#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=tools/mkfalcon.sh
[ -f "$S" ] || fail "$S not found"
UB=/output/rgds-plus/build/uboot-custom
DTB=/output/rgds-plus/images/rk3568-anbernic-rg-ds-plus.dtb
[ -f "$UB/u-boot.itb" ] || fail "no U-Boot build at $UB"
export PATH=/output/rgds-plus/host/bin:$PATH
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
echo kernel | gzip -9 -n > "$T/Image.gz"
sh "$S" "$UB" "$T/Image.gz" "$DTB" "root=PARTLABEL=slot_a quiet" "$T/falcon.itb" >/dev/null || fail "mkfalcon exited nonzero"
L=$("$UB/tools/mkimage" -l "$T/falcon.itb")
echo "$L" | grep -A10 'Image 0 (kernel)' | grep -q 'OS:           Linux' || fail "kernel image is not Linux"
echo "$L" | grep -A10 'Image 0 (kernel)' | grep -q 'gzip compressed' || fail "kernel image is not gzip"
echo "$L" | grep -A10 'Image 0 (kernel)' | grep -q 'Load Address: 0x02000000' || fail "kernel load address"
[ "$(echo "$L" | grep -c '(atf-[0-9]*)')" -eq "$("$UB/tools/mkimage" -l "$UB/u-boot.itb" | grep -c '(atf-[0-9]*)')" ] || fail "BL31 segments differ from u-boot.itb"
echo "$L" | grep -q 'Firmware:     atf-1' || fail "firmware is not atf-1"
fdtget "$T/falcon.itb" /configurations/config-1 description >/dev/null 2>&1 || fail "config-1 has no description, which SPL requires"
"$UB/tools/dumpimage" -T flat_dt -p "$(echo "$L" | grep -c '^ Image [0-9]' | awk '{print $1 - 1}')" -o "$T/fdt.dtb" "$T/falcon.itb" >/dev/null
[ "$(fdtget "$T/fdt.dtb" /chosen bootargs)" = "root=PARTLABEL=slot_a quiet" ] || fail "bootargs"
[ "$(fdtget -tx "$T/fdt.dtb" /memory reg)" = "0 200000 0 3fe00000" ] || fail "memory: $(fdtget -tx "$T/fdt.dtb" /memory reg 2>&1)"
[ "$(stat -c %s "$T/falcon.itb")" -lt 8388608 ] || fail "falcon FIT does not fit in 8 MiB"
for n in $(fdtget -l "$T/falcon.itb" /images); do
    o=$(fdtget "$T/falcon.itb" /images/$n data-offset)
    [ $((o % 512)) -eq 0 ] || fail "image $n data-offset $o is not 512-byte aligned"
done
echo "PASS mkfalcon"
