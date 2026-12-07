#!/bin/sh
# The wifi-* and card-* requests: the --wifi (or --card) command gets the verb as its argument and
# the request's body on its input, and what it prints is the reply. Without
# --wifi the requests are unknown. The passphrase stays out of the log.
set -eu
sup=$1
dir=$(mktemp -d)
trap 'kill "$pid" 2>/dev/null || true; rm -rf "$dir"' EXIT
cat > "$dir/fake.py" <<'FAKE'
import os, socket, sys
d = os.path.dirname(os.path.abspath(__file__))
def trace(s):
    with open(os.path.join(d, "trace"), "a") as f: f.write(s + "\n")
s = socket.socket(socket.AF_UNIX, socket.SOCK_SEQPACKET, fileno=int(os.environ["OSPERATE_CONTROL"]))
for req in (b"wifi-scan", b"wifi-join\nHome net\nhunter2 secret\nwpa", b"wifi-status", b"wifi-bogus", b"card-status", b"card-eject"):
    s.send(req); trace(req.split(b"\n")[0].decode() + ": " + s.recv(16384).decode().replace("\n", "|").replace("\t", ">"))
sys.exit(70)
FAKE
cat > "$dir/fake" <<FAKE
#!/bin/sh
exec python3 -I "$dir/fake.py"
FAKE
cat > "$dir/wifi" <<'FAKE'
#!/bin/sh
case $1 in
scan) printf 'ok\n-40\twpa\tHome net\n-70\topen\tCafe\n' ;;
join) IFS= read -r a; IFS= read -r b; IFS= read -r c; printf 'joined\t%s/%s/%s\n' "$a" "$b" "$c" ;;
status) ;;
esac
FAKE
printf '#!/bin/sh\ncase $1 in status) printf "mounted\\t/mnt/sdcard2\\n" ;; eject) echo ejected ;; esac\n' > "$dir/card"
chmod +x "$dir/fake" "$dir/wifi" "$dir/card"
run() {
  : > "$dir/trace"
  "$sup" --run-dir "$dir/run" --log "$dir/log" "$@" --poweroff "echo off >> $dir/trace" -- "$dir/fake" &
  pid=$!
  i=0
  while ! grep -q '^off$' "$dir/trace" 2>/dev/null; do
    i=$((i + 1)); [ $i -lt 100 ] || { echo "timed out"; cat "$dir/trace" "$dir/log" 2>/dev/null; exit 1; }
    sleep 0.1
  done
  kill -TERM "$pid"; wait "$pid" || true
}
run --wifi "$dir/wifi" --card "$dir/card"
expected='wifi-scan: ok|-40>wpa>Home net|-70>open>Cafe
wifi-join: joined>Home net/hunter2 secret/wpa
wifi-status: failed>internal
wifi-bogus: unknown
card-status: mounted>/mnt/sdcard2
card-eject: ejected
off'
[ "$(cat "$dir/trace")" = "$expected" ] || { echo "trace:"; cat "$dir/trace"; echo "log:"; cat "$dir/log"; exit 1; }
if grep -q hunter2 "$dir/log"; then echo "the passphrase is in the log"; exit 1; fi
grep -q 'Wi-Fi: joined' "$dir/log" || { echo "no join in the log"; cat "$dir/log"; exit 1; }
run
expected='wifi-scan: unknown
wifi-join: unknown
wifi-status: unknown
wifi-bogus: unknown
card-status: unknown
card-eject: unknown
off'
[ "$(cat "$dir/trace")" = "$expected" ] || { echo "trace (no --wifi):"; cat "$dir/trace"; exit 1; }
echo "wifi: ok"
