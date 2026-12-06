#!/bin/sh
# Update an OSperate card from the PC, keeping everything on it.
#
#   sudo tools/update-card.sh /dev/sdX [image]
#
# The image (default: the build's dsos-rgds-plus.img; .img.gz is fine) owns the
# loader area (U-Boot and the falcon FIT, 32 KiB to 32 MiB), the boot partition and
# slot_a. Those are written from it and read back. The partition tables and DSOS
# (BIOS/, Roms/, Saves/, States/, dsOS/: grown to the card on its first boot) are
# not written. The card must have the image's layout: a card flashed from an
# OSperate or dsOS image. Anything else is refused before a byte is written.
#
# -y skips the question. A regular file works in place of a device (the tests).
set -e
YES=
[ "$1" = -y ] && { YES=1; shift; }
DEV=$1
IMG=${2:-$(dirname "$0")/../output/rgds-plus/images/dsos-rgds-plus.img}
die() { echo "update-card: $*" >&2; exit 1; }
[ -n "$DEV" ] || die "usage: update-card.sh [-y] <card device> [image]"
[ -e "$DEV" ] || die "no $DEV"
[ -f "$IMG" ] || die "no image at $IMG"
[ -w "$DEV" ] || die "cannot write $DEV (run it with sudo)"

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
case $IMG in *.gz)
    echo "update-card: unpacking $IMG"
    gzip -dc "$IMG" | cp --sparse=always /dev/stdin "$T/image.img"
    IMG=$T/image.img ;;
esac

# name start size, for each partition
parts() { sfdisk -d "$1" 2>/dev/null | sed -n 's/.*start= *\([0-9]*\), *size= *\([0-9]*\),.*name="\([^"]*\)".*/\3 \1 \2/p'; }
parts "$IMG" > "$T/img"
parts "$DEV" > "$T/card"
[ "$(cut -d' ' -f1 "$T/img" | tr '\n' ' ')" = "boot slot_a slot_b DSOS " ] || die "$IMG is not an OSperate image"
[ "$(cut -d' ' -f1 "$T/card" | tr '\n' ' ')" = "boot slot_a slot_b DSOS " ] ||
    die "$DEV does not hold an OSperate card's partitions (want boot slot_a slot_b DSOS)"
for p in boot slot_a slot_b; do
    [ "$(grep "^$p " "$T/img")" = "$(grep "^$p " "$T/card")" ] || die "$DEV: $p is not where the image has it"
done
[ "$(grep '^DSOS ' "$T/card" | cut -d' ' -f2)" = "$(grep '^DSOS ' "$T/img" | cut -d' ' -f2)" ] ||
    die "$DEV: DSOS does not start where the image has it"
at() { grep "^$1 " "$T/img" | cut -d' ' -f2; }
len() { grep "^$1 " "$T/img" | cut -d' ' -f3; }
# The tables stay: the primary GPT's entries end before the loader area.
[ "$(at boot)" = 65536 ] || die "$IMG: boot does not start at 32 MiB"

# slot_a's squashfs, rounded up to 1 MiB: the rest of the partition is never read.
A=$(at slot_a)
[ "$(dd if="$IMG" bs=512 skip="$A" count=1 status=none | head -c 4)" = hsqs ] || die "$IMG: slot_a is not squashfs"
used=$(dd if="$IMG" bs=1 skip=$((A * 512 + 40)) count=8 status=none | od -An -tu8 | tr -d ' ')
sq=$(( (used + 1048575) / 1048576 * 2048 ))
[ "$sq" -le "$(len slot_a)" ] || die "$IMG: squashfs larger than slot_a"

# The regions written, as start and length in sectors: the loader area (with the boot
# flag sector, zero in the image), the boot partition, slot_a's squashfs.
REGIONS="64:$((65536 - 64)) $(at boot):$(len boot) $A:$sq"

if [ -b "$DEV" ]; then
    model=$(lsblk -dno MODEL,SIZE "$DEV" 2>/dev/null | tr -s ' ')
    # The boot partition is often automounted; DSOS may stay mounted, it is not written.
    lsblk -lnpo NAME,PARTLABEL,MOUNTPOINT "$DEV" | while read -r n l m; do
        case $l in boot|slot_a|slot_b) [ -n "$m" ] && { echo "update-card: unmounting $n ($m)"; umount "$n"; } ;; esac
    done
    lsblk -lnpo PARTLABEL,MOUNTPOINT "$DEV" | grep -qE '^(boot|slot_a|slot_b) +/' && die "$DEV: boot or a slot is still mounted"
fi
if [ -z "$YES" ]; then
    printf 'Update %s %s from %s?\nIts boot, slot_a and loader are rewritten; DSOS and its files stay. [y/N] ' \
        "$DEV" "${model:-}" "$IMG"
    read -r a
    [ "$a" = y ] || [ "$a" = Y ] || die "nothing written"
fi

for r in $REGIONS; do
    s=${r%:*}; n=${r#*:}
    dd if="$IMG" of="$DEV" bs=1M iflag=skip_bytes,count_bytes oflag=seek_bytes \
        skip=$((s * 512)) seek=$((s * 512)) count=$((n * 512)) conv=notrunc,fsync status=none
done
sync
# Read back from the card, not the page cache.
[ -b "$DEV" ] && blockdev --flushbufs "$DEV"
for r in $REGIONS; do
    s=${r%:*}; n=${r#*:}
    a=$(dd if="$IMG" bs=1M iflag=skip_bytes,count_bytes skip=$((s * 512)) count=$((n * 512)) status=none | sha256sum)
    b=$(dd if="$DEV" bs=1M iflag=skip_bytes,count_bytes skip=$((s * 512)) count=$((n * 512)) status=none | sha256sum)
    [ "$a" = "$b" ] || die "sectors $s+$n read back different: run it again (the card still has its files)"
done
echo "update-card: $DEV updated (loader, boot, slot_a; $((sq / 2048)) MiB of system); DSOS untouched"
