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

# X1 = v5 but with :goto_loaded DEFINED (removes undefined-label confounder)
run x1_v5_goto_defined \
".class public Lcom/supercell/titan/LibsSideload;" ".super Ljava/lang/Object;" '.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"' "" "" \
"# direct methods" ".method public static loadLibG(Landroid/content/Context;)Z" "    .registers 6" "" \
"    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' "" \
"    :goto_loaded" "    const/4 v0, 0x1" "    return v0" ".end method"

# X2 = X1 with try body replaced by plain const/4 (no invoke-static)
run x2_x1_no_invoke \
".class public Lcom/supercell/titan/LibsSideload;" ".super Ljava/lang/Object;" '.source "r8-map-id-d6ea99665e6b6d4567c580cea5e848aa4faa3f731212f83fbd9d2f1d5f5413fd"' "" "" \
"# direct methods" ".method public static loadLibG(Landroid/content/Context;)Z" "    .registers 6" "" \
"    # ---- Step 1: load libg.so normally so DT_INIT unpacks it in RAM ----" \
"    :try_start_load" '    const-string v0, "g"' "" \
"    const/4 v0, 0x1" \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' "" \
"    :goto_loaded" "    const/4 v0, 0x1" "    return v0" ".end method"

# X3 = X1 with class renamed to LX; and method f (keeps invoke)
run x3_x1_renamed \
".class public LX;" ".super Ljava/lang/Object;" "" \
".method public static f(Landroid/content/Context;)Z" "    .registers 6" "" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v2" "" \
'    const-string v1, "haydaymod"' "" \
"    :goto_loaded" "    const/4 v0, 0x1" "    return v0" ".end method"

# X5 = build UP from passing v3: add invoke-static into try body of the passing structure
run x5_v3_plus_invoke \
".class public LV3;" ".super Ljava/lang/Object;" "" \
".method public static f()V" "    .registers 2" "" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v0" "" \
"    :goto_loaded" "    return-void" ".end method"

# X6 = X5 but with a blank line between const-string and invoke (our exact layout)
run x6_x5_blankline \
".class public LV3;" ".super Ljava/lang/Object;" "" \
".method public static f()V" "    .registers 2" "" \
"    :try_start_load" '    const-string v0, "g"' "" \
'    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)Z' \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v0" "" \
"    :goto_loaded" "    return-void" ".end method"
