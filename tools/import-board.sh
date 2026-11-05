#!/bin/sh
set -e
COMMIT=21eda218225f22f25d36dcb16de8ccfa43a1704f
REPO=https://github.com/JorreFog/BananaLinux
SRC=buildroot/board/rgds
HERE=$(cd "$(dirname "$0")/.." && pwd)
B=$HERE/buildroot/board/rgds-plus
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
git -C "$W" init -q r
git -C "$W/r" remote add origin "$REPO"
git -C "$W/r" -c advice.detachedHead=false fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
git -C "$W/r" sparse-checkout set --no-cone "/$SRC/"
git -C "$W/r" -c advice.detachedHead=false checkout -q FETCH_HEAD
S=$W/r/$SRC
rm -rf "$B/imported"
mkdir -p "$B/imported/dts" "$B/imported/kernel" "$B/imported/rkbin"
cp "$S/dts/rk3568-anbernic-rg-ds-plus.dts" "$B/imported/dts/"
cp -R "$S/linux-patches" "$S/uboot-patches" "$B/imported/"
cp "$S/kernel/panel-generic-dsi.c" "$S/kernel/rocknix-joypad.h" "$S/kernel/rocknix-singleadc-joypad.c" "$B/imported/kernel/"
cp "$S/linux-rocknix.config" "$B/imported/"
cp "$S/rkbin/rk3568_bl31_v1.45.elf" "$S/rkbin/LICENSE" "$B/imported/rkbin/"
(cd "$B" && find imported -type f | LC_ALL=C sort | xargs sha256sum > imported.sha256)
echo "imported $(wc -l < "$B/imported.sha256" | tr -d ' ') files from $REPO at $COMMIT"
