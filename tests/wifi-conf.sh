#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/wifi-conf
[ -f "$S" ] || fail "$S not found"
[ -x "$S" ] || fail "$S not executable"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf 'network={\n\tssid="home"\n\tpsk="secret12"\n}\n' > "$T/card.conf"
cp "$T/card.conf" "$T/card.orig"
sh "$S" "$T/card.conf" "$T/out.conf"
[ -f "$T/out.conf" ] || fail "no runtime config written"
[ "$(head -1 "$T/out.conf")" = ctrl_interface=/var/run/wpa_supplicant ] || fail "runtime config does not start with the control interface"
[ "$(grep -c '^ctrl_interface=' "$T/out.conf")" = 1 ] || fail "more than one ctrl_interface"
tail -n +2 "$T/out.conf" | cmp -s - "$T/card.conf" || fail "card config not copied after the ctrl_interface line"
cmp -s "$T/card.conf" "$T/card.orig" || fail "card config was changed"
[ "$(ls -l "$T/out.conf" | cut -c1-10)" = -rw------- ] || fail "runtime config holding the passphrase is readable by others"
printf 'ctrl_interface=DIR=/run/other GROUP=0\nupdate_config=1\nnetwork={\n\tssid="home"\n}\n' > "$T/card.conf"
sh "$S" "$T/card.conf" "$T/out.conf"
cmp -s "$T/out.conf" "$T/card.conf" || fail "a card config with its own ctrl_interface was not kept as is"
printf '  ctrl_interface=/var/run/wpa_supplicant\nnetwork={\n}\n' > "$T/card.conf"
sh "$S" "$T/card.conf" "$T/out.conf"
[ "$(grep -c 'ctrl_interface=' "$T/out.conf")" = 1 ] || fail "indented ctrl_interface in the card config not seen"
printf 'network={\n}' > "$T/card.conf"
sh "$S" "$T/card.conf" "$T/out.conf"
[ "$(head -1 "$T/out.conf")" = ctrl_interface=/var/run/wpa_supplicant ] || fail "card config without a trailing newline broke the runtime config"
echo keep > "$T/out.conf"
if sh "$S" "$T/missing.conf" "$T/out.conf" 2>/dev/null; then fail "a missing card config was accepted"; fi
[ "$(cat "$T/out.conf")" = keep ] || fail "a missing card config replaced the runtime config"
[ -z "$(ls "$T" | grep -v '^card\.\(conf\|orig\)$\|^out\.conf$')" ] || fail "temp file left behind: $(ls "$T")"
printf 'ctrl_interface=/var/run/wpa_supplicant\r\nnetwork={\r\n\tssid="home"\r\n}\r\n' > "$T/card.conf"
sh "$S" "$T/card.conf" "$T/out.conf"
cmp -s "$T/out.conf" "$T/card.conf" || fail "a CRLF card config with its own ctrl_interface was not kept as is"
printf 'network={\r\n\tssid="home"\r\n}\r\n' > "$T/card.conf"
sh "$S" "$T/card.conf" "$T/out.conf"
[ "$(head -1 "$T/out.conf")" = ctrl_interface=/var/run/wpa_supplicant ] || fail "CRLF card config got no clean ctrl_interface line"
tail -n +2 "$T/out.conf" | cmp -s - "$T/card.conf" || fail "CRLF card config not copied as is"
echo "PASS wifi-conf"
