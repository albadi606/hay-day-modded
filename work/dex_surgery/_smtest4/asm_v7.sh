#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
F="$ROOT/work/dex_surgery/smali_classes4/com/supercell/titan/LibsSideload.smali"
sed 's/\r$//' "$F" > /tmp/ls_test.smali
rm -f /tmp/ls_test.dex
smali a /tmp/ls_test.smali -o /tmp/ls_test.dex >/tmp/ls_test.out 2>&1
if [ -f /tmp/ls_test.dex ]; then echo "ASSEMBLY_OK $(stat -c%s /tmp/ls_test.dex) bytes"; else echo "ASSEMBLY_FAIL"; cat /tmp/ls_test.out; fi
