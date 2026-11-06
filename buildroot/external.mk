include $(sort $(wildcard $(BR2_EXTERNAL_DSOS_PATH)/package/*/*.mk))

DSOS_IMPORTED = $(BR2_EXTERNAL_DSOS_PATH)/board/rgds-plus/imported

define DSOS_LINUX_IMPORTED_PATCHES
	for p in $(sort $(wildcard $(DSOS_IMPORTED)/linux-patches/*.patch)); do \
		echo "Applying $$(basename $$p)"; \
		patch -p1 -N --no-backup-if-mismatch -d $(LINUX_DIR) < $$p || exit 1; \
	done
endef
LINUX_POST_PATCH_HOOKS += DSOS_LINUX_IMPORTED_PATCHES

define DSOS_LINUX_BOARD_DRIVERS
	cp $(DSOS_IMPORTED)/kernel/panel-generic-dsi.c $(LINUX_DIR)/drivers/gpu/drm/panel/
	grep -q panel-generic-dsi.o $(LINUX_DIR)/drivers/gpu/drm/panel/Makefile || \
		echo 'obj-$$(CONFIG_DRM_MIPI_DSI) += panel-generic-dsi.o' >> $(LINUX_DIR)/drivers/gpu/drm/panel/Makefile
	cp $(DSOS_IMPORTED)/kernel/rocknix-singleadc-joypad.c $(DSOS_IMPORTED)/kernel/rocknix-joypad.h $(LINUX_DIR)/drivers/input/joystick/
	grep -q rocknix-singleadc-joypad.o $(LINUX_DIR)/drivers/input/joystick/Makefile || \
		echo 'obj-$$(CONFIG_INPUT_JOYSTICK) += rocknix-singleadc-joypad.o' >> $(LINUX_DIR)/drivers/input/joystick/Makefile
	cp $(DSOS_IMPORTED)/dts/rk3568-anbernic-rg-ds-plus.dts $(LINUX_DIR)/arch/arm64/boot/dts/rockchip/
	for p in $(sort $(wildcard $(BR2_EXTERNAL_DSOS_PATH)/board/rgds-plus/dts-patches/*.patch)); do \
		patch -p1 -N --no-backup-if-mismatch -d $(LINUX_DIR)/arch/arm64/boot/dts/rockchip < $$p || exit 1; \
	done
	grep -q rk3568-anbernic-rg-ds-plus.dtb $(LINUX_DIR)/arch/arm64/boot/dts/rockchip/Makefile || \
		echo 'dtb-$$(CONFIG_ARCH_ROCKCHIP) += rk3568-anbernic-rg-ds-plus.dtb' >> $(LINUX_DIR)/arch/arm64/boot/dts/rockchip/Makefile
endef
LINUX_POST_PATCH_HOOKS += DSOS_LINUX_BOARD_DRIVERS

ifeq ($(BR2_PACKAGE_BLUEZ5_UTILS)$(BR2_PACKAGE_LINUX_FIRMWARE),yy)
LINUX_FIRMWARE_FILES += rtl_bt/rtl8821cs_fw.bin rtl_bt/rtl8761b_config.bin
LINUX_FIRMWARE_ALL_LICENSE_FILES += LICENCE.rtlwifi_firmware.txt
endif
