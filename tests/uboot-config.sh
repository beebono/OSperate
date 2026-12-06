#!/bin/sh
set -e
. tests/outputs
fail() { echo "FAIL: $*"; exit 1; }
F=buildroot/board/rgds-plus/uboot.fragment
C=$O/build/uboot-custom/.config
[ -f "$C" ] || fail "no U-Boot config at $C"
bad=0
grep -E '^CONFIG_|^# CONFIG_.* is not set' "$F" | while IFS= read -r l; do
    grep -qxF "$l" "$C" || { echo "dropped: $l"; exit 1; }
done || bad=1
[ $bad -eq 0 ] || fail "$F has options U-Boot dropped"
grep -qx 'CONFIG_CMD_SYSBOOT=y' "$C" || fail "no sysboot"
grep -qx '# CONFIG_BOOTSTD_BOOTCOMMAND is not set' "$C" || fail "standard boot still picks the boot command"
echo "PASS uboot-config"
