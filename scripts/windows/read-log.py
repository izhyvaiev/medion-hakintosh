"""Prints the kernel log of the last macOS start, from Windows, read only. As administrator:
    python -I read-log.py 8 > log.txt        8 = Windows' number of the small Apple iSC partition (Get-Partition)
The log lies in the last 1 MiB of that partition. Check it for addresses and serial numbers before you share it."""
import struct, sys
part = int(sys.argv[1]); disk = int(sys.argv[2]) if len(sys.argv) > 2 else 0
import ctypes, msvcrt
from ctypes import wintypes
with open(rf'\\.\Harddisk{disk}Partition{part}', 'rb', buffering=0) as f:
    k = ctypes.WinDLL('kernel32', use_last_error=True); out = ctypes.create_string_buffer(8); got = wintypes.DWORD()
    if not k.DeviceIoControl(wintypes.HANDLE(msvcrt.get_osfhandle(f.fileno())), 0x0007405C, None, 0, out, 8, ctypes.byref(got), None): sys.exit('cannot read the partition size')
    size, = struct.unpack('<Q', out.raw); f.seek(size - (1 << 20)); d = f.read(1 << 20)
if d[:8] != b'X1ELOG01': sys.exit('no kernel log here')
seq, pos, cap, wrapped = struct.unpack_from('<4I', d, 8); body = d[4096:4096 + cap] if d[64:4096].strip(b'\0') == b'' else d[64:64 + cap]
if wrapped: body = body[pos % cap:] + body[:pos % cap]
sys.stdout.buffer.write(body.replace(b'\0', b''))
