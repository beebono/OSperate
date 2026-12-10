BUILDROOT_VERSION = 2026.02.3
IMAGE = dsos-builder
BOARD = rgds-plus
TTY := $(shell [ -t 0 ] && echo -it)
VOLUMES = -v dsos-buildroot:/buildroot -v dsos-output:/output -v dsos-dl:/dl -v dsos-ccache:/ccache
RUN = docker run --rm $(TTY) --platform linux/arm64 -v $(CURDIR):/src -v $(CURDIR)/out:/out $(VOLUMES) $(IMAGE)
BR = make -j$$(nproc) -C /buildroot O=/output/$(BOARD) BR2_EXTERNAL=/src/buildroot
FETCH = test -f /buildroot/Makefile || git clone -q --depth 1 --branch $(BUILDROOT_VERSION) https://github.com/buildroot/buildroot /buildroot
DEFCONFIG = $(BR) dsos_rgds_plus_defconfig
DEV = /output/$(BOARD)-dev
BRDEV = make -j$$(nproc) -C /buildroot O=$(DEV) BR2_EXTERNAL=/src/buildroot
DEVCONFIG = mkdir -p $(DEV) && cat buildroot/configs/dsos_rgds_plus_defconfig buildroot/configs/dev.fragment > $(DEV)/dsos.defconfig && $(BRDEV) defconfig BR2_DEFCONFIG=$(DEV)/dsos.defconfig
EXPORTS = dsos-$(BOARD).img.gz Image rk3568-anbernic-rg-ds-plus.dtb u-boot-rockchip.bin rootfs.squashfs

# Native build, the default: Buildroot (ext/buildroot, a submodule) cross-compiles
# on any Linux host, so no container is needed. The output is in output/$(BOARD),
# downloads are kept in dl/.
#   make                 configure (first time) and build the image
#   make native-TARGET   any Buildroot target on that build (menuconfig, linux-rebuild, ...)
O := $(CURDIR)/output/$(BOARD)
NATIVE = BR2_DL_DIR=$(CURDIR)/dl $(MAKE) -C $(CURDIR)/ext/buildroot O=$(O) BR2_EXTERNAL=$(CURDIR)/buildroot

all: $(O)/.config
	$(NATIVE)

$(O)/.config:
	$(NATIVE) dsos_rgds_plus_defconfig

native-%: $(O)/.config
	$(NATIVE) $*

# OSperate Lite (buildroot/configs/lite.fragment: DSperate's Lite build, the 1800 MHz cap), from the same
# output directory: only DSperate is built again. The image goes to out/dsos-$(BOARD)-lite.img.gz, and the
# directory is left configured for the full image, whose DSperate the next `make` builds again.
lite: $(O)/.config
	cat buildroot/configs/dsos_rgds_plus_defconfig buildroot/configs/lite.fragment > $(O)/lite.defconfig
	$(NATIVE) defconfig BR2_DEFCONFIG=$(O)/lite.defconfig
	$(NATIVE) dsperate-dirclean
	$(NATIVE)
	mkdir -p out && cp --sparse=never $(O)/images/dsos-$(BOARD).img.gz out/dsos-$(BOARD)-lite.img.gz
	$(NATIVE) dsos_rgds_plus_defconfig
	$(NATIVE) dsperate-dirclean

# The container build: for arm64 hosts, as dsOS has always been built.

docker:
	docker build --platform linux/arm64 -t $(IMAGE) docker

configs:
	$(RUN) sh -c '$(FETCH) && $(DEFCONFIG) && $(DEVCONFIG)'

image:
	$(RUN) sh -c '$(FETCH) && $(DEFCONFIG) && $(BR) && cd /output/$(BOARD)/images && cp --sparse=never $(EXPORTS) /out/'

image-dev:
	$(RUN) sh -c '$(FETCH) && $(DEVCONFIG) && $(BRDEV) && cd $(DEV)/images && cp --sparse=never dsos-$(BOARD).img.gz /out/dsos-$(BOARD)-dev.img.gz && cp --sparse=never rootfs.squashfs /out/rootfs-dev.squashfs'

br-dev-%:
	$(RUN) sh -c '$(FETCH) && $(BRDEV) $*'

br-%:
	$(RUN) sh -c '$(FETCH) && $(BR) $*'

shell:
	$(RUN) bash

# Rewrite a card's system from this build, keeping its files: make update-card CARD=/dev/sdX
update-card:
	sudo tools/update-card.sh $(CARD) $(O)/images/dsos-rgds-plus.img

test:
	$(RUN) sh -c 'set -e; for t in $(or $(T),tests/*.sh); do echo "== $$t"; sh $$t; done'

# The same tests against the native build (output/), on this machine.
test-native:
	@set -e; for t in $(or $(T),tests/*.sh); do echo "== $$t"; sh $$t; done

.PHONY: all lite docker configs image image-dev shell test test-native update-card
