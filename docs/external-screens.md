# External screens

Plug the screen in after the login. The picture comes after a few seconds, and the screen appears as a sound device with its own name (System Settings > Sound > Output). Arrange it in System Settings > Displays.

| Tested | Picture | Sound |
| --- | --- | --- |
| HDMI, a 4K television | 3840x2160 at 60 Hz | ✅ |
| USB-C to HDMI adapter, the same television | 3840x2160 at 30 Hz | ✅ |

USB 3 works next to the picture: a stick in the adapter's USB port connects at 5 Gbit/s with the plug either way round.

## Limits

- **One external screen at a time.** Two would need a second display path in the driver.
- **USB-C shares its four lanes.** Most adapters and screens with a USB hub use two for the picture and two for USB 3. That is enough for 2560x1440 at 75 Hz or 3840x2160 at 30 Hz. HDMI always has all four.
- The USB-C port is also the charger.
- No protected video, HDR or variable refresh rate on the external screen.

## Not tested

- A screen that is already plugged in when the laptop starts. An earlier version stayed dark there; patch 0044 stops the picture of the firmware first. If yours stays dark, unplug it and plug it in again.
- Waking by a timer while a screen is connected, see [sleep](sleep.md).
- A screen directly on USB-C, without an adapter.
- Plugging in a screen that is switched off. This could restart the laptop; patch 0046 removes the known cause.

## When it does not work

```bash
sysctl debug.medion_ext          # plugs, link, mode, sound, and the last steps with their results (0 = good)
sysctl debug.x1e_dp0_status      # what the link said last
```

`sudo sysctl debug.x1e_dp0_auto=0` leaves external screens alone until the next start, `3` switches them on again. The start argument `x1e-ext=0` switches the whole part off.

If the laptop's own sound devices disappear together with a screen, the sound plug-in is too old: install 2.5 with `headphones.sh`.

## How it works

1. **Plug.** USB-C reports come from the power controller (PAN messages). HDMI has a pin, GPIO 126, that raises an interrupt.
2. **Link.** A thread in the kernel (`MedionExternal.h`) trains the link and tries the modes of the screen from fast to slow. After three failures it waits for the next plug event.
3. **HDMI** is a DisplayPort output with a converter chip that needs no driver. Its PHY has power only while a screen is connected.
4. **USB-C.** With two lanes, the USB half of the PHY keeps running. It is reset only when the plug sits the other way round, and its settings are put back afterwards. The picture writes only to its own transmitter.
5. **Sound** goes through the sound processor's DisplayPort output. A sound plug-in hands macOS the name of the device, and macOS **releases** that text after reading it: a text made at run time needs a reference for every answer, otherwise the whole plug-in crashes.
6. **Sleep.** The screen is given back first, so that the laptop sleeps as deeply as without one, and is connected again after waking.
