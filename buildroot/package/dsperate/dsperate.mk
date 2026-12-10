################################################################################
#
# dsperate
#
################################################################################

# The working tree of the DSperate checkout beside OSperate (its build
# directories left out).
DSPERATE_VERSION = local
DSPERATE_SITE = $(or $(call qstrip,$(BR2_PACKAGE_DSPERATE_SRCDIR)),$(BR2_EXTERNAL_DSOS_PATH)/../../DSperate)
DSPERATE_SITE_METHOD = local
DSPERATE_OVERRIDE_SRCDIR_RSYNC_EXCLUSIONS = --exclude /build --exclude /scenes
DSPERATE_LICENSE = GPL-3.0-or-later
DSPERATE_LICENSE_FILES = LICENSE
DSPERATE_DEPENDENCIES = sdl2

# Everything GPU and audio (EGL, GBM, GLES, Vulkan, ALSA) is opened at run
# time, so SDL2 is the only library it is built against. dsperate.cmake holds
# the compile settings, which the PGO profile for this compiler
# (DSperate's pgo/aarch64-gcc<version>, made by tools/pgo-refresh.sh) is
# fingerprinted against.
DSPERATE_CONF_OPTS = \
	-C $(DSPERATE_PKGDIR)/dsperate.cmake \
	-DDSPERATE_TESTS=OFF \
	-DDSPERATE_HEADLESS=OFF \
	-DDSPERATE_WAYLAND=OFF \
	-DDSPERATE_PGO=$(if $(BR2_PACKAGE_DSPERATE_PGO),use,OFF) \
	-DDSPERATE_LITE=$(if $(BR2_PACKAGE_DSPERATE_LITE),ON,OFF)

# The build copy has no .git, so DSperate's cmake/version.cmake would find
# OSperate's repository above it and stamp OSperate's tag and commit. Point git
# at the DSperate checkout itself: its tag, commit and clean state.
DSPERATE_MAKE_ENV = \
	GIT_DIR=$(DSPERATE_SITE)/.git \
	GIT_WORK_TREE=$(DSPERATE_SITE)

# DSperate has no install rules: the one binary it needs.
define DSPERATE_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(DSPERATE_BUILDDIR)/src/frontend/sdl/dsperate $(TARGET_DIR)/usr/bin/dsperate
endef

$(eval $(cmake-package))
