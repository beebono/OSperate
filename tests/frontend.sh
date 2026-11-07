#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/frontend
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/card/System" "$T/run"
touch "$T/card/System/launch_frontend.sh"
touch "$T/run/logo-done"
DSOS_DRY=1 DSOS_CARD="$T/card" DSOS_RUN="$T/run" sh "$S" > "$T/plan"
line() { grep -n "$1" "$T/plan" | head -1 | cut -d: -f1; }
l=$(line 'launch_frontend.sh')
[ -n "$l" ] || fail "plan incomplete: $(cat "$T/plan")"
! grep -q 'dsos-panels' "$T/plan" || fail "the logo holder is stopped, which blanks the screens until the frontend draws"
grep -q 'logger -t frontend' "$T/plan" || fail "frontend output not sent to the logger"
grep -q "cd $T/card" "$T/plan" || fail "frontend not run from the card root"
printf 'echo "IS_DSOS=$IS_DSOS" > "%s/env"; echo "ALSA_CONFIG_PATH=$ALSA_CONFIG_PATH" >> "%s/env"\n' "$T" "$T" > "$T/card/System/launch_frontend.sh"
rm "$T/run/logo-done"
env -u IS_DSOS DSOS_CARD="$T/card" DSOS_RUN="$T/run" timeout 1 sh "$S" || fail "frontend waits for the boot logo instead of starting alongside it"
grep -qx 'IS_DSOS=1' "$T/env" || fail "frontend not told it runs on dsOS: $(cat "$T/env" 2>/dev/null)"
grep -qx 'ALSA_CONFIG_PATH=/usr/share/alsa/alsa.conf:/run/dsos/asound.conf' "$T/env" || fail "frontend does not reread the audio route: $(cat "$T/env")"
echo "PASS frontend"
