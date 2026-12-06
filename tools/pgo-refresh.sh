#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Trains DSperate's PGO profile for the image: built by this Buildroot build's
# compiler with the package's settings (package/dsperate/dsperate.cmake), run
# under qemu on its sysroot. The profile goes in DSperate's
# pgo/aarch64-gcc<version>/; commit it there, then rebuild dsperate here.
#
#   DS_ROMS=... DS_BIOS=... [DS_DSI=...] tools/pgo-refresh.sh [--check] [--no-dsi]
#
# Needs a finished build (the toolchain and the sysroot's SDL2). DSperate's
# tools/pgo_refresh.sh does the work; see it for the scenes and the checks.
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
out=$here/output/${BOARD:-rgds-plus}
src=${DSPERATE:-$(cd "$here/../DSperate" && pwd)}
tc=$out/host/share/buildroot/toolchainfile.cmake
[ -f "$tc" ] || { echo "$tc: missing; build first" >&2; exit 1; }
exec "$src/tools/pgo_refresh.sh" --toolchain "$tc" "$@" \
  "$src/build/pgo-gen-osperate" -C "$here/buildroot/package/dsperate/dsperate.cmake"
