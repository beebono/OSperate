# RG DS+ hardware reference for frontends

What a dsOS frontend sees on the RG DS+, measured on the owner's device in
November 2026 unless marked otherwise. Event device numbers can change between
kernels; find devices by name.

## Displays

| Screen | DRM connector | Mode | Touch |
| --- | --- | --- | --- |
| Top | `DSI-2` (DSI1, VP1) | 1024x768, 59.9986 Hz | none |
| Bottom | `DSI-1` (DSI0, VP0) | 1024x768, 59.9986 Hz | Goodix GT911 |

Both are on `/dev/dri/card0` (`rockchip-drm`). `/dev/dri/card1` and
`/dev/dri/renderD128` belong to the GPU. At boot `dsos-panels` lights both panels,
then drops DRM master and keeps its framebuffers alive, so a frontend can take
master and set its own modes. A frontend that opens the first connector without
naming it gets the bottom screen.

Both panels ask for 62.77 MHz and get 62769231 Hz (816 MHz / 13, `dclk_vop0` and
`dclk_vop1` in `/sys/kernel/debug/clk/clk_summary`). With the panel maker's front porches
(120 and 16: htotal 1304, vtotal 800) that is 60.1699 Hz. `dts-patches/0003` moves them to
127 and 14 (htotal 1311, vtotal 798), 59.9986 Hz, the smallest change within 0.002 Hz of 60
that keeps every number's digit count, as BananaOS's `banana-panel-tune` chooses.

Light both panels in one non-blocking atomic commit per panel, or both at once:
each panel's power-on takes about 1.35 s and a blocking modeset per panel doubles
that.

## GPU

Mali-G52 r1 through Arm's libmali (g29p1, as ROCKNIX ships it) on the `mali_kbase`
kernel driver: EGL on GBM, OpenGL ES 3.2 and Vulkan 1.1 (the Vulkan loader finds
libmali's ICD). `mali_kbase` is loaded in the background at boot. Panfrost is not
built: DSperate's Vulkan raster and present run several times faster on libmali
than on PanVK.

## Input

The device tree is ROCKNIX's: the buttons are `gpio-keys`, the stick the mainline
`adc-joystick`. Find devices by name; the names below are the device tree's nodes
and are still to be confirmed on the device. Read them without `EVIOCGRAB`: the OS
may read the same devices for the lid and power key.

| Control | Device | Event |
| --- | --- | --- |
| A, B, X, Y | `gpio-keys-control` | `BTN_EAST`, `BTN_SOUTH`, `BTN_NORTH`, `BTN_WEST` |
| D-pad | `gpio-keys-control` | `BTN_DPAD_UP`, `BTN_DPAD_DOWN`, `BTN_DPAD_LEFT`, `BTN_DPAD_RIGHT` |
| L1, R1, L2, R2 | `gpio-keys-control` | `BTN_TL`, `BTN_TR`, `BTN_TL2`, `BTN_TR2` |
| Start, Select | `gpio-keys-control` | `BTN_START`, `BTN_SELECT` |
| Anbernic logo key | `gpio-keys-control` | `BTN_MODE` |
| Stick presses | `gpio-keys-control` | `BTN_THUMBL`, `BTN_THUMBR` |
| Back | `adc-keys-home` | `BTN_BACK` |
| Play | `adc-keys-play` | `KEY_PLAYPAUSE` |
| Stick | `adc-joystick` | `ABS_X`, `ABS_Y`, ADC range 98 to 856 |
| Volume up, down | `gpio-keys-volume` | `KEY_VOLUMEUP`, `KEY_VOLUMEDOWN` |
| Lid | `gpio-keys-hall` | `SW_LID`, 1 closed, 0 open |
| Power key | `rk805 pwrkey` | `KEY_POWER` |
| Headphone jack | `rk817_hp Headphones` | `SW_HEADPHONE_INSERT`, 1 in |

### Touch

`Goodix Capacitive TouchScreen`, bottom screen only. Multitouch protocol B,
`ABS_MT_POSITION_X` 0 to 1023 and `ABS_MT_POSITION_Y` 0 to 767, mapping directly
onto the bottom panel's pixels with no rotation or flip:

| Tap | X | Y |
| --- | --- | --- |
| Top-left corner | 30 | 65 |
| Top-right corner | 975 | 85 |
| Bottom-left corner | 35 | 745 |
| Bottom-right corner | 1012 | 748 |

## Audio

| Card | ALSA id | Device | Output |
| --- | --- | --- | --- |
| 0 | `rk817hp` | `hw:0,0` | Headphones, and the microphone for capture |
| 1 | `aw88166` | `hw:1,0` | Both speakers, two AW88166 amps |

ALSA's `default` device is the speakers (S16_LE, 2 channels, 48 kHz, through `plug`)
and captures from the codec, set in `/etc/asound.conf`. Open the speakers at S16_LE, 2 channels, 48 kHz. BananaOS measured that the amps
play 48 kHz whatever the I2S is set to, so other rates play at the wrong speed;
resample to 48 kHz.

Speaker volume is `Left PCM Playback Volume` and `Right PCM Playback Volume` on
card 1, an attenuation: 0 is the loudest and 1023 is mute. dsOS restores both to
0, full level, at boot, from `dsOS/asound.state` on the card if present, otherwise
`/etc/dsos/asound.state`, so a frontend's own software volume covers the whole
range. Slot scales samples itself and leaves the amps alone.
BananaOS's `usr/libexec/banana/volume` holds a 101-step table from percent to
attenuation.

The built-in microphone is on the codec's left channel; the right channel
carries only noise. It needs three things the mainline rk817 driver does not do
on its own:

- **The codec's DAC must have run once since boot.** Until then the microphone
  reads about 33 dB low, little more than the ADC's own noise (a flat -71 dBFS),
  and gain only makes that noise louder. The sound plays on the amps, so nothing
  else starts the DAC unless headphones are used. `rcS` plays a tenth of a
  second of silence on `hw:rk817hp` after the mixer restore. Once the DAC has
  run, `DDAC_POPD_DACST` (PMIC register 0x30) reads 0x04 or 0x06 instead of 0x02.
  The state survives a deep sleep (checked 2026-12-07), so resume needs nothing.
- **`Mic Capture Gain` latches when the capture path powers up.** A change while
  a capture is open does nothing until the next open. dsOS restores it to 10
  (+12 dB, the vendor default). At that gain, speech reaches about -9 to -6 dBFS
  at its peaks.
- **`AMIC_CFG1` (0x28) = 0x30,** the vendor driver's value, cancels the ADC's DC
  offset (about -430 LSB at 0 dB, -1750 at +12 dB). The board's kernel patch
  `0002` writes it at codec init.

`Mic Capture Gain` is the codec's analog PGA, from -18 to +27 dB in 3 dB steps.
`Master Capture Volume` is a digital attenuation and is already at 0 dB, its top.

The right amp (`2-0035`) logs `check pll lock fail` and `device start failed` on
every stream start, on dsOS and BananaOS alike, and plays anyway. Both speakers
were heard at the same level with the same tone. Ignore the messages.

The OS switches outputs when headphones go in. `dsos-jack` watches
`SW_HEADPHONE_INSERT` on `rk817_hp Headphones`, and `audio-route` rewrites
`/run/dsos/asound.conf` (which `/etc/asound.conf` links to) so the default pcm plays
on `rk817hp` with headphones in and on `aw88166` without. A program that is already
running sees the change only if `ALSA_CONFIG_PATH` names that file and it reopens the
pcm; the frontend gets `ALSA_CONFIG_PATH` from dsOS, and Slot reopens when the jack
changes. Tested on hardware: output follows the jack both ways. The jack pin also
shows as `Headphone detection` in `/sys/kernel/debug/gpio`, high with headphones in;
dsOS mounts debugfs for frontends that read it.

## Bluetooth

RTL8821CS Bluetooth on `uart1` through `hci_uart` and `btrtl`, firmware
`rtl_bt/rtl8821cs_fw.bin` and `rtl8821cs_config.bin` (version 0x75b8f098).
Off by default. A `dsOS/bluetooth.on` file on the card turns it on at boot:
`/usr/libexec/dsos/bluetooth up` loads `hci_uart`, starts the D-Bus system bus
and `bluetoothd`, and BlueZ powers the controller (`AutoEnable=true`). The
controller is named `dsOS`. `bluetooth down` stops it and unloads the driver,
which cuts the chip's Bluetooth power.

Frontends talk to BlueZ over D-Bus. Pairings live in `/run/dsos/bluetooth` and
are lost at power off; keeping them on the card is still to do. `bluetooth up` also
loads `hidp` and `hid-nintendo`, which are modules and would not load on their
own: the OS has no udev. `UHID` and the PlayStation, Xbox and Sony HID drivers
are built in.
Scanning found 50 devices in 15 s. Pairing a controller or headset is not yet
tested; the owner has none at hand.

## Power

| Path | Meaning |
| --- | --- |
| `/sys/class/power_supply/battery/status` | `Charging`, `Discharging` or `Full` |
| `/sys/class/power_supply/battery/capacity` | percent |
| `/sys/class/power_supply/battery/voltage_avg` | microvolts; there is no `voltage_now` |
| `/sys/class/power_supply/battery/current_avg` | microamps, negative while discharging; there is no `current_now` |
| `/sys/class/power_supply/battery/charge_now`, `charge_full` | microamp hours; full and design are both 4247000 |
| `/sys/class/power_supply/charger/online` | 1 on USB power, 0 on battery |

Measured idle draw on battery: about 570 mA with both panels at half brightness,
Wi-Fi and Bluetooth on, nothing rendering. That is roughly 7 hours from full.

## Backlights and LEDs

| Path | Range | What |
| --- | --- | --- |
| `/sys/class/backlight/backlight0/brightness` | 0 to 1666, boots at 833 | bottom screen |
| `/sys/class/backlight/backlight1/brightness` | 0 to 1666, boots at 833 | top screen |
| `/sys/class/leds/green:power` | 0 to 255 | power light; lit in SPL, then by Linux |
| `/sys/class/leds/red:status` | 0 or 1 | the same window as the power light, shows red over green |
| `/sys/class/leds/amber:charging` | 0 to 255 | a separate light below the power light |

## USB

| Port | Controller | Role |
| --- | --- | --- |
| `DC/USB` | DWC3 at `fcc00000`, device mode | charging, and adb (`18d1:4ee7`, FunctionFS) |
| `OTG` | EHCI at `fd800000` | host, presumably; not yet tested, no USB device at hand |
