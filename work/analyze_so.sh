#!/bin/bash
# ELF analysis for Hay Day native libs — run in WSL/Linux from the project root.
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
D="$PWD/work/so_extracted"
echo "PWD=$(pwd) D=[$D]"
ls -la "$D" 2>&1 | head -8

for F in libsupercell_hayday.so libg.so; do
  echo "=============================================================="
  echo "### $F"
  echo "--- ELF header ---"
  readelf -h "$D/$F" 2>&1 | head -14
  echo "--- program headers ---"
  readelf -lW "$D/$F" 2>&1 | sed -n '1,30p'
  echo "--- .dynamic ---"
  readelf -d "$D/$F" 2>&1 | head -40
  echo "--- section count ---"
  readelf -SW "$D/$F" 2>/dev/null | grep -c '\['
done

echo "=============================================================="
echo "### JNI / protocol marker strings (hayday lib)"
strings -n 6 "$D/libsupercell_hayday.so" | grep -iE 'haydaygame|9339|RegisterNatives|com/supercell/titan|y/p' | head -40
echo "### JNI / protocol marker strings (libg — expect few, packed)"
strings -n 6 "$D/libg.so" | grep -iE 'haydaygame|9339|RegisterNatives|com/supercell/titan' | head -20

echo "=============================================================="
echo "### DT_INIT unpacker stub disasm (libg.so, fileoff 0x15fe340 = vaddr 0x1606340)"
objdump -D -b binary -m aarch64 --start-address=0x015fe340 --stop-address=0x015ff200 "$D/libg.so" 2>&1 | head -300
