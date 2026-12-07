#!/bin/sh
set -e
. tests/outputs
fail() { echo "FAIL: $*"; exit 1; }

T=$O/target
C=$T/etc/ewdbd.conf
grep -qx 'BR2_PACKAGE_EWDB=y' $O/.config || fail "ewdb package not selected"
! grep -q "^BR2_PACKAGE_DROPBEAR=y\|^BR2_PACKAGE_GESFTPSERVER=y\|^BR2_PACKAGE_OPENSSH=y" $O/.config || fail "an SSH or SFTP server is selected"
[ -z "$(find $T -name "dropbear*" -o -name "*sftp-server*" -o -name sshd)" ] || fail "an SSH or SFTP server is in the image"
! grep -q '^BR2_PACKAGE_ANDROID_TOOLS' $O/.config || fail "android-tools still selected"
f=$T/usr/bin/ewdbd
[ -f "$f" ] && [ ! -L "$f" ] && [ -x "$f" ] || fail "$f not installed"
! readelf -l "$f" | grep -q INTERP || fail "ewdbd has an interpreter"
! readelf -d "$f" 2>/dev/null | grep -q NEEDED || fail "ewdbd has shared library dependencies"
for t in getprop logcat bugreportz input screencap; do
    l=$T/usr/bin/ewdb-$t
    [ -L "$l" ] || fail "$l is not a link"
    [ "$(readlink "$l")" = ewdbd ] || fail "$l points to $(readlink "$l")"
done
[ "$(find $T/usr/bin -maxdepth 1 -name 'ewdb*' -type f | wc -l)" -eq 1 ] || fail "more than one ewdb binary"
[ ! -e $T/usr/bin/adbd ] || fail "adbd is still installed"
[ -f "$C" ] || fail "$C not found"
! grep -q '@VERSION@' "$C" || fail "version not filled in"
grep -qx "ro.build.version.release = $(cat VERSION)" "$C" || fail "version not in $C"
grep -qx 'ro.build.version.sdk = 0' "$C" || fail "sdk not in $C"
grep -qx 'drm = grep . /sys/class/drm/\*/status' "$C" || fail "[bugreport] lacks drm"
for t in logcat getprop input bugreportz; do
    grep -qx "$t = ewdbd $t" "$C" || fail "[commands] lacks $t = ewdbd $t"
done
grep -qx 'screencap = ewdbd screencap --screens top=DSI-2,bottom=DSI-1' "$C" || fail "[commands] lacks screencap = ewdbd screencap"
echo "PASS ewdb"
