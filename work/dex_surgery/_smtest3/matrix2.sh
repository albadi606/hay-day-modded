#!/bin/bash
T=_smtest3/matrix
mkdir -p "$T"
run() {
  local name="$1"; shift
  printf '%s\n' "$@" > "$T/$name.smali"
  rm -f "$T/$name.dex"
  smali a "$T/$name.smali" -o "$T/$name.dex" > "$T/$name.out" 2>&1
  local rc=$?; local dex=NO; [ -f "$T/$name.dex" ] && dex=YES
  echo "$name: rc=$rc dex=$dex err=$(head -2 "$T/$name.out" | tr '\n' '|')"
}

# M1: t_catch structure WITH blank lines between every instruction (our layout), .registers 2
run m1_blanklines \
".class public LM1;" ".super Ljava/lang/Object;" "" \
".method public static f()V" "    .registers 2" "" \
"    :try_start_load" "    const/4 v0, 0x1" "" \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v0" "" \
"    :goto_loaded" "    return-void" ".end method"

# M2: t_catch with .registers 31 (only uses v0)
run m2_regs31 \
".class public LM2;" ".super Ljava/lang/Object;" "" \
".method public static f()V" "    .registers 31" "" \
"    :try_start_0" "    const/4 v0, 0x1" "" \
"    :try_end_0" "    .catch Ljava/lang/Throwable; {:try_start_0 .. :try_end_0} :catch_0" "" \
"    goto :goto_a" "" \
"    :catch_0" "    move-exception v0" "" \
"    :goto_a" "    return-void" ".end method"

# M3: long label names, .registers 2
run m3_longlabels \
".class public LM3;" ".super Ljava/lang/Object;" "" \
".method public static f()V" "    .registers 2" "" \
"    :try_start_load" "    const/4 v0, 0x1" "" \
"    :try_end_load" "    .catch Ljava/lang/Throwable; {:try_start_load .. :try_end_9load} :catch_load" "" \
"    goto :goto_loaded" "" \
"    :catch_load" "    move-exception v0" "" \
"    :goto_loaded" "    return-void" ".end method"

# R1-R3: register cap probing (no catch involved)
run r1_regs17_v16 ".class public LR1;" ".super Ljava/lang/Object;" "" ".method public static f()V" "    .registers 17" "    const/4 v16, 0x1" "    return-void" ".end method"
run r2_regs20_v19 ".class public LR2;" ".super Ljava/lang/Object;" "" ".method public static f()V" "    .registers 20" "    const/4 v19, 0x1" "    return-void" ".end method"
run r3_regs30_v29 ".class public LR3;" ".super Ljava/lang/Object;" "" ".method public static f()V" "    .registers 30" "    const/4 v29, 0x1" "    return-void" ".end method"
