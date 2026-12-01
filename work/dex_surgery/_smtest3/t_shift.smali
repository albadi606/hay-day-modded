.class public LTestShift;
.super Ljava/lang/Object;

.method public static bar()J
    .registers 4
    const-wide/32 v0, 0x1
    const/16 v2, 0x20
    ushr-long v0, v0, v2
    return-wide v0
.end method
