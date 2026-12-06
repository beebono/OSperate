EWDB_VERSION = d093294b176ad017a7ba5c80c083cffb27cb39b9
EWDB_SITE = https://github.com/BrandonKowalski/ewdb
EWDB_SITE_METHOD = git
EWDB_GOMOD = ewdb
EWDB_BUILD_TARGETS = cmd/ewdbd
EWDB_GO_ENV = CGO_ENABLED=0
EWDB_BUILD_OPTS = -buildmode=exe
EWDB_LICENSE = Apache-2.0
EWDB_LICENSE_FILES = LICENSE
EWDB_TOOLS = getprop logcat bugreportz input screencap

define EWDB_INSTALL_TOOL_LINKS
	$(foreach t,$(EWDB_TOOLS),ln -sf ewdbd $(TARGET_DIR)/usr/bin/ewdb-$(t)$(sep))
endef
EWDB_POST_INSTALL_TARGET_HOOKS += EWDB_INSTALL_TOOL_LINKS

$(eval $(golang-package))
