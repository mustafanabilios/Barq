package com.mustafanabil.barq.engine;

import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.channels.SocketChannel;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicLong;

/** Receives one batch of files. Files are saved one by one as they finish. */
public final class ReceiveSession {
    public static final class Item {
        public final String name;
        public final long size;
        /** Milliseconds since 1970 when the photo was taken, or 0. Only sent when a whole library moves. */
        public final long date;
        /** The other phone's own name for the photo, or "". Only sent when a whole library moves. */
        public final String id;
        /** Where it was in an Android gallery, like "DCIM/Camera", or "". Only sent when a whole library moves. */
        public final String folder;

        Item(String name, long size, long date, String id, String folder) {
            this.name = name;
            this.size = size;
            this.date = date;
            this.id = id;
            this.folder = folder;
        }
    }

    /** Where one incoming file is written. */
    public interface Target {
        FileChannel channel() throws IOException;
        /** The file is complete. Returns true if it went to the photo library. */
        boolean commit() throws IOException;
        void abort();
    }

    public interface Sink {
        Target create(int index, Item item) throws IOException;
        /** All of these are coming, in about this order. A chance to get ready before the first byte is here. */
        default void begin(List<Item> items) { }
        /** Nothing more is coming. */
        default void end() { }
    }

    public interface Listener {
        void onReconnecting(boolean reconnecting);
        void onFinished(int photos, int files);
        void onFailed(BarqException error);
    }

    private static final class Slot {
        final Set<Long> done = new HashSet<>();
        long left;
        Target target;
        boolean committed;
    }

    private enum State { PENDING, ACCEPTED, FINISHED, ENDED }

    public final String sessionId;
    public final String senderId;
    public final String senderName;
    public final String token;
    /** See SendSession.picture. Empty when the other phone runs Barq 1.1. */
    public final String picture;
    public final List<Item> items;
    /** Set when this is one step of moving a whole photo library. */
    public final MoveTag move;
    private final long total;
    private final AtomicLong received = new AtomicLong();
    private final Slot[] slots;
    private final List<SocketChannel> data = Collections.synchronizedList(new ArrayList<>());
    private final Runnable onClosed;
    private final ThreadPoolExecutor committers = new ThreadPoolExecutor(3, 3, 5, TimeUnit.SECONDS, new LinkedBlockingQueue<>(), r -> {
        Thread t = new Thread(r, "barq-save");
        t.setDaemon(true);
        return t;
    });

    private Wire.Link control;
    private State state = State.PENDING;
    private int filesLeft;
    private int photos;
    private int saved;
    private Sink sink;
    private Listener listener;
    private long lostAt;

    ReceiveSession(Map<String, Object> offer, Wire.Link control, Runnable onClosed) throws BarqException {
        this.control = control;
        this.onClosed = onClosed;
        committers.allowCoreThreadTimeOut(true);
        sessionId = Json.string(offer, "sessionID", "");
        senderId = Json.string(offer, "senderID", "");
        senderName = Json.string(offer, "senderName", "iPhone");
        token = Json.string(offer, "token", "");
        picture = Json.string(offer, "picture", "");
        move = MoveTag.from(offer.get("move"));
        Object raw = offer.get("files");
        if (sessionId.isEmpty() || !(raw instanceof List)) throw new BarqException(BarqException.Kind.PROTOCOL, "offer");
        List<Item> list = new ArrayList<>();
        long sum = 0;
        for (Object o : (List<?>) raw) {
            if (!(o instanceof Map)) throw new BarqException(BarqException.Kind.PROTOCOL, "offer file");
            @SuppressWarnings("unchecked") Map<String, Object> m = (Map<String, Object>) o;
            long size = Json.number(m, "size", -1);
            if (size < 0) throw new BarqException(BarqException.Kind.PROTOCOL, "offer size");
            list.add(new Item(cleanName(Json.string(m, "name", "File")), size, takenAt(m.get("info")), text(m.get("info"), "id"), cleanFolder(text(m.get("info"), "folder"))));
            sum += size;
        }
        items = Collections.unmodifiableList(list);
        total = sum;
        slots = new Slot[items.size()];
        for (int i = 0; i < slots.length; i++) {
            slots[i] = new Slot();
            slots[i].left = items.get(i).size;
        }
        filesLeft = slots.length;
    }

    private static String text(Object info, String key) {
        Object value = info instanceof Map ? ((Map<?, ?>) info).get(key) : null;
        return value instanceof String ? (String) value : "";
    }

    /** Comes from another device, so only plain folders inside the places for photos and videos are taken. */
    static String cleanFolder(String folder) {
        StringBuilder out = new StringBuilder();
        for (String part : folder.split("/")) {
            if (part.trim().isEmpty()) continue;
            if (out.length() > 0) out.append('/');
            out.append(cleanName(part));
        }
        String f = out.toString();
        return f.length() <= 200 && (f.startsWith("DCIM/") || f.startsWith("Pictures/") || f.startsWith("Movies/")) ? f : "";
    }

    private static long takenAt(Object info) {
        if (!(info instanceof Map)) return 0;
        Object date = ((Map<?, ?>) info).get("date");
        return date instanceof Number ? (long) (((Number) date).doubleValue() * 1000) : 0;
    }

    /** File names come from another device: keep only a plain name. */
    static String cleanName(String name) {
        String n = name.replace('/', '-').replace('\\', '-').replace(':', '-').replace("\0", "").trim();
        while (n.startsWith(".")) n = n.substring(1);
        if (n.isEmpty()) n = "File";
        if (n.length() > 180) {
            int dot = n.lastIndexOf('.');
            String ext = dot > 0 && n.length() - dot <= 12 ? n.substring(dot) : "";
            n = n.substring(0, 160) + ext;
        }
        return n;
    }

    public long total() { return total; }

    public long transferred() { return Math.max(0, Math.min(total, received.get())); }

    public void accept(Sink sink, Listener listener) throws IOException {
        synchronized (this) {
            if (state != State.PENDING) return;
            this.sink = sink;
            this.listener = listener;
            state = State.ACCEPTED;
        }
        sink.begin(items);
        for (int i = 0; i < slots.length; i++) {
            if (items.get(i).size == 0) completeFile(i);
        }
        Wire.Link c = control;
        try { c.send(Wire.ACCEPT, null); } catch (IOException ignored) { }
        if (slots.length == 0) finishIfDone();
    }

    public void decline(String reason) {
        Wire.Link c;
        synchronized (this) {
            if (state == State.FINISHED || state == State.ENDED) return;
            state = State.ENDED;
            c = control;
        }
        try { c.send(Wire.DECLINE, Json.map("reason", reason)); } catch (IOException ignored) { }
        c.closeSoon();
        onClosed.run();
    }

    /** The same phone started over, so this one is never coming back. */
    public void supersede() { end(new BarqException(BarqException.Kind.REMOTE_CANCELLED)); }

    public void cancel() {
        Wire.Link c = control;
        Thread t = new Thread(() -> { try { c.send(Wire.CANCEL, null); } catch (IOException ignored) { } }, "barq-cancel");
        t.setDaemon(true);
        t.start();
        end(new BarqException(BarqException.Kind.CANCELLED));
    }

    /** Reads the control connection until it closes. Runs on the connection's own thread. */
    void serveControl(Wire.Link link, boolean resumed) {
        if (resumed) {
            State now;
            synchronized (this) {
                Wire.Link old = control;
                control = link;
                if (old != link) old.close();
                lostAt = 0;
                now = state;
            }
            closeData();
            try {
                if (now == State.ACCEPTED) {
                    link.send(Wire.ACCEPT, null);
                    Listener l = listener;
                    if (l != null) l.onReconnecting(false);
                } else if (now == State.FINISHED) {
                    link.send(Wire.COMPLETE, Json.map("savedToPhotos", photos, "savedToFiles", saved));
                } else if (now == State.ENDED) {
                    link.send(Wire.CANCEL, null);
                }
            } catch (IOException ignored) { }
        }
        link.startHeartbeat();
        try {
            while (true) {
                Wire.Frame f = link.read();
                if (f.type == Wire.CANCEL) {
                    end(new BarqException(BarqException.Kind.REMOTE_CANCELLED));
                    return;
                }
            }
        } catch (IOException e) {
            link.close();
            onControlLost(link);
        }
    }

    private void onControlLost(Wire.Link link) {
        final long mark;
        synchronized (this) {
            if (link != control || state == State.FINISHED || state == State.ENDED) return;
            mark = lostAt = System.nanoTime();
        }
        closeData();
        Listener l = listener;
        if (l != null) l.onReconnecting(true);
        long grace = state == State.PENDING ? 8000 : Wire.RECONNECT_MS + 5000;
        Thread t = new Thread(() -> {
            try { Thread.sleep(grace); } catch (InterruptedException ignored) { }
            boolean gone;
            synchronized (this) { gone = lostAt == mark; }
            if (gone) end(new BarqException(BarqException.Kind.LOST));
        }, "barq-grace");
        t.setDaemon(true);
        t.start();
    }

    /** Handles one data connection. Runs on the connection's own thread. */
    void serveData(SocketChannel ch) {
        synchronized (this) {
            if (state != State.ACCEPTED) { Wire.close(ch); return; }
        }
        data.add(ch);
        ByteBuffer head = ByteBuffer.allocate(17);
        ByteBuffer ack = ByteBuffer.allocate(13);
        ByteBuffer buf = ByteBuffer.allocateDirect(Wire.IO_CHUNK);
        long partial = 0;
        try {
            while (true) {
                head.clear();
                head.limit(1);
                Wire.readFully(ch, head);
                byte kind = head.get();
                if (kind == Wire.END) return;
                if (kind != Wire.SEGMENT) throw new BarqException(BarqException.Kind.PROTOCOL, "record " + kind);
                head.clear();
                head.limit(16);
                Wire.readFully(ch, head);
                int file = head.getInt();
                long offset = head.getLong();
                int length = head.getInt();
                if (file < 0 || file >= slots.length || length <= 0 || length > 64 * 1024 * 1024
                        || offset < 0 || offset + length > items.get(file).size) {
                    throw new BarqException(BarqException.Kind.PROTOCOL, "segment");
                }
                FileChannel out = open(file, offset);
                long pos = offset;
                int left = length;
                partial = 0;
                while (left > 0) {
                    buf.clear();
                    buf.limit(Math.min(left, buf.capacity()));
                    // Fill the buffer before writing: fewer, larger writes.
                    while (buf.hasRemaining()) {
                        int n = ch.read(buf);
                        if (n < 0) throw new IOException("closed");
                        if (out != null) { received.addAndGet(n); partial += n; }
                    }
                    buf.flip();
                    int n = buf.remaining();
                    if (out != null) while (buf.hasRemaining()) pos += out.write(buf, pos);
                    left -= n;
                }
                if (out != null) {
                    if (!markDone(file, offset, length)) received.addAndGet(-partial);
                    partial = 0;
                }
                ack.clear();
                ack.put(Wire.ACK).putInt(file).putLong(offset).flip();
                Wire.writeFully(ch, ack);
            }
        } catch (BarqException e) {
            if (e.kind == BarqException.Kind.FILE) { cancelFromHere(e); }
        } catch (IOException ignored) {
            // The sender re-sends whatever we did not confirm.
        } finally {
            received.addAndGet(-partial);
            data.remove(ch);
            Wire.close(ch);
        }
    }

    /** The channel to write to, or null if we already have this segment. */
    private FileChannel open(int file, long offset) throws BarqException {
        Slot slot = slots[file];
        synchronized (slot) {
            if (slot.committed || slot.done.contains(offset)) return null;
            try {
                if (slot.target == null) slot.target = sink.create(file, items.get(file));
                return slot.target.channel();
            } catch (IOException | RuntimeException e) {
                throw new BarqException(BarqException.Kind.FILE, String.valueOf(e.getMessage()));
            }
        }
    }

    private boolean markDone(int file, long offset, int length) throws IOException {
        Slot slot = slots[file];
        boolean complete;
        synchronized (slot) {
            if (!slot.done.add(offset)) return false;
            slot.left -= length;
            complete = slot.left <= 0 && !slot.committed;
            if (complete) slot.committed = true;
        }
        if (complete) commitLater(slot);
        return true;
    }

    /** Publishing a file (gallery scan and so on) is slow, so it must not hold up the network. */
    private void commitLater(Slot slot) {
        committers.execute(() -> {
            try {
                fileSaved(slot.target.commit());
            } catch (IOException | RuntimeException e) {
                cancelFromHere(new BarqException(BarqException.Kind.FILE, String.valueOf(e.getMessage())));
            }
        });
    }

    /** Empty files never get a segment, so they are created on accept. */
    private void completeFile(int file) throws IOException {
        Slot slot = slots[file];
        slot.committed = true;
        slot.target = sink.create(file, items.get(file));
        slot.target.channel();
        fileSaved(slot.target.commit());
    }

    private void fileSaved(boolean photo) {
        synchronized (this) {
            if (photo) photos++; else saved++;
            filesLeft--;
        }
        finishIfDone();
    }

    private void finishIfDone() {
        Wire.Link c;
        synchronized (this) {
            if (filesLeft > 0 || state != State.ACCEPTED) return;
            state = State.FINISHED;
            c = control;
        }
        try { c.send(Wire.COMPLETE, Json.map("savedToPhotos", photos, "savedToFiles", saved)); } catch (IOException ignored) { }
        sink.end();
        listener.onFinished(photos, saved);
        // Stay reachable for a while in case the last message got lost and the sender asks again.
        Thread t = new Thread(() -> {
            try { Thread.sleep(Wire.RECONNECT_MS); } catch (InterruptedException ignored) { }
            onClosed.run();
        }, "barq-linger");
        t.setDaemon(true);
        t.start();
    }

    private void cancelFromHere(BarqException e) {
        try { control.send(Wire.CANCEL, null); } catch (IOException ignored) { }
        end(e);
    }

    private void end(BarqException error) {
        Wire.Link c;
        Listener l;
        synchronized (this) {
            if (state == State.FINISHED || state == State.ENDED) return;
            state = State.ENDED;
            c = control;
            l = listener;
        }
        closeData();
        c.closeSoon();
        for (Slot s : slots) {
            synchronized (s) {
                if (!s.committed && s.target != null) s.target.abort();
                s.committed = true;
            }
        }
        Sink ending = sink;
        if (ending != null) ending.end();
        onClosed.run();
        if (l != null) l.onFailed(error);
    }

    private void closeData() {
        synchronized (data) {
            for (SocketChannel ch : data) Wire.close(ch);
        }
    }
}
