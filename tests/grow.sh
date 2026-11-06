#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/grow
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/sys/block/mmcblk1" "$T/sys/class/block/mmcblk1p4"
echo 250347520 > "$T/sys/block/mmcblk1/size"
echo 1294336 > "$T/sys/class/block/mmcblk1p4/start"
printf 'PARTNAME=DSOS\nDEVNAME=mmcblk1p4\n' > "$T/sys/class/block/mmcblk1p4/uevent"
line() { grep -n "$1" "$T/plan" | head -1 | cut -d: -f1; }

echo 249051136 > "$T/sys/class/block/mmcblk1p4/size"
DSOS_DRY=1 DSOS_SYS="$T/sys" sh "$S" > "$T/plan"
[ ! -s "$T/plan" ] || fail "grown card touched: $(cat "$T/plan")"

echo 524288 > "$T/sys/class/block/mmcblk1p4/size"
DSOS_DRY=1 DSOS_SYS="$T/sys" sh "$S" > "$T/plan"
for step in 'mount -o ro /dev/mmcblk1p4' 'cp -a' 'umount' 'sfdisk --relocate gpt-bak-std /dev/mmcblk1' \
    'sfdisk -N 4 /dev/mmcblk1' 'partx -u -n 4 /dev/mmcblk1' 'mkfs.vfat -F 32 -n DSOS /dev/mmcblk1p4'; do
    [ -n "$(line "$step")" ] || fail "missing step: $step"
done
[ "$(line 'cp -a')" -lt "$(line 'sfdisk --relocate')" ] || fail "partition changed before the files were saved"
[ "$(line 'partx -u')" -lt "$(line 'mkfs.vfat')" ] || fail "formatted before the kernel saw the new size"
[ "$(grep -n 'cp -a' "$T/plan" | tail -1 | cut -d: -f1)" -gt "$(line 'mkfs.vfat')" ] || fail "files not restored after formatting"
echo "PASS grow"
