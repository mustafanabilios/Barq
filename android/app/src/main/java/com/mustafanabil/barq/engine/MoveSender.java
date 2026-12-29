package com.mustafanabil.barq.engine;

import java.net.InetSocketAddress;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Moves everything a source has to the other phone: a chain of ordinary transfers. As soon as the last byte of one
 * batch has arrived the next one leaves, without waiting until the other phone has filed the photos away.
 * The iPhone's half is MoveSender.swift.
 */
public final class MoveSender {
    public static final class Batch {
        public final List<SendSession.Source> files;
        /** Which photos these are, to remember that they have been moved. */
        public final List<String> ids;
        public final int items;
        public final long units;

        public Batch(List<SendSession.Source> files, List<String> ids, int items, long units) {
            this.files = files;
            this.ids = ids;
            this.items = items;
            this.units = units;
        }
    }

    public interface Source {
        int items();
        long units();
        /** The next batch, or null when there is nothing more. */
        Batch next();
        /** How many couldn't be read. */
        int left();
        /** These are on the other phone now. */
        void saved(List<String> ids);
    }

    private final String id = UUID.randomUUID().toString();
    private volatile InetSocketAddress target;
    private final Source source;
    private final String senderId, senderName, token;
    private final List<SendSession> open = Collections.synchronizedList(new ArrayList<>());
    private final AtomicReference<BarqException> failure = new AtomicReference<>();
    /** Also what is already there. */
    public volatile boolean again;
    private volatile boolean cancelled;
    private volatile boolean welcome;
    private volatile SendSession current;
    private volatile MoveTag currentTag;
    private double fraction;
    private int items;
    private long bytes, finishedBytes;

    public MoveSender(InetSocketAddress target, Source source, String senderId, String senderName, String token) {
        this.target = target;
        this.source = source;
        this.senderId = senderId;
        this.senderName = senderName;
        this.token = token;
    }

    /** The other phone has come back under another address. */
    public void moveTo(InetSocketAddress address) {
        target = address;
        synchronized (open) { for (SendSession s : open) s.moveTo(address); }
    }

    // How far it is. Never goes backwards.

    private synchronized void look() {
        SendSession s = current;
        MoveTag tag = currentTag;
        if (s != null && tag != null) {
            double part = s.total() > 0 ? (double) s.transferred() / s.total() : 0;
            fraction = Math.max(fraction, tag.fraction(part));
            items = Math.max(items, tag.itemsDone(part));
        }
        long now = finishedBytes;
        synchronized (open) { for (SendSession o : open) now += o.transferred(); }
        bytes = Math.max(bytes, now);
    }

    public synchronized double fraction() { look(); return fraction; }
    public synchronized int itemsDone() { look(); return items; }
    public synchronized long bytes() { look(); return bytes; }

    /** Everything sent so far is on the other phone, but not in its photo library yet. */
    public boolean saving() {
        boolean any = false;
        synchronized (open) {
            for (SendSession s : open) {
                if (s.total() == 0) continue;
                if (s.transferred() < s.total()) return false;
                any = true;
            }
        }
        return any;
    }

    public void cancel() {
        cancelled = true;
        cancelOpen();
    }

    private void cancelOpen() {
        List<SendSession> all;
        synchronized (open) { all = new ArrayList<>(open); }
        for (SendSession s : all) s.cancel();
    }

    /** Blocks until everything has arrived. Returns how many stayed behind. */
    public int run(SendSession.Listener listener) throws BarqException {
        int step = 0, before = 0;
        long unitsBefore = 0;
        Thread saving = null;
        try {
            transfer(Collections.emptyList(), new MoveTag(id, step++, source.items(), 0, 0, source.units(), 0, 0, false, 0, again), listener, null);
            welcome = true;
            Batch batch;
            while ((batch = source.next()) != null) {
                MoveTag tag = new MoveTag(id, step++, source.items(), before, batch.items, source.units(), unitsBefore, batch.units, false, 0, again);
                before += batch.items;
                unitsBefore += batch.units;
                if (batch.files.isEmpty()) continue;
                CountDownLatch arrived = new CountDownLatch(1);
                Thread earlier = saving;
                Batch b = batch;
                saving = new Thread(() -> {
                    try {
                        transfer(b.files, tag, listener, arrived);
                        source.saved(b.ids);
                    } catch (BarqException e) {
                        failure.compareAndSet(null, e);
                    } finally {
                        arrived.countDown();
                    }
                }, "barq-move");
                saving.setDaemon(true);
                saving.start();
                // At most one batch is being filed away over there while the next one travels.
                if (earlier != null) earlier.join();
                arrived.await();
                check();
            }
            if (saving != null) saving.join();
            check();
            transfer(Collections.emptyList(), new MoveTag(id, step, source.items(), before, 0, source.units(), unitsBefore, 0, true, source.left(), again), listener, null);
            synchronized (this) {
                fraction = 1;
                items = source.items() - source.left();
            }
            return source.left();
        } catch (InterruptedException e) {
            cancelOpen();
            throw new BarqException(BarqException.Kind.CANCELLED);
        } catch (BarqException e) {
            cancelOpen();
            // Once the move was welcome, "no" means that the other person stopped it.
            if (e.kind == BarqException.Kind.DECLINED && welcome) throw new BarqException(BarqException.Kind.REMOTE_CANCELLED);
            throw e;
        }
    }

    private void check() throws BarqException {
        BarqException e = failure.get();
        if (e != null) throw e;
        if (cancelled) throw new BarqException(BarqException.Kind.CANCELLED);
    }

    private void transfer(List<SendSession.Source> files, MoveTag tag, SendSession.Listener listener, CountDownLatch arrived) throws BarqException {
        SendSession s = new SendSession(target, files, senderId, senderName, token);
        s.move = tag;
        if (cancelled) throw new BarqException(BarqException.Kind.CANCELLED);
        open.add(s);
        if (!files.isEmpty()) {
            current = s;
            currentTag = tag;
        }
        try {
            s.run(new SendSession.Listener() {
                @Override public void onAccepted() { listener.onAccepted(); }
                @Override public void onReconnecting(boolean reconnecting) { listener.onReconnecting(reconnecting); }
                @Override public void onDelivered() { if (arrived != null) arrived.countDown(); }
            });
        } finally {
            synchronized (this) {
                look();
                open.remove(s);
                finishedBytes += s.transferred();
            }
        }
    }
}
