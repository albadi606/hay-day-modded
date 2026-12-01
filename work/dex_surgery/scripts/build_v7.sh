#!/usr/bin/env bash
# v7 dex build + baksmali round-trip verification (run in WSL/Linux; smali + baksmali on PATH)
set -euo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "== assemble classes2 =="
rm -f classes2_new.dex
smali a smali_classes2 -o classes2_new.dex

echo "== assemble classes3 =="
rm -f classes3_new.dex
smali a smali_classes3 -o classes3_new.dex

echo "== assemble classes4 =="
rm -f classes4_new.dex
smali a smali_classes4 -o classes4_new.dex

for n in 2 3 4; do
  echo "== baksmali round-trip verify classes${n} =="
  rm -rf "verify_c${n}"
  mkdir -p "verify_c${n}"
  if baksmali d "classes${n}_new.dex" -o "verify_c${n}"; then
    echo "OK: classes${n}_new.dex disassembles cleanly"
  else
    echo "FAIL: classes${n}_new.dex round-trip failed"
    exit 1
  fi
done

echo "== spot-check v7 markers in verified smali =="
grep -c "RESTORED aI.a RegisterNatives binder" verify_c2/y/*.smali | grep -v ":0$" || true
grep -n "haydaymod v7" verify_c4/com/supercell/titan/TitanApplication.smali || true
grep -n "libg_unpacked.bin" verify_c4/com/supercell/titan/LibsSideload.smali | head -3 || true

echo "== sizes =="
ls -l classes2_new.dex classes3_new.dex classes4_new.dex
echo BUILD_V7_DEX_OK
