# Imported board support

Everything under `imported/` is copied byte for byte by `tools/import-board.sh` and
checked by `imported.sha256`. Do not edit these files; change the pin and re-import.

| Pin | Value |
| --- | --- |
| ROCKNIX distribution | `ea15837de4520a8494e45675913ec6a6c4e7d234` (kernel 7.3.5) |
| BananaLinux | `21eda218225f22f25d36dcb16de8ccfa43a1704f`, `buildroot/board/rgds/` |
| rkbin, as carried by BananaLinux | `74213af1e952c4683d2e35952507133b61394862` |

| Files | Origin | License |
| --- | --- | --- |
| `dts/rk3568-anbernic-rg-ds-plus.dts`, `dts/rk3568-anbernic-rg-ds.dtsi` | ROCKNIX | GPL-2.0+ OR MIT |
| `linux-patches/1-*`, `2-*` up to `008`, `4-*` | ROCKNIX's kernel patches that the RG DS+ needs, in ROCKNIX's order (`import-board.sh` lists them) | GPL-2.0 |
| `linux-patches/2-mainline-rockchip-009-*`, `5-default-9901-*` | BananaLinux kernel patches that ROCKNIX does not carry | GPL-2.0 |
| `linux-rocknix.config` | ROCKNIX RK3566 kernel config | GPL-2.0 |
| `kernel/panel-generic-dsi.c` | ROCKNIX | GPL-2.0 |
| `uboot-patches/` | ROCKNIX and BananaOS U-Boot patches, from BananaLinux | GPL-2.0 |
| `rkbin/rk3568_bl31_v1.45.elf` | rockchip-linux/rkbin, from BananaLinux | Rockchip binary license, `rkbin/LICENSE` |

ROCKNIX's device tree drives the buttons with gpio-keys and the sticks with
adc-joystick, both mainline, so no out-of-tree joypad driver is built.
`dts-patches/` are dsOS's changes to that tree.
