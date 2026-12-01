#!/bin/bash
SRC="smali_classes4/com/supercell/titan/LibsSideload.smali"
D=_smtest3/bin
mkdir -p "$D"
for L in 50 60 70 80 90 100 120 140 160 180 200 220 236; do
  head -$L "$SRC" > "$D/trunc_$L.smali"
  echo ".end method" >> "$D/trunc_$L.smali"
  rm -f "$D/trunc_$L.dex"
  smali a "$D/trunc_$L.smali" -o "$D/trunc_$L.dex" > "$D/out_$L.txt" 2>&1
  RC=$?
  if [ -f "$D/trunc_$L.dex" ]; then DEX=YES; else DEX=NO; fi
  WARN=$(grep -c "Invalid register" "$D/out_$L.txt")
  FATAL=$(grep -ciE "mismatched|expecting|error:" "$D/out_$L.txt")
  echo "line=$L rc=$RC dex=$DEX invalidreg=$WARN fatalish=$FATAL"
done
