#!/bin/sh
set -e
R=$BR2_EXTERNAL_DSOS_PATH/..
H=$BR2_EXTERNAL_DSOS_PATH/board/rgds-plus
sh "$R/tools/check-licenses.sh" "$TARGET_DIR" "$R/LICENSES.md"
cd "$BINARIES_DIR"
gzip -9 -n -c Image > Image.gz
cp "$H/extlinux.conf" "$H/README.txt" .
sh "$R/tools/mkfalcon.sh" "$BUILD_DIR/uboot-custom" Image.gz rk3568-anbernic-rg-ds-plus.dtb \
    "$(sed -n 's/^  APPEND //p' extlinux.conf | head -1)" falcon.itb
rm -rf "$BUILD_DIR/genimage.tmp"
genimage --rootpath "$TARGET_DIR" --tmppath "$BUILD_DIR/genimage.tmp" --inputpath "$BINARIES_DIR" \
    --outputpath "$BINARIES_DIR" --config "$H/genimage.cfg"
sh "$R/tools/check-image.sh" dsos-rgds-plus.img
gzip -kf9 dsos-rgds-plus.img
