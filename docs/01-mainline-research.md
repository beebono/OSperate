# Mainline and licensing research

Checked 2026-11-01. "Confirmed" means checked directly. "Reported" means read in a
secondary source and not tested here.

## Goal

Legally shippable: open source wherever possible, with only redistributable
firmware blobs. Removing all closed code is not possible on this chip, because
RK3568 DDR init has no open replacement that we know of.

## Component status

| Piece | Stock | Replacement | Status |
| --- | --- | --- | --- |
| DDR init | Rockchip blob | `rkbin` blob | Closed, published by Rockchip |
| BL31 | Rockchip blob | Upstream TF-A, `PLAT=rk3568` | Reported: added after TF-A 2.11. Sleep support unknown |
| OP-TEE | Rockchip blob | Dropped | Not needed |
| U-Boot | Rockchip fork | Mainline U-Boot | Open |
| Kernel | Vendor 6.1, source not found | Mainline Linux | Open |
| GPU | `libmali` | Mesa Panfrost | Reported conformant on Mali-G52 |
| Wi-Fi | Out-of-tree modules | `rtw88` SDIO, `linux-firmware` | Reported working on RG DS |
| Bluetooth | Out-of-tree modules | `btrtl`, `linux-firmware` | Reported working on RG DS |
| Speaker amp | AW883xx with `aw883xx_acf.bin` | Unknown | Tuning file has no known redistribution right |

## Why the stock kernel cannot ship

It is GPL, so distributing it requires providing its source, and one GitHub search
found none. Anbernic can be asked for it. `libmali` redistribution rights are also
unconfirmed.

## BaseOS license

`pvaibhav/BaseOS` has no license file (confirmed: the GitHub license API returns
404). By default its code cannot be copied. dsOS reuses ideas and interface
names only.

## Mainline RG DS support

Confirmed in `torvalds/linux`: `arch/arm64/boot/dts/rockchip/rk3568-anbernic-rg-ds.dts`.

| Date | Commit |
| --- | --- |
| 2026-01-22 | Add Anbernic RG-DS |
| 2026-02-22 | Add Awinic aw87391 amplifiers for Anbernic RG-DS |
| 2026-08-02 | Add icm42607p IMU for RG-DS |

From the January 2026 series by Chris Morgan, as reported at that time:

- Both DSI screens and touch are listed as supported.
- Not working then: accelerometer, speakers, one of the two battery gauges.
- The CW2015 gauge appears to conflict with the RK817 charger driver.
- A VOP2 bug paused boot for 30 seconds. Current status unknown.

The later commits suggest the amp and IMU gaps have since been worked on.

## RG DS and RG DS+ differences

| | RG DS (mainline) | RG DS+ |
| --- | --- | --- |
| SoC | RK3568 | RK3568 |
| Panels | 640x480, JD9365DA-style | 1024x768, panel support needed |
| Touch | Reported on both screens | One Goodix controller at 0x14 |
| Amps | Awinic aw87391 | Awinic aw883xx at 0x34 and 0x35 (reported by design review) |
| Wi-Fi | RTL8821CS | RTL8821CS |

## Emulators

Outside the OS, but they affect later choices.

- NNDDSS: closed, ships Android-style shims, and its launcher expects Weston.
- DraStic: closed.
- melonDS: open source. Reports say it runs poorly on this chip.
- "DSperate": the owner's preferred emulator. Searches found nothing under that
  name, and it is still unidentified.

## Community projects

- ROCKNIX: not officially supported on RG DS. A community gist runs the RK3566
  nightly with the RG DS device tree.
- REG Linux: lists the RG DS, marked pre-release.
- Neither source mentions the RG DS+.

## BananaOS

Found 2026-11-05: `github.com/JorreFog/BananaLinux`, a Buildroot system that runs
on the RG DS and RG DS+. Its own code is MIT. Its board support (RG DS+ device tree,
kernel patches, generic DSI panel driver, joypad driver, kernel config, U-Boot
patches) comes from ROCKNIX under GPL-2.0, pinned in `buildroot/board/rgds/ROCKNIX`.
It uses Linux 7.2.7, U-Boot v2026.01 on the `quartz64-a-rk3566` defconfig, and the
closed `rkbin` DDR init and BL31. Version 0.5.0 was run on the owner's device; see
`docs/03-open-questions.md`.

## Sources

- https://ratatoskr.run/linux-devicetree/2026/01/8249316/t
- https://gist.github.com/ggtylerr/75750b7b26627d6b9cd95edf12b6b92d
- https://reglinux.org/wiki/handhelds/anbernic/rg-ds/
- https://github.com/JorreFog/BananaLinux
- https://patchwork.yoctoproject.org/project/yocto/patch/20240927-rk35-upstream-tf-a-v1-1-e3911342113f@cherry.de
- https://docs.mesa3d.org/drivers/panfrost.html
- https://anbernic.com/blogs/news/rg-ds-plus-vs-rg-ds
- https://retrohandhelds.gg/anbernic-rg-ds-plus-unboxing-reveals-full-specs-and-more/
- https://retrohandhelds.gg/anbernic-rg-ds-plus-gets-2x-ds-upscaling-and-new-shaders-with-nnddss-v1-0-2/
