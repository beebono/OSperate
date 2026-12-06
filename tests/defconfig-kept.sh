#!/bin/sh
set -e
. tests/outputs
fail() { echo "FAIL: $*"; exit 1; }
check() {
    D=$1
    C=$2
    [ -f "$C" ] || fail "no config at $C"
    bad=0
    grep -E '^BR2_|^# BR2_.* is not set' "$D" | awk '{ k = $0; sub(/^# /, "", k); sub(/[= ].*/, "", k); v[k] = $0; if (!(k in o)) { o[k] = n++; ks[o[k]] = k } } END { for (i = 0; i < n; i++) print v[ks[i]] }' | while IFS= read -r l; do
        grep -qxF "$l" "$C" || { echo "dropped: $l"; exit 1; }
    done || bad=1
    [ $bad -eq 0 ] || fail "$D has options the build dropped"
}
check buildroot/configs/dsos_rgds_plus_defconfig $O/.config
[ ! -d "$OD" ] || check $OD/dsos.defconfig $OD/.config
echo "PASS defconfig-kept"
