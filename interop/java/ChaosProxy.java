import java.io.*;
import java.net.*;
import java.util.*;
import java.util.concurrent.*;

/** TCP proxy that cuts every connection, and refuses new ones for a moment, at the given times. */
public final class ChaosProxy {
    private final Set<Socket> open = ConcurrentHashMap.newKeySet();
    private volatile boolean down;
    final ServerSocket server;

    ChaosProxy(int listen, InetSocketAddress target, long[] cutAtMs, long downMs) throws IOException {
        server = new ServerSocket(listen, 64, InetAddress.getByName("127.0.0.1"));
        daemon(() -> {
            while (true) {
                try {
                    Socket a = server.accept();
                    if (down) { a.close(); continue; }
                    Socket b = new Socket();
                    b.connect(target, 3000);
                    open.add(a); open.add(b);
                    daemon(() -> pipe(a, b));
                    daemon(() -> pipe(b, a));
                } catch (IOException e) { if (server.isClosed()) return; }
            }
        });
        long start = System.currentTimeMillis();
        daemon(() -> {
            for (long at : cutAtMs) {
                try { Thread.sleep(Math.max(0, start + at - System.currentTimeMillis())); } catch (InterruptedException e) { return; }
                down = true;
                System.out.println("  [proxy] cutting " + open.size() / 2 + " connections for " + downMs + " ms");
                for (Socket s : open) try { s.close(); } catch (IOException ignored) { }
                open.clear();
                try { Thread.sleep(downMs); } catch (InterruptedException e) { return; }
                down = false;
            }
        });
    }

    private void pipe(Socket from, Socket to) {
        byte[] buf = new byte[256 * 1024];
        try {
            InputStream in = from.getInputStream(); OutputStream out = to.getOutputStream();
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            to.shutdownOutput();
        } catch (IOException e) {
            try { from.close(); } catch (IOException ignored) { }
            try { to.close(); } catch (IOException ignored) { }
        }
    }

    static void daemon(Runnable r) { Thread t = new Thread(r); t.setDaemon(true); t.start(); }

    /** ChaosProxy <listen> <host> <port> <downMs> <cutAtMs...> */
    public static void main(String[] a) throws Exception {
        long[] cuts = new long[a.length - 4];
        for (int i = 4; i < a.length; i++) cuts[i - 4] = Long.parseLong(a[i]);
        new ChaosProxy(Integer.parseInt(a[0]), new InetSocketAddress(a[1], Integer.parseInt(a[2])), cuts, Long.parseLong(a[3]));
        Thread.sleep(Long.MAX_VALUE);
    }
}
