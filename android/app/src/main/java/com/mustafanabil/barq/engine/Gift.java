package com.mustafanabil.barq.engine;

import java.io.BufferedOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.net.InetSocketAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.Locale;

/**
 * Hands Barq over to a phone that doesn't have it, without internet: a tiny web server on this phone with one page and
 * one file, Barq's own barq.apk. It only answers on the private network between the two phones, and has nothing else to give.
 */
public final class Gift {
    public interface Handler {
        /** The other phone has opened the page. */
        void onVisit();
        void onProgress(long sent, long total);
        /** Every byte of Barq has left. */
        void onTaken();
    }

    private final File apk;
    private final byte[] page;
    private final Handler handler;
    private ServerSocket server;

    /** `page` is HTML in which the word NAME_OF_THIS_PHONE stands for a JavaScript string. */
    public Gift(File apk, String page, String name, Handler handler) {
        this.apk = apk;
        // "</script>" as a phone's name must not end the script.
        this.page = page.replace("NAME_OF_THIS_PHONE", Json.write(name).replace("<", "\\u003c")).getBytes(StandardCharsets.UTF_8);
        this.handler = handler;
    }

    public int start(int port) throws IOException {
        ServerSocket s = new ServerSocket();
        s.setReuseAddress(true);
        try {
            s.bind(new InetSocketAddress(port), 16);
        } catch (IOException e) {
            s.bind(new InetSocketAddress(0), 16);
        }
        server = s;
        spawn("barq-gift", () -> {
            while (!s.isClosed()) {
                try {
                    Socket c = s.accept();
                    spawn("barq-gift-in", () -> serve(c));
                } catch (IOException ignored) { }
            }
        });
        return s.getLocalPort();
    }

    public void stop() {
        try { if (server != null) server.close(); } catch (IOException ignored) { }
    }

    private void serve(Socket c) {
        try (Socket socket = c) {
            socket.setSoTimeout(15_000);
            socket.setTcpNoDelay(true);
            String head = head(socket.getInputStream());
            String[] first = head.split("\r\n", 2)[0].split(" ");
            OutputStream out = new BufferedOutputStream(socket.getOutputStream(), 64 * 1024);
            if (first.length < 2 || !(first[0].equals("GET") || first[0].equals("HEAD"))) {
                answer(out, "400 Bad Request", "Content-Length: 0\r\n");
            } else if (first[1].split("\\?")[0].equals("/barq.apk")) {
                give(out, head, first[0].equals("GET"));
            } else if (first[1].split("\\?")[0].equals("/")) {
                handler.onVisit();
                answer(out, "200 OK", "Content-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\nContent-Length: " + page.length + "\r\n");
                if (first[0].equals("GET")) out.write(page);
            } else if (first[1].startsWith("/favicon")) {
                answer(out, "404 Not Found", "Content-Length: 0\r\n");
            } else {
                answer(out, "302 Found", "Location: /\r\nContent-Length: 0\r\n");
            }
            out.flush();
            socket.shutdownOutput();
            // Reading until the other side is done, so that closing doesn't cut off the last bytes.
            byte[] rest = new byte[1024];
            InputStream in = socket.getInputStream();
            while (in.read(rest) >= 0) { /* nothing expected */ }
        } catch (IOException | RuntimeException ignored) {
            // The other phone went away. It can ask again.
        }
    }

    private void give(OutputStream out, String head, boolean body) throws IOException {
        long size = apk.length(), from = 0;
        for (String line : head.split("\r\n")) {
            String l = line.toLowerCase(Locale.ROOT);
            // A browser goes on in the middle after a lost connection.
            if (l.startsWith("range:") && l.replace(" ", "").matches("range:bytes=\\d{1,12}-")) from = Long.parseLong(l.replaceAll("[^0-9]", ""));
        }
        if (from >= size) from = 0;
        answer(out, from > 0 ? "206 Partial Content" : "200 OK", "Content-Type: application/vnd.android.package-archive\r\n"
                + "Content-Disposition: attachment; filename=\"barq.apk\"\r\nAccept-Ranges: bytes\r\nETag: \"" + size + "\"\r\nContent-Length: " + (size - from) + "\r\n"
                + (from > 0 ? "Content-Range: bytes " + from + "-" + (size - 1) + "/" + size + "\r\n" : ""));
        if (!body) return;
        try (RandomAccessFile file = new RandomAccessFile(apk, "r")) {
            file.seek(from);
            byte[] buf = new byte[64 * 1024];
            long at = from;
            int n;
            while ((n = file.read(buf)) > 0) {
                out.write(buf, 0, n);
                at += n;
                handler.onProgress(at, size);
            }
            out.flush();
            if (at >= size) handler.onTaken();
        }
    }

    private static void answer(OutputStream out, String status, String headers) throws IOException {
        out.write(("HTTP/1.1 " + status + "\r\n" + headers + "Connection: close\r\n\r\n").getBytes(StandardCharsets.US_ASCII));
    }

    private static String head(InputStream in) throws IOException {
        StringBuilder sb = new StringBuilder();
        int b;
        while (sb.length() < 16 * 1024 && (b = in.read()) >= 0) {
            sb.append((char) b);
            if (b == '\n' && sb.length() >= 4 && sb.substring(sb.length() - 4).equals("\r\n\r\n")) return sb.toString();
        }
        throw new IOException("head");
    }

    private static void spawn(String name, Runnable r) {
        Thread t = new Thread(r, name);
        t.setDaemon(true);
        t.start();
    }
}
