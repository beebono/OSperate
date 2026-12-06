################################################################################
#
# mali-kbase
#
################################################################################

# ROCKNIX's mali-bifrost (projects/ROCKNIX/packages/linux-drivers/mali-bifrost).
MALI_KBASE_VERSION = 39da994bb6fc8819e5e8c1873907dd21d17e53c1
MALI_KBASE_SITE = $(call github,rocknix,mali_kbase,$(MALI_KBASE_VERSION))
MALI_KBASE_LICENSE = GPL-2.0
MALI_KBASE_DEPENDENCIES = linux

MALI_KBASE_SRC = $(@D)/product/kernel/drivers/gpu/arm/midgard

# Through the driver's own Makefile, as ROCKNIX does: it turns the CONFIG_
# settings into the defines the sources need before calling Kbuild.
define MALI_KBASE_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE) -C $(MALI_KBASE_SRC) $(LINUX_MAKE_FLAGS) \
		KDIR=$(LINUX_DIR) \
		CONFIG_MALI_MIDGARD=m \
		CONFIG_MALI_PLATFORM_NAME=devicetree \
		CONFIG_MALI_REAL_HW=y
endef

define MALI_KBASE_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0644 $(MALI_KBASE_SRC)/mali_kbase.ko \
		$(TARGET_DIR)/lib/modules/$(LINUX_VERSION_PROBED)/extra/mali_kbase.ko
endef

$(eval $(generic-package))
