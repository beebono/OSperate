#!/bin/sh
# osperate-supervisor's own tests (policy, relaunch, suspend), built for the host.
set -e
B=$(mktemp -d); trap 'rm -rf "$B"' EXIT
cmake -S buildroot/package/osperate-supervisor/src -B "$B" > /dev/null
cmake --build "$B" -j > /dev/null
ctest --test-dir "$B" --output-on-failure
echo "PASS supervisor"
