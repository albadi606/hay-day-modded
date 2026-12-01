.class public Lcom/supercell/titan/LibsSideload;
.super Ljava/lang/Object;
.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"


# direct methods
.method public constructor <init>()V
    .registers 1

    invoke-direct {p0}, Ljava/lang/Object;-><init>()V

    return-void
.end method

# [haydaymod v7] Pure-Java runtime dumper for the UNPACKED libg.so.
#
# Flow:
#   1) System.loadLibrary("g") -> DT_INIT (0x01606340) unpacks PH[1]/PH[2]/PH[3] in RAM.
#   2) Walk /proc/self/maps; for every VMA whose path contains "libg.so" OR
#      "arm64_v8a.apk" (extractNativeLibs=false => VMAs may show the APK path),
#      stream [vaddr:8B BE][maps-file-offset:4B BE][range bytes] to
#      <externalFilesDir>/libg_unpacked.bin via /proc/self/mem.
#   3) Return true so TitanApplication skips its own loadLibrary("g") path and
#      proceeds to nOnNativeLibrariesLoaded() + nOnApplicationCreate().
# Dump is best-effort: any failure logs [haydaymod] and still returns true.
.method public static loadLibG(Landroid/content/Context;)Z
    .registers 31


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
.end method
