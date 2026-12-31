package com.mustafanabil.barq.engine;

import java.util.ArrayList;
import java.util.List;

/** Which Wi-Fi channel two phones should meet on. Only thinking, no Android in here, so it can be tested anywhere. */
public final class Air {
    public static final int BAND_ANY = 0, BAND_2 = 2, BAND_5 = 5, BAND_6 = 6;

    /** What one phone can do. */
    public static final class Radio {
        /** Direct networks on 6 GHz and on 5 GHz. Old and cheap phones only have 2.4 GHz. */
        public final boolean six, five;
        /** Channel of the router it is joined to, in MHz, or 0. */
        public final int router;
        /** The emptiest 2.4 GHz channel as this phone hears it, in MHz, or 0 when it doesn't know. */
        public final int quiet;

        public Radio(boolean six, boolean five, int router, int quiet) {
            this.six = six;
            this.five = five;
            this.router = router;
            this.quiet = quiet;
        }
    }

    /** One thing to try: an exact channel in MHz, or a band when `frequency` is 0. */
    public static final class Try {
        public final int band, frequency;

        Try(int band, int frequency) {
            this.band = band;
            this.frequency = frequency;
        }

        @Override public String toString() { return frequency > 0 ? String.valueOf(frequency) : "band" + band; }
    }

    /** The best first. `guest` is null when nothing is known about the other phone (an iPhone, which has 5 GHz). */
    public static List<Try> plan(Radio host, Radio guest) {
        Radio other = guest != null ? guest : new Radio(false, true, 0, 0);
        List<Try> out = new ArrayList<>();
        if (host.five && other.five) {
            // The 6 GHz band and a 5 GHz router share one radio, so only when neither phone is with such a router.
            if (host.six && other.six && host.router < 5000 && other.router < 5000) out.add(new Try(BAND_6, 0));
            // Joined to a fast router: its channel is the one place where the radio doesn't have to jump.
            // (Only channels every phone may open a network on.)
            int router = fast(host.router) ? host.router : fast(other.router) ? other.router : 0;
            if (router > 0) out.add(new Try(BAND_5, router));
            // Twice, since the first request after another app used Wi-Fi Direct often comes back "busy".
            out.add(new Try(BAND_5, 0));
            out.add(new Try(BAND_5, 0));
            out.add(new Try(BAND_ANY, 0));
            return out;
        }
        // This phone thinks that it only has 2.4 GHz. If it is wrong about that, one try finds out. If it isn't, Android refuses at once.
        if (!host.five && other.five) out.add(new Try(BAND_5, 0));
        // One of them only has 2.4 GHz: the other one must not open a network which that phone can't even see.
        // Its single radio has to stay on its router's channel. The newer phone comes second: it often has two radios.
        int[] wishes = {host.five ? 0 : host.router, other.five ? 0 : other.router, host.router, other.router, host.five ? other.quiet : host.quiet, host.quiet, other.quiet};
        for (int wish : wishes) if (slow(wish)) {
            out.add(new Try(BAND_2, wish));
            break;
        }
        out.add(new Try(BAND_2, 0));
        out.add(new Try(BAND_2, 0));
        out.add(new Try(BAND_ANY, 0));
        return out;
    }

    private static boolean fast(int mhz) { return mhz >= 5180 && mhz <= 5240 || mhz >= 5745 && mhz <= 5825; }

    /** Channels 1 to 11. The others aren't allowed everywhere. */
    private static boolean slow(int mhz) { return mhz >= 2412 && mhz <= 2462; }

    /** The emptiest of the three 2.4 GHz channels that don't overlap. `heard` holds pairs: MHz, strength in dBm. 0 when nothing was heard. */
    public static int quietest(int[][] heard) {
        double best = Double.MAX_VALUE;
        int channel = 0;
        boolean any = false;
        for (int mine : new int[] {2412, 2437, 2462}) {
            double noise = 0;
            for (int[] h : heard) {
                if (h[0] < 2400 || h[0] > 2500) continue;
                any = true;
                int apart = Math.abs(h[0] - mine);
                if (apart < 25) noise += Math.pow(10, h[1] / 10.0) * (25 - apart) / 25.0 + 1e-9;
            }
            if (noise < best) {
                best = noise;
                channel = mine;
            }
        }
        return any ? channel : 0;
    }

    private Air() { }
}
