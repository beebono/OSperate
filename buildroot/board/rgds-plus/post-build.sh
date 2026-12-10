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
find "$T/lib/firmware/rtw88" -type f ! -name rtw8821c_fw.bin -delete
ln -sf /run/dsos/machine-id "$T/etc/machine-id"
rm -rf "$T/var/lib/bluetooth"
ln -sfn /run/dsos/bluetooth "$T/var/lib/bluetooth"
mkdir -p "$T/usr/share/dsos"
ln -sfn /run/dsos/asound.conf "$T/etc/asound.conf"
# No boot logo (dsOS's is for the slot CFW): dsos-panels lights the panels black and
# DSperate shows as soon as it is ready. Drop one a previous build left in the target.
rm -f "$T/usr/share/dsos/bootlogo.dsl"
# OSperate Lite (BR2_PACKAGE_DSPERATE_LITE): the marker osperate-start reads. Removed again when the same
# output directory goes back to the full build.
if grep -q '^BR2_PACKAGE_DSPERATE_LITE=y' "$BR2_CONFIG"; then mkdir -p "$T/etc/osperate"; : > "$T/etc/osperate/lite"
else rm -rf "$T/etc/osperate"; fi
rm -rf "$T/usr/share/man" "$T/usr/share/doc" "$T/usr/share/info"
