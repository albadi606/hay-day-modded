#!/bin/bash
SRC="smali_classes4/com/supercell/titan/LibsSideload.smali"
T=_smtest3/matrix
mkdir -p "$T"

run() {
  local name="$1" file="$2"
  rm -f "$T/$name.dex"
  smali a "$file" -o "$T/$name.dex" > "$T/$name.out" 2>&1
  local rc=$?
  local dex=NO; [ -f "$T/$name.dex" ] && dex=YES
  local err=$(head -2 "$T/$name.out" | tr '\n' '|')
  echo "$name: rc=$rc dex=$dex err=$err"
}

# baseline (known FAIL)
cp bin/trunc_60.smali "$T/base_fail.smali"; run base_fail "$T/base_fail.smali"

# D1: drop header comment block (orig lines 15-25); keep orig 1-14 + 26-60 = 49 lines
sed '15,25d' "$SRC" | head -49 > "$T/d1.smali"; echo ".end method" >> "$T/d1.smali"; run d1_nohdr_comments "$T/d1.smali"

# D2: drop register-map comments (orig lines 29-45); keep orig 1-28 + 46-60 = 43 lines
sed '29,45d' "$SRC" | head -43 > "$T/d2.smali"; echo ".end method" >> "$T/d2.smali"; run d2_noregmap_comments "$T/d2.smali"

# D3: .registers 31 -> 16 (window only uses v0-v3 + p0)
sed 's/\.registers 31/.registers 16/' bin/trunc_60.smali > "$T/d3.smali"; run d3_regs16 "$T/d3.smali"

# D4: drop constructor method (orig lines 7-13); keep orig 1-6 + 14-60 = 53 lines
sed '7,13d' "$SRC" | head -53 > "$T/d4.smali"; echo ".end method" >> "$T/d4.smali"; run d4_noconstructor "$T/d4.smali"

# D5: drop BOTH comment blocks; keep orig 1-14 + 26-28 + 46-60 = 32 lines
sed -e '15,25d' -e '29,45d' "$SRC" | head -32 > "$T/d5.smali"; echo ".end method" >> "$T/d5.smali"; run d5_nocomments_at_all "$T/d5.smali"

# D8: blank out ALL comment lines in trunc_60 (keep line count)
sed 's/^ *#.*$//' bin/trunc_60.smali > "$T/d8.smali"; run d8_comments_blanked "$T/d8.smali"

echo "=== never-run tests ==="
run t_regs _smtest3/t_regs.smali
run t_shift _smtest3/t_shift.smali
run t_shift_imm _smtest3/t_shift_imm.smali
