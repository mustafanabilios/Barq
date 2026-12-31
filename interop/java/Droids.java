import com.mustafanabil.barq.engine.*;
import java.io.*;
import java.net.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;

/** Two Android phones on one machine: the greeting, the link, files both ways, a link that breaks, a whole library. Droids <folder> <scratch> */
public final class Droids {
    static int bad;

    static void check(String what, boolean ok) { System.out.println((ok ? "  OK " : "  WRONG ") + what); if (!ok) bad++; }

    static boolean same(Path a, Path b) throws IOException {
        for (SendSession.Source s : Peer.sources(a)) {
            Path other = b.resolve(s.name());
            if (!Files.exists(other) || Files.mismatch(a.resolve(s.name()), other) >= 0) { System.out.println("  differs: " + s.name()); return false; }
        }
        return true;
    }

    static int relinked;

    static boolean arrived(BlockingQueue<Object> events) throws InterruptedException {
        for (Object e; (e = events.poll(20, TimeUnit.SECONDS)) != null; ) {
            if (e instanceof Node.Peer) relinked++; else return e.equals("received");
        }
        return false;
    }

    /** What travels over Bluetooth, here over a socket. `answer` is what the person at the host says. */
    static Object greet(Greeting.Ask ask, Greeting.Door door, String answer, ByteArrayOutputStream overheard) throws Exception {
        try (ServerSocket server = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            Thread host = new Thread(() -> {
                try (Socket s = server.accept()) {
                    OutputStream tap = new FilterOutputStream(s.getOutputStream()) {
                        @Override public void write(byte[] b, int o, int n) throws IOException { overheard.write(b, o, n); out.write(b, o, n); }
                    };
                    Greeting g = Greeting.hear(s.getInputStream(), tap);
                    check("host hears who it is", g.ask.name.equals(ask.name) && g.ask.files == ask.files && g.ask.bytes == ask.bytes && g.ask.radio.six == ask.radio.six && g.ask.radio.five == ask.radio.five && g.ask.radio.router == ask.radio.router && g.ask.radio.quiet == ask.radio.quiet && g.ask.everything == ask.everything);
                    if (answer == null) g.welcome(door); else if (!answer.isEmpty()) g.refuse(answer);
                    Thread.sleep(200);
                } catch (Exception e) { System.out.println("  host: " + e); }
            });
            host.start();
            boolean[] heard = {false};
            Object result;
            try (Socket s = new Socket(server.getInetAddress(), server.getLocalPort())) {
                result = Greeting.knock(s.getInputStream(), s.getOutputStream(), ask, () -> heard[0] = true);
            } catch (IOException e) { result = e; }
            check("visitor knows it was heard", heard[0]);
            host.join();
            return result;
        }
    }

    private static void plan(String what, Air.Radio host, Air.Radio guest, String wanted) {
        String got = Air.plan(host, guest).toString();
        check(what + ": " + got, got.equals(wanted));
    }

    public static void main(String[] a) throws Exception {
        Path from = Paths.get(a[0]), scratch = Paths.get(a[1]);
        Files.createDirectories(scratch);
        System.out.println("== the greeting");
        Greeting.Ask ask = new Greeting.Ask("id-1", "هاتف سارة 📱", 212, 9_876_543_210L, false, new Air.Radio(true, false, 5180, 2437));
        Greeting.Door door = new Greeting.Door("DIRECT-ab-Barq", "secret-pass-1", "192.168.49.1", "fe80::1", 47800, "token-1", 5955, true, true);
        ByteArrayOutputStream air = new ByteArrayOutputStream();
        Object r = greet(ask, door, null, air);
        check("the way in arrives", r instanceof Greeting.Door && ((Greeting.Door) r).password.equals(door.password) && ((Greeting.Door) r).token.equals(door.token)
                && ((Greeting.Door) r).frequency == 5955 && ((Greeting.Door) r).strong && ((Greeting.Door) r).old && ((Greeting.Door) r).port == 47800 && ((Greeting.Door) r).address.equals(door.address) && ((Greeting.Door) r).quick.equals(door.quick) && ((Greeting.Door) r).ssid.equals(door.ssid));
        String heard = new String(air.toByteArray(), "UTF-8");
        check("nobody else can read it", !heard.contains("secret") && !heard.contains("token-1") && !heard.contains("DIRECT") && heard.contains("\"door\""));
        Object no = greet(ask, door, "declined", new ByteArrayOutputStream());
        check("no means no", no instanceof BarqException && ((BarqException) no).kind == BarqException.Kind.DECLINED);
        Object busy = greet(ask, door, "busy", new ByteArrayOutputStream());
        check("busy", busy instanceof BarqException && ((BarqException) busy).kind == BarqException.Kind.BUSY);
        Object gone = greet(ask, door, "", new ByteArrayOutputStream());
        check("host walks away", gone instanceof IOException && !(gone instanceof BarqException));

        System.out.println("== where two phones meet");
        Air.Radio modern = new Air.Radio(true, true, 0, 0), plain = new Air.Radio(false, true, 0, 0), old = new Air.Radio(false, false, 0, 2462);
        plan("two new phones", modern, modern, "[band6, band5, band5, band0]");
        plan("a new phone and an iPhone", modern, null, "[band5, band5, band0]");
        plan("on a fast router", new Air.Radio(true, true, 5200, 0), modern, "[5200, band5, band5, band0]");
        plan("the sender is on a fast router", plain, new Air.Radio(false, true, 5745, 0), "[5745, band5, band5, band0]");
        plan("a router channel nobody may use", new Air.Radio(false, true, 5500, 0), plain, "[band5, band5, band0]");
        plan("an old phone sends to a new one", modern, old, "[2462, band2, band2, band0]");
        plan("a new phone sends to an old one", old, modern, "[band5, 2462, band2, band2, band0]");
        plan("the old phone is on a router", new Air.Radio(true, true, 2412, 0), new Air.Radio(false, false, 2437, 2462), "[2437, band2, band2, band0]");
        plan("only the new phone is on a router", new Air.Radio(true, true, 2412, 0), old, "[2412, band2, band2, band0]");
        plan("the new phone is on a fast router", new Air.Radio(true, true, 5200, 0), old, "[2462, band2, band2, band0]");
        plan("an old phone and an iPhone", new Air.Radio(false, false, 0, 0), null, "[band5, band2, band2, band0]");
        plan("two old phones, channel 13", new Air.Radio(false, false, 2472, 2412), old, "[2412, band2, band2, band0]");
        check("the emptiest channel", Air.quietest(new int[][] {{2412, -40}, {2437, -70}, {2462, -55}, {5180, -30}}) == 2437);
        check("a weak neighbour in between", Air.quietest(new int[][] {{2412, -50}, {2417, -50}, {2447, -45}, {2437, -60}}) == 2462);
        check("nothing heard", Air.quietest(new int[][] {{5180, -30}}) == 0 && Air.quietest(new int[0][]) == 0);

        System.out.println("== Barq for a phone that doesn't have it");
        Path apk = scratch.resolve("some.apk");
        byte[] bytes = new byte[2_000_003];
        new Random(7).nextBytes(bytes);
        Files.write(apk, bytes);
        CountDownLatch taken = new CountDownLatch(2);
        boolean[] visited = {false};
        Gift gift = new Gift(apk.toFile(), "<script>var n = NAME_OF_THIS_PHONE;</script>", "Sara\"</script><b>", new Gift.Handler() {
            public void onVisit() { visited[0] = true; }
            public void onProgress(long sent, long total) { }
            public void onTaken() { taken.countDown(); }
        });
        String at = "http://127.0.0.1:" + gift.start(0);
        String page = new String(new URL(at + "/").openStream().readAllBytes(), "UTF-8");
        check("the page, with the phone's name inside the script", visited[0] && page.equals("<script>var n = \"Sara\\\"\\u003c/script>\\u003cb>\";</script>"));
        check("another address leads to the page", new String(new URL(at + "/generate_204").openStream().readAllBytes(), "UTF-8").equals(page));
        check("the whole file", Arrays.equals(new URL(at + "/barq.apk").openStream().readAllBytes(), bytes));
        HttpURLConnection part = (HttpURLConnection) new URL(at + "/barq.apk").openConnection();
        part.setRequestProperty("Range", "bytes=1500000-");
        check("the rest after a break", part.getResponseCode() == 206 && Arrays.equals(part.getInputStream().readAllBytes(), Arrays.copyOfRange(bytes, 1_500_000, bytes.length)));
        check("knows that it was taken", taken.await(3, TimeUnit.SECONDS));
        gift.stop();

        System.out.println("== the link, and files both ways");
        BlockingQueue<Object> hostEvents = new LinkedBlockingQueue<>(), guestEvents = new LinkedBlockingQueue<>();
        Path atHost = scratch.resolve("host"), atGuest = scratch.resolve("guest");
        Node host = Peer.node(atHost, hostEvents), guest = Peer.node(atGuest, guestEvents);
        int hostPort = host.start(0), guestPort = guest.start(0);
        BlockingQueue<String> link = new LinkedBlockingQueue<>();
        Node.Peer[] toHost = new Node.Peer[1];
        // Through a proxy that cuts everything every now and then.
        int proxy = 47931;
        Thread p = new Thread(() -> { try { ChaosProxy.main(new String[]{"" + proxy, "127.0.0.1", "" + hostPort, "600", "550", "1700"}); } catch (Exception e) { System.out.println("  proxy: " + e); } });
        p.setDaemon(true);
        p.start();
        Thread.sleep(300);
        Dialer dialer = new Dialer(new InetSocketAddress("127.0.0.1", proxy), Peer.TOKEN, "guest-1", "Guest", guestPort, new Dialer.Handler() {
            public void onLinked(Node.Peer q) { toHost[0] = q; link.add("linked"); }
            public void onUnlinked(Node.Peer q, boolean bye) { link.add(bye ? "bye" : "lost"); }
            public void onFailed(BarqException e) { link.add("failed " + e.kind); }
        });
        dialer.start();
        check("linked", "linked".equals(link.poll(5, TimeUnit.SECONDS)));
        Node.Peer toGuest = (Node.Peer) hostEvents.poll(5, TimeUnit.SECONDS);
        check("both know each other", toGuest != null && toGuest.name.equals("Guest") && toHost[0].name.equals("Java Phone") && toHost[0].canMove && toGuest.canMove);
        for (int i = 0; i < 2; i++) {
            SendSession s = new SendSession(toHost[0].address, Peer.sources(from), "guest-1", "Guest", Peer.TOKEN);
            long t = System.nanoTime();
            s.run(Peer.quiet());
            System.out.println("  guest to host " + Peer.mbps(s.total(), System.nanoTime() - t));
            check("arrived whole", arrived(hostEvents) && same(from, atHost));
        }
        SendSession back = new SendSession(toGuest.address, Peer.sources(from), "java-peer", "Java Phone", Peer.TOKEN);
        long t = System.nanoTime();
        back.run(Peer.quiet());
        System.out.println("  host to guest " + Peer.mbps(back.total(), System.nanoTime() - t));
        check("arrived whole", arrived(guestEvents) && same(from, atGuest));
        for (int i = 0; i < 80 && !(new ArrayList<>(link).lastIndexOf("linked") > new ArrayList<>(link).lastIndexOf("lost") && link.contains("lost")); i++) Thread.sleep(100);
        Thread.sleep(300);
        List<String> seen = new ArrayList<>(link);
        System.out.println("  link: " + seen);
        check("the link came back after it was cut", seen.contains("lost") && seen.lastIndexOf("linked") > seen.lastIndexOf("lost"));
        check("the host noticed too", relinked > 0);

        System.out.println("== the whole library, guest to host");
        MoveSender m = new MoveSender(toHost[0].address, Peer.library(from), "guest-1", "Guest", Peer.TOKEN);
        m.run(Peer.quiet());
        check("library arrived whole", same(from, atHost));

        System.out.println("== leaving");
        link.clear();
        host.unlink();
        check("goodbye is heard", "bye".equals(link.poll(4, TimeUnit.SECONDS)));
        BlockingQueue<String> second = new LinkedBlockingQueue<>();
        new Dialer(new InetSocketAddress("127.0.0.1", hostPort), "wrong", "x", "Stranger", guestPort, new Dialer.Handler() {
            public void onLinked(Node.Peer q) { second.add("linked"); }
            public void onUnlinked(Node.Peer q, boolean bye) { }
            public void onFailed(BarqException e) { second.add("" + e.kind); }
        }).start();
        check("a stranger stays outside", "DECLINED".equals(second.poll(5, TimeUnit.SECONDS)));
        System.out.println(bad == 0 ? "DROIDS PASSED" : "DROIDS FAILED: " + bad);
        System.exit(bad == 0 ? 0 : 1);
    }
}
