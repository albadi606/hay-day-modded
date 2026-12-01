#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SO="$ROOT/work/so_extracted/libsupercell_hayday.so"
if [ ! -f "$SO" ]; then echo "NOT FOUND: $SO"; exit 1; fi
echo "=== dynamic symbols (JNI_OnLoad / RegisterNatives?) ==="
readelf -d "$SO" | grep -E "NEEDED|INIT" 
nm -D "$SO" 2>/dev/null | grep -iE "jni|register" || echo "(no JNI exports in dynsym)"
echo "=== .init_array ==="
readelf -S "$SO" 2>/dev/null | grep -A1 init_array
echo "=== strings: class names aI / supercell ==="
strings -n 6 "$SO" | grep -E "^y/|aI|supercell_hayday|RegisterNatives|Java_" | head -20
