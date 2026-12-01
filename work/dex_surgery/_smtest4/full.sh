#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
F="$ROOT/work/dex_surgery/smali_classes4/com/supercell/titan/LibsSideload.smali"
cd "$D" || exit 1
rm -f full.dex
echo "=== FULL FILE ASSEMBLY (all output) ==="
smali a "$F" -o full.dex >full.out 2>&1
rc=$?
if [ -f full.dex ]; then st=DEX_OK; else st=NO_DEX; fi
echo "rc=$rc $st"
cat full.out
