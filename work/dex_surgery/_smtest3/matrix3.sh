#!/bin/bash
T=_smtest3/matrix
mkdir -p "$T"
run() {
  local name="$1"; shift
  printf '%s\n' "$@" > "$T/$name.smali"
  rm -f "$T/$name.dex"
  smali a "$T/$name.smali" -o "$T/$name.dex" > "$T/$name.out" 2>&1
  local rc=$?; local dex=NO; [ -f "$T/$name.dex" ] && dex=YES
  echo "$name: rc=$rc dex=$dex err=$(head -3 "$T/$name.out" | tr '\n' '|')"
}

# V2: t_catch + Context parameter + .registers 31 (isolates the PARAMETER)
run v2_param \
".class public LV2;" ".super Ljava/lang/Object;" "" \
".method public static f(Landroid/content/Context;)Z" "    .registers 31" "" \
"    :try_start_0" "    const/4 v0, 0x1" "" \
"    :try_end_0" "    .catch Ljava/lang/Throwable; {:try_start_0 .. :try_end_0} :catch_0" "" \
"    goto :goto_a" "" \
"    :catch_0" "    move-exception v1" "" \
"    :goto_a" "    const/4 v2, 0x1" "    return v2" ".end method"

# V3: t_catch with long label names (corrected m3)
run v3_longlabels \
".class public LV3;" ".super Ljava/lang/Object;" "" \
".method public static f()V" "    .registers 2" "" \
"    :try_start_load" "    const/4 v0, 0x1" "" \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v0" "" \
"    :goto_loaded" "    return-void" ".end method"

# V4: EXACT d5 content (the minimal failing case) re-emitted cleanly, to rule out file corruption
run v4_d5copy \
".class public Lcom/supercell/titan/LibsSideload;" ".super Ljava/lang/Object;" '.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"' "" "" \
"# direct methods" ".method public static loadLibG(Landroid/content/Context;)Z" "    .registers 31" "" \
"    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' ".end method"

# V5: d5 but .registers 31 -> 6 (enough for v0-v2 + p0)
run v5_d5_regs6 \
".class public Lcom/supercell/titan/LibsSideload;" ".super Ljava/lang/Object;" '.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"' "" "" \
"# direct methods" ".method public static loadLibG(Landroid/content/Context;)Z" "    .registers 6" "" \
"    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' ".end method"

# V6: d5 minus the step-1 comment line (tests that specific comment)
run v6_d5_nostepcomment \
".class public Lcom/supercell/titan/LibsSideload;" ".super Ljava/lang/Object;" '.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"' "" "" \
"# direct methods" ".method public static loadLibG(Landroid/content/Context;)Z" "    .registers 31" "" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' ".end method"

# V7: d5 minus the .source line
run v7_d5_nosource \
".class public Lcom/supercell/titan/LibsSideload;" ".super Ljava/lang/Object;" "" "" \
"# direct methods" ".method public static loadLibG(Landroid/content/Context;)Z" "    .registers 31" "" \
"    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_9load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' ".end method"
