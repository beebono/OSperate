#!/bin/sh
SERIAL=${DSOS_SERIAL:-60f4bb517ca2779f}

listing() {
    if [ -n "$DSOS_HW_FIXTURE" ]; then
        tr -d '\r' < "$DSOS_HW_FIXTURE"
        return
    fi
    adb -s "$SERIAL" shell '
        for f in /sys/class/input/*/name; do echo "input $(cat $f)"; done
        for c in /proc/asound/card[0-9]*/id; do echo "sound $(cat $c)"; done
        for c in /sys/class/drm/card0-*; do echo "connector ${c##*card0-} $(cat $c/status)"; done
        for d in /dev/dri/*; do echo "dri ${d##*/}"; done
        for n in /sys/class/net/*; do echo "net ${n##*/}"; done
        for b in /sys/class/bluetooth/*; do [ -e "$b" ] && echo "bluetooth ${b##*/}"; done
        [ -f /mnt/sdcard/dsOS/bluetooth.on ] && echo "flag bluetooth.on"
        [ -f /mnt/sdcard/dsOS/wifi.conf ] && echo "flag wifi.conf"
        for b in /sys/class/backlight/*; do echo "backlight ${b##*/}"; done
        for l in /sys/class/leds/*; do echo "led ${l##*/}"; done
        for p in /sys/class/power_supply/*; do echo "power ${p##*/}"; done
    ' | tr -d '\r'
}

L=$(listing)
need() {
    printf '%s\n' "$L" | grep -qxF "$1" || { echo "missing: $1"; bad=1; }
}

bad=0
for i in "rk805 pwrkey" "Goodix Capacitive TouchScreen" "adc-keys-back" "rk817_hp Headphones" \
    "gpio-keys-hall" "gpio-keys-volume" "retrogame_joypad"; do
    need "input $i"
done
need "sound rk817hp"
need "sound aw88166"
need "connector DSI-1 connected"
need "connector DSI-2 connected"
need "dri card0"
need "dri renderD128"
need "backlight backlight0"
need "backlight backlight1"
need "led amber:charging"
need "led green:power"
need "led red:status"
need "power battery"
need "power charger"
printf '%s\n' "$L" | grep -qx "flag bluetooth.on" && need "bluetooth hci0"
printf '%s\n' "$L" | grep -qx "flag wifi.conf" && need "net wlan0"
[ $bad -eq 0 ] && echo "hwcheck: ok"
exit $bad
