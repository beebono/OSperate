# SPDX-License-Identifier: GPL-2.0-or-later
#
# DSperate's compile settings for the image, preloaded (cmake -C) both by the
# package (dsperate.mk) and by the PGO training (tools/pgo-refresh.sh). The
# profile's fingerprint covers them: change them only with a fresh profile.

# Buildroot's toolchain file puts its -O2 in CMAKE_<LANG>_FLAGS and leaves the
# Release flags at -DNDEBUG, where DSperate turns -O2 into its -O3: without
# these the image's build was -O2. The -O3 comes after Buildroot's and wins.
set(CMAKE_C_FLAGS_RELEASE "-O3 -DNDEBUG" CACHE STRING "")
set(CMAKE_CXX_FLAGS_RELEASE "-O3 -DNDEBUG" CACHE STRING "")
set(DSPERATE_TUNE "-mcpu=cortex-a55" CACHE STRING "")
