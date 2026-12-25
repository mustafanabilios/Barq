package com.mustafanabil.barq.engine;

import java.io.IOException;
import java.net.InetSocketAddress;

/** Test helper: pairs with a Node the way the iPhone does after scanning the code. */
public final class PhoneClient {
    private PhoneClient() {}

    public static String pair(InetSocketAddress android, String token, String name, int myPort) throws IOException {
        Wire.Link link = new Wire.Link(Wire.connect(android, 3000));
        link.send(Wire.HELLO, Json.map("version", Wire.VERSION, "token", token, "id", "test-phone", "name", name, "port", myPort, "move", 1));
        Wire.Frame reply = link.read();
        if (reply.type != Wire.HELLO_OK) throw new IOException("not paired: " + reply.type + " " + reply.body);
        link.startHeartbeat();
        Thread t = new Thread(() -> { try { while (true) link.read(); } catch (IOException e) { System.out.println("  [phone] link closed"); } });
        t.setDaemon(true);
        t.start();
        return Json.string(reply.body, "name", "?");
    }
}
