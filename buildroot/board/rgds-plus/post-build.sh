#!/bin/sh
set -e
T=$1
V=$(cat "$BR2_EXTERNAL_DSOS_PATH/../VERSION")
rm -f "$T"/etc/init.d/S[0-9]*
# rcS loads the modules dsOS wants, when it wants them; udev only describes devices.
rm -f "$T"/lib/udev/rules.d/80-drivers.rules
# The hardware database is not built (SDL needs only the input types udev works out);
# its sources would still be installed.
rm -rf "$T"/etc/udev/hwdb.d
mkdir -p "$T/mnt/sdcard" "$T/mnt/sdcard2" "$T/run" "$T/root"
chmod 700 "$T/root"
printf 'BASEOS_TARGET=rgdsplus\nBASEOS_MODEL="Anbernic RG DS+"\nBASEOS_VERSION=%s\nBASEOS_PLATFORM=rk3568\nBASEOS_PANEL_ROTATION_CCW=0\n' \
    "$V" > "$T/etc/baseos-release"
sed -i "s/@VERSION@/$V/" "$T/etc/ewdbd.conf"
rm -rf "$T/root/.ssh"
ln -s /run/dsos/ssh "$T/root/.ssh"
find "$T/lib/firmware/rtw88" -type f ! -name rtw8821c_fw.bin -delete
ln -sf /run/dsos/machine-id "$T/etc/machine-id"
rm -rf "$T/var/lib/bluetooth"
ln -sfn /run/dsos/bluetooth "$T/var/lib/bluetooth"
mkdir -p "$T/usr/share/dsos"
ln -sfn /run/dsos/asound.conf "$T/etc/asound.conf"
/usr/bin/python3 "$BR2_EXTERNAL_DSOS_PATH/../tools/mklogo.py" "$BR2_EXTERNAL_DSOS_PATH/board/rgds-plus/logo/slot-cart.svg" \
    "$T/usr/share/dsos/bootlogo.dsl" --timing 0:0,0.6:0.5,0.95:0.7,2.35:1.1,2.5:1.15,3.2:1.85,3.55:2.1,3.95:2.5,4.1:2.65 --fps 60 --width 760
rm -rf "$T/usr/share/man" "$T/usr/share/doc" "$T/usr/share/info"
