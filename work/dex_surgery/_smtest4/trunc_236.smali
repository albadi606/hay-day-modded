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

    # Register map (liveness-based):
    #   v0 line str / scratch        v1 tag "haydaymod" (live from step 3 on)
    #   v2-v3 minStart long (loop state, init 0)
    #   v4 dir File (live)           v5 out File (live)
    #   v6 int temp                  v7 int temp
    #   v8 int temp (maps offset / cmp result)
    #   v9 int temp (sp2 etc.)
    #   v10-v11 long temp (rem / shifted header half)
    #   v12-v13 start long == pos long (per-line; pos advances in chunk loop)
    #   v14-v15 maxEnd long (loop state, init 0)
    #   v16-v17 end long (per-line)
    #   v18 count int (loop state)   v19 totalBytes int (loop state)
    #   v20 int temp (cmp result)
    #   v21 RandomAccessFile mem (live)  v22 DataOutputStream dos (live)
    #   v23 BufferedReader br (live)     v24 byte[65536] buf (live)
    #   v25-v26 CHUNK=0x10000 long const (live)
    #   v27 int temp (buf size / chunk n)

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

    new-instance v0, Ljava/lang/StringBuilder;

    invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V

    const-string v3, "loadLibG: System.loadLibrary(g) FAILED: "

    invoke-virtual {v0, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v0

    invoke-virtual {v0, v2}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    move-result-object v0

    invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v0

    invoke-static {v1, v0}, Landroid/util/Log;->e(Ljava/lang/String;Ljava/lang/String;)I

    const/4 v0, 0x0

    return v0

    :goto_loaded

    # ---- Step 2: resolve output dir (externalFilesDir(null) else filesDir()) ----
    const/4 v0, 0x0           # null env type for getExternalFilesDir(String)

    invoke-virtual {p0, v0}, Landroid/content/Context;->getExternalFilesDir(Ljava/lang/String;)Ljava/io/File;
    move-result-object v4

    if-nez v4, :cond_has_ext

    invoke-virtual {p0}, Landroid/content/Context;->getFilesDir()Ljava/io/File;
    move-result-object v4

    :cond_has_ext

    new-instance v5, Ljava/io/File;

    const-string v6, "libg_unpacked.bin"

    invoke-direct {v5, v4, v6}, Ljava/io/File;-><init>(Ljava/io/File;Ljava/lang/String;)V

    # ---- Step 3: open streams + init loop state ----
    :try_start_dump
    new-instance v21, Ljava/io/RandomAccessFile;

    const-string v0, "/proc/self/mem"

    const-string v6, "r"

    invoke-direct {v21, v0, v6}, Ljava/io/RandomAccessFile;-><init>(Ljava/lang/String;Ljava/lang/String;)V

    new-instance v22, Ljava/io/DataOutputStream;

    invoke-direct {v22, v5}, Ljava/io/DataOutputStream;-><init>(Ljava/io/File;)V

    new-instance v0, Ljava/io/FileReader;

    const-string v6, "/proc/self/maps"

    invoke-direct {v0, v6}, Ljava/io/FileReader;-><init>(Ljava/lang/String;)V

    new-instance v23, Ljava/io/BufferedReader;

    invoke-direct {v23, v0}, Ljava/io/BufferedReader;-><init>(Ljava/io/Reader;)V

    const-wide/16 v2, 0x0

    const-wide/16 v14, 0x0

    const/4 v18, 0x0

    const/4 v19, 0x0

    const v27, 0x10000

    new-array v24, v27, [B

    const-wide/32 v25, 0x10000

    # ---- Step 4: walk /proc/self/maps ----
    :loop_maps
    invoke-virtual {v23}, Ljava/io/BufferedReader;->readLine()Ljava/lang/String;
    move-result-object v0

    if-eqz v0, :done_loop

    const-string v6, "libg.so"

    invoke-virtual {v0, v6}, Ljava/lang/String;->indexOf(Ljava/lang/CharSequence;)I
    move-result v7

    if-ltz v7, :process_range

    const-string v8, "arm64_v8a.apk"

    invoke-virtual {v0, v8}, Ljava/lang/String;->indexOf(Ljava/lang/CharSequence;)I
    move-result v9

    if-gez v9, :loop_maps

    # ---- Step 5: parse "start-end perms offset dev inode path" ----
    :process_range
    const/16 v6, 0x2d

    invoke-virtual {v0, v6}, Ljava/lang/String;->indexOf(I)I
    move-result v6            # dashPos

    if-lez v6, :loop_maps

    const/16 v7, 0x20

    invoke-virtual {v0, v7}, Ljava/lang/String;->indexOf(I)I
    move-result v7            # sp1 (first space)

    if-lez v7, :loop_maps

    const/16 v8, 0x20         # ch = ' ' for indexOf(II)

    add-int/lit8 v9, v7, 0x1  # fromIndex = sp1 + 1

    invoke-virtual {v0, v8, v9}, Ljava/lang/String;->indexOf(II)I
    move-result v9            # sp2 (second space)

    if-lez v9, :loop_maps

    add-int/lit8 v10, v9, 0x1 # fromIndex = sp2 + 1

    invoke-virtual {v0, v8, v10}, Ljava/lang/String;->indexOf(II)I
    move-result v10           # sp3 (third space)

    if-lez v10, :loop_maps

    const/4 v8, 0x0           # beginIndex = 0 for substring (' ' no longer needed)

    invoke-virtual {v0, v8, v6}, Ljava/lang/String;->substring(II)Ljava/lang/String;
    move-result-object v11     # startHex

    const/16 v8, 0x10         # radix 16 (reused for all three parses)

    invoke-static {v11, v8}, Ljava/lang/Long;->parse(Ljava/lang/String;I)J
    move-result-wide v12       # start -> v12-v13 (doubles as pos)

    add-int/lit8 v6, v6, 0x1   # dashPos + 1

    invoke-virtual {v0, v6, v7}, Ljava/lang/String;->substring(II)Ljava/lang/String;
    move-result-object v11     # endHex

    invoke-static {v11, v8}, Ljava/lang/Long;->parse(Ljava/lang/String;I)J
    move-result-wide v16       # end -> v16-v17

    add-int/lit8 v9, v9, 0x1   # sp2 + 1 (begin of offset field)

    invoke-virtual {v0, v9, v10}, Ljava/lang/String;->substring(II)Ljava/lang/String;
    move-result-object v11     # offHex

    invoke-static {v11, v8}, Ljava/lang/Integer;->parse(Ljava/lang/String;I)I
    move-result v8             # maps file offset (int); radix consumed by invoke first

    # ---- Step 6: write [vaddr 8B BE][maps-file-offset 4B BE] header ----
    invoke-virtual {v22, v12}, Ljava/io/DataOutputStream;->writeInt(I)V   # low32(start)

    const/16 v11, 0x20        # shift amount 32 (register-form ushr-long in this dex format)

    ushr-long v10, v12, v11   # v10-v11 = start >>> 32

    invoke-virtual {v22, v10}, Ljava/io/DataOutputStream;->writeInt(I)V   # high32(start)

    invoke-virtual {v22, v8}, Ljava/io/DataOutputStream;->writeInt(I)V    # maps file offset

    # ---- Step 7: track minStart (first range) / maxEnd ----
    const/4 v6, 0x0

    if-ne v18, v6, :skip_min_start


.end method
