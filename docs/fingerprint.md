# Fingerprint reader

State on 1 January 2027: **works** on our laptop for `sudo` and for the lock screen, with a finger that was stored in Windows. The password keeps working everywhere. Tested for one evening, so be careful.

> [!IMPORTANT]
> **Use a finger from Windows if Windows is installed.** A finger that we stored from macOS was gone from the reader after the next start of Windows. Most likely Windows removes fingers it does not know. Fingers stored by Windows stay.

The reader (`3274:9003`) is a Realtek chip that stores and compares fingers itself. With our small programs you can use it in macOS for:

- `sudo` in Terminal: touch instead of typing the password
- the lock screen: touch to unlock, after you have logged in once with the password

Not possible: the first login after a start, administrator windows, Touch ID in apps, Apple Pay, passkeys.

## Before you start

- **Know your Windows PIN and test it.** Windows Hello most likely keeps its fingers in the same chip. We never delete them, but we cannot promise that Windows likes a neighbour.
- The chip refuses to store the same finger twice. For a finger you already use in Windows, answer yes to "Use a finger from Windows?" and touch it twice: macOS then accepts that one entry of the chip. Other Windows fingers stay refused.
- A new finger only for macOS can be any finger that Windows does not know. It probably lasts only until Windows starts.
- `fingerprint.sh accept` adds another finger from Windows later, `fingerprint.sh accept none` stops accepting them. Windows keeps its fingers in every case, also after `uninstall`. If you remove a finger in Windows and store it again there, accept it again in macOS.
- There are 10 places in the chip. One must be free.

## Install

Build it with `scripts/build/7-fingerprint.sh` before `5-stage.sh`, and copy the folder `fingerprint` to the boot partition.

```
sudo diskutil mount readOnly MACBOOT
sudo bash /Volumes/MACBOOT/fingerprint/fingerprint.sh
```

The script explains every step and takes about 10 minutes. You can stop at any time and start it again. `sudo` and the lock screen are two separate questions, you can say no to either.

For the lock screen macOS needs your permission: **System Settings > Privacy & Security > System & App Protection Override**, add `MedionUnlock`. The names may differ a little. macOS first offers control of single apps. On a sister laptop that was not enough for the lock screen, the full override was needed.

## Use

- `sudo`: touch within 10 seconds, or press Ctrl-C and type the password. Over ssh, and in scripts with `sudo -n` or `-S`, only the password is used.
- Lock screen: touch lightly when the screen is lit. After 5 wrong fingers only the password works, until you unlock with it.
- After about one minute without any key or movement the lit lock screen stops listening, so that the USB hub can rest. Press a key or move the pointer, then touch.
- After opening the lid the reader needs about 4 seconds. macOS locks the screen only 5 minutes after it went dark (System Settings > Lock Screen); before that there is nothing to unlock. Unlocking a locked screen right after a sleep is not tested yet.

| Command (after `sudo bash /Library/MedionFingerprint/fingerprint.sh`) | |
|---|---|
| `status` | places in the chip, what is active, the last events |
| `off`, `on` | touch off and on. Also `off sudo`, `off unlock` |
| `uninstall` | removes our prints, the stored password, the sudo line and the programs |

After changing your login password, run `fingerprint.sh password`. Until then a touch types the old password once, macOS refuses it, and you type the new one. `sudo` by touch is not affected.

## How safe is it?

**It is a convenience, not Touch ID.** This laptop has no Secure Enclave under macOS, FileVault does not work, and this macOS does not enforce program signatures strictly.

- Your login password is stored: encrypted with a key that only root can read, and then in your login keychain, which is itself encrypted with your password. Somebody who only steals the SSD has to guess your password first, so a short one is weak. **A program with root rights, or a harmful program in your account at the moment you touch, can get it.**
- MedionUnlock gets a wide permission that covers all apps. It types only into the real lock screen, but a bug or a manipulated copy could do more. `sudo` by touch does not need this permission and does not store a password.
- The chip answers without encryption or proof. Somebody who opens the laptop and replaces the reader can pretend a match. A device in a USB port is not accepted: we check the internal hub and the address.
- Any program on the laptop can talk to the reader, also without root. It could delete prints, or store another person's finger under our name. That needs the other person at your laptop.
- If a harmful program runs `sudo` in the background, your touch could be meant for that one. Touch only when you have just started `sudo` yourself.
- How easily a copied finger fools this sensor is not known to us.

What we do about it: our programs send only a fixed list of commands. "Delete everything" and firmware commands are not in it. Only prints with our own random label are ever deleted. The table is compared before and after every change. The password question always remains. At every start a check removes our line from `sudo` if it does not work.

**If `sudo` ever refuses to work at all** ("unable to initialize PAM"), restart. If that does not help:

```
osascript -e 'do shell script "rm /etc/pam.d/sudo_local" with administrator privileges'
```

## A lost print on a sister laptop

On an Acer with the same reader a stored print was gone once, and nobody knows why. From reading the code we think of: a second storing attempt that was taken back, Windows cleaning up prints it does not know, or a power cut of the chip during saving. On our Medion the second one fits: the print was there before Windows started and gone afterwards. None of this is proven. The programs there also sent "cancel" after a successful save, which the Linux driver does not do, so we do not either. `status` tells you if a print has vanished since the last look.

## Administrator windows, later

A plug-in for macOS' authorization system could bring touch to these windows. A mistake there can block every login, so it is left out. It would need a tested way back from recovery first.

## Credits

- [nwjq/Acer-SFA14-Hackintosh](https://github.com/nwjq/Acer-SFA14-Hackintosh) (MIT): first working driver and screen unlock for this reader in macOS. We follow its USB access, session check and way of typing.
- [libfprint](https://gitlab.freedesktop.org/libfprint/libfprint), Realtek driver (LGPL-2.1+): source of the protocol facts. We wrote our own code from a description and copied none.
- [RidgeKey](https://github.com/labrouss/RidgeKey) (MIT): ideas for testing a `sudo` module safely. [BLEUnlock](https://github.com/ts1/BLEUnlock): the original idea of typing into the lock screen.
