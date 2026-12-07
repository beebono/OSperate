# OSperate

A small operating system for the Anbernic RG DS+ that does one thing: run
[DSperate](https://github.com/beebono/DSperate), the Nintendo DS and DSi emulator,
as the console. It boots straight to DSperate's game picker on both screens. There
is no launcher and no desktop.

OSperate is built on [dsOS](https://github.com/slot-cfw/dsOS), a minimal mainline
Linux for the RG DS+. dsOS provides the board support, boot, sleep, Wi-Fi,
Bluetooth and the build. OSperate adds DSperate, the supervisor that runs it, the
GPU blob and the card layout. Version 0.0.1 is in development and runs on the
owner's RG DS+.

## What it does

- **Fast boot.** Falcon boot: SPL loads Linux directly, without U-Boot proper.
  dsOS's boot logo plays while DSperate starts.
- **The console's own behaviour.**
  - Closing the lid or pressing the power key sleeps the device. DSperate saves
    first, and the guest hears its lid close.
  - When a DS-mode firmware app (PictoChat, Download Play, Settings) powers the
    console off, DSperate starts over.
  - A DSi powering off, or a low battery, powers the device off.
- **One gamepad.** `osperate-supervisor` merges the buttons, the stick and the
  Home key into one controller. Home is DSperate's FUNC button for hotkeys.
- **GPU.** The Mali-G52 runs Arm's libmali driver (GLES and Vulkan), the same stack
  DSperate is tuned on.
- **Built with GCC 15** on Linux 7.3.5. The CPU governor is schedutil.

How DSperate and the supervisor talk (exit codes, sleep, power) is described in
[docs/05-supervisor-contract.md](docs/05-supervisor-contract.md).

## The card

One FAT32 partition, `DSOS`, holds everything that is yours. On first boot it
grows to fill the card.

| Folder | What goes there |
| --- | --- |
| `BIOS/` | `bios7.bin`, `bios9.bin`, `firmware.bin`; for DSi, `dsi_bios7.bin`, `dsi_bios9.bin`, `dsi_firmware.bin`, `dsi_nand.bin` |
| `Roms/` | Games (`.nds`, `.dsi`, `.cia`, or zipped) |
| `Saves/`, `States/` | Battery saves and save states, written by DSperate |
| `dsOS/dsperate/` | `dsperate.ini` (written on first boot) and `dsperate.log` |
| `dsOS/` | `wifi.conf`, `authorized_keys`, and `logs/` with each boot's logs |

The DSi NAND is about 241 MB and doesn't fit before the first boot has grown the
partition. Copy it, and any large set of games, after that boot.

The second card slot takes a card of games too: put them in its `Roms/` folder
(`Roms/NDS` is read as well) and they are listed with the main card's, whether the
card goes in before or after power-on. FAT32, exFAT and ext4 cards are read. Before
pulling it, choose **EJECT SD CARD 2** under OPTIONS in DSperate's menu. Saves and
states stay on the main card.

A card holding dsOS's frontend hook (`System/launch_frontend.sh`) runs that
frontend instead of DSperate.

## Install

1. Write `dsos-rgds-plus.img.gz` to a microSD card with any image writer, or with
   `zcat dsos-rgds-plus.img.gz | sudo dd of=/dev/sdX bs=4M conv=fsync`.
2. Boot it once in the RG DS+ so the `DSOS` partition grows, then put the card back
   in the PC.
3. Copy your BIOS dumps to `BIOS/` and your games to `Roms/`.

For Wi-Fi, choose **Nintendo Wi-Fi USB Connector** in the console's own connection
settings (a DS game's Nintendo WFC settings, or the DSi's System Settings under
Internet): DSperate then lists the networks in range and asks for the passphrase.
The network is kept in `dsOS/wifi.conf`, a `wpa_supplicant` network block you can
also write by hand. For SSH as
root, put your public key in `dsOS/authorized_keys`.

## Updating

The RG DS+ boots only from the card, so updates are done on a PC. A failed write is
fixed by running the update again.

```sh
sudo tools/update-card.sh /dev/sdX [dsos-rgds-plus.img[.gz]]
# or, from a build:  make update-card CARD=/dev/sdX
```

This rewrites the bootloader, the boot partition and the system, then reads them
back to check. The partition tables and `DSOS` are left alone, so your games,
saves, dumps and settings stay. It refuses a card whose layout differs from the
image's.

## Remote access

During development the image runs an SSH server (dropbear, with SFTP) and ewdb, an
adb-compatible daemon over USB. The first release image will keep only ewdb.

## Building

You need a Linux PC with Buildroot's usual host packages, and DSperate's source
checked out next to this repository as `../DSperate`. To use a checkout elsewhere,
set `BR2_PACKAGE_DSPERATE_SRCDIR`.

```sh
git clone --recurse-submodules https://github.com/beebono/OSperate
cd OSperate
make                  # native build into output/rgds-plus
make test-native      # the test scripts, against that build
```

The image is written to `output/rgds-plus/images/dsos-rgds-plus.img.gz`. Any
Buildroot target can be run as `make native-<target>`, for example
`make native-dsperate-rebuild`.

dsOS's container build also still works. Run `make docker` once, then
`make image`, `make image-dev` (the dev image, with test tools) and `make test`.
Images land in `out/`.

## Documents

- [docs/00-stock-survey.md](docs/00-stock-survey.md): what is in the stock firmware.
- [docs/01-mainline-research.md](docs/01-mainline-research.md): open replacements, and what mainline already supports.
- [docs/02-debug-serial.md](docs/02-debug-serial.md): the serial adapter and where the UART pads are.
- [docs/03-open-questions.md](docs/03-open-questions.md): decisions made and still open, including boot, sleep and updates.
- [docs/04-hardware-reference.md](docs/04-hardware-reference.md): what software sees on the RG DS+: displays, GPU, input, audio, power, LEDs, USB.
- [docs/05-supervisor-contract.md](docs/05-supervisor-contract.md): DSperate under `osperate-supervisor`.
- [LICENSES.md](LICENSES.md): every third-party component and firmware file in the image.

## Credits

[dsOS](https://github.com/slot-cfw/dsOS) by slot-cfw is the base. Board support
comes from [ROCKNIX](https://github.com/ROCKNIX/distribution) and
[BananaOS](https://github.com/JorreFog/BananaLinux), and
[ewdb](https://github.com/BrandonKowalski/ewdb) is by Brandon Kowalski.
