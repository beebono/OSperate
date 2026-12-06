#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
O=${O:-$([ -d /output/rgds-plus ] && echo /output/rgds-plus || echo output/rgds-plus)}
C=$(ls -d "$O"/build/linux-custom/.config "$O"/build/linux-[0-9]*/.config 2>/dev/null | head -n 1)
[ -f "$C" ] || fail "no kernel .config at $C"
for l in '# CONFIG_FW_LOADER_USER_HELPER is not set' 'CONFIG_LOCALVERSION="-dsos"' 'CONFIG_INITRAMFS_SOURCE=""' CONFIG_SQUASHFS_LZ4=y \
    CONFIG_TOUCHSCREEN_GOODIX=y CONFIG_DRM_MIPI_DSI=y '# CONFIG_DRM_PANFROST is not set' \
    CONFIG_RTW88_8821CS=m '# CONFIG_VT is not set' '# CONFIG_DRM_FBDEV_EMULATION is not set'; do
    grep -qxF "$l" "$C" || fail "missing: $l"
done
for l in CONFIG_DRM_ROCKCHIP=y CONFIG_ROCKCHIP_VOP2=y CONFIG_ROCKCHIP_DW_MIPI_DSI=y CONFIG_MMC_DW_ROCKCHIP=y \
    CONFIG_VFAT_FS=y CONFIG_EXFAT_FS=y CONFIG_EXT4_FS=y CONFIG_SND_SOC_ROCKCHIP_I2S_TDM=y CONFIG_SND_SOC_RK817=y \
    CONFIG_SND_SOC_AW88166=y CONFIG_CHARGER_RK817=y CONFIG_USB_DWC3=y CONFIG_USB_CONFIGFS_F_FS=y CONFIG_BT_HCIUART=m \
    CONFIG_KEYBOARD_GPIO=y CONFIG_KEYBOARD_ADC=y CONFIG_BACKLIGHT_PWM=y CONFIG_LEDS_PWM=y CONFIG_PWM_ROCKCHIP=y \
    CONFIG_ROCKCHIP_SARADC=y CONFIG_HID_GENERIC=y CONFIG_UHID=y CONFIG_USB_HID=y CONFIG_DRM_PANEL=y \
    CONFIG_SND_SOC_ROCKCHIP_I2S=y CONFIG_USB_EHCI_HCD=y CONFIG_JOYSTICK_ADC=y CONFIG_IIO_MUX=y CONFIG_MUX_GPIO=y; do
    grep -qxF "$l" "$C" || fail "missing: $l"
done
for o in BTRFS_FS XFS_FS NFS_FS OVERLAY_FS FUSE_FS ISO9660_FS NETFILTER NET_SCHED XFRM_USER MEDIA_SUPPORT \
    USB_DWC2 MTD ETHERNET KALLSYMS_ALL IKCONFIG BPF_SYSCALL SECURITY IPV6 USB_STORAGE \
    CFG80211 MAC80211 HID_SONY HID_PLAYSTATION DRM_DW_HDMI DRM_PANEL_ELIDA_KD35T133 DRM_PANEL_SITRONIX_ST7703 \
    SND_SOC_ES8316 SND_SOC_MAX98090 SND_SOC_AW87391 USB_NET_DRIVERS USB_F_MASS_STORAGE USB_ACM DYNAMIC_DEBUG \
    CRYPTO_DRBG CRYPTO_JITTERENTROPY; do
    ! grep -qx "CONFIG_$o=y" "$C" || fail "still built in: CONFIG_$o"
done
grep -E '^CONFIG_|^# CONFIG_.* is not set' buildroot/board/rgds-plus/linux.fragment | while IFS= read -r l; do
    grep -qxF "$l" "$C" || { echo "dropped: $l"; exit 1; }
done || fail "linux.fragment has options the kernel dropped"
[ -f $O/images/rk3568-anbernic-rg-ds-plus.dtb ] || fail "no DTB"
$O/host/bin/dtc -I dtb -O dts $O/images/rk3568-anbernic-rg-ds-plus.dtb 2>/dev/null | \
    sed -n '/mmc@fe2b0000 {/,/};/p' | grep -q 'rockchip,desired-num-phases = <0x5a>' || fail "SD tuning phases not 90"
D=$($O/host/bin/dtc -I dtb -O dts $O/images/rk3568-anbernic-rg-ds-plus.dtb 2>/dev/null)
[ "$(echo "$D" | grep -o 'I seq=1100 wait=120' | wc -l)" -eq 2 ] || fail "panel sleep-out wait not 120 on both panels"
[ "$(echo "$D" | grep -o 'I seq=2900 wait=20' | wc -l)" -eq 2 ] || fail "panel display-on wait not 20 on both panels"
! echo "$D" | grep -q 'wait=255' || fail "a 255 ms panel wait remains"
echo "PASS kernel-config"
