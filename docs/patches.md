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

### The webcam, three causes in a row

1. Apple's USB driver needs three event queues (interrupters). The camera's controller has **one**, so the driver gave up. The patch gives the hardware a private queue and sorts events into the three queues Apple expects.
2. The project leaves the kernel module `com.apple.UVCService` out. macOS then waits for it forever, which also blocks USB sticks and the restart. **Any USB device whose Apple module is missing can cause the same hang.**
3. The picture stayed black, because Apple's code only collects finished video buffers when it is called from an interrupt. The project calls it from a thread; the patch raises a real one.

### The headphone jack

The codec sits on two SoundWire buses of its own. Order and values follow Linux' `wcd938x` driver and the device tree. The amplifier is unmuted only after its volume was read back as low, and any failed access resets the chip. The headset microphone stayed silent until the clock dividers of the *voice* block were set as well (`VA macro 0xD0/0xD4/0xD8`), which is easy to miss.

Sound block sizes are selectable, because the original fixed lead of 120 ms makes live playing impossible.

## `kernel/`

- **0001** Idle cores sleep through the firmware interface PSCI instead of only waiting. A cluster may be switched off only by its last core, otherwise the firmware refuses.
- **0002** Reads the hardware clock over SPMI. Before, macOS always started on a fixed date.

## `ath12kwifi/`

**0001** Station power save. The switch existed in the Linux stack, but nothing turned it on, and the driver missed the change because the kernel now reports it through another call.

## `nativemetal/`

- **0001** Shaders for old macOS versions keep their function names in a separate table (`VALUE_SYMTAB`) that the driver skipped. Telegram crashed at start; 82 of its 82 shaders compile now, before 0.
  Newer NativeMetal and Snapdragon-Hackintosh (#125) have their own fix, so drop this patch when you update them. Update both together: the project pins a NativeMetal version. Not tested here yet.
- **0002** The driver's half of patch 0008.

## `macos-droidvm/`

**0001** The kernel file has fixed gaps for driver data. The first gap that fits is not the best one: with best fit there is room for one more module. If the build says `no room for a ... native kext __DATA`, make a static buffer smaller.

## Upstream

Which of these were offered to the original projects: [upstream.md](upstream.md).
