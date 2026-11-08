#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
B=/output/rgds-plus/images/rk3568-anbernic-rg-ds-plus.dtb
DTC=/output/rgds-plus/host/bin/dtc
[ -f "$B" ] || fail "no DTB at $B"
"$DTC" -q -I dtb -O dts "$B" > /tmp/ds.dts
n=$(grep -c 'M clock=62770 horizontal=1024,127,80,80 vertical=768,14,8,8' /tmp/ds.dts || true)
[ "$n" = 2 ] || fail "both panels should be retuned to front porches 127 and 14, found $n"
! grep -q 'horizontal=1024,120,80,80' /tmp/ds.dts || fail "a panel keeps the 60.17 Hz timing"
python3 - <<'PY' || fail "retuned refresh is not within 0.002 Hz of 60"
dclk = 62769231
hz = dclk / ((1024 + 127 + 80 + 80) * (768 + 14 + 8 + 8))
assert abs(hz - 60) < 0.002, hz
PY
echo "PASS panel-timing"
