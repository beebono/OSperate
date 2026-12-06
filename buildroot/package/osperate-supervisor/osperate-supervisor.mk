################################################################################
#
# osperate-supervisor
#
################################################################################

# Its sources are in this package (src/).
OSPERATE_SUPERVISOR_VERSION = local
OSPERATE_SUPERVISOR_SITE = $(OSPERATE_SUPERVISOR_PKGDIR)/src
OSPERATE_SUPERVISOR_SITE_METHOD = local
OSPERATE_SUPERVISOR_LICENSE = GPL-3.0-or-later
OSPERATE_SUPERVISOR_LICENSE_FILES = COPYING
OSPERATE_SUPERVISOR_CONF_OPTS = -DOSPERATE_TESTS=OFF

$(eval $(cmake-package))
