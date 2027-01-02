# macOS on the MEDION 14 S1 Elite

Native macOS 27 next to Windows 11 on the **MEDION 14 S1 Elite** (SPRCHRGD 14 S1, Snapdragon X Elite X1E-78-100). It starts from the internal SSD, without a virtual machine and without a USB stick.

This repository is the reference for owners of this laptop: what works, how to install it, the patches it needs, and the mistakes we already made so you don't have to. It builds on [sqlsec/Snapdragon-Hackintosh](https://github.com/sqlsec/Snapdragon-Hackintosh) and on the [Acer SFA14-11 port](https://github.com/brucekomike/hackintosh-sfa14-x1e).

> [!WARNING]
> Experimental, and tested on **one** laptop (32 GB, 1 TB SSD, macOS 27.3 build 26C62). A mistake while partitioning can leave Windows unable to start; it happened to us once. Make a full backup, keep your BitLocker recovery key somewhere else, and have a bootable Linux stick ready.

## What works

| Part | State | Notes |
| --- | --- | --- |
| Start from the internal SSD, menu with Windows | ✅ | Windows starts by itself after 15 s; the built-in keyboard works in the menu |
| Screen 2880x1800, 60 Hz, brightness | ✅ | By key or slider. There is no light sensor in this laptop, so no automatic brightness |
| Graphics acceleration | ✅ | Native Adreno Metal driver. OpenGL windows need patch 0005 |
| Wi-Fi | ✅ | |
| Bluetooth | ✅ | Headphones, and Low Energy: transferring an account with Okta Verify to a phone works. Low Energy mice and keyboards are not tested here |
| Video decoding on the chip | ✅ | H.264, HEVC, VP9, AV1, also 10 bit, without copying pictures. In Vivaldi, see [after the first start](docs/after-install.md#video) |
| Speakers, built-in microphones | ✅ | Microphone quality is average |
| Headphone jack with headset microphone | ✅ | Own driver, separate devices, switches when plugged in. About 10 ms from microphone to ear |
| Webcam | ✅ | Own fix. The laptop has a hardware switch that hides the camera completely |
| USB-A (both), USB-C, USB sticks, mouse | ✅ | A USB-C SSD connects at 10 Gbit/s with the plug either way round |
| Keyboard, touchpad gestures | ✅ | A firm press is a left click, bottom right or two fingers is a right click |
| Battery level, power saving | ✅ | Empty desktop 5.9 W, YouTube in 1080p 8.3 to 10 W depending on the brightness (24.7 W without the patches), see [power](docs/power.md) |
| Clock | ✅ | Read from the hardware clock |
| YouTube, Telegram, FarPlay | ✅ | Telegram needs a rebuilt graphics driver |
| Netflix | ⚠️ | In Vivaldi. Not in Safari (error S7706), and there is no plan to change that |
| Sleep, closing the lid | ✅ | Closed lid sleeps at about 0.54 W, opening it wakes. Windows needs 0.2 W, see [sleep](docs/sleep.md) |
| Fingerprint reader | ✅ | `sudo` and the lock screen by touch, also with a finger stored in Windows. Not Touch ID, see [fingerprint](docs/fingerprint.md) |
| External screen over HDMI or USB-C | ✅ | Picture and sound, one external screen at a time. HDMI 3840x2160 at 60 Hz, a USB-C adapter at 30 Hz. See [external screens](docs/external-screens.md) |
| Apple Account | ✅ | Signing in works |
| USB4/Thunderbolt, NPU, AirDrop, network shares (SMB, NFS) | ❔ | Not tested on this laptop |
| macOS updates | ⛔ | Keep them off: the kernel only fits this exact build |

## Where to start

1. [Hardware](docs/hardware.md): is your laptop the same?
2. [Installation](docs/install.md): from backup to the first desktop. **Read the partitioning rules before you touch the disk.**
3. [Start menu](docs/boot-menu.md): Windows and macOS in one menu, and how this firmware behaves
4. [After the first start](docs/after-install.md): Wi-Fi, sound, Bluetooth, headphones, webcam
5. [Troubleshooting](docs/troubleshooting.md): symptoms, causes and fixes

For more depth: [Power saving](docs/power.md) · [Sleep](docs/sleep.md) · [Fingerprint reader](docs/fingerprint.md) · [External screens](docs/external-screens.md) · [What each patch does](docs/patches.md) · [Changing the kernel](docs/development.md) · [What went back to the original projects](docs/upstream.md)

You also need a Mac with Apple silicon for a few hours to make the macOS disk image. No ready-made images or kernels are offered here: they contain Apple's files, and every kernel is built for the disk positions of one particular laptop. **Never start a kernel somebody else built.**

## What is in here

| Folder | Content |
| --- | --- |
| `patches/` | One patch per topic, in the order they are applied |
| `scripts/build/` | Linux (WSL works): sources, toolchain, kernel, boot files |
| `scripts/mac/` | The Mac that makes the disk image |
| `scripts/macos/` | macOS on the Medion: setup and measurements |
| `scripts/windows/` | Windows on the Medion: start menu, updates, reading the macOS kernel log |
| `fingerprint/` | Programs for the fingerprint reader, with their tests |
| `config/` | Boot menu template |
| `tests/` | Tests of the drivers' logic that run on any Linux machine |

## Help

Reports from other units are very welcome, also "it just worked". Please say which macOS build, which menu entry and what you see, and remove serial numbers, MAC addresses and network names from logs.

MIT licensed, see [LICENSE](LICENSE) and [NOTICE](NOTICE). Not affiliated with Apple, Qualcomm, Microsoft or Medion.
