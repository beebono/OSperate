#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/etc/init.d/rcS
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
line() { grep -n "$1" "$T/plan" | head -1 | cut -d: -f1; }
mkdir -p "$T/root/mnt/sdcard/dsOS"
DSOS_DRY=1 DSOS_ROOT="$T/root" sh "$S" > "$T/plan"
p=$(line dsos-panels)
[ -n "$p" ] || fail "no dsos-panels in plan"
[ -n "$(line 'mount.*PARTLABEL=DSOS')" ] || fail "card not mounted"
[ "$p" -lt "$(line 'mount.*PARTLABEL=DSOS')" ] || fail "panels after card mount"
[ -n "$(line 'libexec/dsos/grow')" ] || fail "card not grown"
[ "$(line 'libexec/dsos/grow')" -lt "$(line 'mount.*PARTLABEL=DSOS')" ] || fail "card grown after it was mounted"
! grep -q wpa_supplicant "$T/plan" || fail "wpa_supplicant without wifi.conf"
! grep -q dropbear "$T/plan" || fail "dropbear without authorized_keys"
grep -q 'bootlog finish' "$T/plan" || fail "no bootlog finish"
grep -q 'dsos-panels &$' "$T/plan" || fail "panels block the boot"
[ "$(line 'bootlog mark card')" -lt "$(line 'bootlog dmesg')" ] || fail "no early dmesg after the card mark"
grep -q 'bootlog panels' "$T/plan" || fail "no panels mark"
grep -q 'modprobe panfrost &$' "$T/plan" || fail "no panfrost"
[ "$(line 'dsos-panels &')" -lt "$(line 'modprobe panfrost')" ] || fail "panfrost before panels"
grep -q 'alsactl -f /etc/dsos/asound.state restore' "$T/plan" || fail "no default mixer restore"
! grep -q 'bluetooth up' "$T/plan" || fail "bluetooth started without bluetooth.on"
! grep -q 'launch_frontend.sh' "$T/plan" || fail "frontend launched without a frontend on the card"
touch "$T/root/mnt/sdcard/dsOS/wifi.conf" "$T/root/mnt/sdcard/dsOS/authorized_keys"
touch "$T/root/mnt/sdcard/dsOS/asound.state"
touch "$T/root/mnt/sdcard/dsOS/bluetooth.on"
mkdir -p "$T/root/mnt/sdcard/System"
touch "$T/root/mnt/sdcard/System/launch_frontend.sh"
DSOS_DRY=1 DSOS_ROOT="$T/root" sh "$S" > "$T/plan"
w=$(line wpa_supplicant)
d=$(line 'dropbear ')
[ -n "$w" ] || fail "no wpa_supplicant with wifi.conf"
[ -n "$d" ] || fail "no dropbear with authorized_keys"
grep -q 'udhcpc -b -i wlan0 -x hostname:dsos' "$T/plan" || fail "udhcpc sends no hostname"
grep -q 'bootlog mark wlan0' "$T/plan" || fail "no wlan0 mark"
grep -q 'bootlog net' "$T/plan" || fail "no network snapshot"
[ "$(line dsos-panels)" -lt "$w" ] || fail "wifi before panels"
[ "$(line dsos-panels)" -lt "$d" ] || fail "ssh before panels"
grep -q "alsactl -f $T/root/mnt/sdcard/dsOS/asound.state restore" "$T/plan" || fail "card mixer state not used"
! grep -q 'alsactl -f /etc/dsos/asound.state' "$T/plan" || fail "default mixer state used despite card state"
grep -q '/usr/libexec/dsos/bluetooth up &$' "$T/plan" || fail "bluetooth not started with bluetooth.on"
[ "$(line 'dsos-panels &')" -lt "$(line 'bluetooth up')" ] || fail "bluetooth before panels"
grep -q '/usr/libexec/dsos/frontend &$' "$T/plan" || fail "frontend not launched when the card has one"
[ "$(line 'dsos-panels &')" -lt "$(line 'libexec/dsos/frontend')" ] || fail "frontend launched before the panels"
echo "PASS rcs-dry"
