# Troubleshooting

## Start

| Symptom | Cause | What to do |
| --- | --- | --- |
| Windows starts, no menu | The firmware put Windows first again | `menu.ps1 always -Drive M`, and check the `BootNext` block, [boot-menu.md](boot-menu.md) |
| Windows: `INACCESSIBLE_BOOT_DEVICE` after partitioning | Damaged partition table, probably a doubled partition ID | Ubuntu stick: put the saved table back with `sfdisk` |
| Menu file or kernel "not found", MACBOOT looks empty | Windows has encrypted the partition | `manage-bde -off M:` and set `PreventDeviceEncryption`, [install.md](install.md) |
| Kernel panic very early | The interrupt handler is installed too late | `apply-patches.sh all` after `3-prepare.sh`; it must say `fixed` or `already fixed` |
| Black screen, or stuck before the desktop | | "macOS safe", then "macOS safest" |
| Restart hangs for 10 to 15 s | A device stays busy forever, usually a missing Apple module | Unplug USB devices. For details set `kTrace` in `MedionUsbSettle.h` to true, build, and look for `[medion-busy]` in the kernel log |

## In macOS

| Symptom | What to do |
| --- | --- |
| Everything is slow, fans are loud | You are in a safe entry |
| Coarse picture, tiny pointer, right and bottom edges are wrong | System Settings > Displays, choose the Retina mode. Otherwise `screen-reset.sh` |
| The brightness changes by itself, above all after sleep | Patch 0043 is missing. Until you have it: System Settings > Displays, turn automatic brightness off. Test: `brightness.sh` |
| Bluetooth is dead after sleep | Patch 0041 is missing |
| The screen lock does not ask for the password right after opening the lid | That is a macOS setting: System Settings > Lock Screen, the default is 5 minutes |
| Wrong date, websites fail | Clock offset, [boot-menu.md](boot-menu.md) |
| Wi-Fi finds nothing | `wifi.sh` |
| Tapping does nothing, pressing works | `tap.sh`, then log out and in |
| No sound, YouTube stops at 0:00 | `sound.sh`: without the sound service video does not play either |
| Sound plug-in is refused | It must contain **arm64e**, not only arm64 |
| Headphones crackle | `delay.sh 82`, then 81 |
| No camera | The hardware switch on the laptop. Then `camera.sh` |
| Videos make the laptop warm | `video.sh`, then restart the browser. `sysctl debug.x1e_vpu_status`: is `dec=` counting up? |
| Wrong colours or stripes in videos | `sudo touch /private/var/db/x1e-vtpv-direct-disabled`, restart, and please report it |
| A phone or another device cannot find the laptop, but headphones work | Bluetooth Low Energy, [patches.md](patches.md#bluetooth-low-energy) |
| Netflix fails in Safari | Use Vivaldi. Safari needs a device identity of a real Mac, and this project does not fake one |
| An app crashes with "AIR compile failed" | Build the graphics driver with `patches/nativemetal` |
| Screen stays dark after opening the lid | Wait 40 s, press a key. If it happens again: `sudo sysctl debug.x1e_sleep_enable=0` after each start, and please report it with the log |
| A USB device is missing after waking | Plug it in again. `sudo bash ~/medion/usb-check.sh` tests two sleeps in a minute and writes a report |
| Music or a download stops when the lid closes | That is sleep. `sudo sysctl debug.x1e_sleep_enable=0` keeps the laptop running, only the screen goes dark |
| "The installer can not be opened", error -36 | Kernel patch 0004 is missing |
| macOS freezes on battery | Add `x1e-link-save=0` and please report your SSD model |

If it freezes completely, hold the power button for 10 seconds. The next start is a normal one.

## Reading the log from Windows

The kernel writes its log to the end of the iSC partition. After a failed start, in Windows as administrator:

```powershell
python -I scripts\windows\read-log.py 8 > log.txt     # 8 = number of the iSC partition, see Get-Partition
```

It holds the last start only, so read it before you start macOS again. Remove addresses and serial numbers before you share it. Lines of this port begin with `[medion-...]`.

## Things that cost us the most time

- **Never let Windows create or change partitions** on the internal SSD for this project.
- Physical hints beat theories: two days of "no camera" began with a switch on the case.
- "No device found" can mean that macOS found it and is waiting for a module. Look for busy services.
- A setting that is accepted is not a setting that works. Measure, and switch it back to see if the effect goes away.
- Change one thing per kernel, and always keep the last good one in the menu.
