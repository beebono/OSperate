#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
C=buildroot/package/dsos-tools/src/serial.c
[ -f "$C" ] || fail "$C not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
gcc -O2 -Wall -Werror -o "$T/s" "$C" || fail "serial.c does not build"
python3 -c 'import sys; sys.stdout.buffer.write(bytes.fromhex("524b356802" "00fe212802" "4d42463931350000" "0000000000" "0e1f0a" "172d0306"))' > "$T/otp"
got=$("$T/s" "$T/otp")
[ "$got" = 60f4bb517ca2779f ] || fail "serial from OTP is '$got', U-Boot gave 60f4bb517ca2779f"
printf 'short' > "$T/short"
"$T/s" "$T/short" >/dev/null 2>&1 && fail "short OTP accepted"
"$T/s" "$T/none" >/dev/null 2>&1 && fail "missing OTP accepted"
grep -q dsos-serial buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/adb || fail "adb does not use dsos-serial"
grep -q dsos-serial buildroot/package/dsos-tools/dsos-tools.mk || fail "dsos-serial not installed"
echo "PASS serial"
