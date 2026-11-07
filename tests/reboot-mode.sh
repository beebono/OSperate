#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
P=buildroot/board/rgds-plus/dts-patches/0004-reboot-mode.patch
U=buildroot/board/rgds-plus/uboot-patches/0004-rk3568-spl-boot-mode-takes-u-boot.patch
[ -f "$P" ] || fail "$P not found"
[ -f "$U" ] || fail "$U not found"
grep -q '^+#include <dt-bindings/soc/rockchip,boot-mode.h>' "$P" || fail "DTS patch does not include the boot mode values"
grep -q '^+&pmugrf {' "$P" || fail "DTS patch does not extend pmugrf"
grep -q 'compatible = "syscon-reboot-mode";' "$P" || fail "DTS patch has no syscon-reboot-mode"
grep -q 'offset = <0x200>;' "$P" || fail "DTS patch offset is not 0x200"
grep -q 'mode-bootloader = <BOOT_FASTBOOT>;' "$P" || fail "DTS patch has no mode-bootloader"
grep -q 'readl(CONFIG_ROCKCHIP_BOOT_MODE_REG) == BOOT_FASTBOOT' "$U" || fail "SPL does not read the boot mode"
grep -q 'writel(BOOT_NORMAL, CONFIG_ROCKCHIP_BOOT_MODE_REG);' "$U" || fail "SPL does not clear the boot mode"
grep -q '0xfdd60070' "$U" || fail "SPL patch lost the lid check"
for O in /output/rgds-plus /output/rgds-plus-dev; do
    B=$O/build/uboot-custom
    H=$O/host/bin
    grep -qx 'CONFIG_ROCKCHIP_BOOT_MODE_REG=0xfdc20200' $B/.config || fail "$O: boot mode register is not 0xfdc20200"
    grep -q '^#define REBOOT_FLAG[[:space:]]*0x5242C300' $B/arch/arm/include/asm/arch-rockchip/boot_mode.h || fail "$O: REBOOT_FLAG"
    grep -q '^#define BOOT_FASTBOOT[[:space:]]*(REBOOT_FLAG + 9)' $B/arch/arm/include/asm/arch-rockchip/boot_mode.h || fail "$O: BOOT_FASTBOOT"
    grep -q 'BOOT_FASTBOOT' $B/arch/arm/mach-rockchip/rk3568/rk3568.c || fail "$O: U-Boot patch not applied"
    D=$(objdump -d --no-show-raw-insn $B/spl/u-boot-spl | sed -n '/<board_spl_mmc_get_uboot_raw_sector>:/,/^$/p')
    echo "$D" | grep -q '#0xc309' || fail "$O: SPL does not compare against 0x5242c309"
    echo "$D" | grep -q '#0x5242, lsl #16' || fail "$O: SPL does not compare against 0x5242c309"
    T=$(mktemp -d)
    "$B/tools/dumpimage" -T flat_dt -p "$("$B/tools/mkimage" -l $O/images/falcon.itb | grep -c '^ Image [0-9]' | awk '{print $1 - 1}')" \
        -o "$T/fdt.dtb" $O/images/falcon.itb >/dev/null
    for d in $O/images/rk3568-anbernic-rg-ds-plus.dtb "$T/fdt.dtb"; do
        N=/syscon@fdc20000/reboot-mode
        [ "$($H/fdtget $d $N compatible)" = syscon-reboot-mode ] || { rm -rf "$T"; fail "$d: no reboot-mode under pmugrf"; }
        [ "$($H/fdtget -tx $d $N offset)" = 200 ] || { rm -rf "$T"; fail "$d: offset"; }
        [ "$($H/fdtget -tx $d $N mode-bootloader)" = 5242c309 ] || { rm -rf "$T"; fail "$d: mode-bootloader"; }
        [ "$($H/fdtget -tx $d $N mode-normal)" = 5242c300 ] || { rm -rf "$T"; fail "$d: mode-normal"; }
    done
    rm -rf "$T"
done
echo "PASS reboot-mode"
