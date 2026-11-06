#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
S=buildroot/board/rgds-plus/rootfs/usr/libexec/dsos/bootstage
[ -f "$S" ] || fail "$S not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
record() {
    mkdir -p "$T/bs/$1"
    printf '%s\000' "$2" > "$T/bs/$1/name"
    printf "$4" > "$T/bs/$1/$3"
}
record 0 reset mark '\000\000\000\000'
record 1 board_init_f mark '\000\002\123\024'
record 2 start_kernel mark '\000\055\111\214'
got=$(sh "$S" "$T/bs")
want=$(printf '0 reset\n152340 board_init_f\n2967948 start_kernel')
[ "$got" = "$want" ] || fail "marks: got [$got] want [$want]"
record 3 mmc_read accum '\000\000\003\350'
got=$(sh "$S" "$T/bs" | grep accum)
[ "$got" = "accum 1000 mmc_read" ] || fail "accum: got [$got]"
got=$(sh "$S" "$T/missing"; echo "exit $?")
[ "$got" = "exit 0" ] || fail "missing dir: got [$got]"
echo "PASS bootstage"
