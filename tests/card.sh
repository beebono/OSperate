#!/bin/sh
# dsos/card (the second card slot) against a made-up /proc/mounts, /sys/block and blkid.
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/card
[ -x "$S" ] || fail "$S not executable"
R=buildroot/board/rgds-plus/rootfs/etc/udev/rules.d/90-dsos-card.rules
grep -q 'RUN+="/usr/libexec/dsos/card \$env{ACTION} %k"' "$R" || fail "udev rule does not run dsos/card"
grep -q 'mnt/sdcard2' buildroot/board/rgds-plus/post-build.sh || fail "the image has no /mnt/sdcard2 to mount on"
grep -q '^run /usr/libexec/dsos/card scan' buildroot/board/rgds-plus/rootfs/etc/init.d/rcS || fail "rcS does not look for a card at boot"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
TAB=$(printf '\t')
mkdir -p "$T/sys/block/mmcblk1/mmcblk1p4" "$T/sys/block/mmcblk2/mmcblk2p1" "$T/sys/block/mmcblk2/mmcblk2p2" "$T/sys/block/mmcblk0boot0"
cat > "$T/blkid" <<'FAKE'
#!/bin/sh
case $1 in
*/mmcblk1p4) echo "$1: LABEL=\"DSOS\" TYPE=\"vfat\"" ;;
*/mmcblk2p1) cat "$(dirname "$0")/p1" ;;
*/mmcblk2p2) echo "$1: UUID=\"1-2\" TYPE=\"exfat\"" ;;
*/mmcblk3) echo "$1: TYPE=\"vfat\"" ;;
esac
FAKE
chmod +x "$T/blkid"
echo '/dev/mmcblk2p1: LABEL="GAMES" UUID="AB-CD" TYPE="vfat"' > "$T/p1"
echo '/dev/mmcblk1p4 /mnt/sdcard vfat rw 0 0' > "$T/mounts"
run() { DSOS_DRY=1 DSOS_MOUNTS=$T/mounts DSOS_SYS=$T/sys DSOS_BLKID=$T/blkid sh "$S" "$@"; }

[ "$(run status)" = none ] || fail "status with no card"
[ "$(run eject)" = none ] || fail "eject with no card"
[ "$(run add mmcblk2p1)" = "mount -t vfat -o rw,noatime,flush /dev/mmcblk2p1 /mnt/sdcard2" ] || fail "add: $(run add mmcblk2p1)"
[ "$(run add mmcblk2p2)" = "mount -t exfat -o rw,noatime /dev/mmcblk2p2 /mnt/sdcard2" ] || fail "exfat: $(run add mmcblk2p2)"
[ "$(run add mmcblk3)" = "mount -t vfat -o rw,noatime,flush /dev/mmcblk3 /mnt/sdcard2" ] || fail "a card with no partition table"
[ -z "$(run add mmcblk2)" ] || fail "a partitioned card's whole device was mounted"
[ -z "$(run add mmcblk1p4)" ] || fail "the boot card's partition was taken for a second card"
[ -z "$(run add mmcblk1p1)" ] || fail "another partition of the boot card was taken for a second card"
[ -z "$(run add sda1)" ] || fail "a device that is not a card was mounted"
# At boot: the first partition that can be mounted, the boot card and the eMMC's boot areas left alone.
[ "$(run scan)" = "mount -t vfat -o rw,noatime,flush /dev/mmcblk2p1 /mnt/sdcard2" ] || fail "scan: $(run scan)"
echo '/dev/mmcblk2p1: TYPE="ntfs"' > "$T/p1"
[ "$(run scan)" = "mount -t exfat -o rw,noatime /dev/mmcblk2p2 /mnt/sdcard2" ] || fail "scan past a partition it cannot mount: $(run scan)"

echo '/dev/mmcblk2p2 /mnt/sdcard2 exfat rw 0 0' >> "$T/mounts"
[ "$(run status)" = "mounted${TAB}/mnt/sdcard2" ] || fail "status: $(run status)"
[ -z "$(run add mmcblk2p1)" ] || fail "a second mount over the first"
[ -z "$(run remove mmcblk1)" ] || fail "the boot card going took the second card with it"
[ "$(run remove mmcblk2)" = "umount -l /mnt/sdcard2" ] || fail "remove: $(run remove mmcblk2)"
[ "$(run remove mmcblk2p2)" = "umount -l /mnt/sdcard2" ] || fail "remove by partition"
[ "$(run eject)" = "umount /mnt/sdcard2
ejected" ] || fail "eject: $(run eject)"
echo "PASS card"
