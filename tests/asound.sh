#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
R=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/audio-route
[ -f "$R" ] || fail "$R not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
route() { DSOS_RUN="$T" sh "$R" "$1"; cat "$T/asound.conf"; }
for state in speaker hp; do
    route $state > "$T/$state"
    grep -q 'pcm.!default' "$T/$state" || fail "$state: no default pcm"
    grep -A3 'playback.pcm' "$T/$state" | grep -q 'rate 48000' || fail "$state: playback not pinned to 48 kHz"
    grep -A3 'capture.pcm' "$T/$state" | grep -q '"hw:rk817hp"' || fail "$state: capture is not the codec microphone"
done
grep -A3 'playback.pcm' "$T/speaker" | grep -q '"hw:aw88166"' || fail "speaker route does not play on the amps"
grep -A3 'playback.pcm' "$T/hp" | grep -q '"hw:rk817hp"' || fail "headphone route does not play on the codec"
grep -A2 'ctl.!default' "$T/hp" | grep -q 'card rk817hp' || fail "headphone route controls the wrong card"
[ ! -e "$T/asound.conf.new" ] || fail "route left its temporary file"
[ ! -f buildroot/board/rgds-plus/rootfs/etc/asound.conf ] || fail "a fixed /etc/asound.conf would ignore the jack"
grep -q 'ln -sfn /run/dsos/asound.conf "$T/etc/asound.conf"' buildroot/board/rgds-plus/post-build.sh || fail "/etc/asound.conf does not follow the route"
gcc -O2 -Wall -Werror -o "$T/jack" buildroot/package/dsos-tools/src/jack.c || fail "jack.c does not build"
grep -q dsos-jack buildroot/package/dsos-tools/dsos-tools.mk || fail "dsos-jack not installed"
echo "PASS asound"
