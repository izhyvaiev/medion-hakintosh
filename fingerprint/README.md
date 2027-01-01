# Fingerprint reader for macOS on the MEDION 14 S1 Elite

Start: `sudo bash /Volumes/MACBOOT/fingerprint/fingerprint.sh`. User guide: `docs/fingerprint.md` of medion-hakintosh.

| Part | Job |
|---|---|
| `medion-fp` (root) | the only program that talks to the reader, and the service for the lock screen |
| `pam_medion_fp.so` | sudo module, starts `medion-fp match` and waits at most 20 s |
| `MedionUnlock.app` (user) | sees the lock screen, types the password after a match |
| `medion-pamcheck` | loads the module in a test service before sudo gets it |
| `/Library/MedionFingerprint/state` (root only) | list of our prints, `accepted` prints of Windows, key, switches, counters, short history |

`build.sh` builds in Linux, `tests/run.sh` and `tests/dry-run.sh` test without hardware, `src/PROTOCOL.md` describes the reader.

## What a test result means

| Result | Meaning |
|---|---|
| "reader was not found" | the hub did not bring it back: restart, not sleep. If it stays, compare `ioreg -p IOUSB -w0` with address 03120000 |
| "does not answer as expected" + USB code | the code is Apple's IOReturn. e00002c0 and e00002ed = gone or not answering, e0004051 = no answer in time, e000404f = pipe stalled |
| `used=0` although Windows has a finger | the two systems do not share the table |
| "Other prints: DIFFERENT" | storing disturbed a print of Windows: stop, test Windows Hello |
| "since the last look: N gone" | prints vanished between two visits, the answer to the open question of the Acer |
| "names it in a way this program does not expect" | the chip matched a finger of Windows, but the answer does not fit the table. The line says how far it fits; compare with command 45 22 in PROTOCOL.md |
| "does not accept the module" | sudo cannot load our arm64e file, already taken back |
| sudo asks for the password at once | session check (ssh, locked), reader absent, or touch paused. `status` shows the history |
| "matched, but the password did not arrive" | permission too narrow, or the password field was not ready |
| no match recorded at the lock screen | the helper does not listen: check `keys=1 box=1` in `status` |

## Exit codes of `medion-fp`

`match`/`try`: 42 match. 10 + n otherwise: 11 USB, 12 answer, 13 time over, 14 other finger, 15 stored already, 16 full, 17 not in the reader, 18 cancelled, 19 absent, 20 in use, 21 another print changed, 22 refused.
