EWDB_VERSION = 1
EWDB_SITE = /ewdb
EWDB_SITE_METHOD = local
EWDB_GOMOD = ewdb
EWDB_BUILD_TARGETS = cmd/ewdbd cmd/ewdb-getprop cmd/ewdb-logcat cmd/ewdb-bugreportz cmd/ewdb-input cmd/ewdb-screencap
EWDB_GO_ENV = CGO_ENABLED=0
EWDB_BUILD_OPTS = -buildmode=exe
EWDB_LICENSE = Apache-2.0
EWDB_LICENSE_FILES = LICENSE

$(eval $(golang-package))
