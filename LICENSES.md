# Third-party components

Every component shipped in a dsOS image, and every file under `/lib/firmware`.
`tools/check-licenses.sh` fails the build if a shipped firmware file is missing here.

## Components

| Component | Version | License | Source |
| --- | --- | --- | --- |
| Linux | 7.3.5 | GPL-2.0 | https://www.kernel.org |
| ROCKNIX and BananaOS board support | see `buildroot/board/rgds-plus/SOURCES.md` | GPL-2.0, device tree GPL-2.0+ OR MIT | https://github.com/ROCKNIX/distribution, https://github.com/JorreFog/BananaLinux |
| U-Boot | v2026.01 | GPL-2.0 | https://github.com/u-boot/u-boot |
| RK3568 DDR init | `rk3568_ddr_1056MHz_v1.23.bin` | Rockchip binary license | https://github.com/rockchip-linux/rkbin |
| RK3568 BL31 | `rk3568_bl31_v1.45.elf` | Rockchip binary license | https://github.com/rockchip-linux/rkbin |
| Buildroot packages | Buildroot 2026.02.3 | per package, see the build's `legal-info` | https://buildroot.org |
| ewdb (ewdbd and device tools) | d093294b | Apache-2.0 | https://github.com/BrandonKowalski/ewdb |
| creack/pty (in ewdb) | v1.1.24 | MIT | https://github.com/creack/pty |
| golang.org/x/sys (in ewdb) | v0.49.0 | BSD-3-Clause | https://cs.opensource.google/go/x/sys |
| DSperate | the checkout beside this tree | GPL-3.0-or-later | https://github.com/beebono/DSperate |
| osperate-supervisor | in this tree (`buildroot/package/osperate-supervisor`) | GPL-3.0-or-later | this repository |
| eudev | 3.2.14 | GPL-2.0-or-later, libudev LGPL-2.1-or-later | https://github.com/eudev-project/eudev |
| SDL2 | as pinned by Buildroot 2026.02.3 | Zlib | https://libsdl.org |
| fastfetch | 2.70.0, with its bundled yyjson | MIT | https://github.com/fastfetch-cli/fastfetch |
| libmali (Mali-G52 EGL, GLES, GBM, Vulkan) | g29p1, `4233031d818e97a19e8a9cdbbd5c15795ededd93`, with ROCKNIX's patches | proprietary (Rockchip/Arm end user licence, `END_USER_LICENCE_AGREEMENT.txt`) | https://github.com/JeffyCN/mirrors (libmali) |
| mali_kbase (Mali Bifrost kernel driver) | ROCKNIX's tree, `39da994bb6fc8819e5e8c1873907dd21d17e53c1`, with ROCKNIX's patches | GPL-2.0 | https://github.com/rocknix/mali_kbase |
| BlueZ | as pinned by Buildroot 2026.02.3 | GPL-2.0+, LGPL-2.1+ | https://www.bluez.org |
| D-Bus | as pinned by Buildroot 2026.02.3 | AFL-2.1 or GPL-2.0+ | https://www.freedesktop.org/wiki/Software/dbus |
| linux-firmware | as pinned by Buildroot 2026.02.3 | per file, see below | https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git |
| wireless-regdb | as pinned by Buildroot 2026.02.3 | ISC | https://git.kernel.org/pub/scm/linux/kernel/git/wens/wireless-regdb.git |
| ROCKNIX extra-firmware | `925dfb5efbe5d6c3ca654f81e3e1f367f8492777` | proprietary, redistribution right unknown, shipped by owner decision | https://github.com/ROCKNIX/extra-firmware |

## Firmware files

| File | Component | License |
| --- | --- | --- |
| `lib/firmware/aw88166_acf.bin` | ROCKNIX extra-firmware | proprietary, redistribution right unknown, shipped by owner decision |
| `lib/firmware/rtw88/rtw8821c_fw.bin` | linux-firmware | Realtek firmware license, redistributable (`LICENCE.rtlwifi_firmware.txt`) |
| `lib/firmware/regulatory.db` | wireless-regdb | ISC |
| `lib/firmware/regulatory.db.p7s` | wireless-regdb | ISC |
| `lib/firmware/rtl_bt/rtl8821cs_fw.bin` | linux-firmware | Realtek firmware license, redistributable (`LICENCE.rtlwifi_firmware.txt`) |
| `lib/firmware/rtl_bt/rtl8761b_config.bin` | linux-firmware | Realtek firmware license, redistributable (`LICENCE.rtlwifi_firmware.txt`) |
| `lib/firmware/rtl_bt/rtl8821cs_config.bin` | linux-firmware, link to `rtl8761b_config.bin` | Realtek firmware license, redistributable (`LICENCE.rtlwifi_firmware.txt`) |
