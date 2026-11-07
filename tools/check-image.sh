#!/bin/sh
I=$1
bad() { echo "check-image: $*"; exit 1; }
[ -f "$I" ] || bad "no image at $I"
T=$(sfdisk -d "$I" 2>/dev/null) || bad "no partition table"
names=$(echo "$T" | sed -n 's/.*name="\([^"]*\)".*/\1/p' | tr '\n' ' ')
[ "$names" = "boot slot_a slot_b DSOS " ] || bad "partitions are [$names], want [boot slot_a slot_b DSOS]"
start() { echo "$T" | grep "name=\"$1\"" | sed -n 's/.*start= *\([0-9]*\).*/\1/p'; }
[ "$(start boot)" = 65536 ] || bad "boot starts at sector $(start boot), want 65536"
[ "$(dd if="$I" bs=1 skip=32768 count=4 2>/dev/null)" = RKNS ] || bad "no loader at 32 KiB"
[ "$(dd if="$I" bs=512 skip=32768 count=1 2>/dev/null | head -c 4 | od -An -tx1 | tr -d ' ')" = d00dfeed ] || bad "no falcon FIT at 16 MiB"
[ -z "$(dd if="$I" bs=512 skip=65535 count=1 2>/dev/null | tr -d '\000')" ] || bad "boot flag sector 65535 is not zero"
B="$I@@$(( $(start boot) * 512 ))"
for f in a/Image a/rk3568-anbernic-rg-ds-plus.dtb b/Image b/rk3568-anbernic-rg-ds-plus.dtb extlinux/extlinux.conf; do
    MTOOLS_SKIP_CHECK=1 mtype -i "$B" "::$f" >/dev/null 2>&1 || bad "boot partition has no $f"
done
for k in a b; do
    [ "$(MTOOLS_SKIP_CHECK=1 mtype -i "$B" ::$k/Image | head -c 2 | od -An -tx1 | tr -d ' ')" = 1f8b ] || bad "$k/Image is not gzip"
done
MTOOLS_SKIP_CHECK=1 mtype -i "$B" ::extlinux/extlinux.conf | grep -q 'root=PARTLABEL=slot_a' || bad "extlinux.conf does not boot slot_a"
MTOOLS_SKIP_CHECK=1 mtype -i "$B" ::extlinux/extlinux.conf | grep -q 'root=PARTLABEL=slot_b' || bad "extlinux.conf has no slot_b label"
[ "$(MTOOLS_SKIP_CHECK=1 mtype -i "$B" ::extlinux/extlinux.conf | grep -c 'driver_async_probe=Goodix-TS,dwmmc_rockchip,rk817-charger')" = 2 ] || bad "extlinux.conf labels lack driver_async_probe"
[ "$(dd if="$I" bs=512 skip="$(start slot_a)" count=1 2>/dev/null | head -c 4)" = hsqs ] || bad "slot_a is not squashfs"
echo "check-image: ok"
