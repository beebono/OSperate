#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
D=/output/rgds-plus-dev/.config
N=/output/rgds-plus/.config
[ -f "$D" ] || fail "no dev .config at $D"
for o in BR2_PACKAGE_EVTEST BR2_PACKAGE_KMSCUBE BR2_PACKAGE_ALSA_UTILS_SPEAKER_TEST \
    BR2_PACKAGE_ALSA_UTILS_AMIXER BR2_PACKAGE_BLUEZ5_UTILS_CLIENT; do
    grep -qx "$o=y" "$D" || fail "dev image lacks $o"
    ! grep -qx "$o=y" "$N" || fail "normal image has $o"
done
unsquashfs -l -no-progress /out/rootfs.squashfs > /tmp/normal.list
unsquashfs -l -no-progress /out/rootfs-dev.squashfs > /tmp/dev.list
! grep -q 'usr/bin/evtest$' /tmp/normal.list || fail "normal rootfs has evtest"
grep -q 'usr/bin/evtest$' /tmp/dev.list || fail "dev rootfs has no evtest"
grep -q 'usr/share/dsos/bootlogo.dsl$' /tmp/normal.list || fail "normal rootfs has no boot logo"
grep -q 'usr/share/dsos/bootlogo.dsl$' /tmp/dev.list || fail "dev rootfs has no boot logo"
echo "PASS dev-image"
