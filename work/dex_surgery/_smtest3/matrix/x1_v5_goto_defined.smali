.class public Lcom/supercell/titan/LibsSideload;
.super Ljava/lang/Object;
.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"


# direct methods
.method public static loadLibG(Landroid/content/Context;)Z
    .registers 6

    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----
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
