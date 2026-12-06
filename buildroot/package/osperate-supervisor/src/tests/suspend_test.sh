#!/bin/sh
# The control socket: a stand-in DSperate asks for a suspend and gets
# "resumed" once the suspend command has run, then "battery-low" when it
# exits 3, then powers off.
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
s.send(b"bogus"); trace("bogus: " + s.recv(64).decode())
s.send(b"suspend"); trace("suspend: " + s.recv(64).decode())
s.send(b"suspend"); trace("suspend: " + s.recv(64).decode())
sys.exit(70)
FAKE
cat > "$dir/fake" <<FAKE
#!/bin/sh
exec python3 -I "$dir/fake.py"
FAKE
chmod +x "$dir/fake"
"$sup" --run-dir "$dir/run" --log "$dir/log" --suspend "echo slept >> $dir/trace; [ \$(grep -c slept $dir/trace) -lt 2 ] || exit 3" --poweroff "echo off >> $dir/trace" -- "$dir/fake" &
pid=$!
i=0
while ! grep -q '^off$' "$dir/trace" 2>/dev/null; do
  i=$((i + 1)); [ $i -lt 100 ] || { echo "timed out"; cat "$dir/trace" "$dir/log" 2>/dev/null; exit 1; }
  sleep 0.1
done
kill -TERM "$pid"; wait "$pid" || true
expected='bogus: unknown
slept
suspend: resumed
slept
suspend: battery-low
off'
[ "$(cat "$dir/trace")" = "$expected" ] || { echo "trace:"; cat "$dir/trace"; echo "log:"; cat "$dir/log"; exit 1; }
echo "suspend: ok"
