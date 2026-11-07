#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
B=buildroot/board/rgds-plus
U=$B/uboot-patches/0004-rk3568-spl-card-flag-takes-u-boot.patch
F=$B/rootfs/usr/libexec/dsos/bootflag
[ -f "$U" ] || fail "$U not found"
[ -x "$F" ] || fail "$F not found or not executable"
[ ! -e $B/dts-patches/0004-reboot-mode.patch ] || fail "dead reboot-mode DTS patch still present"
[ ! -e $B/uboot-patches/0004-rk3568-spl-boot-mode-takes-u-boot.patch ] || fail "dead boot mode SPL patch still present"
grep -q '^+.*blk_dread(mmc_get_blk_desc(mmc), 0xffff, 1, ' "$U" || fail "SPL does not read sector 0xffff from the boot card"
grep -q '^+.*memcmp(.*"DSOSUBOOT", 9)' "$U" || fail "SPL does not compare the DSOSUBOOT magic"
! grep -q '^+.*\(blk_dwrite\|writel\|BOOT_MODE\)' "$U" || fail "SPL patch writes something or still uses the boot mode register"
grep -q '0xfdd60070' "$U" || fail "SPL patch lost the lid check"
grep -qx 'reboot.bootloader = /usr/libexec/dsos/bootflag set && reboot' $B/rootfs/etc/ewdbd.conf || fail "no reboot.bootloader mapping in ewdbd.conf"

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
sector() { dd if="$T/card" bs=512 skip="$1" count=1 status=none | od -An -v -tx1 | tr -d ' \n'; }
stamp() { stat -c '%s %y' "$T/card"; }
head -c $((65537 * 512)) /dev/zero | tr '\0' '\252' > "$T/card"
before=$(sector 65534)
after=$(sector 65536)
size=$(stat -c %s "$T/card")
zero=$(head -c 512 /dev/zero | od -An -v -tx1 | tr -d ' \n')
magic=$( (printf DSOSUBOOT; head -c 503 /dev/zero) | od -An -v -tx1 | tr -d ' \n')
s=$(stamp)
DSOS_BOOTFLAG_DEV="$T/card" sh "$F" clear || fail "clear without a flag failed"
[ "$(stamp)" = "$s" ] || fail "clear wrote a card that holds no flag"
DSOS_BOOTFLAG_DEV="$T/card" sh "$F" set || fail "set failed"
[ "$(sector 65535)" = "$magic" ] || fail "set did not write DSOSUBOOT and zeros to sector 65535"
[ "$(sector 65534)" = "$before" ] || fail "set touched sector 65534"
[ "$(sector 65536)" = "$after" ] || fail "set touched sector 65536"
[ "$(stat -c %s "$T/card")" = "$size" ] || fail "set changed the card size"
DSOS_BOOTFLAG_DEV="$T/card" sh "$F" clear || fail "clear with a flag failed"
[ "$(sector 65535)" = "$zero" ] || fail "clear did not zero sector 65535"
[ "$(sector 65534)" = "$before" ] || fail "clear touched sector 65534"
[ "$(sector 65536)" = "$after" ] || fail "clear touched sector 65536"
s=$(stamp)
DSOS_BOOTFLAG_DEV="$T/card" sh "$F" clear || fail "second clear failed"
[ "$(stamp)" = "$s" ] || fail "second clear wrote the card"
printf DSOSUBOOX | dd of="$T/card" bs=512 seek=65535 count=1 conv=notrunc,sync status=none
s=$(stamp)
DSOS_BOOTFLAG_DEV="$T/card" sh "$F" clear || fail "clear with a wrong magic failed"
[ "$(stamp)" = "$s" ] || fail "clear wrote a sector without the magic"
if DSOS_BOOTFLAG_DEV="$T/card" sh "$F" bogus 2>/dev/null; then fail "unknown argument accepted"; fi
if DSOS_BOOTFLAG_DEV="$T/missing/card" sh "$F" set 2>/dev/null; then fail "set succeeded without a card"; fi

mkdir -p "$T/root/mnt/sdcard/dsOS" "$T/root/mnt/sdcard/System"
touch "$T/root/mnt/sdcard/dsOS/authorized_keys" "$T/root/mnt/sdcard/System/launch_frontend.sh"
DSOS_DRY=1 DSOS_ROOT="$T/root" sh $B/rootfs/etc/init.d/rcS > "$T/plan"
line() { grep -n "$1" "$T/plan" | head -1 | cut -d: -f1; }
c=$(line 'libexec/dsos/bootflag clear')
[ -n "$c" ] || fail "rcS does not clear the boot flag"
grep -q '^/usr/libexec/dsos/bootflag clear &$' "$T/plan" || fail "boot flag clear blocks the boot"
[ "$c" -lt "$(line 'dsos-panels')" ] || fail "boot flag cleared after the panels start"
for later in 'libexec/dsos/adb' 'dropbear ' 'libexec/dsos/frontend' 'ewdb-input --serve'; do
    [ "$c" -lt "$(line "$later")" ] || fail "boot flag cleared after $later"
done

for O in /output/rgds-plus /output/rgds-plus-dev; do
    UB=$O/build/uboot-custom
    H=$O/host/bin
    grep -q '"DSOSUBOOT"' $UB/arch/arm/mach-rockchip/rk3568/rk3568.c || fail "$O: U-Boot patch not applied"
    ! grep -q 'BOOT_FASTBOOT' $UB/arch/arm/mach-rockchip/rk3568/rk3568.c || fail "$O: old boot mode check still applied"
    D=$(objdump -d --no-show-raw-insn $UB/spl/u-boot-spl | sed -n '/<board_spl_mmc_get_uboot_raw_sector>:/,/^$/p')
    echo "$D" | grep -q '<blk_dread>' || fail "$O: SPL does not call blk_dread"
    echo "$D" | grep -q '#0xffff' || fail "$O: SPL does not read sector 0xffff"
    spl=$(stat -c %s $UB/spl/u-boot-spl.bin)
    [ "$spl" -le $((0x40000)) ] || fail "$O: SPL is $spl bytes, over 0x40000"
    I=$O/images/dsos-rgds-plus.img
    [ "$(dd if=$I bs=512 skip=65535 count=1 status=none | od -An -v -tx1 | tr -d ' \n')" = "$zero" ] || fail "$O: image ships a boot flag"
    falcon=$(stat -c %s $O/images/falcon.itb)
    [ $((32768 * 512 + falcon)) -le $((65535 * 512)) ] || fail "$O: falcon FIT reaches the flag sector"
    uboot=$(stat -c %s $O/images/u-boot-rockchip.bin)
    [ $((64 * 512 + uboot)) -le $((32768 * 512)) ] || fail "$O: u-boot-rockchip.bin reaches the falcon FIT"
    sfdisk -d $I | awk -F'[=,]' '/start=/ { s = $2 + 0; n = $4 + 0; if (s <= 65535 && 65535 < s + n) bad = 1 } END { exit bad }' || fail "$O: a partition covers the flag sector"
    for d in $O/images/rk3568-anbernic-rg-ds-plus.dtb; do
        ! $H/fdtget -l $d /syscon@fdc20000 2>/dev/null | grep -qx reboot-mode || fail "$d: dead reboot-mode node"
    done
done
echo "PASS bootflag"
