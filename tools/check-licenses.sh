#!/bin/sh
T=$1
L=$2
[ -d "$T/lib/firmware" ] || exit 0
bad=0
for f in $(cd "$T" && find lib/firmware \( -type f -o -type l \) | LC_ALL=C sort); do
    if ! grep -qF "\`$f\`" "$L"; then
        echo "unlisted firmware: $f"
        bad=1
    fi
done
exit $bad
