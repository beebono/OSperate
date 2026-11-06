#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/adb
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
DSOS_DRY=1 sh "$S" > "$T/plan"
line() { grep -n "$1" "$T/plan" | head -1 | cut -d: -f1; }
grep -q '0x18d1 > .*/idVendor' "$T/plan" || fail "no vendor id"
grep -q '0x4ee7 > .*/idProduct' "$T/plan" || fail "no product id"
grep -q 'functions/ffs.adb' "$T/plan" || fail "no FunctionFS adb function"
m=$(line 'mount -t functionfs adb /dev/usb-ffs/adb')
a=$(line 'adbd')
u=$(line '/UDC')
[ -n "$m" ] || fail "FunctionFS not mounted"
[ -n "$a" ] || fail "adbd not started"
[ -n "$u" ] || fail "gadget not bound to a UDC"
[ "$m" -lt "$a" ] || fail "adbd before the FunctionFS mount"
[ "$a" -lt "$u" ] || fail "UDC bound before adbd wrote its descriptors"
grep -q 'adb' buildroot/board/rgds-plus/rootfs/etc/init.d/rcS || fail "rcS does not start adb"
echo "PASS adb"
