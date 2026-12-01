#!/bin/bash
# Session 13: analyze libsupercell_hayday.so (Promon SHIELD) - is it packed? does it export JNI symbols?
SO=/tmp/scid/libsupercell_hayday.so
echo "=== file size / sha ==="
wc -c "$SO"
sha256sum "$SO"
echo "=== ELF header ==="
readelf -h "$SO" 2>&1 | head -16
echo "=== section headers (packed check: libg.so had only 5) ==="
readelf -S "$SO" 2>&1 | sed -n '1,40p'
echo "=== program headers ==="
readelf -l "$SO" 2>&1 | head -30
echo "=== dynamic section (DT_INIT etc.) ==="
readelf -d "$SO" 2>&1 | head -30
echo "=== dynsym: Java_y_ / JNI_OnLoad exports ==="
readelf --dyn-syms "$SO" 2>/dev/null | grep -iE 'Java_y_|JNI_On'
echo "grep-exit:$?"
echo "=== total defined dynamic syms ==="
readelf --dyn-syms "$SO" 2>/dev/null | awk '$7!="UND"{c++} END{print c}'
echo "=== all exported (defined) dynsym names, first 60 ==="
readelf --dyn-syms "$SO" 2>/dev/null | awk '$7!="UND"{print $8}' | head -60
echo "=== sig/apk related strings ==="
strings -n 5 "$SO" | grep -aiE 'META-INF|signature|RegisterNatives|PackageManager|haydaygame|\.apk' | sort -u | head -40
echo "=== entropy per PT_LOAD (python) ==="
python3 - "$SO" <<'EOF'
import sys, math, struct
data = open(sys.argv[1],'rb').read()
e_phoff, e_phentsize, e_phnum = struct.unpack_from('<QHI', data, 0x20)
for i in range(e_phnum):
    off = e_phoff + i*e_phentsize
    p_type, p_flags, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_align = struct.unpack_from('<IIQQQQQQ', data, off)
    if p_type == 1:
        chunk = data[p_offset:p_offset+p_filesz]
        freq = [0]*256
        for b in chunk: freq[b]+=1
        ent = -sum((c/len(chunk))*math.log2(c/len(chunk)) for c in freq if c)
        print(f"PH[{i}] vaddr={p_vaddr:#x} filesz={p_filesz:#x} memsz={p_memsz:#x} flags={p_flags} entropy={ent:.3f}")
EOF
