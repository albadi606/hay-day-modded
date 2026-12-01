.class public LV3;
.super Ljava/lang/Object;

.method public static f()V
    .registers 2

    :try_start_load
    const-string v0, "g"

    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z
    :try_end_load
    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load

    goto :goto_loaded

    :catch_load
    move-exception v0

    :goto_loaded
    return-void
.end method
