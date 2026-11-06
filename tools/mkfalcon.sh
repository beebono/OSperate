#!/bin/sh
set -e
UB=$1
KERNEL=$2
DTB=$3
ARGS=$4
OUT=$5
[ -n "$OUT" ] || { echo "usage: mkfalcon.sh <u-boot build dir> <Image.gz> <dtb> <bootargs> <out.itb>"; exit 2; }
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
cp "$KERNEL" "$W/Image.gz"
cp "$DTB" "$W/linux.dtb"
fdtget -l "$W/linux.dtb" / | grep -qx memory || fdtput -c "$W/linux.dtb" /memory
fdtput -t s "$W/linux.dtb" /memory device_type memory
fdtput -t x "$W/linux.dtb" /memory reg 0 0x200000 0 0x3fe00000
fdtget -l "$W/linux.dtb" / | grep -qx chosen || fdtput -c "$W/linux.dtb" /chosen
fdtput -t s "$W/linux.dtb" /chosen bootargs "$ARGS"
"$UB/tools/mkimage" -l "$UB/u-boot.itb" | awk '/^ Image [0-9]+ \(atf-[0-9]+\)/ { n = $3; gsub(/[()]/, "", n) } n && /Load Address:/ { print n, $3; n = "" }' > "$W/atf.txt"
[ -s "$W/atf.txt" ] || { echo "mkfalcon: no BL31 segments in $UB/u-boot.itb"; exit 1; }
"$UB/tools/mkimage" -l "$UB/u-boot.itb" | awk '/^ Image [0-9]+ \(/ { print $2, $3 }' | tr -d '()' > "$W/index.txt"
loadables='"kernel"'
atfnodes=
while read -r name load; do
    idx=$(awk -v n="$name" '$2 == n { print $1 }' "$W/index.txt")
    "$UB/tools/dumpimage" -T flat_dt -p "$idx" -o "$W/$name.bin" "$UB/u-boot.itb" >/dev/null
    atfnodes="$atfnodes
		$name {
			data = /incbin/(\"$name.bin\");
			type = \"firmware\";
			arch = \"arm64\";
			os = \"arm-trusted-firmware\";
			compression = \"none\";
			load = <$load>;
			entry = <$load>;
		};"
    [ "$name" = atf-1 ] || loadables="$loadables, \"$name\""
done < "$W/atf.txt"
cat > "$W/falcon.its" <<EOF
/dts-v1/;
/ {
	description = "dsOS falcon";
	#address-cells = <1>;
	images {
		kernel {
			data = /incbin/("Image.gz");
			type = "kernel";
			arch = "arm64";
			os = "linux";
			compression = "gzip";
			load = <0x02000000>;
			entry = <0x02000000>;
		};$atfnodes
		fdt-1 {
			data = /incbin/("linux.dtb");
			type = "flat_dt";
			arch = "arm64";
			compression = "none";
			load = <0x12000000>;
		};
	};
	configurations {
		default = "config-1";
		config-1 {
			description = "rk3568-anbernic-rg-ds-plus";
			firmware = "atf-1";
			loadables = $loadables;
			fdt = "fdt-1";
		};
	};
};
EOF
(cd "$W" && "$UB/tools/mkimage" -f falcon.its -E -B 0x200 falcon.itb >/dev/null)
cp "$W/falcon.itb" "$OUT"
