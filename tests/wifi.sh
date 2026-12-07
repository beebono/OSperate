#!/bin/sh
# dsos/wifi (the supervisor's --wifi command) against a stand-in wpa_cli.
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/wifi
[ -x "$S" ] || fail "$S not executable"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/card/dsOS" "$T/run"
TAB=$(printf '\t')
# The stand-in: `state` holds what `status` and `list_networks` say next.
cat > "$T/wpa_cli" <<FAKE
#!/bin/sh
shift 2
case \$1 in
ping) echo PONG ;;
scan) echo OK ;;
scan_results)
    printf 'bssid / frequency / signal level / flags / ssid\n'
    printf 'aa:aa\t2412\t-71\t[WPA2-PSK-CCMP][ESS]\tHome net\n'
    printf 'aa:ab\t5180\t-48\t[WPA2-PSK-CCMP][ESS]\tHome net\n'
    printf 'bb:bb\t2437\t-60\t[ESS]\tCaf\\\\xc3\\\\xa9\n'
    printf 'cc:cc\t2437\t-65\t[WPA2-EAP-CCMP][ESS]\tWork\n'
    printf 'dd:dd\t2462\t-80\t[WPA2-PSK-CCMP][ESS]\t\n'
    printf 'ee:ee\t2462\t-55\t[WPA3-SAE-CCMP][ESS]\tNew\n' ;;
reconfigure) cp "$T/run/wpa_supplicant.conf" "$T/seen.conf"; echo OK ;;
status) cat "$T/state.status" ;;
list_networks) cat "$T/state.networks" ;;
esac
FAKE
chmod +x "$T/wpa_cli"
run() { DSOS_CARD=$T/card DSOS_RUN=$T/run DSOS_WPA_CLI=$T/wpa_cli DSOS_WIFI_SCAN_S=0 DSOS_WIFI_JOIN_TRIES=2 sh "$S" "$@"; }

want="ok
-48${TAB}wpa${TAB}Home net
-55${TAB}sae${TAB}New
-60${TAB}open${TAB}Caf\\xc3\\xa9
-65${TAB}eap${TAB}Work"
[ "$(run scan)" = "$want" ] || fail "scan: $(run scan)"

printf 'wpa_state=COMPLETED\nssid=Home net\n' > "$T/state.status"
: > "$T/state.networks"
[ "$(run status)" = "connected${TAB}Home net${TAB}192.0.2.7" ] || fail "status: $(run status)"
printf 'wpa_state=SCANNING\n' > "$T/state.status"
[ "$(run status)" = off ] || fail "status while scanning"

# A join that works: the card's file is the network, the SSID as hex.
printf 'wpa_state=COMPLETED\nssid=Home net\n' > "$T/state.status"
out=$(printf 'Home net\nsay "hi" there\nwpa\n' | run join)
[ "$out" = "joined${TAB}192.0.2.7" ] || fail "join: $out"
grep -qx '    ssid=486f6d65206e6574' "$T/card/dsOS/wifi.conf" || fail "ssid not written as hex: $(cat "$T/card/dsOS/wifi.conf")"
grep -qxF '    psk="say "hi" there"' "$T/card/dsOS/wifi.conf" || fail "passphrase not written whole"
cmp -s "$T/seen.conf" "$T/run/wpa_supplicant.conf" || fail "wpa_supplicant did not read the new file"
[ "$(head -1 "$T/seen.conf")" = ctrl_interface=/var/run/wpa_supplicant ] || fail "runtime config lost its control interface"
[ "$(ls -l "$T/run/wpa_supplicant.conf" | cut -c1-10)" = -rw------- ] || fail "runtime config readable by others"
cp "$T/card/dsOS/wifi.conf" "$T/good.conf"

# Escaped bytes, an open network.
out=$(printf 'Caf\\xc3\\xa9\n\nopen\n' | run join)
[ "$out" = "joined${TAB}192.0.2.7" ] || fail "open join: $out"
grep -qx '    ssid=436166c3a9' "$T/card/dsOS/wifi.conf" || fail "escaped ssid: $(cat "$T/card/dsOS/wifi.conf")"
grep -qx '    key_mgmt=NONE' "$T/card/dsOS/wifi.conf" || fail "open network has no key_mgmt=NONE"
cp "$T/good.conf" "$T/card/dsOS/wifi.conf"

# A passphrase the access point turns down: the old file comes back.
printf 'wpa_state=SCANNING\n' > "$T/state.status"
printf '0\tOther\tany\t[TEMP-DISABLED]\n' > "$T/state.networks"
out=$(printf 'Other\nwrongwrong\nwpa\n' | run join)
[ "$out" = "failed${TAB}auth" ] || fail "wrong passphrase: $out"
cmp -s "$T/card/dsOS/wifi.conf" "$T/good.conf" || fail "a failed join left its network on the card"
grep -q 486f6d65206e6574 "$T/seen.conf" || fail "wpa_supplicant not put back on the old network"
: > "$T/state.networks"
out=$(printf 'Other\nrightright\nwpa\n' | run join)
[ "$out" = "failed${TAB}timeout" ] || fail "no answer: $out"
cmp -s "$T/card/dsOS/wifi.conf" "$T/good.conf" || fail "a timed-out join left its network on the card"

# A passphrase WPA cannot take never reaches the card; with no file before, none after.
out=$(printf 'Other\nshort\nwpa\n' | run join)
[ "$out" = "failed${TAB}passphrase" ] || fail "short passphrase: $out"
cmp -s "$T/card/dsOS/wifi.conf" "$T/good.conf" || fail "a refused passphrase changed the card"
rm "$T/card/dsOS/wifi.conf"
out=$(printf 'Other\nrightright\nwpa\n' | run join)
[ "$out" = "failed${TAB}timeout" ] || fail "no answer, no file: $out"
[ ! -e "$T/card/dsOS/wifi.conf" ] || fail "a failed first join left a file on the card"
[ -z "$(ls "$T/run" | grep -v '^wpa_supplicant\.conf$')" ] || fail "left in the run directory: $(ls "$T/run")"
echo "PASS wifi"
