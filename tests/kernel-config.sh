#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
C=/output/rgds-plus/build/linux-custom/.config
[ -f "$C" ] || fail "no kernel .config at $C"
for l in 'CONFIG_LOCALVERSION="-dsos"' 'CONFIG_INITRAMFS_SOURCE=""' CONFIG_SQUASHFS_LZ4=y \
    CONFIG_TOUCHSCREEN_GOODIX=y CONFIG_DRM_MIPI_DSI=y CONFIG_INPUT_POLLDEV=y CONFIG_DRM_PANFROST=m \
    CONFIG_RTW88_8821CS=m '# CONFIG_VT is not set' '# CONFIG_DRM_FBDEV_EMULATION is not set'; do
    grep -qxF "$l" "$C" || fail "missing: $l"
done
[ -f /output/rgds-plus/images/rk3568-anbernic-rg-ds-plus.dtb ] || fail "no DTB"
echo "PASS kernel-config"
