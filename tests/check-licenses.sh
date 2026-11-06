#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=tools/check-licenses.sh
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/target/lib/firmware/rtw88"
: > "$T/target/lib/firmware/a.bin"
: > "$T/target/lib/firmware/rtw88/b.bin"
printf '| `lib/firmware/a.bin` | x |\n' > "$T/LICENSES.md"
if out=$(sh "$S" "$T/target" "$T/LICENSES.md" 2>&1); then fail "passed with an unlisted file"; fi
echo "$out" | grep -qx 'unlisted firmware: lib/firmware/rtw88/b.bin' || fail "message: $out"
echo "$out" | grep -q 'a.bin' && fail "listed file reported: $out"
printf '| `lib/firmware/rtw88/b.bin` | x |\n' >> "$T/LICENSES.md"
sh "$S" "$T/target" "$T/LICENSES.md" >/dev/null || fail "failed with every file listed"
rm -rf "$T/target/lib/firmware"
sh "$S" "$T/target" "$T/LICENSES.md" >/dev/null || fail "failed with no firmware dir"
echo "PASS check-licenses"
