#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
F=buildroot/board/rgds-plus/rootfs/etc/asound.conf
[ -f "$F" ] || fail "$F not found"
grep -q 'pcm.!default' "$F" || fail "no default pcm"
grep -q 'playback.pcm' "$F" || fail "no playback route"
grep -A3 'playback.pcm' "$F" | grep -q '"hw:aw88166"' || fail "default playback is not the speaker amps"
grep -A3 'playback.pcm' "$F" | grep -q 'rate 48000' || fail "speaker playback not pinned to 48 kHz"
grep -A3 'capture.pcm' "$F" | grep -q '"hw:rk817hp"' || fail "default capture is not the codec microphone"
echo "PASS asound"
