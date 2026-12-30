package com.mustafanabil.barq.engine;

import java.io.EOFException;
import java.io.IOException;
import java.net.Inet6Address;
import java.net.InetSocketAddress;
import java.net.NetworkInterface;
import java.net.StandardSocketOptions;
import java.nio.ByteBuffer;
import java.nio.channels.SocketChannel;
import java.nio.charset.StandardCharsets;
import java.util.Collections;
import java.util.Map;

/**
 * Barq protocol, version 2. The iPhone side is WireProtocol.swift; the two must stay in step.
 *
 * Control connection, one per transfer: frame = [u32 length][u8 type][JSON], length = type + JSON.
 * Data connections, several per transfer: a DATA_HELLO frame, then binary records:
 *   sender   -> [0x07][file u32][offset u64][length u32] + bytes, and [0x0F] when nothing is left
 *   receiver -> [0x08][file u32][offset u64] once those bytes are written
 * Link connection (iPhone to Android, while the two are paired): HELLO / HELLO_OK, then PINGs.
 *
 * If the control connection drops, the sender opens a new one and sends RESUME; the receiver
 * answers with where things stand (ACCEPT, COMPLETE or DECLINE) and the transfer carries on.
 */
public final class Wire {
    private Wire() {}

    public static final int VERSION = 2;

    public static final int OFFER = 1;
    public static final int ACCEPT = 2;
    public static final int DECLINE = 3;
    public static final int CANCEL = 4;
    public static final int COMPLETE = 5;
    public static final int DATA_HELLO = 6;
    public static final int RESUME = 7;
    public static final int HELLO = 9;
    public static final int HELLO_OK = 10;
    public static final int PING = 11;

    static final byte SEGMENT = 0x07;
    static final byte ACK = 0x08;
    static final byte END = 0x0F;

    static final int SEGMENT_SIZE = 4 * 1024 * 1024;
    static final int IO_CHUNK = 1024 * 1024;
    static final int STREAMS = 4;
    static final int MAX_FRAME = 4 * 1024 * 1024;

    static final long PING_EVERY_MS = 1500;
    static final long SILENCE_MS = 9000;
    /** Long, because the usual reason is that somebody left Barq over there and will open it again. */
    static final long RECONNECT_MS = 600_000;

    public static final class Frame {
        public final int type;
        public final Map<String, Object> body;

        Frame(int type, Map<String, Object> body) {
            this.type = type;
            this.body = body;
        }
    }

    static SocketChannel connect(InetSocketAddress address, int timeoutMs) throws IOException {
        SocketChannel ch = SocketChannel.open();
        try {
            ch.socket().connect(here(address), timeoutMs);
            ch.setOption(StandardSocketOptions.TCP_NODELAY, true);
            return ch;
        } catch (IOException | RuntimeException e) {
            close(ch);
            if (e instanceof IOException) throw (IOException) e;
            throw new IOException(e);
        }
    }

    /**
     * An address of the kind fe80::1 only means something together with the network interface it is on. When a phone
     * leaves a direct network and comes back, that interface is a new one with a new number, and the old address leads nowhere.
     */
    static InetSocketAddress here(InetSocketAddress address) {
        if (!(address.getAddress() instanceof Inet6Address) || !address.getAddress().isLinkLocalAddress()) return address;
        Inet6Address a = (Inet6Address) address.getAddress();
        try {
            NetworkInterface other = null;
            for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (!n.isUp()) continue;
                if (n.getIndex() == a.getScopeId()) return address;
                if (n.getName().startsWith("p2p")) other = n;
            }
            return other == null ? address : new InetSocketAddress(Inet6Address.getByAddress(null, a.getAddress(), other.getIndex()), address.getPort());
        } catch (IOException e) {
            return address;
        }
    }

    static void close(SocketChannel ch) {
        if (ch == null) return;
        try { ch.close(); } catch (IOException ignored) { }
    }

    static void writeFully(SocketChannel ch, ByteBuffer buf) throws IOException {
        while (buf.hasRemaining()) ch.write(buf);
    }

    static void readFully(SocketChannel ch, ByteBuffer buf) throws IOException {
        while (buf.hasRemaining()) {
            if (ch.read(buf) < 0) throw new EOFException();
        }
        buf.flip();
    }

    static ByteBuffer encode(int type, Map<String, Object> body) {
        byte[] json = Json.write(body == null ? Json.map() : body).getBytes(StandardCharsets.UTF_8);
        ByteBuffer buf = ByteBuffer.allocate(5 + json.length);
        buf.putInt(json.length + 1).put((byte) type).put(json).flip();
        return buf;
    }

    static Frame readFrame(SocketChannel ch) throws IOException {
        ByteBuffer head = ByteBuffer.allocate(4);
        readFully(ch, head);
        int length = head.getInt();
        if (length < 1 || length > MAX_FRAME) throw new BarqException(BarqException.Kind.PROTOCOL, "frame " + length);
        ByteBuffer data = ByteBuffer.allocate(length);
        readFully(ch, data);
        int type = data.get() & 0xFF;
        byte[] json = new byte[data.remaining()];
        data.get(json);
        try {
            return new Frame(type, json.length == 0 ? Json.map() : Json.object(new String(json, StandardCharsets.UTF_8)));
        } catch (RuntimeException e) {
            throw new BarqException(BarqException.Kind.PROTOCOL, "json");
        }
    }

    /** A frame connection that keeps itself honest: pings regularly and closes when the peer goes silent. */
    static final class Link {
        final SocketChannel ch;
        private final Object writeLock = new Object();
        private volatile long lastHeard = System.nanoTime();
        private volatile boolean closed;
        /** Something has arrived on this connection, so the app at the other end is awake. */
        volatile boolean spoken;

        Link(SocketChannel ch) { this.ch = ch; }

        void send(int type, Map<String, Object> body) throws IOException {
            ByteBuffer buf = encode(type, body);
            synchronized (writeLock) { writeFully(ch, buf); }
        }

        Frame read() throws IOException {
            Frame f = readFrame(ch);
            lastHeard = System.nanoTime();
            spoken = true;
            return f;
        }

        void startHeartbeat() {
            Thread t = new Thread(() -> {
                while (!closed && ch.isOpen()) {
                    if (System.nanoTime() - lastHeard > SILENCE_MS * 1_000_000L) { close(); return; }
                    try {
                        send(PING, null);
                        Thread.sleep(PING_EVERY_MS);
                    } catch (IOException | InterruptedException e) {
                        close();
                        return;
                    }
                }
            }, "barq-ping");
            t.setDaemon(true);
            t.start();
        }

        /** A sleeping app still accepts connections but never answers. Don't sit there waiting for it. */
        void expectFirstWord(long millis) {
            Thread t = new Thread(() -> {
                try { Thread.sleep(millis); } catch (InterruptedException ignored) { }
                if (!spoken) close();
            }, "barq-first");
            t.setDaemon(true);
            t.start();
        }

        void close() {
            closed = true;
            Wire.close(ch);
        }

        /** Gives the last frame time to leave before closing. */
        void closeSoon() {
            Thread t = new Thread(() -> {
                try { Thread.sleep(1500); } catch (InterruptedException ignored) { }
                close();
            }, "barq-close");
            t.setDaemon(true);
            t.start();
        }
    }
}
