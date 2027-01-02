# After the first start

Copy the scripts to your home folder in macOS first; they write their results next to themselves.

```bash
sudo diskutil mount readOnly MACBOOT
cp -R /Volumes/MACBOOT/macos ~/medion
```

Add these files from the Mac that made the image to `~/medion`: `X1EAudio.driver.tgz`, `x1e-bluetool`, and `org.x1e.bluetool.plist` from `tools/stage5-bt` of the main project.

| Step | Command | What it does |
| --- | --- | --- |
| 1 | `sudo bash ~/medion/wifi.sh` | Installs the Wi-Fi helper that the kernel brings along. Then choose your network |
| 2 | `bash ~/medion/tap.sh` | Tap to click. Without `sudo` |
| 3 | `sudo bash ~/medion/sound.sh` | First, quiet sound test |
| 4 | `sudo bash ~/medion/sound-bluetooth.sh` | Sound at every start, and Bluetooth |
| 5 | `sudo bash ~/medion/headphones.sh` | Checks headphones and headset microphone |
| 6 | `sudo bash ~/medion/video.sh` | Checks the video chip and installs its helper, see below |
| 7 | `sudo bash /Volumes/MACBOOT/fingerprint/fingerprint.sh` | Optional: touch instead of the password, [fingerprint.md](fingerprint.md) |

Also do this right away:

- **Change the password** of the account.
- Turn automatic updates off and leave them off. An update replaces system files and the kernel no longer fits.
- System Settings > Displays: choose the Retina mode. After a "safe" start macOS may keep a coarse one, and then the pointer is tiny and misses the right and bottom edges.

## Headphones

Headphones and headset microphone appear as devices of their own when you plug them in. For playing music live there are shorter delays:

`sudo bash ~/medion/delay.sh 83` (79 = safest, 83 = shortest, the default at every start). Without a number it measures which level is clean on your laptop. If 83 crackles, use 82.

## External screen

Plug it in; there is nothing to install besides the sound plug-in from `headphones.sh`. See [external screens](external-screens.md).

## Video

Without the helper, every video is decoded by the processor: it works, but it is warm and loud. `video.sh` needs the folder `video` that `scripts/build/6-video.sh` makes. It plays eight test clips, compares every single picture with a software decoder, and installs the helper only if H.264, VP9 and AV1 are right. If writing straight into the app's pictures fails, it tries again with copying. All eight clips were identical here.

- Quit Vivaldi completely afterwards (Command+Q) and open it again.
- While a video plays, `dec=` in `sysctl debug.x1e_vpu_status` must count up.
- Only Vivaldi is let in. For another Chromium browser change the name in patch 0012.
- `sudo bash /Users/Shared/video/video.sh off` goes back to the processor.

## Webcam

Look for the hardware switch first: when it is off, no system sees a camera at all. The first picture takes a second or two.

## Graphics driver

If you built the driver again, put `NativeAdrenoMetalV2.bundle.tgz` and its `.sha256` next to `gpu-driver.sh` and run that with `sudo`. It keeps the old driver, watches the next start, and puts the old one back by itself when the desktop does not stay up. `gpu-driver.sh old` does the same by hand.
