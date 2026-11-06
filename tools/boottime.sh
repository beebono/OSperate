#!/bin/sh
SERIAL=${DSOS_SERIAL:-60f4bb517ca2779f}

median() {
    sort -n | awk '{ v[NR] = $1 } END { if (NR % 2) m = v[(NR + 1) / 2]; else m = (v[NR / 2] + v[NR / 2 + 1]) / 2; printf "%.2f\n", m }'
}

stage() {
    for f in $FILES; do
        case "$1" in
        kernel_start) awk '/^kernel_start_us / { printf "%.6f\n", $2 / 1e6 }' "$f" ;;
        board_init_r|main_loop|bootm_start|start_kernel) awk -v n="$1" '$2 == n && $1 ~ /^[0-9]+$/ { printf "%.6f\n", $1 / 1e6 }' "$f" ;;
        lit) awk '/^kernel_start_us / { k = $2 / 1e6 } $1 == "panels" { p = $2 } END { printf "%.6f\n", k + p }' "$f" ;;
        *) awk -v n="$1" '$1 == n && $NF == "s" { print $2 }' "$f" ;;
        esac
    done | median
}

parse() {
    FILES="$*"
    [ $# -ge 3 ] || { echo "need at least 3 boots"; exit 1; }
    for s in kernel_start board_init_r main_loop bootm_start start_kernel init card panels lit; do
        echo "$s $(stage $s)"
    done
}

run() {
    n=${1:-3}
    D=$(mktemp -d)
    i=1
    while [ $i -le $n ]; do
        adb -s "$SERIAL" reboot
        adb -s "$SERIAL" wait-for-disconnect
        adb -s "$SERIAL" wait-for-device
        t=0
        until adb -s "$SERIAL" shell 'grep -q kernel_start_us /mnt/sdcard/dsOS/logs/boot.txt && grep -q "^panels" /mnt/sdcard/dsOS/logs/boot.txt && echo ready' 2>/dev/null | grep -q ready || [ $t -ge 60 ]; do
            sleep 1
            t=$((t + 1))
        done
        adb -s "$SERIAL" pull /mnt/sdcard/dsOS/logs/boot.txt "$D/boot$i.txt" >/dev/null 2>&1
        i=$((i + 1))
    done
    parse "$D"/boot*.txt
}

case "$1" in
parse) shift; parse "$@" ;;
run) shift; run "$@" ;;
*) echo "usage: boottime.sh parse <boot.txt>... | run <n>"; exit 2 ;;
esac
