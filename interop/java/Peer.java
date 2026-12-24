import com.mustafanabil.barq.engine.*;
import java.io.*;
import java.net.*;
import java.nio.channels.FileChannel;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;

/**
 * Command-line stand-in for the Android app, built on the exact same engine.
 *   Peer serve <port> <outDir> [sendBackDir]   accept a pairing, take files, then send a folder back
 *   Peer push <port> <dir>                     send a folder
 *   Peer phone <port> <sendDir> <recvDir> <myPort>  play the iPhone against the Android app
 *   Peer selftest                              Java to Java, clean and with cut connections
 */
public final class Peer {
    static final String TOKEN = "interop-token";
    static final String PICTURE = "aB3/+".repeat(12_000);

    static final class DirSink implements ReceiveSession.Sink {
        final Path dir;
        DirSink(Path dir) { this.dir = dir; }
        public ReceiveSession.Target create(int index, String name, long size) throws IOException {
            Files.createDirectories(dir);
            Path tmp = dir.resolve(".part-" + index);
            FileChannel ch = FileChannel.open(tmp, StandardOpenOption.CREATE, StandardOpenOption.WRITE, StandardOpenOption.TRUNCATE_EXISTING);
            return new ReceiveSession.Target() {
                public FileChannel channel() { return ch; }
                public boolean commit() throws IOException { ch.close(); Files.move(tmp, dir.resolve(name), StandardCopyOption.REPLACE_EXISTING); return false; }
                public void abort() { try { ch.close(); Files.deleteIfExists(tmp); } catch (IOException ignored) { } }
            };
        }
    }

    static List<SendSession.Source> sources(Path dir) throws IOException {
        List<SendSession.Source> out = new ArrayList<>();
        try (DirectoryStream<Path> s = Files.newDirectoryStream(dir)) {
            for (Path p : s) {
                if (!Files.isRegularFile(p) || p.getFileName().toString().startsWith(".")) continue;
                long size = Files.size(p);
                out.add(new SendSession.Source() {
                    public String name() { return p.getFileName().toString(); }
                    public long size() { return size; }
                    public FileChannel open() throws IOException { return FileChannel.open(p, StandardOpenOption.READ); }
                });
            }
        }
        return out;
    }

    static String mbps(long bytes, long nanos) { return String.format(Locale.US, "%.0f MB/s", bytes / 1e6 / (nanos / 1e9)); }

    static SendSession.Listener quiet() {
        return new SendSession.Listener() {
            public void onAccepted() { System.out.println("  [java] accepted"); }
            public void onReconnecting(boolean r) { if (r) System.out.println("  [java] reconnecting"); }
        };
    }

    static Node node(Path out, BlockingQueue<Object> events) {
        return new Node(TOKEN, "java-peer", "Java Phone", new Node.Handler() {
            public void onLinked(Node.Peer p) { System.out.println("  [java] linked to " + p.name + " at " + p.address); events.add(p); }
            public void onUnlinked(Node.Peer p, boolean goodbye) { System.out.println("  [java] unlinked"); }
            public void onOffer(ReceiveSession s) {
                long t0 = System.nanoTime();
                if (!s.picture.isEmpty()) System.out.println("  [java] " + (s.picture.equals(PICTURE) ? "picture arrived" : s.picture.startsWith("/9j/") ? "picture arrived, a JPEG of " + s.picture.length() * 3 / 4000 + " KB" : "PICTURE BROKEN"));
                try {
                    s.accept(new DirSink(out), new ReceiveSession.Listener() {
                        public void onReconnecting(boolean r) { System.out.println("  [java] receiver reconnecting=" + r); }
                        public void onFinished(int photos, int files) {
                            System.out.println("  [java] received " + files + " files, " + s.total() + " bytes, " + mbps(s.total(), System.nanoTime() - t0));
                            events.add("received");
                        }
                        public void onFailed(BarqException e) { System.out.println("  [java] failed " + e); events.add(e); }
                    });
                } catch (IOException e) { events.add(e); }
            }
        });
    }

    public static void main(String[] a) throws Exception {
        if (a[0].equals("serve")) {
            BlockingQueue<Object> events = new LinkedBlockingQueue<>();
            Node node = node(Paths.get(a[2]), events);
            System.out.println("  [java] listening on " + node.start(Integer.parseInt(a[1])));
            Node.Peer peer = null;
            while (true) {
                Object e = events.poll(120, TimeUnit.SECONDS);
                if (e == null) throw new IllegalStateException("timed out");
                if (e instanceof Node.Peer) peer = (Node.Peer) e;
                else if (e instanceof Exception) throw (Exception) e;
                else if (e.equals("received")) break;
            }
            if (a.length > 3) {
                if (peer == null) throw new IllegalStateException("no link");
                List<SendSession.Source> files = sources(Paths.get(a[3]));
                InetSocketAddress to = a.length > 4 ? new InetSocketAddress("127.0.0.1", Integer.parseInt(a[4])) : peer.address;
                SendSession s = new SendSession(to, files, "java-peer", "Java Phone", TOKEN);
                s.picture = PICTURE;
                long t0 = System.nanoTime();
                SendSession.Result r = s.run(quiet());
                System.out.println("  [java] sent back " + (r.photos + r.files) + " files, " + mbps(s.total(), System.nanoTime() - t0));
            }
            Thread.sleep(1500);
            System.exit(0);
        } else if (a[0].equals("phone")) {
            // Plays the iPhone against the Android app: pair, send a folder, take the same files back.
            BlockingQueue<Object> events = new LinkedBlockingQueue<>();
            int mine = node(Paths.get(a[3]), events).start(Integer.parseInt(a[4]));
            InetSocketAddress android = new InetSocketAddress("127.0.0.1", Integer.parseInt(a[1]));
            System.out.println("  [phone] paired with " + PhoneClient.pair(android, TOKEN, "Test iPhone", mine));
            SendSession s = new SendSession(android, sources(Paths.get(a[2])), "test-phone", "Test iPhone", TOKEN);
            s.picture = PICTURE;
            long t0 = System.nanoTime();
            SendSession.Result r = s.run(quiet());
            System.out.println("  [phone] sent; Android saved " + r.photos + " to the gallery, " + r.files + " to Downloads, " + mbps(s.total(), System.nanoTime() - t0));
            Object e = events.poll(90, TimeUnit.SECONDS);
            if (!"received".equals(e)) throw new IllegalStateException("nothing came back: " + e);
            Thread.sleep(1000);
            System.exit(0);
        } else if (a[0].equals("push")) {
            SendSession s = new SendSession(new InetSocketAddress("127.0.0.1", Integer.parseInt(a[1])), sources(Paths.get(a[2])), "java-peer", "Java Phone", TOKEN);
            s.picture = PICTURE;
            long t0 = System.nanoTime();
            SendSession.Result r = s.run(quiet());
            System.out.println("  [java] sent " + (r.photos + r.files) + " files, " + mbps(s.total(), System.nanoTime() - t0));
            System.exit(0);
        } else {
            selftest();
            System.exit(0);
        }
    }

    static void make(Path dir, Object... nameSize) throws IOException {
        Files.createDirectories(dir);
        Random rnd = new Random(7);
        for (int i = 0; i < nameSize.length; i += 2) {
            byte[] block = new byte[1 << 20];
            long left = ((Number) nameSize[i + 1]).longValue();
            try (OutputStream o = Files.newOutputStream(dir.resolve((String) nameSize[i]))) {
                while (left > 0) { rnd.nextBytes(block); int n = (int) Math.min(left, block.length); o.write(block, 0, n); left -= n; }
            }
        }
    }

    static void same(Path a, Path b) throws IOException {
        int n = 0;
        try (DirectoryStream<Path> s = Files.newDirectoryStream(a)) {
            for (Path p : s) {
                Path q = b.resolve(p.getFileName().toString());
                if (Files.mismatch(p, q) != -1) throw new IOException("MISMATCH " + p);
                n++;
            }
        }
        System.out.println("  identical: " + n + " files");
    }

    static void selftest() throws Exception {
        Path base = Files.createTempDirectory("barq");
        Path src = base.resolve("src");
        make(src, "video 4K.mp4", 700_000_001L, "صورة.jpg", 3_456_789L, "empty.txt", 0L, "one.bin", 1L, "exact.bin", 8L * 1024 * 1024);
        Path many = base.resolve("many");
        Object[] small = new Object[1200];
        for (int i = 0; i < 600; i++) { small[i * 2] = "IMG_" + i + ".heic"; small[i * 2 + 1] = 40_000L + i * 997; }
        make(many, small);

        run("clean, big file", src, base.resolve("out1"), new long[0]);
        run("600 small files", many, base.resolve("out2"), new long[0]);
        run("link cut 3 times", src, base.resolve("out3"), new long[]{250, 2200, 4300});
        run("small files, link cut twice", many, base.resolve("out4"), new long[]{120, 1900});
        cancelTest(src, base.resolve("out5"));
        System.out.println("ALL OK");
    }

    static void run(String title, Path src, Path out, long[] cuts) throws Exception {
        System.out.println(title);
        BlockingQueue<Object> events = new LinkedBlockingQueue<>();
        Node node = node(out, events);
        int port = node.start(0);
        ChaosProxy proxy = cuts.length > 0 ? new ChaosProxy(0, new InetSocketAddress("127.0.0.1", port), cuts, 700) : null;
        int to = proxy == null ? port : proxy.server.getLocalPort();
        SendSession s = new SendSession(new InetSocketAddress("127.0.0.1", to), sources(src), "x", "Sender", TOKEN);
        long t0 = System.nanoTime();
        SendSession.Result r = s.run(quiet());
        System.out.println("  sender done: " + r.files + " files, " + mbps(s.total(), System.nanoTime() - t0));
        same(src, out);
        node.stop();
    }

    static void cancelTest(Path src, Path out) throws Exception {
        System.out.println("cancel half way");
        BlockingQueue<Object> events = new LinkedBlockingQueue<>();
        Node node = node(out, events);
        int port = node.start(0);
        SendSession s = new SendSession(new InetSocketAddress("127.0.0.1", port), sources(src), "x", "Sender", TOKEN);
        ChaosProxy.daemon(() -> { while (s.transferred() < 50_000_000) Thread.onSpinWait(); s.cancel(); });
        try { s.run(quiet()); throw new IllegalStateException("should have been cancelled"); }
        catch (BarqException e) { System.out.println("  sender: " + e.kind); }
        Object e = events.poll(5, TimeUnit.SECONDS);
        System.out.println("  receiver: " + e);
        if (!(e instanceof BarqException)) throw new IllegalStateException("receiver did not notice");
        node.stop();
    }
}
