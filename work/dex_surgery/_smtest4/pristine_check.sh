#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
P="$ROOT/work/dex_surgery/smali_classes2_pristine"
F="$ROOT/work/dex_surgery/smali_classes4/com/supercell/titan/LibsSideload.smali"
cd "$D" || exit 1

echo "=== our file: line 85-92 (the v30 reference) ==="
sed -n '85,92p' "$F" | cat -A | head -20

echo ""
echo "=== our file: CRLF check ==="
if grep -qU $'\r' "$F"; then echo "HAS CR"; else echo "no CR (LF-only)"; fi

echo ""
echo "=== pristine: REAL operand refs to v16+ (instruction lines, not comments) ==="
# instruction lines start with whitespace + letter; exclude lines whose first non-space char is #
grep -rnE '^\s+[a-z][a-z0-9/_]*.*\bv(1[6-9]|[2-9][0-9])\b' "$P" --include='*.smali' 2>/dev/null | head -8
echo "count: $(grep -rlE '^\s+[a-z][a-z0-9/_]*.*\bv(1[6-9]|[2-9][0-9])\b' "$P" --include='*.smali' 2>/dev/null | wc -l) files"

echo ""
echo "=== pristine: where do v16+ tokens actually appear? sample raw lines ==="
grep -rnE '\bv(1[6-9]|[2-9][0-9])\b' "$P" --include='*.smali' 2>/dev/null | head -8

echo ""
echo "=== assemble one pristine file with high .registers standalone ==="
HF=$(grep -rl "\.registers 2[0-9][0-9]" "$P" --include='*.smali' 2>/dev/null | head -1)
echo "file: $HF"
if [ -n "$HF" ]; then
  rm -f hf.dex
  smali a "$HF" -o hf.dex >hf.out 2>&1
  if [ -f hf.dex ]; then echo "PRISTINE_HIGHREG: OK"; else echo "PRISTINE_HIGHREG: FAIL"; head -3 hf.out; fi
fi

echo ""
echo "=== register semantics probe: .registers 16 + params, ref v15/p0 ==="
cat > regprobe.smali <<'EOF'
.class public Lregprobe;
.super Ljava/lang/Object;

.method public static h(II)I
    .registers 16

    add-int v0, p0, p1
    const/4 v15, 0x7
    add-int/lit8 v0, v0, 0x1
    return v0
.end method
EOF
rm -f regprobe.dex
smali a regprobe.smali -o regprobe.dex >regprobe.out 2>&1
if [ -f regprobe.dex ]; then echo "regprobe(16+2params,v15): OK"; else echo "regprobe: FAIL"; cat regprobe.out; fi

cat > regprobe2.smali <<'EOF'
.class public Lregprobe2;
.super Ljava/lang/Object;

.method public static h(II)I
    .registers 30

    const/4 v16, 0x7
    return v16
.end method
EOF
rm -f regprobe2.dex
smali a regprobe2.smali -o regprobe2.dex >regprobe2.out 2>&1
if [ -f regprobe2.dex ]; then echo "regprobe2(30+2params,v16): OK"; else echo "regprobe2: FAIL"; cat regprobe2.out; fi
