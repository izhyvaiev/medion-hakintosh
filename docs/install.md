# Installation

From a normal Windows laptop to macOS beside it. Plan a weekend. The steps that only wait are marked ⏳.

Read this page to the end before you start. The general background is in the [install guide of the main project](https://github.com/sqlsec/Snapdragon-Hackintosh/blob/main/docs/en/install.md); this page has what is different on the Medion and what went wrong for us.

## You need

- The laptop with Windows, and at least 110 GB free for macOS (we use 300 GB)
- A Mac with Apple silicon, about 150 GB free, for a few hours
- An external drive for a full backup, and a USB stick with [Ubuntu for Snapdragon laptops](https://discourse.ubuntu.com/t/ubuntu-concept-snapdragon-x-elite/48800) that has started on this laptop at least once
- Your BitLocker recovery key **on another device**

The only USB-C port is also the charging port. Charge fully before a long copy to a USB-C drive, or use USB-A.

## 1. Safety first

1. Make a full image backup of the SSD.
2. Write down the BitLocker key, then suspend BitLocker: `Suspend-BitLocker -MountPoint C: -RebootCount 0`. Switch it back on at the very end.
3. Turn Secure Boot off in the firmware settings. It has to stay off for macOS.
4. Turn fast startup off, or always use **Restart** when you change the system.
5. Keep Windows from encrypting the new boot partition (as administrator):
   `reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f`
   Windows silently encrypts new partitions on this laptop, and then the firmware cannot read them.

## 2. Make room

Shrink `C:` in Windows' Disk Management. If Windows offers much less than is free, files that cannot be moved are in the way. What helped us, from 58 to 222 GB: restart, turn the page file off for the moment, `fsutil usn deletejournal /D C:`, `defrag C: /X /U`, shrink, repeat. Deleting restore points also helps. Shrinking in several steps keeps what you already gained. Turn the page file on again afterwards.

## 3. Create three partitions, from Linux

> [!CAUTION]
> **Do not create these partitions in Windows.** We did, and Windows crashed and no longer started (`INACCESSIBLE_BOOT_DEVICE`). In a virtual machine we could repeat it: when Windows changes the type of a partition it has just created, it can write the ID of a *different* partition to it. Windows then loses its own drive. Deleting the new partitions from Linux repaired it.

Rules that have worked since:

- Create them from the live Ubuntu stick, with their final type. Never change the type later.
- **No second EFI system partition** on this disk. The boot partition is a plain data partition; the firmware starts from it anyway.
- Do not sort or renumber the existing partitions.
- Save the table first, and compare it afterwards.

| Partition | Type | Size |
| --- | --- | --- |
| macOS | `7C3457EF-0000-11AA-AA11-00306543ECAC` | 110 GB or more |
| iSC, directly after it | `69646961-6700-11AA-AA11-00306543ECAC` | 1026048 sectors (501 MiB) |
| MACBOOT, FAT32 | `EBD0A0A2-B9E5-4433-87C0-68B6B72699C7` | 1 GiB |

```bash
sudo sfdisk -d /dev/nvme0n1 > gpt-before.txt          # copy this file to the USB stick
sudo sfdisk -F /dev/nvme0n1                           # the free space: work out your start sectors from it, multiples of 2048
# START1/SIZE1 = macOS, START2 = START1+SIZE1, START3 = START2+1026048
cat > new.txt <<T
start=START1, size=SIZE1,   type=7C3457EF-0000-11AA-AA11-00306543ECAC, name="macOS"
start=START2, size=1026048, type=69646961-6700-11AA-AA11-00306543ECAC, name="iSCPreboot"
start=START3, size=2097152, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name="MACBOOT"
T
sudo sfdisk --append --no-act /dev/nvme0n1 < new.txt  # shows the result, writes nothing
```

Compare every old line with `gpt-before.txt`. Only when nothing else changed, run it again without `--no-act`, then format **the new third partition only**: `sudo mkfs.vfat -F 32 -n MACBOOT /dev/nvme0n1pN`.

Start Windows **twice** before you go on. If it does not start: back to Ubuntu, `sudo sfdisk /dev/nvme0n1 < gpt-before.txt`.

## 4. The macOS image, on the Mac ⏳

macOS must be exactly **27.3, build 26C62**. The kernel files and the disk have to come from the same build.

1. Put this repository, [Snapdragon-Hackintosh](https://github.com/sqlsec/Snapdragon-Hackintosh) at `c0d3d987` and [xnulinux](https://github.com/AFK-surf/xnulinux) at `e1aacf6` in one folder, for example `~/medion-mac`. Apply the patches there too: set `SH` and `ACER` to your folders and run `scripts/build/apply-patches.sh`.
2. On the laptop, collect its own firmware: `scripts\windows\get-firmware.ps1 -To C:\medion-mac\firmware`. Copy the folder to `~/medion-mac/firmware`. These files belong to Qualcomm and Medion; do not publish them.
3. Install macOS into a virtual disk, but **never start** that machine:
   ```bash
   brew install openai/tools/tart
   tart create x1e-mac --from-ipsw UniversalMac_27.3_26C62_Restore.ipsw --disk-size 70
   ```
   The restore image has the SHA-256 `4a7db30fe135832b8955753c21722894324640f6cf772a5cb7522cda31d9cb87`.
4. Build the CPU graphics plug-in as described in `xnulinux/gpu/xnu-cpu-metal`. Without any graphics plug-in the desktop does not start.
5. Build the native graphics driver and the helpers from the Snapdragon-Hackintosh folder. The scripts expect to reach a Mac over ssh; the two small stand-ins here make them run locally, so Remote Login can stay off:
   ```bash
   export PATH="$HOME/medion-mac/medion-hakintosh/scripts/mac/local-ssh:$PATH" MAC_HOST=local
   bash tools/stage4-native-metal/prepare-sources-on-mac.sh
   for p in ~/medion-mac/medion-hakintosh/patches/nativemetal/*.patch; do git -C ~/x1e-native-metal/src apply "$p"; done
   bash tools/stage4-native-metal/build-bundle-on-mac.sh
   bash tools/stage4-absentd/build.sh
   bash tools/stage5-bt/build-bluetool-macos.sh
   bash tools/stage1-kc/native-audio/hal/build-hal-on-mac.sh
   tar -C build/stage5-audio -czf X1EAudio.driver.tgz X1EAudio.driver
   ```
6. `bash scripts/mac/make-image.sh ~/medion-mac` in the Terminal app. It ends with `ALL CHECKS PASSED` and leaves `mac.img` and `mac.conf` in `out/macvm`. The account and its password come from xnulinux' `mk-macvm-disk.sh`, with automatic login: **change the password after the first start.**

Take `mac.img`, `mac.conf`, `X1EAudio.driver.tgz` and `build/stage5-bt/x1e-bluetool` to the laptop.

## 5. The kernel, on the laptop ⏳

Any Arm64 Ubuntu works, also WSL in Windows (`wsl --install Ubuntu`), as root. Pulling the two Apple files out of the restore image is described in the main project's guide, sections 4.1 and 6: `kernelcache.release.vma2` decompressed as `kc-26C62-vma2.bin`, and the output of `tools/build-trustcache.py` as `kc-x1e.macho.trustcache`. Put both in `~/apple-local`, and the firmware folder in `~/firmware`.

```bash
bash scripts/build/1-setup.sh
bash scripts/build/2-toolchain.sh
bash scripts/build/3-prepare.sh
```

Now tell the kernel where it may write. This is the most important setting of all: the SSD driver refuses every write outside this range. In `~/Snapdragon-Hackintosh/config/machine.env`:

| Setting | Value |
| --- | --- |
| `X1E_NVME_SAFE_FIRST` | first sector of the macOS partition |
| `X1E_NVME_SAFE_LAST` | last sector of the iSC partition |
| `X1E_NVME_LOG_RING_LBA` | `SAFE_LAST - 2047` |
| `X1E_ROOT_UUID`, `X1E_BOOT_UUID` | from `mac.conf` |
| `X1E_APFS_CONTAINER_UUID` | printed by `sudo tools/detect-disk-layout.py` in Linux, after step 6 |

`detect-disk-layout.py` also prints the first three. Compare them with your partition table by hand; all three must agree. The file holds your laptop's made-up serial number too: keep it private.

```bash
bash scripts/build/4-kernel.sh          # tests, build, and a check that your disk values are really in the kernel
bash scripts/build/6-video.sh           # helper and test clips for video decoding on the chip; needs ffmpeg
bash scripts/build/7-fingerprint.sh     # optional: fingerprint reader, docs/fingerprint.md
bash scripts/build/5-stage.sh ~/stage
```

## 6. Copy macOS to the SSD, from Linux ⏳

`p1` of the image is iSC and `p2` is macOS. Check all four sizes and types **before** you write; `dd` does not ask.

```bash
L=$(sudo losetup --show -rfP mac.img)
lsblk -bo NAME,SIZE,PARTTYPE,PARTLABEL $L /dev/nvme0n1        # find YOUR numbers for A (iSC) and B (macOS)
sudo dd if=${L}p1 of=/dev/nvme0n1pA bs=4M conv=fsync status=progress
sudo dd if=${L}p2 of=/dev/nvme0n1pB bs=4M conv=fsync status=progress
sudo cmp -n $(sudo blockdev --getsize64 ${L}p2) ${L}p2 /dev/nvme0n1pB && echo identical
```

(We copied from Windows with a small program that only opened these two partitions and compared position, size, type and ID first. The commands above do the same job and were not used for our own installation.)

If the container UUID was still missing in `machine.env`, fill it in now and repeat `4-kernel.sh` and `5-stage.sh`.

## 7. First start

1. Copy the content of the stage folder to MACBOOT: `scripts\windows\update.ps1 -Source <folder> -Target M:\`
2. `scripts\windows\menu.ps1 test -Drive M` shows the menu once at the next restart. If it does not work, the next start is Windows as always.
3. Choose **macOS 27 (safe)** first. It draws with the processor, so it is slow, the fans are loud and the picture is coarse. That is normal.
4. If the desktop appears, restart and choose **macOS**.

Then [set up the menu for good](boot-menu.md) and go on with [After the first start](after-install.md).

To let macOS use its whole partition, add `x1e-apfs-grow=1` to the boot arguments **for one start** and remove it afterwards. Make an image of the partition first.

## What has been tested

The patches and `4-kernel.sh`/`5-stage.sh` were run from a clean checkout and gave a complete kernel; `6-video.sh` ran on our build machine. `1`, `2` and `3` are cleaned-up versions of the scripts we used, but they were not run again on an empty machine. If one stops, please open an issue with the last lines.
