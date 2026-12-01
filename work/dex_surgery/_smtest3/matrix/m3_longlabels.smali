.class public LM3;
.super Ljava/lang/Object;

.method public static f()V
    .registers 2

    :try_start_load
    const/4 v0, 0x1

    :try_end_load
    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_9load} :catch_load

    goto :goto_loaded

    :catch_load
    move-exception v0

    :goto_loaded
    return-void
.end method
