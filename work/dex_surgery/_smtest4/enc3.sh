#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
P="$ROOT/work/dex_surgery/smali_classes2_pristine"
cd "$D" || exit 1

echo "=== which pristine file was HF? ==="
HF=$(grep -rl "\.registers 2[0-9][0-9]" "$P" --include='*.smali' 2>/dev/null | head -1)
echo "file: $HF"
if [ -n "$HF" ]; then
  echo "plain-form pN refs in that file: $(grep -cE '^\s+[a-z][a-z0-9/_]*\s*\{[^}]*p[0-9]' "$HF")"
  grep -oE '\.registers [0-9]+' "$HF" | sort -u | head -5
  echo "sample pN lines:"; grep -nE '^\s+[a-z][a-z0-9/_]*\s*\{[^}]*p[0-9]' "$HF" | head -3
fi

t() { # $1=name $2=body
cat > enc_$1.smali <<EOF
.class public Lenc$1;
.super Ljava/lang/Object;

.method public static m(Ljava/lang/Object;)Z
    .registers $3

$2
    const/4 v0, 0x1
    return v0
.end method
EOF
rm -f enc_$1.dex
smali a enc_$1.smali -o enc_$1.dex >enc_$1.out 2>&1
if [ -f enc_$1.dex ]; then echo "$1: OK"; else echo "$1: FAIL $(head -1 enc_$1.out)"; fi
}

t p0r16 "    invoke-virtual {p0, v0}, Ljava/lang/Object;->toString()Ljava/lang/String;" 16
t p0r17 "    invoke-virtual {p0, v0}, Ljava/lang/Object;->toString()Ljava/lang/String;" 17
