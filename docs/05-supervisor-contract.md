# The supervisor and DSperate

OSperate runs DSperate as the handheld's only frontend. BusyBox init stays
PID 1; an inittab `::respawn:` entry runs `osperate-supervisor`, which starts
DSperate, waits for it, and decides what runs next from how it exited.

The split:

- **DSperate** does everything that has to save first: POWER OFF, POWER
  CYCLE, SWAP TO DS / DSi, and starting a game picked from the list. It
  flushes saves, writes what should run next, and exits with a code that
  says what it wants.
- **The supervisor** does what DSperate cannot do for itself: start it
  again in a fresh process, recover from a crash, and power off or reboot.

## Contract version 1

### What the supervisor passes in

| Variable | Value |
|---|---|
| `OSPERATE` | `1`, the contract version |
| `OSPERATE_RUN` | a writable directory (normally `/run/osperate`) for the handoff file |
| `OSPERATE_CONTROL` | the file descriptor of DSperate's end of the control socket (below); unset if none could be made |
| `OSPERATE_DISPLAY_GATE` | files, `:`-separated (set by `osperate-start`, passed through): DSperate loads its settings, BIOS and game, then waits before it opens the display until one of them exists, at most 10 s. OSperate gives `/run/dsos/logo-done` (`dsos-panels` has lit the panels, and played a boot logo to its last frame if the image has one) and `/run/dsos/panels-failed` |

DSperate uses the exit codes below only when both are set. Without them it
behaves as it does anywhere else: its menu rows restart it in place
(`execv`), and QUIT quits.

### Exit codes

| Code | Name | The supervisor then |
|---|---|---|
| 70 | `POWER_OFF` | powers the handheld off |
| 71 | `REBOOT` | reboots it |
| 72 | `RELAUNCH` | starts DSperate with the arguments in `$OSPERATE_RUN/next`, or the default command if that file is missing or empty |
| anything else | | treats it as a failure: logs it and starts the default command (the firmware), backing off if it keeps failing |

POWER CYCLE, SWAP and a game picked from DSperate's own list restart inside
DSperate's process (DSperate 30b8b3d8): the panels keep the last picture while
the next console starts, and the supervisor sees no exit. `RELAUNCH` now comes
from a DS console powering itself off back to the menu, or from every restart
when DSperate runs with `DS_RESTART=exec`.

Any other exit, including 0, a nonzero code or a signal, means DSperate
stopped on its own. The supervisor never shuts the handheld down for it.

### `$OSPERATE_RUN/next`

One argument per line, UTF-8, `\n`-separated, without `argv[0]`: the
supervisor runs its own DSperate binary with them. DSperate writes it to a
temporary name and renames it into place before exiting with 72. The
supervisor deletes it before every start, so a stale file never applies to
the next exit.

### The control socket

`OSPERATE_CONTROL` is DSperate's end of an `AF_UNIX` `SOCK_SEQPACKET`
socket pair, made fresh for every run. DSperate sends one request as one
packet and waits for the one-packet reply. The supervisor answers any other
request with `unknown`.

| Request | What the supervisor does | Reply |
|---|---|---|
| `suspend` | `sync`, then the sleep state into `/sys/power/state` (`--sleep-state`: `mem` by default, `freeze` for s2idle), which returns once the handheld wakes | `resumed`; `battery-low` if it woke with the battery too low to go on (a `--suspend` command's exit status 3: dsOS's sleep, waking every 4 hours (every 5 minutes while charging), finds 5% or less); `failed` if it could not suspend |

| `wifi-scan` | runs the `--wifi` command as `CMD scan` | `ok`, then a line per network, strongest first: signal in dBm, `open`/`wpa`/`wep`/`sae`/`eap`, the SSID, tab-separated; or `failed<tab>radio` |
| `wifi-join`, then the SSID, the passphrase and the scan's security word, a line each | runs `CMD join` with those three lines on its input | `joined<tab>ADDRESS`; or `failed<tab>` and `passphrase` (not one WPA can take), `auth` (turned down), `timeout`, `dhcp` or `radio` |
| `wifi-status` | runs `CMD status` | `connected<tab>SSID<tab>ADDRESS`, or `off` |

| `card-status` | runs the `--card` command as `CMD status` | `mounted<tab>MOUNT POINT`, or `none` |
| `card-eject` | runs `CMD eject`: sync, then unmount the second slot's card | `ejected`; `none` if no card was mounted; `failed<tab>busy` if a file on it is open (the running game) |

The Wi-Fi requests are answered only with `--wifi CMD` (dsOS's is
`/usr/libexec/dsos/wifi`); without it they are `unknown`. The command's
output is the reply, so the format is the command's. An SSID is written the
way `wpa_cli` prints it (`\xNN` for bytes that are not printable ASCII), so
it is always one line, and it goes back to `wifi-join` unchanged. A network
that was joined is kept in the card's `dsOS/wifi.conf`, which is what boot
starts Wi-Fi from; a join that fails puts the file back as it was. The
passphrase is never logged. A scan takes about four seconds and a join up to
half a minute; the supervisor answers nothing else meanwhile.

The card requests are answered only with `--card CMD` (dsOS's is
`/usr/libexec/dsos/card`). A card put in the second slot is mounted at
`/mnt/sdcard2` by udev (`90-dsos-card.rules`), or by rcS if it is in at boot:
FAT32, exFAT or ext4, the first partition that mounts. The boot card is never
taken for one. DSperate lists the games in its `Roms/` folder (`paths.games_extra`
in `dsperate.ini`; `Roms/NDS` too) beside the main card's, reads the list again
each time it comes up, and offers EJECT SD CARD 2 on its OPTIONS page while a
card is mounted. Saves and states stay on the main card. A card pulled without
being ejected is unmounted when the kernel reports it gone; FAT is mounted
`flush` for that case.

DSperate raises its Wi-Fi page, which sends these, when the console looks
for a Nintendo Wi-Fi USB Connector: the button of that name in a DS game's
Nintendo WFC settings and in the DSi's Internet settings. The console then
probes for the connector's network (`NWCUSBAP`), which nothing else does.

The supervisor only carries out the suspend. When to suspend is DSperate's
decision, because only DSperate can see the console. The sequence:

1. **The trigger.** The lid closes (the hall sensor), or the power key gets
   a short press. A press closes the console's lid without the real one.
2. **The guest gets its lid closed.** It plays its lid sound and goes to
   sleep (the ARM7's sleep halt).
3. **The wait.** DSperate waits until the guest is asleep, then another
   200 ms for the queued audio to drain. A game that stays awake under a
   closed lid (Duck Amuck is played that way) keeps running with both
   backlights off: it gets 2 minutes, counted again each time it answers a button
   press with a new sound (one started within a second of the press), and suspends at once if it goes to sleep in the
   meantime. After a power-key press, a game that never sleeps gets
   3 seconds.
4. **The request.** It sends `suspend`, then waits for the reply.
5. **On waking,** DSperate resyncs the console's clock and reopens the lid
   it closed for a power-key press. With the hall sensor, the real lid
   decides: if it is still shut, the handheld goes back to sleep. Power-key
   events right after waking are ignored until the key is released, so the
   press that woke the handheld does not put it back to sleep.

Some wakes never reach DSperate: dsOS's sleep (`/usr/libexec/dsos/sleep`)
handles them and suspends again before it answers, so the console stays
asleep and no frame runs.

- **The charger going in or out** wakes the handheld. Under a shut lid, or
  after a power-key sleep, the sleep sets the amber charge LED from the
  battery's state and goes back to sleep. (The kernel's `battery-charging`
  trigger follows a moment too late for that, so the sleep takes the LED
  from it for as long as it lasts and gives it back at the end.)
- **The alarm.** While the battery charges it is set 5 minutes ahead, so the
  LED goes out soon after the battery is full; otherwise 4 hours ahead, for
  the battery check. Either way the handheld sleeps on, unless the battery
  is at 5% or less (`battery-low`).

Holding the power key for 2 seconds is POWER OFF (exit 70). The kernel's
wake sources (the hall sensor, the power key) are the OS image's to set up.

On the RG DS Plus (RK3566), deep sleep (`mem` with `mem_sleep` = `deep`)
wakes on the lid only if the lid pin has no hardware debounce. gpio-keys
turns it on by default (5 ms). The GPIO0 debounce clock runs off the 24 MHz
oscillator, which deep sleep stops, so the debounced input freezes and the
lid opening never reaches the wake logic. The power key wakes it regardless,
through the PMIC's level interrupt. The image's device tree sets
`debounce-interval = <0>;` on `gpio-keys-hall/lid-switch`. A hall sensor's
output is clean. Without that, use `--sleep-state freeze`.

### What DSperate does under the supervisor

- **QUIT** reads **POWER OFF** and exits with 70.
- **POWER CYCLE**, **SWAP TO DS / DSi**, a game picked from the no-dumps
  game list, and **RESET** of a game picked from the firmware's list write
  `next` and exit with 72.
- **A DSi powering off** (its power button, the DSi Menu's power-off)
  exits with 70.
- **A DS powering off** goes back to the supervisor's own command, with 72
  and no `next`: a DS has no power-off of its own, so it is the firmware's
  programs closing (PictoChat, Download Play, the settings), which a real
  DS does by turning itself off. The saves and the firmware's settings are
  written first.
- **A DSiWare title that exits** (the DSi soft reset that would otherwise
  quit) goes back to the menu the session started from, with 72.

`loader.console` (`off | ds | dsi`) is separate: it decides whether POWER
CYCLE and SWAP are offered and which menu a start with no game named
boots. OSperate's config sets it to `ds` or `dsi`.

### What the supervisor does

```
osperate-supervisor [options] -- /usr/bin/dsperate ARGS...
```

- **The default command** after `--` is what runs at boot and after a
  failure. OSperate's is `dsperate --fullscreen --dual-window --config ...`,
  which boots the menu `loader.console` names.
- **Before each start:** it deletes `next` and rotates the log once the log
  passes 1 MiB, keeping one old copy. Then it starts DSperate with the two
  variables set, its output appended to the log.
- **Failures:** three failed runs in a row that each lasted under 30
  seconds start a backoff, from 2 seconds doubling to 30. The waits don't
  count as run time, so a crash loop stays slowed. A run of a minute or more
  clears it, and so does a failure after a long run.
- **SIGTERM / SIGINT** (init shutting down): it passes the signal on to
  DSperate, waits up to 10 seconds for it to save and exit, and then exits
  itself without powering off. The shutdown is init's.
- **Power off and reboot:** these run `poweroff` and `reboot` (BusyBox),
  which `--poweroff CMD` and `--reboot CMD` override (tests use this).

## Sound

The image's ALSA configuration defines two PCMs, `speaker` and
`headphones`. Under the supervisor (`audio.jack = auto`), DSperate opens
whichever matches the headphone jack: the sound card's
`SW_HEADPHONE_INSERT` switch, ignoring any on a game pad. When the plug has
been still for 250 ms, DSperate reopens its output on the other PCM. On the
RG DS Plus these are two separate sound cards, so the program that holds the
stream has to move it; no sound server runs to do that. The volume is
DSperate's own, in software, and the image leaves the codec's mixer at full.
