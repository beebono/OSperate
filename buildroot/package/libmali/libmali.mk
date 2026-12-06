################################################################################
#
# libmali
#
################################################################################

# ROCKNIX's choice for RK3566 (projects/ROCKNIX/packages/graphics/libmali):
# JeffyCN's mirror of Rockchip's libmali, g29p1 for the Mali-G52.
LIBMALI_VERSION = 4233031d818e97a19e8a9cdbbd5c15795ededd93
LIBMALI_SITE = $(call github,JeffyCN,mirrors,$(LIBMALI_VERSION))
LIBMALI_LICENSE = Proprietary
LIBMALI_LICENSE_FILES = END_USER_LICENCE_AGREEMENT.txt
LIBMALI_INSTALL_STAGING = YES
LIBMALI_DEPENDENCIES = libdrm
LIBMALI_PROVIDES = libegl libgles libgbm

LIBMALI_GPU = bifrost-g52
LIBMALI_DRIVER = g29p1
LIBMALI_BLOB = libmali-$(LIBMALI_GPU)-$(LIBMALI_DRIVER).so

# The archive holds every GPU's blobs for every architecture (about 1 GB);
# take only the build files and the one blob.
define LIBMALI_EXTRACT_CMDS
	$(call suitable-extractor,$(LIBMALI_SOURCE)) $(LIBMALI_DL_DIR)/$(LIBMALI_SOURCE) | \
	$(TAR) --strip-components=1 -C $(@D) $(TAR_OPTIONS) - --wildcards \
		'*/hook/*' '*/include/*' '*/scripts/*' '*/meson*' '*/data/*' \
		'*/END_USER_LICENCE_AGREEMENT.txt' \
		'*/lib/aarch64-linux-gnu/$(LIBMALI_BLOB)'
endef

# Wrappers (libEGL, libGLESv2, libgbm, libMaliVulkan) in the library
# directory, each linked to the hook library and the blob.
LIBMALI_CONF_OPTS = \
	-Darch=aarch64 \
	-Dgpu=$(LIBMALI_GPU) \
	-Dversion=$(LIBMALI_DRIVER) \
	-Dplatform= \
	-Dkhr-header=true \
	-Dvendor-package=false \
	-Dwrappers=true \
	-Dhooks=true \
	-Dopencl-icd=false

# Rockchip's real-time priority for the GPU threads is for a desktop's
# compositor; DSperate sets its own priorities.
define LIBMALI_REMOVE_PROFILE
	rm -f $(TARGET_DIR)/etc/profile.d/mali-priority.sh
endef
LIBMALI_POST_INSTALL_TARGET_HOOKS += LIBMALI_REMOVE_PROFILE

$(eval $(meson-package))
