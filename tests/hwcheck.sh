#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=tools/hwcheck.sh
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
out=$(DSOS_HW_FIXTURE=tests/fixtures/hw/full.txt sh "$S") || fail "full listing failed: $out"
[ "$out" = "hwcheck: ok" ] || fail "full listing: $out"
grep -v 'Goodix' tests/fixtures/hw/full.txt > "$T/notouch.txt"
if out=$(DSOS_HW_FIXTURE="$T/notouch.txt" sh "$S"); then fail "missing touch accepted"; fi
echo "$out" | grep -qx 'missing: input Goodix Capacitive TouchScreen' || fail "message: $out"
grep -v 'bluetooth hci0' tests/fixtures/hw/full.txt > "$T/nobt.txt"
if DSOS_HW_FIXTURE="$T/nobt.txt" sh "$S" >/dev/null; then fail "missing hci0 accepted with bluetooth.on"; fi
grep -v 'bluetooth hci0\|flag bluetooth.on' tests/fixtures/hw/full.txt > "$T/btoff.txt"
DSOS_HW_FIXTURE="$T/btoff.txt" sh "$S" >/dev/null || fail "hci0 required without bluetooth.on"
grep -v 'net wlan0' tests/fixtures/hw/full.txt > "$T/nowifi.txt"
if DSOS_HW_FIXTURE="$T/nowifi.txt" sh "$S" >/dev/null; then fail "missing wlan0 accepted with wifi.conf"; fi
grep -v 'net wlan0\|flag wifi.conf' tests/fixtures/hw/full.txt > "$T/wifioff.txt"
DSOS_HW_FIXTURE="$T/wifioff.txt" sh "$S" >/dev/null || fail "wlan0 required without wifi.conf"
echo "PASS hwcheck"
