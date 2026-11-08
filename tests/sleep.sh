#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/sleep
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

world() {
    rm -rf "$T/sys" "$T/card" "$T/run" "$T/calls"
    mkdir -p "$T/sys/kernel/debug" "$T/sys/class/power_supply/battery" "$T/sys/class/rtc/rtc0" \
        "$T/sys/module/rtw88_8821cs" "$T/sys/power" "$T/card/dsOS/logs" "$T/run"
    printf ' gpio-19  (                    |LID                 ) in  %s IRQ ACTIVE LOW\n' "$1" > "$T/sys/kernel/debug/gpio"
    echo "$2" > "$T/sys/class/power_supply/battery/capacity"
    echo Discharging > "$T/sys/class/power_supply/battery/status"
    : > "$T/sys/class/rtc/rtc0/wakealarm"
    : > "$T/calls"
}

cat > "$T/suspend" <<'EOF'
#!/bin/sh
echo "suspend $1" >> "$DSOS_TEST/calls"
n=$(grep -c '^suspend' "$DSOS_TEST/calls")
[ -n "$DSOS_TEST_FAIL_DEEP" ] && [ "$1" = deep ] && exit 1
if [ "$n" -ge "${DSOS_TEST_OPEN_AFTER:-1}" ]; then
    sed -i.bak 's/ lo / hi /' "$DSOS_TEST/sys/kernel/debug/gpio"
fi
exit 0
EOF
cat > "$T/hook" <<'EOF'
#!/bin/sh
echo "hook $*" >> "$DSOS_TEST/calls"
EOF
chmod +x "$T/suspend" "$T/hook"

run_sleep() {
    DSOS_TEST="$T" DSOS_SYS="$T/sys" DSOS_CARD="$T/card" DSOS_RUN="$T/run" \
        DSOS_SUSPEND="$T/suspend" DSOS_HOOK="$T/hook" sh "$S"
}
line() { grep -n "$1" "$T/calls" | head -1 | cut -d: -f1; }

world lo 80
run_sleep || fail "a plain lid sleep failed"
[ "$(grep -c '^suspend deep' "$T/calls")" = 1 ] || fail "lid opened after one sleep but slept $(grep -c '^suspend' "$T/calls") times"
[ -n "$(line 'hook pre')" ] || fail "pre hooks did not run"
[ "$(line 'hook pre')" -lt "$(line 'suspend deep')" ] || fail "pre hooks ran after the suspend"
[ "$(line 'suspend deep')" -lt "$(line 'hook post')" ] || fail "post hooks did not run after the wake"
[ -n "$(cat "$T/sys/class/rtc/rtc0/wakealarm")" ] || fail "no battery check alarm set"
grep -q 'deep' "$T/card/dsOS/logs/sleep.log" || fail "the sleep was not logged"

world lo 80
DSOS_TEST_OPEN_AFTER=3 run_sleep || fail "a sleep with the lid shut through two wakes failed"
[ "$(grep -c '^suspend deep' "$T/calls")" = 3 ] || fail "woken with the lid shut, it did not go back to sleep"
[ "$(grep -c 'hook post' "$T/calls")" = 1 ] || fail "post hooks ran on a wake with the lid still shut"

world lo 4
DSOS_TEST_OPEN_AFTER=5 run_sleep && fail "low battery with the lid shut did not report itself" || rc=$?
[ "$rc" = 3 ] || fail "low battery exit was $rc, not 3"
[ "$(grep -c '^suspend' "$T/calls")" = 1 ] || fail "low battery went back to sleep"

world lo 80
DSOS_TEST_FAIL_DEEP=1 run_sleep || fail "a failed deep sleep did not fall back"
grep -q '^suspend s2idle' "$T/calls" || fail "no s2idle after deep failed"

H=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/sleep-hooks
[ -f "$H" ] || fail "$H not found"
world lo 80
DSOS_DRY=1 DSOS_SYS="$T/sys" DSOS_RUN="$T/run" sh "$H" pre > "$T/pre"
grep -q 'modprobe -r rtw88_8821cs' "$T/pre" || fail "Wi-Fi driver not unloaded before sleep"
grep -q 'killall udhcpc wpa_supplicant' "$T/pre" || fail "Wi-Fi not stopped before its driver is unloaded"
[ "$(grep -n killall "$T/pre" | cut -d: -f1)" -lt "$(grep -n 'modprobe -r' "$T/pre" | cut -d: -f1)" ] || fail "driver unloaded while Wi-Fi still runs"
touch "$T/run/wifi-unloaded" "$T/run/wifi-was-up" "$T/card/dsOS/wifi.conf"
DSOS_DRY=1 DSOS_SYS="$T/sys" DSOS_RUN="$T/run" DSOS_CARD="$T/card" sh "$H" post > "$T/post"
grep -q '^modprobe rtw88_8821cs' "$T/post" || fail "Wi-Fi driver not loaded again after sleep"
grep -qx "/usr/libexec/dsos/wifi-conf $T/card/dsOS/wifi.conf $T/run/wpa_supplicant.conf" "$T/post" || fail "runtime supplicant config not rebuilt after sleep"
grep -qx "wpa_supplicant -B -i wlan0 -c $T/run/wpa_supplicant.conf" "$T/post" || fail "Wi-Fi not rejoined from the runtime config after sleep"
grep -qx 'udhcpc -b -i wlan0 -p /run/udhcpc.wlan0.pid -x hostname:dsos' "$T/post" || fail "udhcpc after sleep keeps no pidfile for the frontend"
[ "$(grep -n wifi-conf "$T/post" | cut -d: -f1)" -lt "$(grep -n "^wpa_supplicant " "$T/post" | cut -d: -f1)" ] || fail "runtime config built after wpa_supplicant starts"
touch "$T/run/wifi-unloaded" "$T/run/wifi-was-up"
DSOS_DRY=1 DSOS_DRY_FAIL=wpa_supplicant DSOS_SYS="$T/sys" DSOS_RUN="$T/run" DSOS_CARD="$T/card" sh "$H" post > "$T/post3"
grep -q '^wpa_supplicant ' "$T/post3" || fail "wpa_supplicant not tried after sleep"
! grep -q 'udhcpc' "$T/post3" || fail "udhcpc started after sleep though wpa_supplicant failed"
touch "$T/run/wifi-unloaded" "$T/run/wifi-was-up" "$T/slotwifi.on"
DSOS_DRY=1 DSOS_SLOTWIFI="$T/slotwifi.on" DSOS_SYS="$T/sys" DSOS_RUN="$T/run" DSOS_CARD="$T/card" sh "$H" post > "$T/post3"
grep -q '^modprobe rtw88_8821cs' "$T/post3" || fail "Wi-Fi driver not loaded after sleep when Slot has claimed Wi-Fi"
! grep -q 'wpa_supplicant\|udhcpc' "$T/post3" || fail "dsOS started its own Wi-Fi after sleep though Slot has claimed it"
rm -f "$T/slotwifi.on"
rm -f "$T/card/dsOS/wifi.conf"
touch "$T/run/wifi-unloaded" "$T/run/wifi-was-up"
DSOS_DRY=1 DSOS_SYS="$T/sys" DSOS_RUN="$T/run" DSOS_CARD="$T/card" sh "$H" post > "$T/post2"
grep -q '^modprobe rtw88_8821cs' "$T/post2" || fail "Wi-Fi driver not loaded again after sleep without a card config"
! grep -q 'wpa_supplicant\|udhcpc' "$T/post2" || fail "dsOS Wi-Fi started after sleep without a card config"
rm -rf "$T/sys/module/rtw88_8821cs"
DSOS_DRY=1 DSOS_SYS="$T/sys" DSOS_RUN="$T/run" sh "$H" pre > "$T/pre2"
! grep -q modprobe "$T/pre2" || fail "touched Wi-Fi that was never loaded"
world lo 80
rm -rf "$T/sys/module/rtw88_8821cs"
mkdir -p "$T/sys/kernel/config/usb_gadget/dsos"
echo fcc00000.usb > "$T/sys/kernel/config/usb_gadget/dsos/UDC"
DSOS_SYS="$T/sys" DSOS_RUN="$T/run" DSOS_CARD="$T/card" sh "$H" pre > /dev/null 2>&1 || true
[ -z "$(cat "$T/sys/kernel/config/usb_gadget/dsos/UDC")" ] || fail "the USB gadget stays bound, so the controller can refuse deep sleep"
DSOS_SYS="$T/sys" DSOS_RUN="$T/run" DSOS_CARD="$T/card" sh "$H" post > /dev/null 2>&1 || true
[ "$(cat "$T/sys/kernel/config/usb_gadget/dsos/UDC")" = fcc00000.usb ] || fail "the USB gadget is not bound again after sleep"
grep -q 'libexec/dsos/sleep' buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/frontend || fail "the frontend is not told where to ask for sleep"
echo "PASS sleep"
