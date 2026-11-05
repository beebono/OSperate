#!/bin/sh
set -e
R=$BR2_EXTERNAL_DSOS_PATH/..
H=$BR2_EXTERNAL_DSOS_PATH/board/rgds-plus
sh "$R/tools/check-licenses.sh" "$TARGET_DIR" "$R/LICENSES.md"
cd "$BINARIES_DIR"
lz4 -9 -f -q Image Image.lz4
cp "$H/extlinux.conf" "$H/README.txt" .
rm -rf "$BUILD_DIR/genimage.tmp"
genimage --rootpath "$TARGET_DIR" --tmppath "$BUILD_DIR/genimage.tmp" --inputpath "$BINARIES_DIR" \
    --outputpath "$BINARIES_DIR" --config "$H/genimage.cfg"
sh "$R/tools/check-image.sh" dsos-rgds-plus.img
gzip -kf9 dsos-rgds-plus.img
