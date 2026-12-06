#!/bin/sh
set -e
. tests/outputs
fail() { echo "FAIL: $*"; exit 1; }
S=$PWD/tools/check-image.sh
[ -f "$S" ] || fail "tools/check-image.sh not found"
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/in" "$T/root" "$T/sq"
printf 'RKNS' > "$T/in/u-boot-rockchip.bin"
head -c 4096 /dev/zero >> "$T/in/u-boot-rockchip.bin"
echo kernel | gzip -9 -n > "$T/in/Image"
echo dtb > "$T/in/rk3568-anbernic-rg-ds-plus.dtb"
printf 'LABEL a\n  APPEND root=PARTLABEL=slot_a rootfstype=squashfs driver_async_probe=Goodix-TS,dwmmc_rockchip,rk817-charger\nLABEL b\n  APPEND root=PARTLABEL=slot_b rootfstype=squashfs driver_async_probe=Goodix-TS,dwmmc_rockchip,rk817-charger\n' > "$T/in/extlinux.conf"
echo x > "$T/sq/x"
echo readme > "$T/in/README.txt"
mksquashfs "$T/sq" "$T/in/rootfs.squashfs" -quiet -noappend >/dev/null
printf '\320\015\376\355' > "$T/in/falcon.itb"
head -c 4096 /dev/zero >> "$T/in/falcon.itb"
build() {
    cat > "$T/genimage.cfg" <<EOF
image boot.vfat {
	vfat {
		label = "BOOT"
		file a/Image { image = "Image" }
		file a/rk3568-anbernic-rg-ds-plus.dtb { image = "rk3568-anbernic-rg-ds-plus.dtb" }
		file b/Image { image = "Image" }
		file b/rk3568-anbernic-rg-ds-plus.dtb { image = "rk3568-anbernic-rg-ds-plus.dtb" }
		file extlinux/extlinux.conf { image = "extlinux.conf" }
	}
	size = 4M
}
image dsosvol.vfat {
	vfat {
		label = "DSOS"
		file dsOS/README.txt { image = "README.txt" }
	}
	size = 4M
}
image test.img {
	hdimage { partition-table-type = "gpt" }
	$1
	partition falcon { in-partition-table = false image = "falcon.itb" offset = 16M }
	partition boot { image = "boot.vfat" offset = 32M }
	partition slot_a { image = "rootfs.squashfs" size = 2M }
	partition slot_b { size = 2M }
	partition DSOS { image = "dsosvol.vfat" }
}
EOF
    rm -rf "$T/tmp" "$T/out"
    mkdir -p "$T/out"
    genimage --rootpath "$T/root" --tmppath "$T/tmp" --inputpath "$T/in" --outputpath "$T/out" \
        --config "$T/genimage.cfg" > "$T/genimage.log" 2>&1 || { tail -5 "$T/genimage.log"; fail "genimage failed"; }
}
build 'partition u-boot { in-partition-table = false image = "u-boot-rockchip.bin" offset = 32K }'
out=$(sh "$S" "$T/out/test.img" 2>&1) || fail "good image rejected: $out"
echo "$out" | grep -qx 'check-image: ok' || fail "no ok line: $out"
printf 'LABEL a\n  APPEND root=PARTLABEL=slot_a rootfstype=squashfs\nLABEL b\n  APPEND root=PARTLABEL=slot_b rootfstype=squashfs\n' > "$T/in/extlinux.conf"
build 'partition u-boot { in-partition-table = false image = "u-boot-rockchip.bin" offset = 32K }'
if out=$(sh "$S" "$T/out/test.img" 2>&1); then fail "labels without async probe accepted"; fi
echo "$out" | grep -q 'driver_async_probe' || fail "async message: $out"
build_one_label() {
    printf 'LABEL a\n  APPEND root=PARTLABEL=slot_a rootfstype=squashfs\n' > "$T/in/extlinux.conf"
    build 'partition u-boot { in-partition-table = false image = "u-boot-rockchip.bin" offset = 32K }'
}
build_one_label
if out=$(sh "$S" "$T/out/test.img" 2>&1); then fail "image with one boot label accepted"; fi
echo "$out" | grep -q 'slot_b' || fail "one-label message: $out"
printf 'LABEL a\n  APPEND root=PARTLABEL=slot_a rootfstype=squashfs\nLABEL b\n  APPEND root=PARTLABEL=slot_b rootfstype=squashfs\n' > "$T/in/extlinux.conf"
build ''
if out=$(sh "$S" "$T/out/test.img" 2>&1); then fail "image without loader accepted"; fi
echo "$out" | grep -q 'no loader at 32 KiB' || fail "message: $out"
echo kernel > "$T/in/Image"
build 'partition u-boot { in-partition-table = false image = "u-boot-rockchip.bin" offset = 32K }'
if out=$(sh "$S" "$T/out/test.img" 2>&1); then fail "uncompressed kernel accepted"; fi
echo "$out" | grep -q 'not gzip' || fail "gzip message: $out"
printf 'XXXX' > "$T/in/falcon.itb"
build 'partition u-boot { in-partition-table = false image = "u-boot-rockchip.bin" offset = 32K }'
if out=$(sh "$S" "$T/out/test.img" 2>&1); then fail "image without a falcon FIT accepted"; fi
echo "$out" | grep -q 'no falcon FIT' || fail "falcon message: $out"
echo "PASS check-image"
