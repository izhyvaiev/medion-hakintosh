# What each patch does

Applied by `scripts/build/apply-patches.sh` to fixed versions: Snapdragon-Hackintosh `c0d3d987`, first the Acer patches 0001 and 0004 to 0006 from their author's repository at `b3774de`, then these. The result is exactly the source of the kernel in daily use.

## `snapdragon-hackintosh/`

| Patch | Problem | Cause and fix | Switch off |
| --- | --- | --- | --- |
| 0001 Medion port | | Panel 2880x1800 at 60 Hz, firmware folder, menu. Checks the firmware's panel mode before it changes anything | `x1e-medion-native=0` |
| 0002 menu search | "Exit" ends on the firmware screen, not in Windows | Entries can find their file on another volume | |
| 0003 webcam | No camera; USB sticks do not mount; restart hangs for 15 s | See below | `x1e-usb-cam=0` |
| 0004 USB waiting | Processor woken a thousand times a second | Waits for the interrupt line with a look every 100 ms. Falls back to polling if a line is unreliable | `x1e-usb-irq=0` |
| 0005 OpenGL windows | FarPlay shows no video | The accelerator refused the connection types that OpenGL windows use | `x1e-gl=0` |
| 0006 headphone jack | Jack dead | New WCD9385 driver, see below | |
| 0007 touchpad | A firm press becomes a right click | The pad reports two contacts on a firm press, so the number of fingers says nothing. Position decides now | |
| 0008 protected surfaces | Window server crashes with Netflix | Protected memory has no processor address. Only the window server may import it, nobody can read it | |
| 0009 video layers | Netflix turns black when the pointer rests | macOS assumed that the screen hardware can show YUV video. It is now told that it cannot | `x1e-iomfb-yuv=1` |
| 0010 clocks | 24.7 W during video | Clocks follow the measured load on battery | `debug.x1e_saver=0` |
| 0011 SSD and Wi-Fi | Links never slept; the log was rewritten every 3 s | ASPM, APST, Wi-Fi power save, log once a minute | `x1e-link-save=0` |
| 0012 video in the browser | The browser decodes on the processor | macOS allows its sandbox to use this decoder only in a virtual machine. The decoder now lets in the process "Vivaldi Helper" | `x1e-vtpv-browser=0` |
| 0013 video unit off | The unit stays on after the last video | Off after a pause. By Tinnci, from [#140](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/140) | leave out `x1e-vpu-idle-ms=5000` |
| 0014 hidden pictures | VP9 and AV1 fall back to the processor after a moment; no 10 bit AV1 | See below | file `/private/var/db/x1e-vtpv-av1-10-disabled` for 10 bit AV1 |
| 0015 sleeping helper | The decoder helper keeps a processor core busy | It learns the time per picture and sleeps for most of it | |
| 0016 no copies | The processor copies every decoded picture | The chip writes straight into the app's picture | file `/private/var/db/x1e-vtpv-direct-disabled` |
| 0017 Bluetooth Low Energy | Other devices cannot find the laptop; Okta Verify says "session expired" | See below. By JohnWJ-co, from [#120](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/120) | `x1e-bt-madv=0` |
| 0018 lid | Closing the lid does nothing | The sensor was read only for sleep. Now it turns the panel off and tells macOS | `x1e-lid=0` |
| 0019 sleep, drivers | The log could hit an SSD queue in use; Wi-Fi dropped after waking | Log only when the queue is free; "on" while on changes nothing. Wi-Fi part from [#113](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/113) | |
| 0020 sleep, devices | Devices keep running while the cores sleep | Each part gives back clocks and supplies, [sleep.md](sleep.md) | one switch each |
| 0021 sleep, USB and lid | USB alone needed 2 W; sleep had to be started by hand | Links to U3, PHYs suspend, empty USB-C off. Sleep is on a minute after the start | `debug.x1e_sleep_enable=0` |
| 0022 mice behind the hub | The right USB-A port never saw a mouse; the hub was sometimes missing after waking | Low speed devices are handled too (Apple counts speeds from 0), a suspended hub port is woken before asking again | none |
| 0023 sleep, supplies | 1.7 W asleep, because the chip's main supplies stayed on | Last votes withdrawn, SSD without supply in deep sleep. Needs kernel/0005 | `debug.x1e_collapse=0`, `debug.medion_ssd_off=0` |
| 0024 SSD answers | After a timeout, a late answer could complete the wrong command: wrong data without an error | Answers count only for their own number. A silent SSD is stopped, started again and asked once more | |
| 0025 stability | Waiting times and barriers were missing because `;` starts a comment in this assembler | Upstream fixes, with kernel/0006 and ath12kwifi/0004 | |
| 0026 memory and graphics | Top memory speed for every video and every pointer movement | On battery they follow the real load | `debug.medion_lean=0` |
| 0027 video unit | | Its supply and clock by load. Saved nothing, so **off** | `debug.medion_video` |
| 0028 one cluster | | Light work on four cores. Saved nothing, so **off** | `debug.medion_core_span` |
| 0029 empty USB ports | A thread looked every 5 ms, empty ports stayed awake | Looks only after something happened; empty ports rest | `debug.medion_usb_poll=0`, `debug.medion_usb_rest=0` |
| 0030 picture | Rare wrong or late pictures | Upstream #137, #138, #145 | `x1e-gpu-raw=0` |
| 0031 sound worker | Woke up every 3 ms in silence | 20 ms while nothing plays. Idea from #131 | `debug.medion_sound_idle=0` |
| 0032 AirDrop radio | On all the time | Only on demand. AirDrop itself is not tested | `debug.x1e_wifi_awdl_idle_ps=0` |
| 0033 read-out | | Shows the memory speed; the graphics clock thread naps | |
| 0034 taps | Two slow taps became a double click | Keeps the pauses. By JohnWJ-co | |
| 0035 Wi-Fi list | macOS did not hear about scan results and link quality | Upstream work of several people. Network names no longer appear in the log | `debug.medion_wifi_extra=0` |
| 0036 SMB, NFS | Network shares were left out | Kept. Not tested with a real share. By JohnWJ-co | |
| 0037 settings | Every program could change driver settings | Only root. After yimingy72 | |
| 0038 USB 3 reading | Reads were slow on the Yoga | Receive threshold. By Dr_Black | `debug.medion_usb_rx=0` |
| 0039 sound delay | macOS got a wrong delay for the speakers | The real one. By JohnWJ-co | |
| 0040 broadcasts | | Switch and counter for ath12kwifi/0005 | `debug.medion_wifi_group=0` |
| 0041 Bluetooth after sleep | Bluetooth was sometimes dead after waking | The chip may fall asleep unheard. Now it is woken before the first command, and started again if it stays silent | |
| 0042 after measuring | The resting webcam did not come back after sleep | The webcam never rests. Sets the defaults named above | |
| 0043 light sensor | The brightness changed by itself: 95 to 60 % after the start, 28 % after sleep | macOS was told about a light sensor that this laptop does not have and that always said 200 lux. Now it is announced after a first real reading | |
| 0044 external screens | HDMI and USB-C screens stay dark | Link, second framebuffer and refresh rates from upstream; new: HDMI, USB-C with two lanes, sound, sleep. See [external-screens.md](external-screens.md). Needs sound plug-in 2.4 or newer | `x1e-ext=0` |
| 0045 events | Lid and HDMI plug were read 20 times a second, the sound plug-in asked 5 times a second | Interrupts, with a look every 5 s. The plug-in (2.5) waits in the kernel | |
| 0046 screen that does not answer | The laptop could restart at once, without a log, when a screen was off or asleep while plugging in | Registers of the link are touched only while their clock runs. By happyme531, from [#270](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/270) | |
| 0047 plug direction | USB 3 only with the USB-C plug one way round | PHY and retimer are set to the direction right after plugging in; the USB half stays untouched next to a picture. By happyme531, from [#271](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/271) | `debug.medion_usb_turn=0` |

### The webcam, three causes in a row

1. Apple's USB driver needs three event queues (interrupters). The camera's controller has **one**, so the driver gave up. The patch gives the hardware a private queue and sorts events into the three queues Apple expects.
2. The project leaves the kernel module `com.apple.UVCService` out. macOS then waits for it forever, which also blocks USB sticks and the restart. **Any USB device whose Apple module is missing can cause the same hang.**
3. The picture stayed black, because Apple's code only collects finished video buffers when it is called from an interrupt. The project calls it from a thread; the patch raises a real one.

### The headphone jack

The codec sits on two SoundWire buses of its own. Order and values follow Linux' `wcd938x` driver and the device tree. The amplifier is unmuted only after its volume was read back as low, and any failed access resets the chip. The headset microphone stayed silent until the clock dividers of the *voice* block were set as well (`VA macro 0xD0/0xD4/0xD8`), which is easy to miss.

Sound block sizes are selectable, because the original fixed lead of 120 ms makes live playing impossible.

### Video on the chip

The way of a picture: browser → Apple's decoder interface for virtual machines → helper `x1e-vt-encoderd` → video unit. Three things were in the way:

1. **Access** (0012). Only for one process name, not for web pages: those run in "Vivaldi Helper (Renderer)", which does not match. For another browser, change the name in the patch.
2. **Hidden pictures** (0014). VP9 and AV1 may pack pictures that are never shown together with the visible one. The first hidden one counted as "dropped", and the browser gave up on the hardware.
3. **Copies** (0016). The chip wrote into its own memory, then the processor copied everything. Now each output slot of the chip is mapped to a surface of the app. A surface that does not fit, or none within 0.4 s, means copying as before. `sysctl debug.x1e_vpu_status` counts both ways: `direct=` and `copied=`.

The other half of "no copies" is the boot argument `x1e-dpu-flip=2`: the screen reads the finished picture directly. That part comes with the main project.

Not solved: our two 4K AV1 test clips give no picture, while 4K AV1 from YouTube works. There is also no video interrupt on this port, so the helper has to look by itself.

### Bluetooth Low Energy

Headphones use classic Bluetooth, so they work even when Low Energy does not. macOS announces itself to other devices with vendor commands (`0xFD48` to `0xFD4E`), and the driver answered "unknown command". To check a kernel:

```bash
sudo sysctl -b debug.x1e_bt_hci_log | grep -a SHIMMED | grep -ai 'op=0xfd4'      # lines here: refused
sudo sysctl -n debug.x1e_bt_stats | grep madv                                      # with the patch: counters
```

The refused filter commands `0xFCE9` ([#40](https://github.com/sqlsec/Snapdragon-Hackintosh/issues/40), AirPods and AirDrop) are a different problem and not fixed.

## `kernel/`

- **0001** Idle cores sleep through the firmware interface PSCI instead of only waiting. A cluster may be switched off only by its last core, otherwise the firmware refuses.
- **0002** Reads the hardware clock over SPMI. Before, macOS always started on a fixed date.
- **0003** Light and deep sleep: cores off through PSCI, wake by lid, key, power button or timer. From [host2318's branch](https://github.com/host2318/Snapdragon-Hackintosh/tree/yoga-x1p64-eco) for the Yoga, adapted to this kernel, plus the step from light to deep sleep when the lid is closed. Applied after `fix-armcpu-irq-order.py`.
- **0004** Builds `nullfs` into the kernel. macOS uses it to run apps from the Downloads folder in isolation; without it the Spotify installer fails with error -36.
- **0005** In deep sleep the kernel withdraws all votes for clocks, buses and supplies, so that the chip can switch its core and memory supplies off. Method from [nwjq's branch for the Acer](https://github.com/nwjq/Snapdragon-Hackintosh/tree/acer/sfa14-11). Needs patch 0023.
- **0006** Upstream fixes: real waiting time after a kernel panic, barriers before firmware calls.
- **0007** Large memory areas start at round addresses. By liang1228. Switch: `debug.x1e_mmap_large_align`.
- **0008** Only root can change the sleep settings.
- **0009** Freed memory is handed back in one pass. By JohnWJ-co. Switch: `debug.x1e_batch_refmod`.

We also tried upstream's fast clock reads (88291ec): 36 ns instead of 277 ns, but 1 to 3 readings in a million went backwards between cores here. Left out.

The start menu no longer blocks `dasd`, so Spotlight, Photos and other background work of macOS run again. Expect some activity in the first days.

## `ath12kwifi/`

**0001** Station power save. The switch existed in the Linux stack, but nothing turned it on, and the driver missed the change because the kernel now reports it through another call.

**0002** The Wi-Fi chip rests in its M3 state while the laptop sleeps, and wakes without loading its firmware again. From the same branch as kernel/0003.

**0003** Tells the Wi-Fi firmware about the sleep and waits for its answer, as Linux does. Without this the connection was lost after some sleeps.

**0004** Upstream fixes for memory handling (#31). **0005** Accepts broadcasts that the access point held back while the chip dozed ([#27](https://github.com/UniXNU/Ath12kWifi/pull/27)). **0006, 0007** Scan priority, and AirDrop's interface stops first when the radio is needed elsewhere; both by Tinnci.

## `nativemetal/`

- **0001** Shaders for old macOS versions keep their function names in a separate table (`VALUE_SYMTAB`) that the driver skipped. Telegram crashed at start; 82 of its 82 shaders compile now, before 0.
  Newer NativeMetal and Snapdragon-Hackintosh (#125) have their own fix, so drop this patch when you update them. Update both together: the project pins a NativeMetal version. Not tested here yet.
- **0002** The driver's half of patch 0008.
- **0003** For the newer driver of Snapdragon-Hackintosh `e1ce8a0`, in daily use here: protected surfaces as in 0002, and the window server keeps at most 256 MB of unused surfaces. It **replaces 0001 and 0002** and belongs on the finished `NativeAdrenoMetalV2.mm`.

## `macos-droidvm/`

**0001** The kernel file has fixed gaps for driver data. The first gap that fits is not the best one: with best fit there is room for one more module. If the build says `no room for a ... native kext __DATA`, make a static buffer smaller.

**0002** Reserves less for the NPU driver, whose data is small since patch 0036.

## Upstream

Which of these were offered to the original projects: [upstream.md](upstream.md).
