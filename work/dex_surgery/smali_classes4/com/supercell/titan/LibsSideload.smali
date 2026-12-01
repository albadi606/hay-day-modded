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
#
# TOOLCHAIN CONSTRAINTS (empirically proven, see work/dex_surgery/_smtest4/):
#   * `.registers N` counts TOTAL registers (core+params) in this build.
#   * EVERY resolved register referenced by a plain-form instruction must be
#     <= v15 — INCLUDING PARAMETERS. With 1 param, .registers must be <= 16,
#     giving core v0-v14 and p0=v15 (proven: enc_p0r16 OK / enc_p0r17 FAIL).
#   * high registers only via /from16 or /range forms.
#   * `move-long` is NOT accepted by this smali build (use move-wide).
.method public static loadLibG(Landroid/content/Context;)Z
    .registers 16

    # Register map (.registers 16 TOTAL = core v0-v14 + p0=v15):
    #   v0 line str / wide temp A (rem, shifted start)   v1 hexStr str / wide temp B
    #   v2-v3 pos long (=start; advances in chunk loop)  v4-v5 end long (per-line)
    #   v6 int temp A (dashPos/spB/radix/char)           v7 int temp B (radix/dash+1/spA+1/n)
    #   v8 count int (loop state)                        v9 totalBytes int (loop state)
    #   v10 BufferedReader maps (live)                   v11 RandomAccessFile /proc/self/mem (live)
    #   v12 DataOutputStream dos (live)                  v13 byte[65536] buf (live)
    #   v14 int temp C (out File pre-loop; spA/offset/' '/0x7fff in loop)
    #   p0 (=v15): Context — used only in step 2, dead afterwards

    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----
    :try_start_load
    const-string v0, "g"

    # NOTE: System.loadLibrary returns void (V), NOT boolean — wrong descriptor
    # would throw NoSuchMethodError at runtime (caught by :catch_load => no dump).
    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)V
    :try_end_load
    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load

    goto :goto_loaded

    :catch_load
    move-exception v6

    const-string v0, "haydaymod"

    new-instance v1, Ljava/lang/StringBuilder;

    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V

    const-string v7, "loadLibG: System.loadLibrary(g) FAILED: "

    invoke-virtual {v1, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1

    invoke-static {v0, v1}, Landroid/util/Log;->e(Ljava/lang/String;Ljava/lang/String;)I

    const/4 v0, 0x0

    return v0

    :goto_loaded

    # ---- Step 2: resolve output dir (externalFilesDir(null) else filesDir()) + out file ----
    const/4 v1, 0x0           # null env type for getExternalFilesDir(String)

    invoke-virtual {p0, v1}, Landroid/content/Context;->getExternalFilesDir(Ljava/lang/String;)Ljava/io/File;
    move-result-object v0   # dir File (temp slot; dead after child construction)

    if-nez v0, :cond_has_ext

    invoke-virtual {p0}, Landroid/content/Context;->getFilesDir()Ljava/io/File;
    move-result-object v0

    :cond_has_ext

    new-instance v14, Ljava/io/File;

    const-string v1, "libg_unpacked.bin"

    invoke-direct {v14, v0, v1}, Ljava/io/File;-><init>(Ljava/io/File;Ljava/lang/String;)V

    # ---- Step 3: open streams + init loop state ----
    :try_start_dump
    new-instance v11, Ljava/io/RandomAccessFile;

    const-string v0, "/proc/self/mem"

    const-string v1, "r"

    invoke-direct {v11, v0, v1}, Ljava/io/RandomAccessFile;-><init>(Ljava/lang/String;Ljava/lang/String;)V

    new-instance v12, Ljava/io/DataOutputStream;

    # out File (v14) dies here — only the open stream is kept live from now on
    invoke-direct {v12, v14}, Ljava/io/DataOutputStream;-><init>(Ljava/io/File;)V

    new-instance v0, Ljava/io/FileReader;

    const-string v1, "/proc/self/maps"

    invoke-direct {v0, v1}, Ljava/io/FileReader;-><init>(Ljava/lang/String;)V

    new-instance v10, Ljava/io/BufferedReader;

    invoke-direct {v10, v0}, Ljava/io/BufferedReader;-><init>(Ljava/io/Reader;)V

    const/4 v8, 0x0           # count = 0

    const/4 v9, 0x0           # totalBytes = 0

    const/16 v6, 0x7fff       # 32767
    add-int/lit8 v6, v6, 0x1  # +1 => 65536 (const/16 cannot hold 0x10000)

    new-array v13, v6, [B     # buf = new byte[65536]

    # ---- Step 4: walk /proc/self/maps ----
    :loop_maps
    invoke-virtual {v10}, Ljava/io/BufferedReader;->readLine()Ljava/lang/String;
    move-result-object v0   # line (null => EOF)

    if-eqz v0, :done_loop

    const-string v1, "libg.so"

    invoke-virtual {v0, v1}, Ljava/lang/String;->indexOf(Ljava/lang/CharSequence;)I
    move-result v6

    if-ltz v6, :filter_apk   # contains libg.so -> parse below

    :filter_apk
    const-string v1, "arm64_v8a.apk"

    invoke-virtual {v0, v1}, Ljava/lang/String;->indexOf(Ljava/lang/CharSequence;)I
    move-result v6

    if-ltz v6, :loop_maps    # not a libg.so VMA -> next line

    # ---- Step 5: parse "start-end perms offset dev inode path" (hex fields) ----
    const/16 v7, 0x2d        # '-'

    invoke-virtual {v0, v7}, Ljava/lang/String;->indexOf(I)I
    move-result v6           # dashPos

    if-ltz v6, :loop_maps

    const/4 v7, 0x0          # beginIndex = 0

    invoke-virtual {v0, v7, v6}, Ljava/lang/String;->substring(II)Ljava/lang/String;
    move-result-object v1    # startHex

    const/16 v7, 0x10        # radix 16 (reused for all three parses)

    invoke-static {v1, v7}, Ljava/lang/Long;->parseLong(Ljava/lang/String;I)J
    move-result-wide v2      # pos = start (v2-v3); pos advances in chunk loop

    const/16 v7, 0x20        # ' '

    invoke-virtual {v0, v7}, Ljava/lang/String;->indexOf(I)I
    move-result v14          # spA (first space, after range field)

    if-ltz v14, :loop_maps

    add-int/lit8 v7, v6, 0x1 # dashPos + 1 (begin of endHex)

    invoke-virtual {v0, v7, v14}, Ljava/lang/String;->substring(II)Ljava/lang/String;
    move-result-object v1    # endHex   [live ints: v6(dash), v7(dash+1), v14(spA)]

    const/16 v6, 0x10        # radix (v6 dashPos dead after previous invoke)

    invoke-static {v1, v6}, Ljava/lang/Long;->parseLong(Ljava/lang/String;I)J
    move-result-wide v4      # end (v4-v5)

    add-int/lit8 v7, v14, 0x1 # spA + 1 (fromIndex for second space search)

    const/16 v6, 0x20        # ' '

    invoke-virtual {v0, v6, v7}, Ljava/lang/String;->indexOf(II)I
    move-result v6           # spB (second space); overwrites dead ' ' char

    if-ltz v6, :loop_maps

    add-int/lit8 v7, v14, 0x1 # spA + 1 (begin of offset field; recompute)

    invoke-virtual {v0, v7, v6}, Ljava/lang/String;->substring(II)Ljava/lang/String;
    move-result-object v1    # offHex   [v14(spA)/v6(spB) now dead]

    const/16 v7, 0x10        # radix 16 (maps offset field is hex)

    invoke-static {v1, v7}, Ljava/lang/Integer;->parseInt(Ljava/lang/String;I)I
    move-result v14          # maps file offset within backing file (int)

    # ---- Step 6: write [vaddr 8B BE][maps-file-offset 4B BE] header ----
    const/16 v7, 0x20        # shift amount 32

    ushr-long v0, v2, v7     # start >>> 32 (v0-v1)

    invoke-virtual {v12, v0}, Ljava/io/DataOutputStream;->writeInt(I)V   # high32(start), BE first
    invoke-virtual {v12, v2}, Ljava/io/DataOutputStream;->writeInt(I)V   # low32(start)
    invoke-virtual {v12, v14}, Ljava/io/DataOutputStream;->writeInt(I)V  # maps file offset (BE per writeInt)

    # ---- Step 7: stream range bytes via /proc/self/mem in <=64K chunks ----
    :chunk_loop
    cmp-long v6, v4, v2      # end vs pos -> -1/0/+1 (correct wide compare)

    if-lez v6, :chunk_done   # end <= pos => range fully streamed

    sub-long v0, v4, v2      # rem = end - pos (v0-v1); ranges here are < 2^31
                             # (libg.so file is ~23MB) so the int truncation below is exact.

    long-to-int v7, v0       # n = (int)rem; >= 1 because cmp-long said end > pos

    const/16 v14, 0x7fff     # 32767
    add-int/lit8 v14, v14, 0x1  # +1 => 65536 (chunk cap == buf.length)

    if-gt v7, v14, :full_chunk   # rem > 65536 -> full chunk
    goto :have_n

    :full_chunk
    const/16 v7, 0x7fff      # 32767
    add-int/lit8 v7, v7, 0x1 # +1 => n = 65536

    :have_n
    invoke-virtual {v11, v2, v3}, Ljava/io/RandomAccessFile;->seek(J)V   # seek(pos) — BOTH long halves

    const/4 v14, 0x0         # off = 0 (buf offset arg)

    invoke-virtual {v11, v13, v14, v7}, Ljava/io/RandomAccessFile;->readFully([BII)V
    invoke-virtual {v12, v13, v14, v7}, Ljava/io/DataOutputStream;->write([BII)V

    int-to-long v0, v7       # n as wide (v0-v1)

    add-long v2, v2, v0      # pos += n

    goto :chunk_loop

    :chunk_done
    add-int/lit8 v8, v8, 0x1 # count++

    sub-long v0, v4, v2      # rangeSize = end - start (pos == end now)

    long-to-int v7, v0       # int (exact: < 2^31)

    add-int/2addr v9, v7     # totalBytes += rangeSize

    goto :loop_maps

    # ---- Step 8: close + success log (outside try region on purpose) ----
    :done_loop
    invoke-virtual {v10}, Ljava/io/BufferedReader;->close()V

    invoke-virtual {v11}, Ljava/io/RandomAccessFile;->close()V

    invoke-virtual {v12}, Ljava/io/DataOutputStream;->flush()V

    invoke-virtual {v12}, Ljava/io/DataOutputStream;->close()V

    const-string v0, "haydaymod"

    new-instance v1, Ljava/lang/StringBuilder;

    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V

    const-string v6, "loadLibG: DUMP OK ranges="

    invoke-virtual {v1, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1, v8}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    move-result-object v1

    const-string v6, " bytes="

    invoke-virtual {v1, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1, v9}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    move-result-object v1

    const-string v6, " file=/sdcard/Android/data/com.supercell.hayday/files/libg_unpacked.bin"

    invoke-virtual {v1, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1

    invoke-static {v0, v1}, Landroid/util/Log;->i(Ljava/lang/String;Ljava/lang/String;)I

    const/4 v0, 0x1

    return v0

    # ---- Step 9: dump failure is non-fatal (still return true) ----
    :catch_dump
    move-exception v6

    if-eqz v10, :skip_close_br

    invoke-virtual {v10}, Ljava/io/BufferedReader;->close()V

    :skip_close_br
    if-eqz v11, :skip_close_mem

    invoke-virtual {v11}, Ljava/io/RandomAccessFile;->close()V

    :skip_close_mem
    if-eqz v12, :skip_close_dos

    invoke-virtual {v12}, Ljava/io/DataOutputStream;->close()V

    :skip_close_dos
    const-string v0, "haydaymod"

    new-instance v1, Ljava/lang/StringBuilder;

    invoke-direct {v1}, Ljava/lang/StringBuilder;-><init>()V

    const-string v7, "loadLibG: DUMP FAILED: "

    invoke-virtual {v1, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1, v6}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;
    move-result-object v1

    invoke-virtual {v1}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v1

    invoke-static {v0, v1}, Landroid/util/Log;->e(Ljava/lang/String;Ljava/lang/String;)I

    const/4 v0, 0x1

    return v0

    .catch Ljava/lang/Throwable; {:try_start_dump .. :done_loop} :catch_dump
.end method
