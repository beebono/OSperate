DSOS_TOOLS_VERSION = 1
DSOS_TOOLS_SITE = $(BR2_EXTERNAL_DSOS_PATH)/package/dsos-tools/src
DSOS_TOOLS_SITE_METHOD = local
DSOS_TOOLS_LICENSE = MIT
DSOS_TOOLS_DEPENDENCIES = libdrm

define DSOS_TOOLS_BUILD_CMDS
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -o $(@D)/dsos-bootclock $(@D)/bootclock.c
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -o $(@D)/dsos-serial $(@D)/serial.c
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -o $(@D)/dsos-jack $(@D)/jack.c
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_LDFLAGS) -I$(STAGING_DIR)/usr/include/libdrm \
		-o $(@D)/dsos-panels $(@D)/panels.c -ldrm
endef

define DSOS_TOOLS_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/dsos-bootclock $(TARGET_DIR)/usr/bin/dsos-bootclock
	$(INSTALL) -D -m 0755 $(@D)/dsos-serial $(TARGET_DIR)/usr/bin/dsos-serial
	$(INSTALL) -D -m 0755 $(@D)/dsos-jack $(TARGET_DIR)/usr/bin/dsos-jack
	$(INSTALL) -D -m 0755 $(@D)/dsos-panels $(TARGET_DIR)/usr/bin/dsos-panels
endef

$(eval $(generic-package))
