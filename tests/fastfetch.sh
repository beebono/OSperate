#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
for O in /output/rgds-plus /output/rgds-plus-dev; do
    grep -qx 'BR2_PACKAGE_FASTFETCH=y' $O/.config || fail "$O lacks BR2_PACKAGE_FASTFETCH"
    T=$O/target
    f=$T/usr/bin/fastfetch
    [ -f "$f" ] && [ -x "$f" ] || fail "$f not installed"
    [ ! -e $T/usr/bin/flashfetch ] || fail "flashfetch installed in $O"
    L="$T/lib/ld-linux-aarch64.so.1 --library-path $T/lib:$T/usr/lib"
    $L "$f" --version | grep -q '^fastfetch 2\.70\.0 ' || fail "$f does not run"
    out=$($L "$f" --pipe -s OS:Kernel:CPU --logo none 2>&1) || fail "$f fails: $out"
    printf '%s\n' "$out" | grep -q '^CPU: ' || fail "$f prints no CPU: $out"
    C=$T/etc/xdg/fastfetch/config.jsonc
    [ -f "$C" ] || fail "$C not installed"
    [ -f $T/etc/xdg/fastfetch/logo.txt ] || fail "logo not installed in $O"
    grep -q '"source": "/etc/xdg/fastfetch/logo.txt"' "$C" || fail "$C does not use the dsOS logo"
    out=$($L "$f" -c "$C" --pipe --logo none 2>&1) || fail "$f rejects $C: $out"
    ! printf '%s\n' "$out" | grep -qi 'error' || fail "$C reports an error: $out"
    for k in kernel cpu memory; do
        printf '%s\n' "$out" | grep -q "^$k" || fail "$C prints no $k: $out"
    done
    grep -qx 'shell = /usr/libexec/dsos/shell' $T/etc/ewdbd.conf || fail "ewdbd in $O does not use the dsOS shell"
    [ -x $T/usr/libexec/dsos/shell ] || fail "dsOS shell not installed in $O"
    [ -f $T/etc/profile.d/fastfetch.sh ] || fail "fastfetch login hook not installed in $O"
done
R=buildroot/board/rgds-plus/rootfs
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
printf '#!/bin/sh\necho FASTFETCH\n' > "$W/fastfetch"
chmod +x "$W/fastfetch"
export PATH="$W:$PATH"
out=$(sh $R/usr/libexec/dsos/shell -c 'echo hi' </dev/null)
[ "$out" = hi ] || fail "shell -c printed: $out"
out=$(echo 'echo hi' | sh $R/usr/libexec/dsos/shell)
[ "$out" = hi ] || fail "shell without a tty printed: $out"
out=$(script -qec "sh $R/usr/libexec/dsos/shell -c 'echo hi'" /dev/null </dev/null | tr -d '\r')
[ "$out" = hi ] || fail "shell -c on a tty printed: $out"
out=$(printf 'exit\n' | script -qec "sh $R/usr/libexec/dsos/shell" /dev/null | tr -d '\r')
printf '%s\n' "$out" | grep -q FASTFETCH || fail "interactive shell on a tty skipped fastfetch: $out"
out=$(SSH_TTY= sh -c ". $R/etc/profile.d/fastfetch.sh")
[ -z "$out" ] || fail "login hook ran without SSH_TTY: $out"
out=$(SSH_TTY=/dev/pts/0 sh -c ". $R/etc/profile.d/fastfetch.sh")
[ "$out" = FASTFETCH ] || fail "login hook skipped fastfetch over SSH: $out"
echo "PASS fastfetch"
