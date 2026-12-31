package com.mustafanabil.barq.engine;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.EOFException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.MessageDigest;
import java.security.PublicKey;
import java.security.SecureRandom;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.X509EncodedKeySpec;
import java.util.Base64;
import java.util.Map;
import javax.crypto.Cipher;
import javax.crypto.KeyAgreement;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;

/**
 * The first words between two Android phones, over Bluetooth, before there is a fast network between them.
 *
 *   visitor -> {key, id, name, files, bytes, ...}      "I have 12 files for you"
 *   host    -> {key}                                   "I heard you, the person is being asked"
 *   host    -> {door} or {no}                          the way into the private Wi-Fi network, or why not
 *
 * Bluetooth can be overheard, so the way in is encrypted with a key only these two phones can work out
 * (ECDH on P-256, then AES-GCM). Each message is [u16 length][JSON].
 */
public final class Greeting {
    /** Who wants to come in, with what, and what that phone's radio can do. */
    public static final class Ask {
        public final String id, name;
        public final int files;
        public final long bytes;
        /** The whole photo library. */
        public final boolean everything;
        /** Its Wi-Fi: the host opens a network that this phone can join, on the best channel for both. */
        public final Air.Radio radio;

        public Ask(String id, String name, int files, long bytes, boolean everything, Air.Radio radio) {
            this.id = id;
            this.name = name;
            this.files = files;
            this.bytes = bytes;
            this.everything = everything;
            this.radio = radio;
        }
    }

    /** Everything needed to join the host's network and be let in there. */
    public static final class Door {
        public final String ssid, password, address, token;
        /** The host's own IPv6 address on that network, or "". Whoever knows it doesn't have to wait until an address is handed out. */
        public final String quick;
        public final int port, frequency;
        /** The network only speaks WPA3. */
        public final boolean strong;
        /** It is on 2.4 GHz because one of the two phones has nothing better. */
        public final boolean old;

        public Door(String ssid, String password, String address, String quick, int port, String token, int frequency, boolean strong, boolean old) {
            this.ssid = ssid;
            this.password = password;
            this.address = address;
            this.quick = quick;
            this.port = port;
            this.token = token;
            this.frequency = frequency;
            this.strong = strong;
            this.old = old;
        }
    }

    private static final int MAX = 8192;
    private static final SecureRandom RANDOM = new SecureRandom();

    public final Ask ask;
    private final DataOutputStream out;
    private final byte[] secret;

    private Greeting(Ask ask, DataOutputStream out, byte[] secret) {
        this.ask = ask;
        this.out = out;
        this.secret = secret;
    }

    // The visitor's side

    /** Blocks until the other person has said yes or no. `heard` runs as soon as the other phone has answered at all. */
    public static Door knock(InputStream rawIn, OutputStream rawOut, Ask ask, Runnable heard) throws IOException {
        DataInputStream in = new DataInputStream(rawIn);
        KeyPair mine = keys();
        write(new DataOutputStream(rawOut), Json.map("version", Wire.VERSION, "key", text(mine), "id", ask.id, "name", ask.name, "files", ask.files,
                "bytes", ask.bytes, "everything", ask.everything, "six", ask.radio.six, "five", ask.radio.five, "router", ask.radio.router, "quiet", ask.radio.quiet));
        Map<String, Object> hello = read(in);
        refuse(hello);
        byte[] secret = secret(mine, Json.string(hello, "key", ""), true);
        heard.run();
        Map<String, Object> answer = read(in);
        refuse(answer);
        Map<String, Object> d;
        try {
            byte[] sealed = Base64.getDecoder().decode(Json.string(answer, "door", ""));
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.DECRYPT_MODE, new SecretKeySpec(secret, "AES"), new GCMParameterSpec(128, sealed, 0, 12));
            d = Json.object(new String(c.doFinal(sealed, 12, sealed.length - 12), StandardCharsets.UTF_8));
        } catch (GeneralSecurityException | RuntimeException e) {
            throw new BarqException(BarqException.Kind.PROTOCOL, "door");
        }
        return new Door(Json.string(d, "s", ""), Json.string(d, "p", ""), Json.string(d, "a", ""), Json.string(d, "q", ""), (int) Json.number(d, "o", 0),
                Json.string(d, "k", ""), (int) Json.number(d, "f", 0), Boolean.TRUE.equals(d.get("w")), Boolean.TRUE.equals(d.get("l")));
    }

    private static void refuse(Map<String, Object> m) throws BarqException {
        String no = Json.string(m, "no", "");
        if (no.isEmpty()) return;
        switch (no) {
            case "busy": throw new BarqException(BarqException.Kind.BUSY);
            case "space": throw new BarqException(BarqException.Kind.SPACE);
            case "update": throw new BarqException(BarqException.Kind.UPDATE);
            case "trouble": throw new BarqException(BarqException.Kind.NO_ROUTE);
            default: throw new BarqException(BarqException.Kind.DECLINED);
        }
    }

    // The host's side

    /** Reads what the visitor wants and tells it that somebody is home. */
    public static Greeting hear(InputStream rawIn, OutputStream rawOut) throws IOException {
        DataOutputStream out = new DataOutputStream(rawOut);
        Map<String, Object> m = read(new DataInputStream(rawIn));
        if (Json.number(m, "version", 0) != Wire.VERSION) {
            write(out, Json.map("no", "update"));
            throw new BarqException(BarqException.Kind.UPDATE);
        }
        KeyPair mine = keys();
        byte[] secret = secret(mine, Json.string(m, "key", ""), false);
        String name = Json.string(m, "name", "").trim();
        Ask ask = new Ask(Json.string(m, "id", ""), name.isEmpty() ? "Android" : name.substring(0, Math.min(name.length(), 40)),
                (int) Math.max(0, Json.number(m, "files", 0)), Math.max(0, Json.number(m, "bytes", 0)), Boolean.TRUE.equals(m.get("everything")),
                // Android versions of Barq before 118 don't say whether they have 5 GHz.
                new Air.Radio(Boolean.TRUE.equals(m.get("six")), !Boolean.FALSE.equals(m.get("five")), (int) Json.number(m, "router", 0), (int) Json.number(m, "quiet", 0)));
        write(out, Json.map("key", text(mine)));
        return new Greeting(ask, out, secret);
    }

    public void welcome(Door d) throws IOException {
        byte[] plain = Json.write(Json.map("s", d.ssid, "p", d.password, "a", d.address, "q", d.quick, "o", d.port, "k", d.token, "f", d.frequency, "w", d.strong, "l", d.old))
                .getBytes(StandardCharsets.UTF_8);
        try {
            byte[] iv = new byte[12];
            RANDOM.nextBytes(iv);
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(secret, "AES"), new GCMParameterSpec(128, iv));
            byte[] body = c.doFinal(plain);
            byte[] sealed = new byte[12 + body.length];
            System.arraycopy(iv, 0, sealed, 0, 12);
            System.arraycopy(body, 0, sealed, 12, body.length);
            write(out, Json.map("door", Base64.getEncoder().encodeToString(sealed)));
        } catch (GeneralSecurityException e) {
            throw new IOException(e);
        }
    }

    public void refuse(String why) throws IOException { write(out, Json.map("no", why)); }

    // Both

    private static KeyPair keys() throws IOException {
        try {
            KeyPairGenerator g = KeyPairGenerator.getInstance("EC");
            g.initialize(new ECGenParameterSpec("secp256r1"), RANDOM);
            return g.generateKeyPair();
        } catch (GeneralSecurityException e) {
            throw new IOException(e);
        }
    }

    private static String text(KeyPair k) { return Base64.getEncoder().encodeToString(k.getPublic().getEncoded()); }

    private static byte[] secret(KeyPair mine, String theirs, boolean visitor) throws IOException {
        try {
            byte[] other = Base64.getDecoder().decode(theirs);
            PublicKey key = KeyFactory.getInstance("EC").generatePublic(new X509EncodedKeySpec(other));
            KeyAgreement a = KeyAgreement.getInstance("ECDH");
            a.init(mine.getPrivate());
            a.doPhase(key, true);
            MessageDigest d = MessageDigest.getInstance("SHA-256");
            d.update("barq door 1".getBytes(StandardCharsets.US_ASCII));
            d.update(a.generateSecret());
            d.update(visitor ? mine.getPublic().getEncoded() : other);
            d.update(visitor ? other : mine.getPublic().getEncoded());
            return d.digest();
        } catch (GeneralSecurityException | RuntimeException e) {
            throw new BarqException(BarqException.Kind.PROTOCOL, "key");
        }
    }

    private static void write(DataOutputStream out, Map<String, Object> body) throws IOException {
        byte[] json = Json.write(body).getBytes(StandardCharsets.UTF_8);
        byte[] all = new byte[json.length + 2];
        all[0] = (byte) (json.length >> 8);
        all[1] = (byte) json.length;
        System.arraycopy(json, 0, all, 2, json.length);
        out.write(all);
        out.flush();
    }

    private static Map<String, Object> read(DataInputStream in) throws IOException {
        int length = in.readUnsignedShort();
        if (length > MAX) throw new BarqException(BarqException.Kind.PROTOCOL, "greeting " + length);
        byte[] json = new byte[length];
        int at = 0;
        while (at < length) {
            int n = in.read(json, at, length - at);
            if (n < 0) throw new EOFException();
            at += n;
        }
        try {
            return Json.object(new String(json, StandardCharsets.UTF_8));
        } catch (RuntimeException e) {
            throw new BarqException(BarqException.Kind.PROTOCOL, "greeting");
        }
    }
}
