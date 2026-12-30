package com.mustafanabil.barq.engine;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.ByteBuffer;
import java.nio.channels.FileChannel;
import java.nio.channels.SocketChannel;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicLong;

/** Sends a batch of files over several parallel connections and survives dropped links. */
public final class SendSession {
    public interface Source {
        String name();
        long size();
        FileChannel open() throws IOException;
        /** What the gallery knows about it: see PhotoInfo in WireProtocol.swift. Null for ordinary files. */
        default java.util.Map<String, Object> info() { return null; }
    }

    public interface Listener {
        void onAccepted();
        void onReconnecting(boolean reconnecting);
        /** Every byte is on the other phone's disk. Saving to its library may still take a moment. */
        default void onDelivered() { }
    }

    public static final class Result {
        public final int photos;
        public final int files;

        Result(int photos, int files) {
            this.photos = photos;
            this.files = files;
        }
    }

    private static final class Segment {
        final int file;
        final long offset;
        final int length;

        Segment(int file, long offset, int length) {
            this.file = file;
            this.offset = offset;
            this.length = length;
        }
    }

    /** Work shared by all data connections. A segment is "in flight" until the receiver confirms it. */
    private static final class Queue {
        private static final long MAX_IN_FLIGHT = 24L * 1024 * 1024;
        private final ArrayDeque<Segment> pending = new ArrayDeque<>();
        private final List<ArrayDeque<Segment>> inFlight = new ArrayList<>();
        private int outstanding;

        Queue(List<Segment> all, int workers) {
            pending.addAll(all);
            outstanding = all.size();
            for (int i = 0; i < workers; i++) inFlight.add(new ArrayDeque<>());
        }

        synchronized boolean done() { return outstanding == 0; }

        /** Next segment for this worker, or null if there is nothing to do right now. */
        synchronized Segment next(int worker) throws InterruptedException {
            long bytes = 0;
            for (Segment s : inFlight.get(worker)) bytes += s.length;
            if (!pending.isEmpty() && bytes < MAX_IN_FLIGHT) {
                Segment s = pending.poll();
                inFlight.get(worker).add(s);
                return s;
            }
            if (outstanding > 0) wait(50);
            return null;
        }

        synchronized int ack(int worker, int file, long offset) {
            ArrayDeque<Segment> list = inFlight.get(worker);
            for (Segment s : list) {
                if (s.file == file && s.offset == offset) {
                    list.remove(s);
                    outstanding--;
                    notifyAll();
                    return s.length;
                }
            }
            return 0;
        }

        synchronized void requeue(int worker) {
            ArrayDeque<Segment> list = inFlight.get(worker);
            while (!list.isEmpty()) pending.addFirst(list.pollLast());
            notifyAll();
        }
    }

    public final String sessionId = UUID.randomUUID().toString();
    private volatile InetSocketAddress target;
    private final List<Source> files;
    private final String senderId;
    private final String senderName;
    private final String token;
    private final long total;
    private final AtomicLong sent = new AtomicLong();
    private final Queue queue;

    /** A small JPEG of the first photo in base64, shown on the other phone while files arrive. Set before run(). */
    public volatile String picture = "";
    /** Set before run() when this is one step of moving a whole library. */
    public volatile MoveTag move;
    private final AtomicBoolean delivered = new AtomicBoolean();
    private volatile Listener listener;

    private volatile Wire.Link control;
    private volatile boolean linkUp;
    private volatile boolean stopping;
    private volatile boolean cancelled;
    private volatile IOException fileError;
    private final List<SocketChannel> data = Collections.synchronizedList(new ArrayList<>());

    public SendSession(InetSocketAddress target, List<Source> files, String senderId, String senderName, String token) {
        this.target = target;
        this.files = files;
        this.senderId = senderId;
        this.senderName = senderName;
        this.token = token;
        long sum = 0;
        List<Segment> segments = new ArrayList<>();
        for (int i = 0; i < files.size(); i++) {
            long size = files.get(i).size();
            sum += size;
            for (long off = 0; off < size; off += Wire.SEGMENT_SIZE) {
                segments.add(new Segment(i, off, (int) Math.min(Wire.SEGMENT_SIZE, size - off)));
            }
        }
        total = sum;
        queue = new Queue(segments, Wire.STREAMS);
    }

    /** The other phone has come back under another address. */
    public void moveTo(InetSocketAddress address) { target = address; }

    public long total() { return total; }

    public long transferred() { return Math.max(0, Math.min(total, sent.get())); }

    /** Blocks until the receiver confirms everything is saved. */
    public Result run(Listener listener) throws BarqException {
        boolean started = false;
        long lostAt = 0;
        this.listener = listener;
        try {
            Wire.Link link = open(20_000);
            if (link == null) throw new BarqException(BarqException.Kind.NO_ROUTE);
            List<Object> list = new ArrayList<>();
            for (Source f : files) {
                java.util.Map<String, Object> file = Json.map("name", f.name(), "size", f.size());
                java.util.Map<String, Object> info = f.info();
                if (info != null) file.put("info", info);
                list.add(file);
            }
            // Until the other phone has answered, it may never have seen the offer, so it is sent again.
            boolean delivered = false;
            while (true) {
                try {
                    if (!delivered) {
                        java.util.Map<String, Object> offer = Json.map("version", Wire.VERSION, "sessionID", sessionId, "senderID", senderId,
                                "senderName", senderName, "files", list, "streams", Wire.STREAMS, "token", token, "picture", picture);
                        if (move != null) offer.put("move", move.toMap());
                        link.send(Wire.OFFER, offer);
                    } else {
                        link.send(Wire.RESUME, Json.map("sessionID", sessionId));
                    }
                    link.startHeartbeat();
                    link.expectFirstWord(4000);
                    while (true) {
                        Wire.Frame f = link.read();
                        if (f.type == Wire.ACCEPT) {
                            linkUp = true;
                            if (lostAt != 0) listener.onReconnecting(false);
                            lostAt = 0;
                            if (!started) {
                                started = true;
                                listener.onAccepted();
                                startWorkers();
                            }
                        } else if (f.type == Wire.COMPLETE) {
                            sent.set(total);
                            return new Result((int) Json.number(f.body, "savedToPhotos", 0), (int) Json.number(f.body, "savedToFiles", files.size()));
                        } else if (f.type == Wire.CANCEL) {
                            throw new BarqException(BarqException.Kind.REMOTE_CANCELLED);
                        } else if (f.type == Wire.DECLINE) {
                            String reason = Json.string(f.body, "reason", "declined");
                            if (reason.equals("unknown") && !started) {
                                link.spoken = false;
                                delivered = false;
                                throw new IOException("offer lost");
                            }
                            throw declined(reason);
                        }
                    }
                } catch (BarqException e) {
                    throw e;
                } catch (IOException e) {
                    delivered = link.spoken || (delivered && started);
                    linkUp = false;
                    link.close();
                    closeData();
                    if (cancelled) throw new BarqException(BarqException.Kind.CANCELLED);
                    if (fileError != null) throw new BarqException(BarqException.Kind.FILE, String.valueOf(fileError.getMessage()));
                    // Ten minutes in total to get the link back, however many attempts that takes.
                    if (lostAt == 0) {
                        lostAt = System.nanoTime();
                        if (started) listener.onReconnecting(true);
                    }
                    sleep(250);
                    link = open((delivered ? Wire.RECONNECT_MS : 20_000) - (System.nanoTime() - lostAt) / 1_000_000L);
                    if (link == null) {
                        throw new BarqException(cancelled ? BarqException.Kind.CANCELLED : delivered ? BarqException.Kind.LOST : BarqException.Kind.NO_ROUTE);
                    }
                }
            }
        } finally {
            stopping = true;
            linkUp = false;
            Wire.Link c = control;
            if (c != null) c.closeSoon();
            closeData();
        }
    }

    public void cancel() {
        cancelled = true;
        Wire.Link c = control;
        if (c != null) {
            Thread t = new Thread(() -> {
                try { c.send(Wire.CANCEL, null); Thread.sleep(200); } catch (IOException | InterruptedException ignored) { }
                c.close();
            }, "barq-cancel");
            t.setDaemon(true);
            t.start();
        }
    }

    private static BarqException declined(String reason) {
        switch (reason) {
            case "busy": return new BarqException(BarqException.Kind.BUSY);
            case "space": return new BarqException(BarqException.Kind.SPACE);
            case "update": return new BarqException(BarqException.Kind.UPDATE);
            case "unknown": return new BarqException(BarqException.Kind.LOST);
            default: return new BarqException(BarqException.Kind.DECLINED);
        }
    }

    private Wire.Link open(long budgetMs) {
        long deadline = System.nanoTime() + budgetMs * 1_000_000L;
        while (!cancelled && System.nanoTime() < deadline) {
            try {
                Wire.Link link = new Wire.Link(Wire.connect(target, 4000));
                control = link;
                return link;
            } catch (IOException e) {
                sleep(400);
            }
        }
        return null;
    }

    private void startWorkers() {
        for (int i = 0; i < Wire.STREAMS; i++) {
            final int index = i;
            Thread t = new Thread(() -> worker(index), "barq-send-" + i);
            t.setDaemon(true);
            t.start();
        }
        Thread watchdog = new Thread(this::watchStalls, "barq-stall");
        watchdog.setDaemon(true);
        watchdog.start();
    }

    /** If the control link is healthy but no bytes move for a while, restart the data connections. */
    private void watchStalls() {
        long last = -1;
        long since = System.nanoTime();
        while (!stopping) {
            sleep(500);
            long now = sent.get();
            if (now != last || !linkUp || queue.done()) {
                last = now;
                since = System.nanoTime();
            } else if (System.nanoTime() - since > 10_000_000_000L) {
                closeData();
                since = System.nanoTime();
            }
        }
    }

    private void worker(int index) {
        work(index);
        if (queue.done() && delivered.compareAndSet(false, true)) listener.onDelivered();
    }

    private void work(int index) {
        while (!stopping && !queue.done()) {
            if (!linkUp) { sleep(50); continue; }
            SocketChannel ch = null;
            AtomicLong unacked = new AtomicLong();
            boolean clean = false;
            try {
                ch = Wire.connect(target, 6000);
                data.add(ch);
                Wire.writeFully(ch, Wire.encode(Wire.DATA_HELLO, Json.map("sessionID", sessionId, "stream", index)));
                clean = pump(ch, index, unacked);
            } catch (IOException | InterruptedException ignored) {
                // The link hiccuped: whatever was not confirmed goes back in the queue below.
            } finally {
                data.remove(ch);
                if (!clean) Wire.close(ch);
            }
            queue.requeue(index);
            sent.addAndGet(-unacked.getAndSet(0));
            if (clean) return;
            sleep(150);
        }
    }

    private boolean pump(SocketChannel ch, int index, AtomicLong unacked) throws IOException, InterruptedException {
        AtomicBoolean broken = new AtomicBoolean();
        Thread acks = new Thread(() -> {
            ByteBuffer rec = ByteBuffer.allocate(13);
            try {
                while (true) {
                    rec.clear();
                    Wire.readFully(ch, rec);
                    if (rec.get() != Wire.ACK) break;
                    int length = queue.ack(index, rec.getInt(), rec.getLong());
                    unacked.addAndGet(-length);
                }
            } catch (IOException ignored) { }
            broken.set(true);
            Wire.close(ch);
        }, "barq-ack-" + index);
        acks.setDaemon(true);
        acks.start();

        ByteBuffer head = ByteBuffer.allocate(17);
        ByteBuffer buf = ByteBuffer.allocateDirect(Wire.IO_CHUNK);
        int openIndex = -1;
        FileChannel open = null;
        try {
            while (!stopping && !broken.get()) {
                Segment s = queue.next(index);
                if (s == null) {
                    if (!queue.done()) continue;
                    head.clear();
                    head.put(Wire.END).flip();
                    Wire.writeFully(ch, head);
                    ch.shutdownOutput();
                    return true;
                }
                if (openIndex != s.file) {
                    if (open != null) open.close();
                    open = null;
                    try {
                        open = files.get(s.file).open();
                    } catch (IOException | RuntimeException e) {
                        failFile(e);
                        return false;
                    }
                    openIndex = s.file;
                }
                head.clear();
                head.put(Wire.SEGMENT).putInt(s.file).putLong(s.offset).putInt(s.length).flip();
                Wire.writeFully(ch, head);
                int left = s.length;
                long pos = s.offset;
                while (left > 0) {
                    buf.clear();
                    buf.limit(Math.min(left, buf.capacity()));
                    int n = open.read(buf, pos);
                    if (n <= 0) {
                        failFile(new IOException(files.get(s.file).name() + " changed while sending"));
                        return false;
                    }
                    buf.flip();
                    while (buf.hasRemaining()) {
                        int w = ch.write(buf);
                        sent.addAndGet(w);
                        unacked.addAndGet(w);
                    }
                    left -= n;
                    pos += n;
                }
            }
            return false;
        } finally {
            if (open != null) try { open.close(); } catch (IOException ignored) { }
        }
    }

    private void failFile(Exception e) {
        fileError = e instanceof IOException ? (IOException) e : new IOException(e);
        cancelled = false;
        stopping = true;
        Wire.Link c = control;
        if (c != null) {
            try { c.send(Wire.CANCEL, null); } catch (IOException ignored) { }
            c.close();
        }
    }

    private void closeData() {
        synchronized (data) {
            for (SocketChannel ch : data) Wire.close(ch);
        }
    }

    private static void sleep(long ms) {
        try { Thread.sleep(ms); } catch (InterruptedException ignored) { }
    }
}
