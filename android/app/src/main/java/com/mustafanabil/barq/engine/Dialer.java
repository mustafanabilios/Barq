package com.mustafanabil.barq.engine;

import java.io.IOException;
import java.net.InetSocketAddress;

/** The visiting side of a pairing: what the iPhone does after scanning the code, for an Android phone that joined another one. */
public final class Dialer {
    public interface Handler {
        void onLinked(Node.Peer peer);
        /** `goodbye` is true when the other phone left on purpose, false when the link dropped and is being looked for. */
        void onUnlinked(Node.Peer peer, boolean goodbye);
        /** Never got through, or not let in. */
        void onFailed(BarqException error);
    }

    private final InetSocketAddress host;
    private final String token, id, name;
    private final int port;
    private final Handler handler;
    private volatile Wire.Link link;
    private volatile boolean stopped;

    /** `port` is where this phone's own [Node] listens, so that the host can send files too. */
    public Dialer(InetSocketAddress host, String token, String id, String name, int port, Handler handler) {
        this.host = host;
        this.token = token;
        this.id = id;
        this.name = name;
        this.port = port;
        this.handler = handler;
    }

    public void start() {
        Thread t = new Thread(this::run, "barq-dial");
        t.setDaemon(true);
        t.start();
    }

    /** Says goodbye first when the link is still there. */
    public void stop() {
        stopped = true;
        Wire.Link l = link;
        if (l == null) return;
        Thread t = new Thread(() -> {
            try { l.send(Wire.CANCEL, null); } catch (IOException ignored) { }
            l.closeSoon();
        }, "barq-bye");
        t.setDaemon(true);
        t.start();
    }

    private void run() {
        long since = System.nanoTime();
        boolean linkedOnce = false;
        while (!stopped) {
            Node.Peer peer = null;
            boolean goodbye = false;
            Wire.Link l = null;
            try {
                l = new Wire.Link(Wire.connect(host, 3000));
                l.expectFirstWord(4000);
                l.send(Wire.HELLO, Json.map("version", Wire.VERSION, "token", token, "id", id, "name", name, "port", port, "move", 1));
                Wire.Frame f = l.read();
                while (f.type == Wire.PING) f = l.read();
                if (f.type != Wire.HELLO_OK) {
                    l.close();
                    handler.onFailed(new BarqException("update".equals(Json.string(f.body, "reason", "")) ? BarqException.Kind.UPDATE : BarqException.Kind.DECLINED));
                    return;
                }
                peer = new Node.Peer(Json.string(f.body, "id", ""), Json.string(f.body, "name", "Android"), host, Json.number(f.body, "move", 0) > 0);
                link = l;
                if (stopped) { stop(); return; }
                l.startHeartbeat();
                linkedOnce = true;
                handler.onLinked(peer);
                while (l.read().type != Wire.CANCEL) { /* pings keep the pairing alive */ }
                goodbye = true;
            } catch (IOException ignored) {
                // Try again below.
            }
            if (l != null) l.close();
            link = null;
            if (stopped) return;
            if (peer != null) {
                handler.onUnlinked(peer, goodbye);
                if (goodbye) return;
                since = System.nanoTime();
            } else if (System.nanoTime() - since > (linkedOnce ? Wire.RECONNECT_MS : 20_000) * 1_000_000L) {
                handler.onFailed(new BarqException(linkedOnce ? BarqException.Kind.LOST : BarqException.Kind.NO_ROUTE));
                return;
            }
            try { Thread.sleep(300); } catch (InterruptedException e) { return; }
        }
    }
}
