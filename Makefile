BUILDROOT_VERSION = 2026.02.3
IMAGE = dsos-builder
BOARD = rgds-plus
TTY := $(shell [ -t 0 ] && echo -it)
VOLUMES = -v dsos-buildroot:/buildroot -v dsos-output:/output -v dsos-dl:/dl -v dsos-ccache:/ccache
RUN = docker run --rm $(TTY) --platform linux/arm64 -v $(CURDIR):/src -v $(CURDIR)/out:/out -v $(EWDB):/ewdb $(VOLUMES) $(IMAGE)
BR = make -j$$(nproc) -C /buildroot O=/output/$(BOARD) BR2_EXTERNAL=/src/buildroot
FETCH = test -f /buildroot/Makefile || git clone -q --depth 1 --branch $(BUILDROOT_VERSION) https://github.com/buildroot/buildroot /buildroot
DEFCONFIG = $(BR) dsos_rgds_plus_defconfig
DEV = /output/$(BOARD)-dev
BRDEV = make -j$$(nproc) -C /buildroot O=$(DEV) BR2_EXTERNAL=/src/buildroot
DEVCONFIG = mkdir -p $(DEV) && cat buildroot/configs/dsos_rgds_plus_defconfig buildroot/configs/dev.fragment > $(DEV)/dsos.defconfig && $(BRDEV) defconfig BR2_DEFCONFIG=$(DEV)/dsos.defconfig
EWDB ?= $(abspath $(CURDIR)/../ewdb)
EXPORTS = dsos-$(BOARD).img.gz Image rk3568-anbernic-rg-ds-plus.dtb u-boot-rockchip.bin rootfs.squashfs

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

test:
	$(RUN) sh -c 'set -e; for t in $(or $(T),tests/*.sh); do echo "== $$t"; sh $$t; done'

.PHONY: docker configs image image-dev shell test
