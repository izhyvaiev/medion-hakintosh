# Sleep and closing the lid

**State on 30 December 2026: not working on the Medion, and switched off.** Nothing on this page has been tried on this laptop. It collects what others have achieved, so nobody has to search again.

Do not switch on `x1e-sleep=1` with the kernel from this repository. The sleep code is in it, but fixes it needs are missing: on the Yoga Slim 7x the same code got stuck when the lid was closed and had to be forced off.

## How far others are

| Machine | System | What works | Power asleep |
| --- | --- | --- | ---: |
| Medion 14 S1 Elite | Windows 11 | Everything (64 sleeps on battery, 268 h, December 2026) | **0.18 W** |
| ASUS Vivobook S15 | Linux, [x1e-sleep](https://github.com/justririll/x1e-sleep) | Deepest state of the chip | 0.17 to 0.25 W |
| Galaxy Book4 Edge 14 | Linux, [omarchy-pkgs #7114](https://github.com/omacom/omarchy-pkgs/issues/7114) | Every unused supply switched off | 0.26 W |
| Yoga Slim 7x, X1E-78-100 | macOS 26C60, [#29](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/29) (draft) | Lid, deep sleep, 8.4 h without a restart | **1.25 to 1.36 W** |
| Yoga Air 14s, X1P-64-100 | macOS 26C60, [#208](https://github.com/sqlsec/Snapdragon-Hackintosh/issues/208) | Lid, deep sleep, Wi-Fi back by itself, 103 min on the move | 1.8 W |
| Yoga Slim 7x | Linux with a [device tree change](https://gist.github.com/radixcl/c2c9c5fcf83a1d28eaba6c59857b7837) | Light sleep | 3.2 W (5.4 W before) |
| Yoga Slim 7x | macOS, light sleep only | Lid, wakes in milliseconds | 7.6 to 13 W |

The figures come from the linked authors, except the Windows row, which is from this laptop's own `powercfg /sleepstudy`.

The last row matters: **light sleep alone saves little.** Stopping the processor cores is not enough while screen, Wi-Fi, sound, graphics and memory still ask for power.

## Medion compared with the Yoga

| Part | Medion | Same as the Yoga? |
| --- | --- | --- |
| Lid sensor | GPIO 92, closed = 0 (Linux device tree and ACPI agree) | Yes |
| GPIO 71, which holds the lid signal on the Yoga | Not mentioned in the Medion device tree | Probably not needed ([#88](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/88)) |
| Keyboard, touchpad interrupt | GPIO 67, GPIO 3 | Yes |
| Controller for fans and standby | I2C address 0x76, register 0x23; Windows writes 1 when standby starts and 0 when it ends | Same address and register; Lenovo expects other values |
| Screen | LCD with a PWM backlight, supply on GPIO 54 | **No.** The Yoga has an OLED with another power-off order. Do not copy that part |
| Battery | 51 Wh | Yoga: 71 Wh |

## What is needed

**Step 1: lid closed, screen off, everything keeps running.** The kernel reads the lid only for sleep, so with sleep off macOS never hears about it. [#108](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/108) (closed, to be replaced) removed that condition.

**Step 2: light sleep.** Needed for reliability, all still open:

- [#92](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/92): without it the system hangs on the way into sleep
- [#93](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/93): opening the lid during that phase
- [#95](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/95): Wi-Fi woke the laptop 632 times in 7 hours
- [#109](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/109): watchdog addresses are swapped, restart after about 45 s
- [#113](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/113), [#196](https://github.com/sqlsec/Snapdragon-Hackintosh/pull/196): Wi-Fi sleeps and reconnects

**Step 3: deep sleep.** #29, or the [newer branch](https://github.com/host2318/Snapdragon-Hackintosh/tree/yoga-x1p64-eco) behind #208: cores really off, the lid wakes the chip through its always-on interrupt controller, and every part withdraws its request for power. Needs its own screen part for the Medion.

Never set these bits of the power request mask: `0x10` (black screen until restart), `0x80` and `0x800` (immediate restart).

macOS on the Yoga stops at about 1.25 W. The author of #29 puts that down to the firmware layer below macOS. The Linux results of 0.2 W on the Vivobook and the Galaxy Book were reached without that layer.
