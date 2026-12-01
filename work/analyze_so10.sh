#!/bin/bash
# analyze_so10.sh — llvm-objdump ground truth for dynamic tags + section headers of control lib
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
OUT="work/analysis"
mkdir -p "$OUT"
exec > "$OUT/so10.log" 2>&1

python3 -c "
import zipfile
z=zipfile.ZipFile('apk/split_config.arm64_v8a.apk')
open('/tmp/scid.so','wb').write(z.read('lib/arm64-v8a/libscid_sdk.so'))
"
echo "=== A. llvm-objdump -p (dynamic section, named tags) on CONTROL libscid_sdk.so ==="
llvm-objdump-18 --triple=aarch64-linux-android /tmp/scid.so -p 2>/dev/null || llvm-objdump-21 --triple=aarch64-linux-android /tmp/scid.so -p

echo ""
echo "=== B. section headers of control lib ==="
llvm-objdump-18 --triple=aarch64-linux-android /tmp/scid.so -h 2>/dev/null | head -50 || true

echo ""
echo "=== C. llvm-objdump -p on PACKED libg.so (see how it names the scrambled tags) ==="
llvm-objdump-18 --triple=aarch64-linux-android "work/so_extracted/libg.so" -p 2>/dev/null || llvm-objdump-21 --triple=aarch64-linux-android "work/so_extracted/libg.so" -p

echo ""
echo "=== DONE ==="
