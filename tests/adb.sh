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
a=$(line ewdbd)
u=$(line '/UDC')
[ -n "$m" ] || fail "FunctionFS not mounted"
[ -n "$a" ] || fail "ewdbd not started"
[ -n "$u" ] || fail "gadget not bound to a UDC"
[ "$m" -lt "$a" ] || fail "ewdbd before the FunctionFS mount"
[ "$a" -lt "$u" ] || fail "UDC bound before ewdbd wrote its descriptors"
grep -q 'ewdbd -c /etc/ewdbd.conf' "$T/plan" || fail "ewdbd not given its config"
grep -q 'ewdbd -c /etc/ewdbd.conf' "$T/plan" || fail "ewdbd not given its config"
grep -q 'logger -t ewdbd' "$T/plan" || fail "ewdbd output not logged"
grep -q 'ewdbd exited' "$T/plan" || fail "ewdbd exit status not logged"
grep -q 'kill -0' "$T/plan" || fail "ep1 wait not tied to ewdbd being alive"
grep -q '/run/dsos/udc' "$T/plan" || fail "no wait for the sleep script's saved UDC"
grep -q 'sleep 1' "$T/plan" || fail "no UDC write retry"
grep -q '^while ' "$T/plan" || fail "no restart loop"
grep -q 'sleep 1' "$T/plan" || fail "restart loop can spin"
[ "$(line '^while ')" -lt "$a" ] || fail "ewdbd outside the restart loop"
grep -q 'adb' buildroot/board/rgds-plus/rootfs/etc/init.d/rcS || fail "rcS does not start adb"
echo "PASS adb"
