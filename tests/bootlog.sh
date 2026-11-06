#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/bootlog
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export DSOS_LOGDIR="$T/logs"
DSOS_UPTIME=1.21 sh "$S" start
DSOS_UPTIME=1.21 sh "$S" mark init
DSOS_UPTIME=1.52 sh "$S" mark card
sh "$S" mark late 0.42
grep -q '^init  *1.21 s$' "$T/logs/boot.txt" || fail "init mark: $(cat "$T/logs/boot.txt")"
grep -q '^card  *1.52 s$' "$T/logs/boot.txt" || fail "card mark"
grep -q '^late  *0.42 s$' "$T/logs/boot.txt" || fail "explicit seconds"
[ "$(grep -n '^init ' "$T/logs/boot.txt" | cut -d: -f1)" -lt "$(grep -n '^card ' "$T/logs/boot.txt" | cut -d: -f1)" ] || fail "order"
first=$(cat "$T/logs/boot.txt")
DSOS_UPTIME=1.30 sh "$S" start
[ "$(cat "$T/logs/boot.1.txt")" = "$first" ] || fail "boot.1.txt is not the previous boot"
DSOS_UPTIME=1.30 sh "$S" start
[ ! -e "$T/logs/boot.2.txt" ] || fail "boot.2.txt exists"
! grep -q '^init ' "$T/logs/boot.txt" || fail "new boot.txt not fresh"
sh "$S" finish
[ -f "$T/logs/dmesg.txt" ] || fail "no dmesg.txt"
mkdir -p "$T/bin"
printf '#!/bin/sh\necho sync >> "%s/calls"\n' "$T" > "$T/bin/sync"
printf '#!/bin/sh\necho "inet 192.168.1.29/24 scope global wlan0"\n' > "$T/bin/ip"
chmod +x "$T/bin/sync" "$T/bin/ip"
OLDPATH=$PATH
export PATH="$T/bin:$PATH"
rm -f "$T/calls"
DSOS_UPTIME=1.30 sh "$S" start
[ "$(grep -c sync "$T/calls")" -ge 1 ] || fail "start did not sync"
rm -f "$T/calls"
sh "$S" mark x 1.00
[ "$(grep -c sync "$T/calls" 2>/dev/null)" -ge 1 ] || fail "mark did not sync"
rm -f "$T/logs/dmesg.txt"
sh "$S" dmesg
[ -f "$T/logs/dmesg.txt" ] || fail "dmesg subcommand wrote no dmesg.txt"
sh "$S" net
grep -q '192.168.1.29' "$T/logs/boot.txt" || fail "net did not record the address"
rm -f "$T/logs/dmesg.txt"
echo stale > "$T/logs/dmesg.1.txt"
DSOS_UPTIME=1.30 sh "$S" start
[ ! -e "$T/logs/dmesg.1.txt" ] || fail "dmesg.1.txt kept from an unrelated boot"
export PATH=$OLDPATH
export DSOS_RUN="$T/run"
mkdir -p "$DSOS_RUN"
DSOS_UPTIME=1.30 sh "$S" start
echo 2.76 > "$DSOS_RUN/panels-lit"
sh "$S" panels
grep -q '^panels  *2.76 s$' "$T/logs/boot.txt" || fail "panels success not marked"
rm -f "$DSOS_RUN/panels-lit"
echo 2.80 > "$DSOS_RUN/panels-failed"
echo "dsos-panels: could not light DSI-2" > "$DSOS_RUN/panels.err"
sh "$S" panels
grep -q '^panels-failed  *2.80 s$' "$T/logs/boot.txt" || fail "panels failure not marked"
grep -q 'could not light DSI-2' "$T/logs/boot.txt" || fail "panels error text not logged"
rm -f "$DSOS_RUN/panels-failed" "$DSOS_RUN/panels.err"
DSOS_UPTIME=21.00 sh "$S" panels
grep -q '^panels-missing  *21.00 s$' "$T/logs/boot.txt" || fail "missing panels result not marked"
export DSOS_LOGDIR=/nonexistent/x
sh "$S" start || fail "start on unwritable dir"
sh "$S" mark init || fail "mark on unwritable dir"
sh "$S" finish || fail "finish on unwritable dir"
sh "$S" dmesg || fail "dmesg on unwritable dir"
sh "$S" net || fail "net on unwritable dir"
echo "PASS bootlog"
