#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
P=buildroot/board/rgds-plus/dts-patches/0005-amber-led-charging-trigger.patch
B=/output/rgds-plus/images/rk3568-anbernic-rg-ds-plus.dtb
DTC=/output/rgds-plus/host/bin/dtc
[ -f "$P" ] || fail "no patch at $P"
[ -f "$B" ] || fail "no DTB at $B"
"$DTC" -q -I dtb -O dts "$B" > /tmp/leds.dts
t=$(awk '/led-1 \{/{f=1} f&&/linux,default-trigger/{print; exit} f&&/\};/{exit}' /tmp/leds.dts)
echo "$t" | grep -q '"battery-charging"' || fail "amber LED lacks the battery-charging trigger, got: $t"
echo "PASS leds"
