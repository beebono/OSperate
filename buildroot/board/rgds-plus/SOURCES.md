# Imported board support

Everything under `imported/` is copied byte for byte by `tools/import-board.sh` and
checked by `imported.sha256`. Do not edit these files; change the pin and re-import.

| Pin | Value |
| --- | --- |
| BananaLinux | `21eda218225f22f25d36dcb16de8ccfa43a1704f`, `buildroot/board/rgds/` |
| ROCKNIX, as carried by BananaLinux | `7af4b5bcf33a762216b4c2a23fa058f1afdade56` |
| rocknix-joypad | `d02ed13aae08113f6f9e0e9d699cb29bb3450fa2` |
| rkbin | `74213af1e952c4683d2e35952507133b61394862` |

| Files | Origin | License |
| --- | --- | --- |
| `dts/rk3568-anbernic-rg-ds-plus.dts` | ROCKNIX | GPL-2.0+ OR MIT |
| `linux-patches/` | ROCKNIX and BananaOS kernel patches | GPL-2.0 |
| `linux-rocknix.config` | ROCKNIX RK3566 kernel config | GPL-2.0 |
| `kernel/panel-generic-dsi.c` | ROCKNIX | GPL-2.0 |
| `kernel/rocknix-joypad.h`, `kernel/rocknix-singleadc-joypad.c` | hackbar/rocknix-joypad | GPL-2.0-or-later |
| `uboot-patches/` | ROCKNIX and BananaOS U-Boot patches | GPL-2.0 |
| `rkbin/rk3568_bl31_v1.45.elf` | rockchip-linux/rkbin | Rockchip binary license, `rkbin/LICENSE` |
