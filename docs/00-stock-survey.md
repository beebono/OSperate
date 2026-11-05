# RG DS+ stock firmware survey

Source: `RG-DS-PLUS-EN16GB-V1.0-20260915.IMG` (15.4 GB, 7z from Anbernic).
Everything here comes from reading that image. Nothing has been tested on a
device yet.

## Platform

| Item | Stock value |
| --- | --- |
| SoC | Rockchip RK3568, board `rockchip,rk3568-deep-lp3-v10` |
| SDK defconfig | `rockchip_rk3568_deeplay_defconfig` |
| DRAM init | Rockchip DDR blob v1.25 |
| Kernel | Linux 6.1.141, 37.6 MiB uncompressed |
| Rootfs | Buildroot 2024.02, ext4, 809 MB used |
| Init | BusyBox init, 24 `S*` scripts |
| GPU | Mali-G52 kernel driver built in, userspace `libmali-bifrost-g52-g24p0-wayland-gbm.so` |
| Compositor | Weston, DRM backend, outputs `DSI-1` and `DSI-2` |
| Wi-Fi / BT | RTL8821CS, shipped as out-of-tree modules plus firmware |
| Audio | RK817 codec, AW883xx amplifier (built in, `aw883xx_acf.bin` firmware) |
| Battery | RK817 charger and gauge, CW2015 gauge also present in the tree |

Only three `.ko` files exist: `RTL8821CS`, `hci_uart`, `rtk_btusb`. Display,
input, GPU, audio and the `anbernic_misc` driver are all built into the kernel.

## Boot chain

1. BootROM reads the `RKNS` idbloader at LBA 64 (DDR init and SPL).
2. SPL loads the `uboot` FIT at LBA 16384: U-Boot, ATF, OP-TEE.
3. U-Boot runs `boot_android; boot_fit; bootrkp; distro_bootcmd` with
   `bootdelay=0` and loads the `boot` FIT at LBA 32768.
4. The kernel starts with no ramdisk. `root=PARTUUID=614e0000-0000` is set in the
   device tree `chosen` node and matches the unique GUID of p6.

The boot FIT holds three images: `fdt`, `kernel` (uncompressed) and `resource`
(an `RSCE` archive holding the DTB, `logo.bmp`, `logo_kernel.bmp` and the battery
bitmaps).

### Signing

The boot FIT has a `signature` node with `key-name-hint = "dev"` but no signature
value, and the DTB inside the U-Boot FIT holds no public key node. U-Boot should
therefore accept a rebuilt FIT as long as its hashes are correct. This is a
reading of the image and needs confirming on hardware. OTP fuses cannot be read
from an image.

## Partitions (GPT)

| # | Name | Start LBA | Size | Contents |
| --- | --- | --- | --- | --- |
| - | (gap) | 64 | - | idbloader |
| 1 | `uboot` | 16384 | 4 MiB | U-Boot FIT |
| 2 | `misc` | 24576 | 4 MiB | empty |
| 3 | `boot` | 32768 | 64 MiB | kernel FIT |
| 4 | `recovery` | 163840 | 128 MiB | recovery FIT |
| 5 | `backup` | 425984 | 32 MiB | empty |
| 6 | `rootfs` | 491520 | 5120 MiB | ext4, 809 MB used |
| 7 | `ports` | 10977280 | 512 MiB | PortMaster and libs |
| 8 | `vendor` | 12025856 | 1024 MiB | launcher, control scripts, emulators |
| 9 | `oem` | 14123008 | 3072 MiB | RetroArch and cores, Java |
| 10 | `userdata` | 20414464 | 1024 MiB | ext4 |
| 11 | `ROMS` | 22511616 | 3267 MiB | FAT32 |

`S60launch` reads `/sys/class/anbernic_misc/boot_device` to choose between
`/dev/mmcblk0` and `/dev/mmcblk1`.

## Displays

Each screen is its own MIPI DSI host: DSI0 on VOP VP0, DSI1 on VOP VP1. Both use two-lane DSI
at 1024x768 with a 62.8 MHz pixel clock, which works out to about 60 Hz.

| Host | Address | Enable GPIO | Reset GPIO | Physical size in DT |
| --- | --- | --- | --- | --- |
| `dsi@fe060000` | DSI0, VP0 | GPIO0 pin 0x17 | GPIO0 pin 0x0b | 119 x 143 mm |
| `dsi@fe070000` | DSI1, VP1 | GPIO0 pin 0x12 | GPIO0 pin 0x0c | 229 x 143 mm |

Which host is the top screen is not established. The physical sizes in the device
tree are not accurate for 4.3 inch panels.

Touch is a Goodix GT9xx at I2C address 0x14, 1024x768 (`goodix,gt9xx`). There is
one controller.

Stock runs two full DRM connectors under Weston. `subscreen.dge` draws the second
screen as a separate program, and `/sys/class/anbernic_misc/tpctrl` turns touch on
and off.

## Input

`gpio-keys-polled` registers `ANBERNIC-rk3568-keys` at a 20 ms poll: D-pad as an
absolute hat, A, B, X, Y, Start, Select, L1, L2, R1, R2, L3, R3, Menu, Vol up and
Vol down. The same node has an ADC mux (`A0_gpio`, `A1_gpio`, `amux-en-gpios`) which is
probably the analog sticks. A separate `adc-keys` node adds one more key.

The hall sensor for the lid is `hall_key` on GPIO0 pin 0x13, owned by
`anbernic,misc`, along with three LEDs and the vibration PWM.

## Stock startup costs

Measured values do not exist yet. These are the visible delays in the scripts:

- `loadapp.sh`: `sleep 1.5` waiting on PulseAudio, up to 2.5 s more polling for
  Weston, and 2 s in `off_wait_loading` when the wait screen is up.
- Services started before the launcher: NetworkManager, chronyd, avahi, dnsmasq,
  bluetoothd, PulseAudio, irqbalance, sshd, crond, log guardian, btagent.
- The stock root mounts `ports`, `vendor`, `oem` and `userdata` through fstab and
  runs udev, dbus and Weston.
- A 37.6 MiB uncompressed kernel is read from the card on every boot.

## Dependencies a replacement OS must keep

- Stock idbloader, U-Boot FIT and kernel. One GitHub search found no Anbernic kernel
  source for this device, and `anbernic_misc`, the joypad code and the AW883xx driver live in it.
- `libmali` and its `libgbm`, from the stock rootfs.
- `RTL8821CS.ko`, `hci_uart.ko`, `rtk_btusb.ko` and their firmware, built for this
  exact kernel.
- `aw883xx_acf.bin`.
- The tinymix defaults from `S60launch`: `set 11 2` (speaker path) and `set 12 1`
  (main mic).

## NNDDSS

`vendor/deep/nnddss/launch.sh` sets `SDL_VIDEODRIVER=wayland` and
`WESTON_OUTPUT_FLOW=horizontal`. It expects a running Weston. An OS without Weston
would need another way to run it.
