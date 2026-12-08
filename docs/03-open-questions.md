# Decisions and open questions

## Decided by the owner

- Target mainline Linux.
- Legally shippable is the bar, and a few redistributable firmware blobs are fine.
- OS first. The Slot-based dual-screen frontend and emulators come later.
- The owner runs on-device tests. No serial adapter; bring-up is done blind.
- Build on BananaOS and ROCKNIX board support. Both screens already run on mainline.
- The project is called dsOS.
- Ship ROCKNIX's `aw88166_acf.bin` as BananaOS does.
- Speed first for now (2026-11-06): falcon mode is allowed and automatic rollback is
  deferred; reflashing the card is the recovery until rollback is revisited.
- OSperate (2026-12-06): cards are updated from the PC, keeping DSOS (see Updates).

## Open

1. **DSperate.** Identify the emulator the owner means. Needed before the frontend
   work, not for the OS.

## Confirmed on hardware

Found on 2026-11-05 by running BananaOS 0.5.0 on the owner's RG DS+ and reading it
over SSH.

- No secure boot fuses block a mainline loader: BananaOS boots with mainline U-Boot
  2026.01 and the closed `rkbin` BL31 v1.45.
- No eMMC is fitted: the `sdhci` host at `fe310000` finds no device. Item 3 above no
  longer applies.
- The top screen is `DSI-2`, on DSI1 (`fe070000`, VP1), as BananaOS's SDL patch
  names it.
- The amps are AW88166, driven by mainline `aw88166` with `aw88166_acf.bin` from
  ROCKNIX's extra-firmware, marked proprietary there. Its redistribution right is
  still unknown.
- The VOP2 boot pause does not happen on Linux 7.2.7.
- 981 MB of RAM is visible.
- BananaOS boot baseline: about 9.5 s from pressing power to its menu by stopwatch.
  The arch counter reads 3.08 s at kernel start, so about 1 s passes before the
  counter starts and 3 s more before Linux runs. U-Boot loads a 10 MB uncompressed
  `Image` from FAT through extlinux. Linux reaches init at 1.2 s and BananaOS's menu
  at 5.5 s.

## dsOS first boot

dsOS 0.0.1 booted on 2026-11-05: both panels lit (top blue, bottom orange, bottom
first), logs and bootstage records written to the card. No Wi-Fi on this boot.
Times are seconds from the arch counter starting, from `boot.txt`.

| Stage | Ends at | Takes |
| --- | --- | --- |
| BootROM and DDR init, before U-Boot's timer | 0.33 | 0.33 |
| SPL | 0.70 | 0.37 |
| U-Boot proper start-up, driver model (`dm_f` 0.55) | 1.20 | 0.50 |
| U-Boot `board_init_r`, 0.12 of it Ethernet init for hardware the device does not have | 1.39 | 0.19 |
| U-Boot finding and reading the 14 MB LZ4 kernel (`main_loop` to `bootm_start`) | 3.04 | 1.64 |
| Unpacking the LZ4 kernel and starting it | 3.64 | 0.60 |
| Kernel to `init` | 4.96 | 1.32 |
| `dsos-panels` lighting both panels, one after the other | 7.73 | 2.77 |

About 7.7 s from counter start to both panels lit, so about 8.7 s from the button.
After the review fixes (panels lit in the background), the card is mounted and
logging at 1.47 s after kernel start, SSH starts at 1.54 s, `wlan0` appears at
1.67 s and the panels finish at 4.12 s. Wi-Fi had an address by the 55 s snapshot.

Lighting the panels with one non-blocking atomic commit per panel, instead of a
blocking legacy modeset each, lets both power-on sequences run at once: both panels
lit at 2.76 s instead of 4.12 s. Each panel's power-on still takes about 1.35 s, of
which 0.51 s is the two 255 ms waits in its init sequence.

adb works over the USB-C port: a configfs gadget with FunctionFS (`18d1:4ee7`)
served by ewdb's `ewdbd`, which replaced Buildroot's `adbd` 4.2.2, with a root
shell. `adb devices -l` shows `product:dsos model:RG_DS_Plus device:rgds-plus` and
the serial comes from the SoC. It speaks shell v2 (exit codes, separate stderr) and
`exec-out`, and `screencap` is `ewdbd screencap`, so `adb exec-out screencap -p`
works. Its config is `/etc/ewdbd.conf`; a copy at `dsOS/ewdbd.conf` on the card
overrides it. `adb shell input` is `ewdbd input`, which injects keys and touches
directly; `input text` goes through `ewdb-input --serve`, started at boot.

The green power LED (`pwm5`, pin GPIO0_C4) is lit by a two-register write in
SPL (`buildroot/board/rgds-plus/uboot-patches/`), about 0.4 s after the counter
starts instead of when Linux probes `leds_pwm`. Lighting it from a U-Boot
`preboot` command instead cost 0.16 s in `bootm`, with any preboot command at all,
including `echo`; the cause is not known, so `CONFIG_USE_PREBOOT` stays off.

Kernel log notes: no eMMC (expected), a GPT backup header warning on the first
boot only (the image is smaller than the card), and an `of_node_put` warning from the speaker sound card
during deferred probe.

## Falcon boot

SPL skips U-Boot proper. With the lid open it loads one FIT from sector 0x8000
(16 MiB) holding BL31, the gzip kernel and the Linux DTB, with `root=` and the
other bootargs written into the DTB's `/chosen`, and BL31 starts Linux with the DTB
in x0. With the lid closed at power-on it loads the U-Boot FIT at sector 0x4000
instead, and U-Boot boots extlinux's DEFAULT label from the boot partition. That is
the recovery path. Power to both panels lit is about 3 s by stopwatch, 1.94 s from
the counter at kernel start.

`adb reboot bootloader` also takes the U-Boot path. A flag in the PMU GRF boot mode
register does not work: the warm reset clears every PMU GRF `os_reg` before SPL
runs. The flag lives on the card instead, in sector 65535, the last sector before
the boot partition at 32 MiB, outside every partition and well past the falcon FIT
(about 7 MB from 16 MiB). ewdbd.conf maps `reboot.bootloader` to
`/usr/libexec/dsos/bootflag set && reboot`, which writes `DSOSUBOOT` padded with
zeros to that sector and reboots. SPL (`uboot-patches/0004`) reads the sector from
the card it booted from and, if it starts with `DSOSUBOOT`, loads the U-Boot FIT
whatever the lid. SPL never writes the card. Early in every boot rcS runs
`bootflag clear` in the background, which reads the sector and zeroes it only if it
holds the magic, so normal boots never write the card and the boot after the
U-Boot one is falcon again. `check-image.sh` fails a build whose image has
anything in that sector.

Without U-Boot proper the DTB has no `serial-number`, so `dsos-serial` rebuilds
U-Boot's serial from the OTP cpuid (16 bytes at 0x0a, CRC32 of the odd and even
bytes) and adb reports the same serial as before.

### Updates

OSperate updates a card from the PC (owner, 2026-12-06): the RG DS+ boots only from
the card, so a bad write is undone by writing again, and nothing on the device needs
to update itself. `sudo tools/update-card.sh /dev/sdX [image]` writes what the image
owns, the loader area (U-Boot, the falcon FIT and the boot flag sector, 32 KiB to
32 MiB), the boot partition and slot_a's squashfs, then reads them back. It leaves the
partition tables and DSOS alone, so the games, saves, BIOS dumps and dsOS/ settings
stay, and it refuses a card whose boot, slot_a, slot_b and DSOS do not start where the
image has them. `tests/update-card.sh` covers it.

slot_b and the boot partition's `b/` stay in the layout, unused: an A/B scheme under
falcon would need two FITs and SPL choosing between them from a record, which the PC
route does not need.

## Sleep

Deep sleep (`deep` in `/sys/power/mem_sleep`, PSCI system suspend through rkbin BL31 v1.45) works when two
things are out of the way first, as BananaOS also found for the first: the RTL8821CS driver (`rtw88_8821cs` and its
helpers, unloaded, then loaded again and Wi-Fi rejoined after the wake), and the adb gadget, unbound from
`fcc00000.usb` (with it bound the controller sometimes refuses with `-EAGAIN` and the suspend is aborted). With
Wi-Fi loaded the deep sleep hung on the way back: panels lit, nothing answering. Every kernel stage under
`pm_test` passed, so the hang is past Linux's part.

`/usr/libexec/dsos/sleep` does it: `sleep-hooks pre`, a sync, a 4-hour RTC alarm for a battery check, then deep sleep
again for as long as the lid stays shut (the `LID` line in `/sys/kernel/debug/gpio` reads `lo`), `s2idle` if deep
fails, and exit 3 at 5% or less on battery. Each sleep is a line in `dsOS/logs/sleep.log`. The frontend gets the
command as `DSOS_SLEEP`. Measured: a lid sleep of 190 s woken by the lid (irq 76); resume takes about 1.6 s, of
which the panels are 0.95 s and the empty SDIO bus of the Wi-Fi 0.54 s. `s2idle` also works (woken by the RK817
alarm in 10.8 s, about 2 s to resume).

## Card expansion

On first boot `grow` copies the DSOS volume into RAM, moves the GPT backup to the
end of the card, stretches DSOS to fill it, formats it FAT32 and copies the files
back. After `partx` the kernel no longer knows the partition name, so that boot
finds the card by its filesystem label. Measured on a 128 GB card: 252 MB became
118.8 GB with every file kept, and the next boot left the card alone.

## Still to confirm on hardware

- The headset microphone (the built-in one is covered in the hardware reference).
- Bluetooth pairing with a controller or headset.
- The `OTG` port as a USB host.
- UART pad locations, if serial is ever needed.
- Whether the CW2015 conflict still applies.
