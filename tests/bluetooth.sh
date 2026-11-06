#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/bluetooth
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
line() { grep -n "$1" "$T/plan" | head -1 | cut -d: -f1; }
DSOS_DRY=1 sh "$S" up > "$T/plan"
m=$(line 'modprobe hci_uart')
d=$(line 'dbus-daemon --system')
b=$(line 'bluetoothd')
[ -n "$m" ] && [ -n "$d" ] && [ -n "$b" ] || fail "up plan incomplete: $(cat "$T/plan")"
[ "$m" -lt "$d" ] && [ "$d" -lt "$b" ] || fail "up order wrong: $(cat "$T/plan")"
grep -q 'modprobe -a hidp hid-nintendo' "$T/plan" || fail "controller HID drivers not loaded"
grep -qx 'AutoEnable=true' buildroot/board/rgds-plus/rootfs/etc/bluetooth/main.conf || fail "controller not powered on by bluetoothd"
DSOS_DRY=1 DSOS_RUNNING=1 sh "$S" up > "$T/plan"
! grep -q 'bluetoothd' "$T/plan" || fail "second bluetoothd started"
DSOS_DRY=1 sh "$S" down > "$T/plan"
k=$(line 'killall bluetoothd')
r=$(line 'modprobe -r hci_uart')
[ -n "$k" ] && [ -n "$r" ] && [ "$k" -lt "$r" ] || fail "down order wrong: $(cat "$T/plan")"
DSOS_DRY=1 sh "$S" bogus > /dev/null; [ $? -eq 0 ] || fail "unknown subcommand did not exit 0"
echo "PASS bluetooth"
