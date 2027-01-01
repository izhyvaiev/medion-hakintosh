# Power saving

On battery the kernel saves power by itself; on the charger everything is as before. **Nothing is capped:** parts sleep only while they have nothing to do, and the processor (3.4 GHz) and graphics (1250 MHz) still reach full speed.

## Measured

Current and voltage from the battery's own meter: 60 s to settle, then 30 s average. One laptop, 29 December 2026, empty desktop, charger unplugged. The steps add up from top to bottom.

| Step | Power | Saved |
| --- | ---: | ---: |
| Clocks follow the load, core sleep | 8.7 W | |
| + Wi-Fi power save | 8.3 W | 0.4 |
| + Wi-Fi link sleep (ASPM L1) | 7.8 W | 0.5 |
| + SSD sleep states (APST) | 7.6 W | 0.2, within the noise |
| + SSD link sleep (ASPM L1) | 6.3 W | **1.4** |
| + processor cluster sleep | 6.0 W | 0.3, within the noise |
| + graphics power-off | 5.9 W | nothing, so it stays off |
| First step again, as a cross-check | 8.9 W | |

At 5.9 W the 49 Wh battery would last about 8 hours; that is a calculation, not a test.

### Video

YouTube in Vivaldi, 1080p, not full screen, Bluetooth headphones connected.

| State | Power |
| --- | ---: |
| Without the patches | 24.7 W |
| Clocks follow the load (0010) | 13.7 W |
| Everything: decoding on the chip, no copies, video unit off in pauses, SSD and Wi-Fi sleep | **10.2 W** |
| The same with patches 0024 to 0043, full brightness, 1 January 2027 | **9.7 to 10.0 W** |

The 10.2 W figure is from 30 December 2026: 60 s to settle, 120 s average, readings between 9.9 and 10.6 W. The video had 25 pictures per second; the chip delivered 3001 of them, none was copied. A video with 60 pictures per second will need more. The rows are different videos on different days, so read them as a direction and not as an exact comparison. Windows needs 6.0 W for the same, measured with its own energy meter at full brightness, so there is still room.

**What patches 0024 to 0043 save:** 0.35 to 0.50 W, from four runs on 1 January 2027 that switched between the old and the new settings while the same video played.

| Brightness | New settings | Old settings |
| --- | ---: | ---: |
| Full | 9.7 to 10.0 W | 10.2 to 10.4 W |
| Half | 8.9 W | 9.2 W |
| Minimum | 8.3 W | 8.7 W |

The saving comes from memory and graphics no longer running at top speed because a video plays (0026), from empty USB ports (0029) and from the AirDrop radio (0032). The video unit's own clock (0027) and keeping light work on one processor cluster (0028) saved nothing, so both are off. Pausing background programs changed nothing measurable either.

> [!TIP]
> Before you compare two runs, look at `sysctl debug.x1e_brightness`. Ours differed by up to 1 W and we searched for the reason in the kernel, but macOS had changed the brightness (see patch 0043). The first three minutes after a start also need more, up to 13 W.

Afterwards, with everything automatic: 1.2 GB of random data written, caches dropped and read back with pauses in between, identical three times; no lost packets.

## Good to know

- The link sleep counters used to read 0 because the driver looked in the wrong register block. Since patch 0021 `debug.x1e_nvme_power` and `debug.x1e_wifi_power` show real numbers: both links reach L1.2.
- With the lid closed the laptop sleeps at about 0.54 W, see [sleep.md](sleep.md).
- On battery the processor needs about ten steps to full speed for sudden background work, and three while you type or move the pointer.
- The first Wi-Fi answer after a pause can take a little longer.
- The kernel log goes to the SSD once a minute instead of 512 KB every 3 seconds. After a hard freeze the last minute is missing.

## Switches

Read with `sysctl NAME`, change with `sudo sysctl NAME=VALUE`, until the next start.

| Name | Values |
| --- | --- |
| `debug.x1e_saver` | 0 off, 1 always, **2 on battery**. All the others follow it |
| `debug.x1e_idle_state` | 0 plain wait, 1 core sleep, 2 core and cluster |
| `debug.x1e_wifi_ps` | 0, 1 |
| `debug.x1e_wifi_aspm`, `debug.x1e_nvme_aspm` | 0 off, 1 L1, 2 L1 with substates |
| `debug.x1e_nvme_apst` | 0, 1 |
| `debug.medion_lean` | sum of 1 memory, 2 graphics boost, 4 graphics clock thread; 7 |
| `debug.medion_usb_rest` | sum of 2 USB-C, 4 USB-A, while nothing is plugged in; 6 |
| `debug.medion_usb_poll`, `debug.medion_sound_idle` | 1 = fewer wake-ups while nothing happens |
| `debug.x1e_wifi_awdl_idle_ps` | 1 = AirDrop's radio only on demand |
| `debug.medion_video`, `debug.medion_core_span` | 0, they saved nothing |
| `debug.medion_memory`, `debug.x1e_brightness` | show memory speed in milliseconds, brightness in percent |
| `debug.x1e_vpu_status` | text: `direct=` and `copied=` pictures, state of the video unit |
| `debug.x1e_wifi_power`, `debug.x1e_nvme_power`, `debug.x1e_idle_stats` | text with the current state |

Boot argument `x1e-link-save=0` keeps SSD and Wi-Fi sleep off for good. Try it first if your SSD is another model and macOS freezes on battery.

## Measure it yourself

`sudo bash ~/medion/power-check.sh` takes two minutes and compares real data. `sudo bash ~/medion/power.sh` measures each step, about 12 minutes. Save your work before both. `sudo bash ~/medion/video-power.sh` measures while a video plays, about 3 minutes; the video has to be longer than that.
