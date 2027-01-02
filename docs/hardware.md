# Hardware

Measured on one MEDION 14 S1 Elite with 32 GB, mostly from a live Ubuntu session. Linux has a device tree for exactly this laptop: [`x1e80100-medion-sprchrgd-14-s1.dts`](https://github.com/torvalds/linux/blob/master/arch/arm64/boot/dts/qcom/x1e80100-medion-sprchrgd-14-s1.dts). Look there first when a pin or voltage is in question.

| Part | Details |
| --- | --- |
| Name in the firmware | `Medion SPRCHRGD 14 S1`, `medion,sprchrgd14s1` |
| Processor | X1E-78-100, 12 cores in 3 clusters of 4, up to 3.4 GHz |
| Pointer authentication | Works on all 12 cores outside a virtual machine. macOS needs this |
| Screen | 2880x1800, 301x188 mm, sRGB. Modes 120, 60 and 48 Hz; macOS uses 60 |
| Firmware picture | 1360x779, 32 bit, although the panel already runs as 2 x 1440x1800 |
| Backlight | PM8550 PWM, channel 3 |
| SSD | Kingston OM8PGP4, PCIe 4.0 x4, on PCIe6a. Other units may have another one |
| Wi-Fi and Bluetooth | Qualcomm WCN7850 (17cb:1107) on PCIe4, 3.0 x2 |
| Keyboard, touchpad | I2C, `048D:8987` and `36B6:C001` |
| Sound | Four WSA amplifiers, two built-in microphones, WCD9385 for the combined headphone jack (reset GPIO 191) |
| Webcam | Sunplus `1bcf:28c4` on `usb_2`, a controller with only **one** interrupter |
| Fingerprint reader | `3274:9003`, a Realtek chip that stores and compares fingers itself. See [fingerprint](fingerprint.md) |
| Light sensor | None; Windows finds none either |
| Battery | 49 Wh |
| Ports | One USB-C (also the charger), two USB-A, HDMI, headphone jack. The right USB-A port is behind an internal hub (`05e3:0610` for USB 2, `05e3:0626` for USB 3) together with the fingerprint reader, the left one has its own line |
| Screen outputs | USB-C: PS8830 retimer, QMP PHY `fd5000`, DP0, INTF_0. HDMI: CS5263 DisplayPort bridge without retimer on QMP PHY `fdf000`, DP2, INTF_6, plug detect GPIO 126 |

## Is yours the same?

In Windows: `Get-CimInstance Win32_ComputerSystem | Select Manufacturer, Model`. Another memory or SSD size should not matter, but is not tested. Other Medion models with an X1P processor have a different number of cores and need changes this repository does not have.

The closest relatives are the Acer Swift 14 AI (SFA14-11) and, for the drivers, the Lenovo Yoga Slim 7x that the main project uses.
