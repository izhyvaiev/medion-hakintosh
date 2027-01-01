# What the reader 3274:9003 expects (facts used by rtfp.c)

Realtek match-on-chip. Images and templates never leave the chip. Sources of these facts: the Realtek driver of
libfprint (`libfprint/drivers/realtek`, LGPL-2.1+) and the macOS program of nwjq (MIT). No code was copied.

Bulk OUT 1 carries commands and data, bulk IN 2 carries data and status.
A command is 12 bytes: type, number, 4 bytes parameter, 4 bytes address (zero), data length (low byte first).
Type 05 = no data, 45 = the chip sends data, 85 = we send data. After that the chip always sends a status packet, first byte 0 = good.
Before the first command: vendor control request to the device, request 7, value 13, 8 bytes in.

| Command | Parameter | Data | Meaning |
|---|---|---|---|
| 05 13 | 1 | | choose the operating system (only in the chip's memory) |
| 45 0d | | 2 | second byte = number of places |
| 45 0e | | 35 x places | table. Per place: byte 0 = used, byte 2 = finger kind, bytes 3-30 = label |
| 05 05 | | | start waiting for a finger |
| 45 06 | | 5 | first byte 0 = a finger was read |
| 45 08 | purpose | 9 | use this sample. 0 good, 1-10 bad sample, 11 no match, 12 error |
| 45 22 | | 42 | search. Byte 0 as above, byte 1 = finger kind, bytes 2-29 = label |
| 05 20 | place | | begin storing in this place |
| 45 10 | | 34 | is the finger known already? 0 = yes, 11 = no |
| 85 21 | ff | 32 | save with this label (28 bytes used) |
| 05 0f | place | | delete this place. **ff deletes everything and is refused by our code** |
| 05 07 | purpose | | stop waiting |

Prints of Windows (seen on this laptop): byte 1 = 1, kind f5, f6, f7 ..., then 32 random bytes, different for every finger. Ours: byte 1 = 0, kind ff, label, 4 zeros.

Purpose: 2 = search, 4 = store. Storing takes 8 good samples and one more for the final merge.
The status after 45 08, 45 10 and 45 22 is not meaningful, the data tells the result.
No cancel after a successful save: libfprint does not send one, the earlier macOS program did.
Never used: 05 11 (rewrites a stored template after a match), everything for firmware (86, 46) and the secure set of Windows.
