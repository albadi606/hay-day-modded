#!/bin/bash
# analyze_so3.sh — static deep-dive (no device needed). Logs to analysis/so3.log
cd "${HAYDAY_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}" || exit 1
SO="work/so_extracted"
OUT="work/analysis"
JX="work/jadx_out/sources"
mkdir -p "$OUT"
exec > "$OUT/so3.log" 2>&1

echo "=== A. tooling probe ==="
ls /usr/bin/*objdump* 2>/dev/null || echo no-objdumps-in-usr-bin
which aarch64-linux-gnu-objdump && echo HAVE_AARCH64_OBJDUMP || echo NO_AARCH64_OBJDUMP
sudo -n true 2>/dev/null && echo SUDO_OK || echo NO_SUDO
python3 -c "import capstone; print('capstone', capstone.__version__)" 2>&1 | head -1

echo ""
echo "=== B. libg.so .dynstr (fileoff 0x1608218, size 18511) ==="
python3 - <<'PYEOF'
d = open("work/so_extracted/libg.so","rb").read()
blob = d[0x1608218:0x1608218+18511]
out = "work/analysis/libg_dynstr.txt"
open(out,"wb").write(blob)
import re
strs = [s.decode("latin1") for s in blob.split(b"\0") if len(s)>=4]
print(len(strs), "strings written to", out)
for i,s in enumerate(strs):
    if re.search(r"jni|hayday|supercell|titan|http|connect|socket|encrypt|decrypt|message|pepper|nacl|crypto", s, re.I):
        print(i, s)
PYEOF

echo ""
echo "=== C. libsupercell_hayday.so dynamic symbols ==="
readelf --dyn-syms "$SO/libsupercell_hayday.so" > "$OUT/hayday_dynsyms.txt" 2>&1
wc -l < "$OUT/hayday_dynsyms.txt"
echo "--- JNI / supercell hits in dynsyms ---"
grep -in "jni\|hayday\|supercell\|titan" "$OUT/hayday_dynsyms.txt" | head -40

echo ""
echo "=== D. libsupercell_hayday.so full strings sweep ==="
strings -a -n 5 "$SO/libsupercell_hayday.so" > "$OUT/hayday_strings.txt"
wc -l < "$OUT/hayday_strings.txt"
echo "--- interesting hits ---"
grep -in "supercell\|titan\|hayday\|jni\|registernative\|com/\|http\|loadlibrary\|frida\|ptrace\|/proc/\|\.so\"" "$OUT/hayday_strings.txt" | head -100

echo ""
echo "=== E. libsupercell_hayday.so init_array / fini_array targets ==="
python3 - <<'PYEOF'
import struct
p = "work/so_extracted/libsupercell_hayday.so"
d = open(p, "rb").read()
def rd(off): return struct.unpack("<Q", d[off:off+8])[0]
for name, va, n in [("INIT_ARRAY", 0x6fbd88, 1), ("FINI_ARRAY", 0x6fbd78, 2)]:
    fo = va - 0x4000
    print(name, [hex(rd(fo + i*8)) for i in range(n)])
PYEOF

echo ""
echo "=== F. Java-side RegisterNatives / loadLibrary usage (jadx_out) ==="
grep -rn "RegisterNatives\|registerNatives" "$JX" --include=*.java 2>/dev/null | head -20 || echo none-found
echo "--- files calling System.loadLibrary under com/supercell ---"
grep -rln "loadLibrary" "$JX/com/supercell" 2>/dev/null | head -30

echo ""
echo "=== DONE ==="
