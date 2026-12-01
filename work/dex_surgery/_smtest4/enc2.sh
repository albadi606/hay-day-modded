#!/bin/bash
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
D="$ROOT/work/dex_surgery/_smtest4"
cd "$D" || exit 1

t() { # $1=name $2=body
cat > enc_$1.smali <<EOF
.class public Lenc$1;
.super Ljava/lang/Object;

.method public static m(II)Z
    .registers 8

$2
    const/4 v0, 0x1
    return v0
.end method
EOF
rm -f enc_$1.dex
smali a enc_$1.smali -o enc_$1.dex >enc_$1.out 2>&1
if [ -f enc_$1.dex ]; then echo "$1: OK"; else echo "$1: FAIL $(head -1 enc_$1.out)"; fi
}

t ushr "    const/16 v4, 0x20
    ushr-long v2, v3, v4"
t ifgt "    if-gt p0, p1, :cond_x
    :cond_x"
t ltoi "    long-to-int v5, v2"
t i2l  "    int-to-long v6, v5"
t addi2 "    add-int/2addr v5, v4"
