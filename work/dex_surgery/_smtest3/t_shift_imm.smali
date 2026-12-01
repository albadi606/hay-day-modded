.class public LTestShiftImm;
.super Ljava/lang/Object;

.method public static baz()J
    .registers 4
    const-wide/32 v0, 0x1
    ushr-long v0, v0, #0x20
    return-wide v0
.end method
