"""any_version.py <mac program>: takes the version it was linked with off every @rpath library.

macOS can refuse a library that says it is older than the one a program was linked with. Which SDL Barony.app brings is up to
the game, so the program asks for the library by name only."""
import struct, sys
path = sys.argv[1]; b = bytearray(open(path, 'rb').read()); n = 0
starts = [struct.unpack_from('>5I', b, 8 + 20 * i)[2] for i in range(struct.unpack_from('>I', b, 4)[0])] if b[:4] == b'\xca\xfe\xba\xbe' else [0]
for at in starts:
    assert struct.unpack_from('<I', b, at)[0] == 0xFEEDFACF; p = at + 32
    for _ in range(struct.unpack_from('<I', b, at + 16)[0]):
        cmd, size, name = struct.unpack_from('<3I', b, p)
        if cmd in (0xC, 0x80000018) and bytes(b[p + name:p + name + 6]) == b'@rpath': struct.pack_into('<I', b, p + 20, 0); n += 1
        p += size
open(path, 'wb').write(b); print(n, 'libraries by name only')
