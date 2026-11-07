#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
O=/output/rgds-plus
T=$O/target
C=$T/etc/ewdbd.conf
grep -qx 'BR2_PACKAGE_EWDB=y' $O/.config || fail "ewdb package not selected"
! grep -q '^BR2_PACKAGE_ANDROID_TOOLS' $O/.config || fail "android-tools still selected"
for b in ewdbd ewdb-getprop ewdb-logcat ewdb-bugreportz ewdb-input ewdb-screencap; do
    f=$T/usr/bin/$b
    [ -x "$f" ] || fail "$f not installed"
    ! readelf -l "$f" | grep -q INTERP || fail "$b has an interpreter"
    ! readelf -d "$f" 2>/dev/null | grep -q NEEDED || fail "$b has shared library dependencies"
done
[ ! -e $T/usr/bin/adbd ] || fail "adbd is still installed"
[ -f "$C" ] || fail "$C not found"
! grep -q '@VERSION@' "$C" || fail "version not filled in"
grep -qx "ro.build.version.release = $(cat VERSION)" "$C" || fail "version not in $C"
grep -qx 'ro.build.version.sdk = 0' "$C" || fail "sdk not in $C"
grep -qx 'drm = grep . /sys/class/drm/\*/status' "$C" || fail "[bugreport] lacks drm"
for m in 'logcat = ewdb-logcat' 'getprop = ewdb-getprop' 'input = ewdb-input' \
    'screencap = ewdb-screencap' 'bugreportz = ewdb-bugreportz'; do
    grep -q "^$m" "$C" || fail "[commands] lacks $m"
done
echo "PASS ewdb"
