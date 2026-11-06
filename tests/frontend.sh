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
grep -q "cd $T/card" "$T/plan" || fail "frontend not run from the card root"
echo "PASS frontend"
