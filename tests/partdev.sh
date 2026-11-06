#!/bin/sh
set -e
fail() { echo "FAIL: $*"; exit 1; }
T=$(mktemp -d)
sed -n '/^partdev() {/,/^}/p' buildroot/board/rgds-plus/rootfs/etc/init.d/rcS > "$T/f"
printf '#!/bin/sh\n[ "$1 $2" = "-L DSOS" ] && echo /dev/mmcblk1p4\n' > "$T/blkid"
chmod +x "$T/blkid"
got=$(PATH="$T:$PATH" sh -c ". $T/f; partdev DSOS")
[ "$got" = /dev/mmcblk1p4 ] || fail "unnamed grown card not found by label, got '$got'"
echo "PASS partdev"
