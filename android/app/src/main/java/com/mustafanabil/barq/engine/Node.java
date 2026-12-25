package com.mustafanabil.barq.engine;

import java.io.IOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.StandardSocketOptions;
import java.nio.channels.ServerSocketChannel;
import java.nio.channels.SocketChannel;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/** The listening side: pairs with an iPhone and takes its files. */
public final class Node {
    /** The paired phone and where to reach it. */
    public static final class Peer {
        public final String id;
        public final String name;
        public final InetSocketAddress address;
        /** Barq over there is new enough to take a whole photo library. */
        public final boolean canMove;

        Peer(String id, String name, InetSocketAddress address, boolean canMove) {
            this.id = id;
            this.name = name;
            this.address = address;
            this.canMove = canMove;
        }
    }

    public interface Handler {
        void onLinked(Peer peer);
        /** `goodbye` is true when the other phone left on purpose, false when the link dropped. */
        void onUnlinked(Peer peer, boolean goodbye);
        /** Must answer with accept() or decline(), from any thread. */
        void onOffer(ReceiveSession session);
    }

    private final String token;
    private final String id;
    private final String name;
    private final Handler handler;
    private final Map<String, ReceiveSession> sessions = new ConcurrentHashMap<>();
    private ServerSocketChannel server;
    private volatile Wire.Link link;
    private volatile boolean stopped;

    public Node(String token, String id, String name, Handler handler) {
        this.token = token;
        this.id = id;
        this.name = name;
        this.handler = handler;
    }

    public int start(int port) throws IOException {
        server = ServerSocketChannel.open();
        server.socket().setReuseAddress(true);
        try {
            server.socket().bind(new InetSocketAddress(port), 64);
        } catch (IOException e) {
            server.socket().bind(new InetSocketAddress(0), 64);
        }
        spawn("barq-accept", () -> {
            while (!stopped) {
                try {
                    SocketChannel ch = server.accept();
                    ch.setOption(StandardSocketOptions.TCP_NODELAY, true);
                    spawn("barq-in", () -> serve(ch));
                } catch (IOException e) {
                    if (!server.isOpen()) return;
                }
            }
        });
        return server.socket().getLocalPort();
    }

    public void stop() {
        stopped = true;
        Wire.Link l = link;
        if (l != null) l.close();
        try { if (server != null) server.close(); } catch (IOException ignored) { }
    }

    /** Ends the pairing but keeps listening. */
    public void unlink() {
        Wire.Link l = link;
        if (l == null) return;
        spawn("barq-bye", () -> {
            try { l.send(Wire.CANCEL, null); } catch (IOException ignored) { }
            l.closeSoon();
        });
    }

    private void serve(SocketChannel ch) {
        // A connection that says nothing within 10 seconds is dropped.
        final boolean[] spoke = {false};
        spawn("barq-guard", () -> {
            try { Thread.sleep(10_000); } catch (InterruptedException ignored) { }
            if (!spoke[0]) Wire.close(ch);
        });
        try {
            Wire.Link conn = new Wire.Link(ch);
            Wire.Frame f = conn.read();
            spoke[0] = true;
            switch (f.type) {
                case Wire.HELLO: serveLink(conn, f.body); break;
                case Wire.OFFER: serveOffer(conn, f.body); break;
                case Wire.RESUME: {
                    ReceiveSession s = sessions.get(Json.string(f.body, "sessionID", ""));
                    if (s != null) {
                        s.serveControl(conn, true);
                    } else {
                        conn.send(Wire.DECLINE, Json.map("reason", "unknown"));
                        conn.closeSoon();
                    }
                    break;
                }
                case Wire.DATA_HELLO: {
                    ReceiveSession s = sessions.get(Json.string(f.body, "sessionID", ""));
                    if (s != null) s.serveData(ch); else Wire.close(ch);
                    break;
                }
                default: Wire.close(ch);
            }
        } catch (IOException | RuntimeException e) {
            Wire.close(ch);
        }
    }

    private void serveOffer(Wire.Link conn, Map<String, Object> body) throws IOException {
        if (Json.number(body, "version", 0) != Wire.VERSION) {
            conn.send(Wire.DECLINE, Json.map("reason", "update"));
            conn.closeSoon();
            return;
        }
        // Only the phone that scanned our code knows the token.
        if (!token.equals(Json.string(body, "token", ""))) {
            conn.send(Wire.DECLINE, Json.map("reason", "declined"));
            conn.closeSoon();
            return;
        }
        String key = Json.string(body, "sessionID", "");
        ReceiveSession known = sessions.get(key);
        if (known != null) {
            // Our first answer got lost, so the iPhone asked again.
            known.serveControl(conn, true);
            return;
        }
        ReceiveSession session = new ReceiveSession(body, conn, () -> sessions.remove(key));
        sessions.put(key, session);
        spawn("barq-offer", () -> handler.onOffer(session));
        session.serveControl(conn, false);
    }

    private void serveLink(Wire.Link conn, Map<String, Object> body) throws IOException {
        if (!token.equals(Json.string(body, "token", ""))) {
            conn.send(Wire.DECLINE, Json.map("reason", "declined"));
            conn.closeSoon();
            return;
        }
        if (Json.number(body, "version", 0) != Wire.VERSION) {
            conn.send(Wire.DECLINE, Json.map("reason", "update"));
            conn.closeSoon();
            return;
        }
        InetAddress remote = ((InetSocketAddress) conn.ch.getRemoteAddress()).getAddress();
        Peer peer = new Peer(Json.string(body, "id", ""), Json.string(body, "name", "iPhone"),
                new InetSocketAddress(remote, (int) Json.number(body, "port", 0)), Json.number(body, "move", 0) > 0);
        Wire.Link old = link;
        link = conn;
        if (old != null) old.close();
        conn.send(Wire.HELLO_OK, Json.map("id", id, "name", name, "version", Wire.VERSION, "move", 1));
        conn.startHeartbeat();
        handler.onLinked(peer);
        boolean goodbye = false;
        try {
            while (conn.read().type != Wire.CANCEL) { /* pings keep the pairing alive */ }
            goodbye = true;
        } catch (IOException ignored) {
        } finally {
            conn.close();
            if (link == conn) {
                link = null;
                handler.onUnlinked(peer, goodbye);
            }
        }
    }

    private static void spawn(String name, Runnable r) {
        Thread t = new Thread(r, name);
        t.setDaemon(true);
        t.start();
    }
}
