package com.mustafanabil.barq.engine;

import java.util.Map;

/**
 * Moving everything means many transfers in a row that belong together. Each one says which move it is part of
 * and how far the whole thing is. The first (step 0) has no files, the last has none either. See WireProtocol.swift.
 */
public final class MoveTag {
    public final String id;
    public final int step;
    /** Photos and videos in the whole move, before this step, and in it. */
    public final int items, before, here;
    /** The same in estimated bytes. */
    public final long units, unitsBefore, unitsHere;
    public final boolean last;
    /** Stayed on the other phone. Said at the end. */
    public final int left;
    /** The person wants everything once more, also what is already there. */
    public final boolean again;

    public MoveTag(String id, int step, int items, int before, int here, long units, long unitsBefore, long unitsHere, boolean last, int left, boolean again) {
        this.id = id;
        this.step = step;
        this.items = items;
        this.before = before;
        this.here = here;
        this.units = units;
        this.unitsBefore = unitsBefore;
        this.unitsHere = unitsHere;
        this.last = last;
        this.left = left;
        this.again = again;
    }

    static MoveTag from(Object raw) {
        if (!(raw instanceof Map)) return null;
        @SuppressWarnings("unchecked") Map<String, Object> m = (Map<String, Object>) raw;
        String id = Json.string(m, "id", "");
        if (id.isEmpty()) return null;
        return new MoveTag(id, (int) Json.number(m, "step", 0), (int) Json.number(m, "items", 0), (int) Json.number(m, "before", 0),
                (int) Json.number(m, "here", 0), Json.number(m, "units", 0), Json.number(m, "unitsBefore", 0), Json.number(m, "unitsHere", 0),
                Boolean.TRUE.equals(m.get("last")), (int) Json.number(m, "left", 0), Boolean.TRUE.equals(m.get("again")));
    }

    Map<String, Object> toMap() {
        return Json.map("id", id, "step", step, "items", items, "before", before, "here", here, "units", units,
                "unitsBefore", unitsBefore, "unitsHere", unitsHere, "last", last, "left", left, "again", again);
    }

    /** How much of the whole move is done when this step is `part` done. */
    public double fraction(double part) {
        if (last) return 1;
        return units <= 0 ? 0 : Math.max(0, Math.min(1, (unitsBefore + unitsHere * part) / units));
    }

    public int itemsDone(double part) { return Math.min(items, before + (int) (here * part)); }
}
