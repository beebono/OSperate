#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
printf 'ctrl_interface=%s/ctrl\nap_scan=2\nnetwork={\n\tssid="slotlink"\n\tmode=2\n\tfrequency=5745\n\tkey_mgmt=WPA-PSK\n\tpsk="slotlink0"\n}\n' "$W" > "$W/ap.conf"
for O in /output/rgds-plus /output/rgds-plus-dev; do
    for o in CLI CTRL_IFACE AP_SUPPORT; do
        grep -qx "BR2_PACKAGE_WPA_SUPPLICANT_$o=y" $O/.config || fail "$O lacks BR2_PACKAGE_WPA_SUPPLICANT_$o"
    done
    B=$(ls -d $O/build/wpa_supplicant-*/wpa_supplicant | head -1)
    [ -f "$B/.config" ] || fail "no wpa_supplicant build config in $O"
    grep -qx 'CONFIG_CTRL_IFACE=y' "$B/.config" || fail "$O wpa_supplicant built without CONFIG_CTRL_IFACE"
    grep -qx 'CONFIG_AP=y' "$B/.config" || fail "$O wpa_supplicant built without CONFIG_AP"
    T=$O/target
    f=$T/usr/sbin/wpa_cli
    [ -f "$f" ] && [ -x "$f" ] || fail "$f not installed"
    L="$T/lib/ld-linux-aarch64.so.1 --library-path $T/lib:$T/usr/lib"
    $L "$f" -v 2>&1 | grep -q '^wpa_cli v' || fail "$f does not run"
    out=$($L $T/usr/sbin/wpa_supplicant -i dsos-none -c "$W/ap.conf" -D nl80211 2>&1) || true
    ! printf '%s\n' "$out" | grep -q 'Failed to read or parse configuration' || fail "$O wpa_supplicant rejects a ctrl_interface AP config: $out"
    printf '%s\n' "$out" | grep -q 'Failed to initialize driver interface' || fail "$O wpa_supplicant stopped before the driver: $out"
    printf 'network={\r\n\tssid="home"\r\n\tpsk="secret12"\r\n}\r\n' > "$W/crlf.conf"
    sh buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/wifi-conf "$W/crlf.conf" "$W/run.conf"
    out=$($L $T/usr/sbin/wpa_supplicant -i dsos-none -c "$W/run.conf" -D nl80211 2>&1) || true
    ! printf '%s\n' "$out" | grep -q 'Failed to read or parse configuration' || fail "$O wpa_supplicant rejects a runtime config built from a CRLF card file: $out"
done
echo "PASS wpa"
