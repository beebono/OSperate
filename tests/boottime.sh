#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=tools/boottime.sh
[ -f "$S" ] || fail "$S not found"
F=tests/fixtures/boot
out=$(sh "$S" parse $F/boot1.txt $F/boot2.txt $F/boot3.txt) || fail "parse exited nonzero"
echo "$out" | grep -qx 'lit 6.44' || fail "lit median: $out"
echo "$out" | grep -qx 'panels 2.80' || fail "panels median: $out"
echo "$out" | grep -qx 'kernel_start 3.64' || fail "kernel_start: $out"
echo "$out" | grep -qx 'main_loop 1.06' || fail "main_loop: $out"
echo "$out" | grep -qx 'bootm_start 2.71' || fail "bootm_start: $out"
if out=$(sh "$S" parse $F/boot1.txt $F/boot2.txt 2>&1); then fail "accepted two boots"; fi
echo "$out" | grep -q 'need at least 3 boots' || fail "message: $out"
echo "PASS boottime"
