#!/bin/sh
# The LEDs on plain GPIOs that hold through deep sleep, amber on the charger.
set -e
fail() { echo "FAIL: $*"; exit 1; }
O=${O:-$([ -d /output/rgds-plus ] && echo /output/rgds-plus || echo output/rgds-plus)}
P=buildroot/board/rgds-plus/dts-patches/0005-leds-on-gpio-through-sleep.patch
B=$O/images/rk3568-anbernic-rg-ds-plus.dtb
[ -f "$P" ] || fail "no patch at $P"
[ -f "$B" ] || fail "no DTB at $B"
T=$(mktemp); trap 'rm -f "$T"' EXIT
"$O/host/bin/dtc" -q -I dtb -O dts "$B" > "$T"
! grep -q 'compatible = "pwm-leds"' "$T" || fail "PWM LEDs still there: they go out in deep sleep"
node() { awk -v n="$1" '$0 ~ "^\t\t"n" \\{" {f=1} f {print} f && /^\t\t\};/ {exit}' "$T"; }
for n in led-0 led-1 led-2; do
    node $n | grep -q 'gpios = ' || fail "$n not a GPIO LED"
    node $n | grep -q 'retain-state-suspended' || fail "$n does not keep its state in sleep"
done
node led-1 | grep -q 'linux,default-trigger = "battery-charging"' || fail "amber LED lacks the battery-charging trigger"
echo "PASS leds"
