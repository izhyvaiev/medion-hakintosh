# Start menu

[UniXNU](https://github.com/UniXNU/UniXNU) on the plain FAT32 partition MACBOOT shows the menu. The template is [`config/unixnu.toml`](../config/unixnu.toml).

| Entry | For |
| --- | --- |
| Windows | Starts by itself after 15 seconds |
| macOS | Everyday kernel in `Payloads/` |
| macOS test | Newest kernel in `Payloads/test/`. Copy it over the everyday one when it has proven itself |
| macOS safe, macOS safest | Rescue: graphics on the processor. "Safest" also keeps the firmware's picture |

The built-in keyboard works in this menu (it does not in GRUB).

## Two values that are yours alone

**Clock.** The hardware clock counts seconds from an offset that the firmware stores. Without it macOS starts with a wrong date, and then secure websites fail. `scripts\windows\rtc-offset.ps1` prints something like `x1e-rtc-offset=1234567890`; add it to the `args` of every macOS entry. The value can change when the clock is set again in the firmware.

**Bringing the menu back.** This firmware moves Windows to the front of its start order at every start, so a changed order lasts for one start. It does respect `BootNext`, the one-time wish for the next start. So each menu entry asks for the menu again:

```toml
[[entry.variable]]
guid = "8be4df61-93ca-11d2-aa0d-00e098032b8c"
name = "BootNext"
type = "u16"
value = 4            # YOUR number: Boot0004 = 4
volatile = false
```

Put this block after **every** `[[entry]]`, Windows included. The number is the one of "Medion start menu", shown by `efibootmgr` in Linux. A wrong number starts something else.

Then run `scripts\windows\menu.ps1 always -Drive M` once. If the menu ever fails, Windows starts: that is the safety net. Starting something without the menu (a USB stick, or Windows from the firmware's own list) breaks the chain; run the same command again. `menu.ps1 off` goes back to plain Windows.

## Notes

- `search = true` in the Windows entry comes from patch 0002. It finds the Windows boot manager on its own EFI partition. "Exit" would only end on the firmware's screen.
- Boot arguments may have 1023 characters at most. `tools/check-bootargs-len.py` of the main project counts them.
- Useful arguments: `x1e-scale=1` real Retina resolution, `x1e-link-save=0` no SSD/Wi-Fi link sleep, `x1e-usb-cam=0` no webcam, `x1e-usb-irq=0` USB polling as before, `x1e-gl=0` no OpenGL windows, `x1e-dpu-flip=0` copy pictures to the screen instead of showing them directly, `x1e-bt-madv=0` no Bluetooth Low Energy advertising.
