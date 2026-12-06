#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/tools"
cp tools/import-board.sh "$T/tools/" 2>/dev/null || fail "tools/import-board.sh: not found"
sh "$T/tools/import-board.sh" >/dev/null || fail "import exited nonzero"
B="$T/buildroot/board/rgds-plus"
[ -f "$B/imported.sha256" ] || fail "no imported.sha256"
(cd "$B" && sha256sum -c --quiet imported.sha256) || fail "hashes do not match"
n=$(ls "$B/imported/linux-patches" | wc -l)
[ "$n" -eq 22 ] || fail "expected 22 kernel patches, got $n"
for f in dts/rk3568-anbernic-rg-ds-plus.dts dts/rk3568-anbernic-rg-ds.dtsi kernel/panel-generic-dsi.c \
    linux-rocknix.config uboot-patches/001-fix-defconfig.patch \
    uboot-patches/002-boot-order.patch rkbin/rk3568_bl31_v1.45.elf rkbin/LICENSE; do
    [ -f "$B/imported/$f" ] || fail "missing $f"
done
[ ! -e "$B/imported/dts/rk3568-anbernic-rg-ds.dts" ] || fail "RG DS tree imported"
before=$(cd "$B" && find . -type f | sort | xargs sha256sum)
sh "$T/tools/import-board.sh" >/dev/null || fail "second import exited nonzero"
after=$(cd "$B" && find . -type f | sort | xargs sha256sum)
[ "$before" = "$after" ] || fail "second import changed files"
echo "PASS import-board"
