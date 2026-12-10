#!/bin/sh
# osperate-start: the card's folders and first settings, the environment DSperate
# gets, and stepping aside for a card's own frontend.
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/sbin/osperate-start
[ -x "$S" ] || fail "$S not executable"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/card" "$T/run"; touch "$T/run/logo-done"
# The card is not a mount point here, so the mount wait runs out (10 s); keep it short.
sed 's/-lt 100/-lt 1/' "$S" > "$T/start"
out=$(DSOS_DRY=1 DSOS_CARD="$T/card" DSOS_RUN="$T/run" sh "$T/start")
for d in BIOS Roms Saves States dsOS/dsperate; do [ -d "$T/card/$d" ] || fail "no $d/"; done
I=$T/card/dsOS/dsperate/dsperate.ini
grep -qx "games = $T/card/Roms" "$I" || fail "games path: $(cat "$I")"
grep -qx "saves = $T/card/Saves" "$I" || fail "saves path"
grep -qx "states = $T/card/States" "$I" || fail "states path"
grep -qx "bios9 = $T/card/BIOS/bios9.bin" "$I" || fail "bios9 path"
grep -qx "console = ds" "$I" || fail "loader.console not set: the POWER CYCLE and SWAP rows would be hidden"
echo "$out" | grep -q -- '--suspend /usr/libexec/dsos/sleep' || fail "suspend hook: $out"
echo "$out" | grep -q -- '--wifi /usr/libexec/dsos/wifi' || fail "wifi command: $out"
echo "$out" | grep -q -- '--card /usr/libexec/dsos/card' || fail "card command: $out"
grep -qx "games_extra = /mnt/sdcard2/Roms" "$I" || fail "second card's games folder: $(cat "$I")"
echo "$out" | grep -q -- "--log $T/card/dsOS/dsperate/dsperate.log" || fail "log path: $out"
echo "$out" | grep -q -- '-- /usr/bin/dsperate --fullscreen --dual-window' || fail "command: $out"
# The Lite profile's CPU cap: only for a Lite image or ui.profile = lite, and never without them.
mkdir -p "$T/cpu" "$T/etc"; echo 1992000 > "$T/cpu/scaling_max_freq"
lite() { DSOS_DRY=1 DSOS_CARD="$T/card" DSOS_RUN="$T/run" DSOS_CPUFREQ="$T/cpu" DSOS_ETC="$T/etc" sh "$T/start" > /dev/null; cat "$T/cpu/scaling_max_freq"; }
[ "$(lite)" = 1992000 ] || fail "the clock is capped outside the Lite profile"
cp "$I" "$T/ini"; printf '[video]\nprofile = lite\n\n[ui]\nprofile = lite\n' >> "$I"
[ "$(lite)" = 1800000 ] || fail "ui.profile = lite does not cap the clock"
cp "$T/ini" "$I"; echo 1992000 > "$T/cpu/scaling_max_freq"; printf '[video]\nprofile = lite\n' >> "$I"
[ "$(lite)" = 1992000 ] || fail "a profile key outside [ui] capped the clock"
cp "$T/ini" "$I"; touch "$T/etc/lite"
[ "$(lite)" = 1800000 ] || fail "a Lite image does not cap the clock"
rm "$T/etc/lite"
echo '[video]' > "$I"
DSOS_DRY=1 DSOS_CARD="$T/card" DSOS_RUN="$T/run" sh "$T/start" > /dev/null
grep -qx '\[video\]' "$I" || fail "a kept settings file was overwritten"
mkdir -p "$T/card/System"; touch "$T/card/System/launch_frontend.sh"
[ "$(DSOS_DRY=1 DSOS_CARD="$T/card" DSOS_RUN="$T/run" sh "$T/start")" = idle ] || fail "runs beside the card's frontend"
grep -q "udevadm settle" "$S" || fail "DSperate does not wait for udev"
! grep -q 'logo-done" ] &&' "$S" || fail "waits for the boot logo instead of loading DSperate alongside it"
grep -q '^export OSPERATE_DISPLAY_GATE="$RUN/logo-done:$RUN/panels-failed"$' "$S" || fail "DSperate not told to hold its picture until the logo has played"
grep -q '^::respawn:/usr/sbin/osperate-start$' buildroot/board/rgds-plus/rootfs/etc/inittab || fail "not in inittab"
echo "PASS osperate-start"
