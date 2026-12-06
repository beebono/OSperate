#!/bin/sh
# Copies the RG DS+ board support into buildroot/board/rgds-plus/imported, byte for
# byte, from two pinned trees, and records the hashes in imported.sha256.
#
# ROCKNIX (kernel 7.3.5): the device tree, the panel driver, the kernel config and
# the kernel patches the RG DS+ needs, in the order ROCKNIX applies them
# (mainline, mainline-rockchip, 7.3, then the RK3566 device's). Patches for other
# devices and for hardware the RG DS+ does not have are left out.
# It also takes ROCKNIX's patches for libmali and mali_kbase (imported/package-patches,
# Buildroot's global patch directory).
# BananaLinux: U-Boot's patches, the rkbin BL31, and two kernel patches ROCKNIX
# does not carry.
set -e
ROCKNIX_COMMIT=ea15837de4520a8494e45675913ec6a6c4e7d234
ROCKNIX_REPO=https://github.com/ROCKNIX/distribution
BANANA_COMMIT=21eda218225f22f25d36dcb16de8ccfa43a1704f
BANANA_REPO=https://github.com/JorreFog/BananaLinux

# ROCKNIX's kernel patches that are kept, by directory, in ROCKNIX's order.
RP=projects/ROCKNIX/packages/linux/patches
DP=projects/ROCKNIX/devices/RK3566/patches/linux
KEEP="
1-mainline $RP/mainline/0003-pwm-add-pwm_set_period.patch
1-mainline $RP/mainline/0004-input-adc-keys-redirect-keycode-316-to-rocknix-joypa.patch
2-mainline-rockchip $RP/mainline-rockchip/001-power-supply-rk817-charger-Fix-NVRAM-SoC-Value.patch
2-mainline-rockchip $RP/mainline-rockchip/002-power-supply-rk817-battery-resolve-boot-soc-from-counter.patch
2-mainline-rockchip $RP/mainline-rockchip/005-power-supply-rk817-charger-correct-gauge-across-sleep.patch
2-mainline-rockchip $RP/mainline-rockchip/006-dt-bindings-power-supply-rk817-charger-add-rockchip-gate-function-disable.patch
2-mainline-rockchip $RP/mainline-rockchip/007-power-supply-rk817-clear-sys-can-sd-register-by-default.patch
2-mainline-rockchip $RP/mainline-rockchip/008-power-supply-rk817-bound-the-boot-soc-with-the-ocv-table.patch
4-rk3566 $DP/0001-rk356x-set-higher-cpu-opps-to-6.12-level.patch
4-rk3566 $DP/0002-power-supply-rk817-update-battery-and-charger-name-s.patch
4-rk3566 $DP/0008-arm64-dts-rockchip-add-support-for-mali-bifrost-driv.patch
4-rk3566 $DP/0008-mmc-sd-retry-a-failed-resume-after-a-power-cycle.patch
4-rk3566 $DP/0021-arm64-dts-rockchip-fix-missing-dma-names.patch
4-rk3566 $DP/0027-ASoC-codecs-aw88166-load-firmware-without-stalling-boot.patch
4-rk3566 $DP/0028-regulator-fan53555-accept-the-STI8070A-on-the-Silergy-path.patch
4-rk3566 $DP/0030-ASoC-audio-graph-card2-fix-double-put-of-multi-port-nodes.patch
4-rk3566 $DP/0031-ASoC-codecs-aw88166-start-the-amp-once-the-bit-clock-runs.patch
4-rk3566 $DP/1001-arm64-dts-rockchip-Add-idle-states-for-rk356x.patch
4-rk3566 $DP/1011-input-touchscreen-goodix-usability-fixes.patch
4-rk3566 $DP/1012-pmdomain-rockchip-let-mali_kbase-own-the-rk3568-GPU-clocks.patch
"
# BananaLinux's, by name in its linux-patches, with the name they get here: the
# rk817 one continues ROCKNIX's mainline-rockchip series.
BANANA_KEEP="
5-mainline-rockchip-009-power-supply-rk817-take-the-ocv-floor-below-a-stale-save.patch 2-mainline-rockchip-009-power-supply-rk817-take-the-ocv-floor-below-a-stale-save.patch
3-default-9901-pm-disable-async-suspend-resume-by-default.patch 5-default-9901-pm-disable-async-suspend-resume-by-default.patch
"
RDTS=projects/ROCKNIX/devices/RK3566/linux/dts/rockchip
RPANEL=projects/ROCKNIX/packages/linux-drivers/generic-dsi/sources/panel-generic-dsi.c
RCONF=projects/ROCKNIX/devices/RK3566/linux/linux.aarch64.conf
# ROCKNIX's patches for the GPU packages, by Buildroot package name.
RPKG="libmali:projects/ROCKNIX/packages/graphics/libmali/patches/next mali-kbase:projects/ROCKNIX/devices/RK3566/patches/mali-bifrost"
BSRC=buildroot/board/rgds

HERE=$(cd "$(dirname "$0")/.." && pwd)
B=$HERE/buildroot/board/rgds-plus
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

fetch() {   # dir repo commit paths...
    d=$1 repo=$2 commit=$3; shift 3
    git -C "$W" init -q "$d"
    git -C "$W/$d" remote add origin "$repo"
    git -C "$W/$d" -c advice.detachedHead=false fetch -q --depth 1 --filter=blob:none origin "$commit"
    git -C "$W/$d" sparse-checkout set --no-cone "$@"
    git -C "$W/$d" -c advice.detachedHead=false checkout -q FETCH_HEAD
}
fetch r "$ROCKNIX_REPO" "$ROCKNIX_COMMIT" "/$RP/" "/$DP/" "/$RDTS/rk3568-anbernic-rg-ds-plus.dts" \
    "/$RDTS/rk3568-anbernic-rg-ds.dtsi" "/$RPANEL" "/$RCONF" \
    $(for p in $RPKG; do echo "/${p#*:}/"; done)
fetch b "$BANANA_REPO" "$BANANA_COMMIT" "/$BSRC/"
R=$W/r S=$W/b/$BSRC

rm -rf "$B/imported"
mkdir -p "$B/imported/dts" "$B/imported/kernel" "$B/imported/linux-patches" "$B/imported/rkbin"
echo "$KEEP" | while read -r group path; do
    [ -n "$path" ] || continue
    cp "$R/$path" "$B/imported/linux-patches/$group-$(basename "$path")"
done
echo "$BANANA_KEEP" | while read -r from to; do
    [ -n "$from" ] || continue
    cp "$S/linux-patches/$from" "$B/imported/linux-patches/$to"
done
cp "$R/$RDTS/rk3568-anbernic-rg-ds-plus.dts" "$R/$RDTS/rk3568-anbernic-rg-ds.dtsi" "$B/imported/dts/"
cp "$R/$RPANEL" "$B/imported/kernel/"
cp "$R/$RCONF" "$B/imported/linux-rocknix.config"
for p in $RPKG; do
    mkdir -p "$B/imported/package-patches/${p%%:*}"
    cp "$R/${p#*:}"/*.patch "$B/imported/package-patches/${p%%:*}/"
done
cp -R "$S/uboot-patches" "$B/imported/"
cp "$S/rkbin/rk3568_bl31_v1.45.elf" "$S/rkbin/LICENSE" "$B/imported/rkbin/"
(cd "$B" && find imported -type f | LC_ALL=C sort | xargs sha256sum > imported.sha256)
echo "imported $(wc -l < "$B/imported.sha256" | tr -d ' ') files: ROCKNIX $ROCKNIX_COMMIT, BananaLinux $BANANA_COMMIT"
