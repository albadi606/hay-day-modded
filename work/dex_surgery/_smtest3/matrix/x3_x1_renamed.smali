.class public LX;
.super Ljava/lang/Object;

.method public static f(Landroid/content/Context;)Z
    .registers 6

    :try_start_load
    const-string v0, "g"

    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z
    :try_end_load
    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load

    goto :goto_loaded

    :catch_load
    move-exception v2

    const-string v1, "haydaymod"

    :goto_loaded
    const/4 v0, 0x1
    return v0
.end method
