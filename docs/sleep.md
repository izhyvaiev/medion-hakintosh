# Sleep and closing the lid

**State on 31 December 2026: works.** Close the lid and the laptop sleeps, open it and it wakes. Asleep it needs about **1.7 W**, so a full battery loses roughly 3.5 % an hour.

| Situation | What happens |
| --- | --- |
| Lid closed | Deep sleep: all cores but one are off, every device rests. Opening the lid wakes |
| Sleep from the Apple menu, lid open | Light sleep. A key, the touchpad or the power button wakes. Needs clearly more power |
| Lid closed during light sleep | Wakes for a moment and goes on to deep sleep |
| First minute after the start | Sleep is still off. It switches itself on when all drivers are up |

Closing the lid stops music and downloads, as on any MacBook.

## Measured

One laptop, macOS 27.3 (26C62), charger unplugged, nothing plugged in, Wi-Fi connected.

| Test, 30 December 2026 | Power asleep |
| --- | ---: |
| Lid closed for 108 minutes, one sleep, 392 mAh used | **1.7 W** (1.4 to 2.0, the battery counts in steps of 66 mAh) |
| Six sleeps of 40 s: everything but USB rests | 3.9 to 4.1 W |
| Same test, USB rests as well | 1.87 to 1.95 W |

The short sleeps alternated between both settings and used an earlier kernel that also lowered memory and bus clocks through the power controller (`debug.x1e_sleep_rpmh_mask=1350`). The kernel here leaves that off, and that is how the 108 minutes were measured.

After every sleep the picture, sound, Bluetooth, webcam, USB and Wi-Fi came back; Wi-Fi needs 5 to 8 s. Short sleeps by lid were also tested with the charger connected.

**Not tested:** a disk or stick plugged in during sleep, more than two hours at a time, external screens.

## What made the difference

1. **The lid.** The sensor was only read for sleep, so macOS never heard about it (patch 0018).
2. **Everything has to rest.** Stopping the cores alone left 4 to 6 W. Screen supply, graphics, video, sound, Wi-Fi and Bluetooth each give back their clocks (0020).
3. **USB was the biggest single item: 2 W.** Camera, internal hub and USB-C stayed fully awake although their controllers were stopped. The links must go to U3 *before* the controller stops, and the PHYs need permission to suspend (0021).
4. **An empty USB-C port is not free.** Its SuperSpeed PHY and the retimer chip keep their supplies until somebody switches them off.

## Switches

Read with `sysctl NAME`, change with `sudo sysctl NAME=VALUE`, until the next start. If something does not come back after waking, switch its part off and try again.

| Name | Default | Values |
| --- | --- | --- |
| `debug.x1e_sleep_enable` | 1, a minute after the start | 0 = no sleep, the lid only turns the screen off |
| `debug.x1e_lid` | 2 | 0 ignored, 1 panel light off, 2 also tell macOS |
| `debug.medion_usb_u3`, `debug.medion_usb_susphy` | 7 | sum of 1 camera, 2 USB-C, 4 internal hub |
| `debug.medion_usbc_phy`, `debug.medion_retimer_rest` | 1 | 0, 1; only act while USB-C is empty |
| `debug.medion_panel` | 2 | 1 screen supply, 2 also the backlight driver |
| `debug.medion_clocks`, `debug.medion_dispcc`, `debug.medion_sound` | 2 | 0 to 2 |
| `debug.medion_adsp`, `debug.medion_ec` | 1 | sound processor and board controller are told about standby |
| `debug.medion_rail_release` | 2 | supplies of the video unit when it is off |
| `debug.x1e_wifi_m3_sleep`, `debug.x1e_gpu_sleep_clk`, `debug.x1e_vpu_sleep_mode`, `debug.x1e_dpu_sleep_mode` | 1 | 0, 1 |
| `debug.x1e_bt_sleep_mode` | 2 | 0 to 2 |
| `debug.x1e_sleep_pd_mode`, `debug.x1e_sleep_pdc_mode` | 4, 3 | 4 = deep sleep, 3 = the lid can wake it |
| `machdep.x1e_sleep` | | text: number of sleeps, last reason, duration |

Test it on your laptop: `sudo bash ~/medion/sleep.sh`, about 5 minutes and one long sleep.

> [!CAUTION]
> Never set these bits of `debug.x1e_sleep_rpmh_mask`: `0x10` (black screen until restart), `0x80` and `0x800` (immediate restart).

## Known problem

After waking, the internal USB hub with the fingerprint reader behind it sometimes fails to answer and comes back at the next sleep. The reader has no driver anyway, and camera and USB ports were not affected.

## Medion compared with the Yoga Slim 7x

Most of the sleep work was done on the Yoga. These points differ or had to be checked:

| Part | Medion |
| --- | --- |
| Lid sensor | GPIO 92, closed = 0, as on the Yoga |
| Keyboard, touchpad interrupt | GPIO 67, GPIO 3, as on the Yoga |
| Board controller | I2C controller at **0xB94000**, address 0x76, register 0x23: 1 = standby, 0 = end. Windows calls this bus I2C6; the block at 0xB98000 is a different one, and touching it with its clock off is a kernel panic |
| Screen supply | **GPIO 54**, backlight driver on PMC8380 no. 3 GPIO 4. GPIO 70 is the Yoga's screen supply; don't touch it here |
| Link training after the supply was off | Always needed. "All lanes locked" is reported too early, and the picture is blue noise |
| USB-C retimer | PS8830; reset and three supplies are PMIC GPIOs. Its three registers must be written back |

## How far others are

| Machine | System | Power asleep |
| --- | --- | ---: |
| Medion 14 S1 Elite | Windows 11, 64 sleeps, 268 h | **0.18 W** |
| ASUS Vivobook S15 | Linux, [x1e-sleep](https://github.com/justririll/x1e-sleep) | 0.17 to 0.25 W |
| Galaxy Book4 Edge 14 | Linux, [omarchy-pkgs #7114](https://github.com/omacom/omarchy-pkgs/issues/7114) | 0.26 W |
| Yoga Slim 7x, X1E-78-100 | macOS 26C60, [#29](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/29) (draft) | 1.25 to 1.36 W |
| **Medion 14 S1 Elite** | **macOS 26C62, this repository** | **1.7 W** |
| Yoga Air 14s, X1P-64-100 | macOS 26C60, [#208](https://github.com/sqlsec/Snapdragon-Hackintosh/issues/208) | 1.8 W |

Figures from the linked authors, except the two Medion rows. The gap to Windows: the chip's main supplies (cx, mx) and the memory never reach their sleep state here. The counters of the power controller (`aosd`, `cxsd`, `ddr`) stay at 0. That is the next step.
