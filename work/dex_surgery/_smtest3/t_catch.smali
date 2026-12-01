.class public LTestCatch;
.super Ljava/lang/Object;

.method public static f()V
    .registers 2
    :try_start_0
    const/4 v0, 0x1
    :try_end_0
    .catch Ljava/lang/Throwable; {:try_start_0 .. :try_end_0} :catch_0
    goto :goto_a
    :catch_0
    move-exception v0
    :goto_a
    return-void
.end method
