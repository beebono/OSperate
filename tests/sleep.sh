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
    mkdir -p "$T/sys/class/power_supply/charger" "$T/sys/class/leds/amber:charging"
    echo 0 > "$T/sys/class/power_supply/charger/online"
    echo 'none [battery-charging] timer' > "$T/sys/class/leds/amber:charging/trigger"
    echo 1 > "$T/sys/class/leds/amber:charging/max_brightness"
    echo 0 > "$T/sys/class/leds/amber:charging/brightness"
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
# A suspend that the charger going in ends, the lid as it was; then (DSOS_TEST_ALARM_THEN) one the alarm ends
# with the battery full; the next one ends with the lid open.
cat > "$T/suspend-plug" <<'EOF'
#!/bin/sh
L="$DSOS_TEST/sys/class/leds/amber:charging"
echo "led $(cat "$L/brightness") $(cat "$L/trigger")" >> "$DSOS_TEST/calls"
echo "suspend $1 alarm $(cat "$DSOS_TEST/sys/class/rtc/rtc0/wakealarm")" >> "$DSOS_TEST/calls"
n=$(grep -c '^suspend' "$DSOS_TEST/calls")
if [ "$n" = 1 ]; then
    echo 1 > "$DSOS_TEST/sys/class/power_supply/charger/online"
    echo Charging > "$DSOS_TEST/sys/class/power_supply/battery/status"
elif [ -n "$DSOS_TEST_ALARM_THEN" ] && [ "$n" = 2 ]; then
    : > "$DSOS_TEST/sys/class/rtc/rtc0/wakealarm"
    echo Full > "$DSOS_TEST/sys/class/power_supply/battery/status"
else
    sed -i.bak 's/ lo / hi /' "$DSOS_TEST/sys/kernel/debug/gpio"
    echo woken >> "$DSOS_TEST/calls"
fi
exit 0
EOF
cat > "$T/hook" <<'EOF'
#!/bin/sh
echo "hook $*" >> "$DSOS_TEST/calls"
EOF
chmod +x "$T/suspend" "$T/suspend-plug" "$T/hook"

run_sleep() {
    DSOS_TEST="$T" DSOS_SYS="$T/sys" DSOS_CARD="$T/card" DSOS_RUN="$T/run" DSOS_SETTLE=0 \
        DSOS_SUSPEND="${SUSPEND:-$T/suspend}" DSOS_HOOK="$T/hook" sh "$S"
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

# The charger goes in under a shut lid: the LED lights and the handheld sleeps again, with a 5 minute alarm;
# once the alarm finds the battery full the LED goes out and the alarm is the long one. The trigger comes back.
world lo 80
SUSPEND="$T/suspend-plug" DSOS_TEST_ALARM_THEN=1 run_sleep || fail "a sleep the charger interrupts failed"
[ "$(grep -c '^suspend deep' "$T/calls")" = 3 ] || fail "the charger going in under a shut lid ended the sleep"
[ "$(grep '^suspend' "$T/calls" | sed -n 1p)" = "suspend deep alarm +14400" ] || fail "first alarm: $(grep '^suspend' "$T/calls" | sed -n 1p)"
[ "$(grep '^suspend' "$T/calls" | sed -n 2p)" = "suspend deep alarm +300" ] || fail "no 5 minute alarm while charging"
[ "$(grep '^suspend' "$T/calls" | sed -n 3p)" = "suspend deep alarm +14400" ] || fail "the 5 minute alarm stayed once full"
[ "$(grep '^led' "$T/calls" | sed -n 1p)" = "led 0 none" ] || fail "the LED was not taken from its trigger: $(grep '^led' "$T/calls" | sed -n 1p)"
[ "$(grep '^led' "$T/calls" | sed -n 2p)" = "led 1 none" ] || fail "the charge LED did not light before sleeping again"
[ "$(grep '^led' "$T/calls" | sed -n 3p)" = "led 0 none" ] || fail "the charge LED stayed lit with the battery full"
[ "$(cat "$T/sys/class/leds/amber:charging/trigger")" = battery-charging ] || fail "the LED's trigger was not given back"
[ "$(grep -c 'hook post' "$T/calls")" = 1 ] || fail "post hooks ran on a charger wake"

# A power-key sleep (lid open): the charger and the alarm go back to sleep, anything else wakes.
world hi 80
SUSPEND="$T/suspend-plug" DSOS_TEST_ALARM_THEN=1 run_sleep || fail "a power-key sleep the charger interrupts failed"
[ "$(grep -c '^suspend deep' "$T/calls")" = 3 ] || fail "a power-key sleep: $(grep -c '^suspend' "$T/calls") suspends, not 3"
world hi 80
run_sleep || fail "a plain power-key sleep failed"
[ "$(grep -c '^suspend deep' "$T/calls")" = 1 ] || fail "a power-key sleep did not end on a wake of the user's"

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
