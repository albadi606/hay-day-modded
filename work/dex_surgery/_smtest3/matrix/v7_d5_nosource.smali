.class public Lcom/supercell/titan/LibsSideload;
.super Ljava/lang/Object;


# direct methods
.method public static loadLibG(Landroid/content/Context;)Z
    .registers 31

    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----
    :try_start_load
    const-string v0, "g"

    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z
    :try_end_load
    .catch Ljava/lang/Throwable; {:try_start_9load .. :try_end_load} :catch_load

    goto :goto_loaded

    :catch_load
    move-exception v2

    const-string v1, "haydaymod"
.end method
