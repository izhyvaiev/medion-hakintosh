# What went back to the original projects

This port exists because others published their work. Fixes that are not specific to the Medion are offered back. The first ones were opened on 29 December 2026. They build on the projects' current code, but were not started on hardware in that form, and the before/after benchmarks that Snapdragon-Hackintosh asks for are missing, because its code does not boot on this laptop without the port. Whether they are accepted is up to the projects.

| Offered | Where | Patch here | Difference |
| --- | --- | --- | --- |
| USB webcams start and show a picture | [Snapdragon-Hackintosh #185](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/185) | part of 0003 | Without the code for controllers with one interrupter |
| No black full-screen video | [Snapdragon-Hackintosh #186](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/186) | 0009 | Off by default |
| OpenGL windows | [Snapdragon-Hackintosh #187](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/187) | 0005 | Off by default |
| SSD sleep | [Snapdragon-Hackintosh #188](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/188) | part of 0011 | Switched by hand, not by the battery |
| Wi-Fi power save | [Ath12kWifi #34](https://github.com/UniXNU/Ath12kWifi/pull/34) | ath12kwifi/0001 | |
| Controllers with one interrupter | [Snapdragon-Hackintosh #266](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/266) | part of 0003 | Build switch, off by default. Glue code rewritten |
| Headphone jack | [Snapdragon-Hackintosh #267](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/267) | 0006 | Build switch, off by default. Separate sound plug-in |
| Sound of an external screen | [Snapdragon-Hackintosh #272](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/272) | part of 0044 | Build switch, off by default. Separate sound plug-in |

Not offered:

- **Touchpad (0007):** builds on the Acer port, which has no licence. That is the author's to offer.
- **Old shader names (nativemetal 0001):** NativeMetal already has its own fix.
- **Protected surfaces (0008, nativemetal 0002), battery clocks (0010), USB waiting (0004), core sleep and clock (kernel):** either only tested on the Medion, or somebody else already has an open pull request for the same thing (#126, #127, #130, #160).
- **Video unit off (0013) and Bluetooth Low Energy (0017):** not ours. They come from the open pull requests #140 and #120, and work here on macOS 26C62.
- **Video (0012, 0014 to 0016):** in daily use on the Medion since 29 December 2026, not offered yet.
- **Mice behind a USB 2 hub (0022):** not offered yet, but the fault is in the shared code and affects every laptop with an internal hub.
- **Sleep (0018 to 0021, 0023, kernel/0003 and 0005):** mostly the work of others for the Yoga and the Acer. New here are the USB part, the empty USB-C port and the Medion wiring. Not offered yet.
- **External screens (0044):** the basis is upstream's own work. New here are HDMI, two lanes with USB 3, the connection service in the kernel, and the sound. The sound is offered (#272). Two lanes are not, because [#271](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/271) and [#60](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/60) already do that. HDMI needs the wiring of this laptop.
- **Events instead of looking (0045):** not offered yet.
- **Best fit (macos-droidvm):** only helps this set of drivers.

Patches 0025, 0026, 0030 to 0032, 0034 to 0040, 0046 and 0047, kernel/0006, 0007, 0009 and ath12kwifi/0004 to 0007 came **from** these projects and are only adapted here. Offered since 1 January 2027: the SSD fix 0024 ([#263](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/263)), the light sensor 0043 ([#264](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/264)) and a link to this port ([#265](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/265)). Bluetooth after sleep (0041) belongs to our sleep code, so it is not useful there.

When you update to a newer version of these projects, check this list first: a patch that was accepted there must not be applied twice.
