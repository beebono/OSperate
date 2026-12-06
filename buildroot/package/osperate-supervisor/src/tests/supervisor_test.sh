#!/bin/sh
# The supervisor against a stand-in DSperate: a relaunch through `next`, a
# failure recovered with the default command, then a power off.
set -eu
sup=$1
dir=$(mktemp -d)
trap 'kill "$pid" 2>/dev/null || true; rm -rf "$dir"' EXIT
cat > "$dir/fake" <<'FAKE'
#!/bin/sh
d=$(dirname "$0")
[ "${OSPERATE:-}" = 1 ] && [ -n "${OSPERATE_RUN:-}" ] || { echo "no contract" >> "$d/trace"; exit 9; }
[ ! -e "$OSPERATE_RUN/next" ] || { echo "stale next" >> "$d/trace"; exit 9; }
n=$(cat "$d/count" 2>/dev/null || echo 0); n=$((n + 1)); echo $n > "$d/count"
echo "run $n: $*" >> "$d/trace"
case $n in
  1) printf -- '--config\n/x y.ini\nBootMenuDSi.nds\n' > "$OSPERATE_RUN/next.tmp"; mv "$OSPERATE_RUN/next.tmp" "$OSPERATE_RUN/next"; exit 72 ;;
  2) exit 1 ;;
  3) exit 70 ;;
esac
FAKE
chmod +x "$dir/fake"
"$sup" --run-dir "$dir/run" --log "$dir/log" --poweroff "echo off >> $dir/trace" -- "$dir/fake" --default &
pid=$!
i=0
while ! grep -q '^off$' "$dir/trace" 2>/dev/null; do
  i=$((i + 1)); [ $i -lt 100 ] || { echo "timed out"; cat "$dir/trace" "$dir/log" 2>/dev/null; exit 1; }
  sleep 0.1
done
kill -TERM "$pid"; wait "$pid" || true
expected='run 1: --default
run 2: --config /x y.ini BootMenuDSi.nds
run 3: --default
off'
if [ "$(cat "$dir/trace")" != "$expected" ]; then
  echo "trace:"; cat "$dir/trace"; echo "log:"; cat "$dir/log"; exit 1
fi
grep -q 'stopped (exit 1); back to the menu' "$dir/log" || { echo "no failure line in the log"; cat "$dir/log"; exit 1; }
echo "supervisor: ok"
