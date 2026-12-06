#!/bin/sh
# tools/update-card.sh on a made-up image and card: the image's regions land, the
# tables and DSOS do not change, a card of another layout is refused untouched.
set -e
fail() { echo "FAIL: $*"; exit 1; }
U=tools/update-card.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
layout() {
    sfdisk -q "$1" <<L
label: gpt
start=65536, size=131072, name=boot
start=196608, size=524288, name=slot_a
start=720896, size=524288, name=slot_b
start=1245184, size=$2, name=DSOS
L
}
fill() { head -c "$3" /dev/zero | tr '\0' "$4" | dd of="$1" bs=512 seek="$2" conv=notrunc status=none; }
sum() { dd if="$1" bs=512 skip="$2" count="$3" status=none | sha256sum; }

# The image: loader bytes, a boot partition, a 3 MiB squashfs in slot_a.
truncate -s $(( (1245184 + 524288) * 512 + 1048576 )) "$T/img"
layout "$T/img" 524288
fill "$T/img" 64 $((1024 * 1024)) L
fill "$T/img" 32768 $((7 * 1024 * 1024)) F
fill "$T/img" 65536 $((64 * 1024 * 1024)) B
fill "$T/img" 196608 $((3 * 1024 * 1024 - 100)) S
printf hsqs | dd of="$T/img" bs=1 seek=$((196608 * 512)) conv=notrunc status=none
printf '\034\377\057\000\000\000\000\000' | dd of="$T/img" bs=1 seek=$((196608 * 512 + 40)) conv=notrunc status=none  # 3145500 used

# The card: an older image, grown, with files, a stale boot flag, and slot_a bytes past the squashfs.
truncate -s $(( 4 * 1024 * 1024 * 1024 )) "$T/card"
layout "$T/card" $(( 4 * 1024 * 1024 * 2 - 1245184 - 2048 ))
fill "$T/card" 64 $((1024 * 1024)) o
fill "$T/card" 65536 $((64 * 1024 * 1024)) o
fill "$T/card" 196608 $((8 * 1024 * 1024)) o
fill "$T/card" 1245184 $((4 * 1024 * 1024)) D
printf DSOSUBOOT | dd of="$T/card" bs=512 seek=65535 conv=notrunc status=none
gpt=$(sum "$T/card" 0 64)
dsos=$(sum "$T/card" 1245184 8192)
tail=$(sum "$T/card" $((196608 + 6144)) 2048)
bgpt=$(dd if="$T/card" bs=512 skip=$(( 4 * 1024 * 1024 * 2 - 33 )) status=none | sha256sum)

sh $U -y "$T/card" "$T/img" > "$T/out" || { cat "$T/out"; fail "update failed"; }
[ "$(sum "$T/card" 0 64)" = "$gpt" ] || fail "the primary GPT changed"
[ "$(dd if="$T/card" bs=512 skip=$(( 4 * 1024 * 1024 * 2 - 33 )) status=none | sha256sum)" = "$bgpt" ] || fail "the backup GPT changed"
[ "$(sum "$T/card" 1245184 8192)" = "$dsos" ] || fail "DSOS changed"
for r in 64:65472 65536:131072 196608:6144; do
    [ "$(sum "$T/card" ${r%:*} ${r#*:})" = "$(sum "$T/img" ${r%:*} ${r#*:})" ] || fail "sectors $r not the image's"
done
[ -z "$(dd if="$T/card" bs=512 skip=65535 count=1 status=none | tr -d '\000')" ] || fail "the boot flag survived"
[ "$(sum "$T/card" $((196608 + 6144)) 2048)" = "$tail" ] || fail "slot_a written past its squashfs (rounded to 1 MiB)"
grep -q '3 MiB of system' "$T/out" || fail "report: $(cat "$T/out")"

# Another layout: refused, nothing written.
truncate -s $((2 * 1024 * 1024 * 1024)) "$T/other"
sfdisk -q "$T/other" <<L
label: gpt
start=2048, name=data
L
o=$(sha256sum < "$T/other")
if sh $U -y "$T/other" "$T/img" 2>/dev/null; then fail "a card of another layout was written"; fi
[ "$(sha256sum < "$T/other")" = "$o" ] || fail "a refused card changed"
cp --sparse=always "$T/card" "$T/moved"
sfdisk -q "$T/moved" <<L
label: gpt
start=65536, size=131072, name=boot
start=196608, size=524288, name=slot_a
start=720896, size=262144, name=slot_b
start=1245184, name=DSOS
L
if sh $U -y "$T/moved" "$T/img" 2>/dev/null; then fail "a card with slot_b moved was written"; fi
# A gzip image works too.
gzip -c "$T/img" > "$T/img.gz"
sh $U -y "$T/card" "$T/img.gz" > /dev/null || fail "a .img.gz was refused"
echo "PASS update-card"
