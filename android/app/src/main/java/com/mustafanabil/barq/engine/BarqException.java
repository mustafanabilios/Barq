package com.mustafanabil.barq.engine;

import java.io.IOException;

public final class BarqException extends IOException {
    public enum Kind { CANCELLED, REMOTE_CANCELLED, DECLINED, BUSY, SPACE, UPDATE, NO_ROUTE, LOST, FILE, PROTOCOL }

    public final Kind kind;

    public BarqException(Kind kind) { this(kind, kind.name()); }

    public BarqException(Kind kind, String detail) {
        super(kind + ": " + detail);
        this.kind = kind;
    }
}
