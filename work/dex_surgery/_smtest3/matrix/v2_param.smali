.class public LV2;
.super Ljava/lang/Object;

.method public static f(Landroid/content/Context;)Z
    .registers 31

    :try_start_0
    const/4 v0, 0x1

    :try_end_0
    .catch Ljava/lang/Throwable; {:try_start_0 .. :try_end_0} :catch_0

    goto :goto_a

    :catch_0
    move-exception v1

    :goto_a
    const/4 v2, 0x1
    return v2
.end method
