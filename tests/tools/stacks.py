"""Where a running game copy is, from outside, without changing it (used by run_all_tests.py for hangs, and to find what is slow).

  python tests/tools/stacks.py <pid> [seconds] [samples a second]     what it spends its time on (default 5 s, 100 a second)

Names come from the linker's map, which has to belong to the exe: build.sh writes it with every build.
"""
import bisect, collections, ctypes as C, ctypes.wintypes as W, os, re, sys, time

k = C.WinDLL('kernel32', use_last_error=True); d = C.WinDLL('dbghelp', use_last_error=True); ps = C.WinDLL('psapi')
V, Q, D = C.c_void_p, C.c_ulonglong, W.DWORD
k.OpenProcess.restype = k.OpenThread.restype = k.CreateToolhelp32Snapshot.restype = V
for f, a in ((k.SuspendThread, [V]), (k.ResumeThread, [V]), (k.CloseHandle, [V]), (k.GetThreadContext, [V, V]), (k.Thread32First, [V, V]), (k.Thread32Next, [V, V])): f.argtypes = a
d.SymInitializeW.argtypes = [V, W.LPCWSTR, W.BOOL]; d.SymCleanup.argtypes = [V]
d.SymFunctionTableAccess64.argtypes = d.SymGetModuleBase64.argtypes = [V, Q]; d.SymFunctionTableAccess64.restype = V; d.SymGetModuleBase64.restype = Q
d.StackWalk64.argtypes = [D, V, V, V, V, V, V, V, V]


class Thread(C.Structure): _fields_ = [('size', D), ('usage', D), ('id', D), ('pid', D), ('pri', C.c_long), ('dpri', C.c_long), ('flags', D)]
class Addr(C.Structure): _fields_ = [('offset', Q), ('seg', W.WORD), ('mode', D)]
class Frame(C.Structure): _fields_ = [('pc', Addr), ('ret', Addr), ('frame', Addr), ('stack', Addr), ('bstore', Addr), ('table', V), ('params', Q * 4), ('far', W.BOOL), ('virtual', W.BOOL), ('res', Q * 3), ('help', C.c_byte * 112)]


class Map:
    """Function names of the exe by address."""
    def __init__(self, path):
        self.at, self.name = [], []; rows = []
        for l in open(path, errors='replace'):
            m = re.match(r'\s*0001:([0-9a-f]{8})\s+(\S+)\s+([0-9a-f]{16})', l)
            if m: rows.append((int(m[3], 16) - 0x140000000, self.plain(m[2])))
        for a, n in sorted(rows): self.at.append(a); self.name.append(n)

    @staticmethod
    def plain(n):
        if n[:1] != '?': return n
        n = re.sub(r'\?A0x[0-9a-f]+@', '', n); m = re.match(r'\?\??([\w<>$]+)@([\w@]*?)@@', n)
        return '::'.join([*reversed([x for x in m[2].split('@') if x]), m[1]]) if m else n[:70]

    def __call__(self, offset): return self.name[max(0, bisect.bisect_right(self.at, offset) - 1)]


class Game:
    def __init__(self, pid, names):
        self.pid, self.names = pid, names; self.h = V(k.OpenProcess(0x1F0FFF, False, pid)); assert self.h.value, 'no such process'
        d.SymInitializeW(self.h, None, True); self.mods = []
        a = (V * 512)(); need = D(); ps.EnumProcessModules(self.h, a, C.sizeof(a), C.byref(need))
        for m in a[:need.value // 8]:
            b = C.create_unicode_buffer(260); ps.GetModuleBaseNameW(self.h, V(m), b, 260); self.mods.append((m, b.value))
        self.mods.sort(); self.base = next(m for m, n in self.mods if n.lower() == 'barony.exe')

    def threads(self):
        s = V(k.CreateToolhelp32Snapshot(4, 0)); t = Thread(); t.size = C.sizeof(t); out = []; more = k.Thread32First(s, C.byref(t))
        while more:
            if t.pid == self.pid: out.append(t.id)
            more = k.Thread32Next(s, C.byref(t))
        k.CloseHandle(s); return out

    def called(self, pc):
        i = bisect.bisect_right(self.mods, (pc, chr(0x10ffff))) - 1
        if i < 0: return '?'
        base, name = self.mods[i]
        return self.names(pc - base) if base == self.base else name

    def stack(self, tid, deep=40):
        """The names of one thread's calls, the innermost first."""
        t = V(k.OpenThread(0x5A, False, tid))
        if not t.value: return []
        raw = C.create_string_buffer(1232 + 16); p = C.addressof(raw) + -C.addressof(raw) % 16; pcs = []
        D.from_address(p + 0x30).value = 0x10000B
        if k.SuspendThread(t) == 0xFFFFFFFF: k.CloseHandle(t); return []
        try:
            if k.GetThreadContext(t, V(p)):
                f = Frame(); f.pc.offset, f.stack.offset, f.frame.offset = (Q.from_address(p + o).value for o in (0xF8, 0x98, 0xA0)); f.pc.mode = f.stack.mode = f.frame.mode = 3
                while len(pcs) < deep and d.StackWalk64(0x8664, self.h, t, C.byref(f), V(p), None, d.SymFunctionTableAccess64, d.SymGetModuleBase64, None) and f.pc.offset: pcs.append(f.pc.offset)
        finally: k.ResumeThread(t); k.CloseHandle(t)
        return [self.called(x) for x in pcs]

    def main_thread(self): return self.threads()[0]

    def close(self): d.SymCleanup(self.h); k.CloseHandle(self.h)


def variables(exe, map_path):
    """SAMLP_VARS for loopback_net/dev.c; '' when the map is of another build than the exe."""
    b = open(exe, 'rb').read(4096); stamp = int.from_bytes(b[(at := int.from_bytes(b[0x3c:0x40], 'little') + 8):at + 4], 'little')
    if not os.path.exists(map_path) or f'Timestamp is {stamp:08x}' not in open(map_path, errors='replace').read(300): return ''
    want = {f'?{n}@@3': n for n in ('introstage', 'initialized', 'fadeout', 'fadefinished')} | {f'?{n}@@3': n for n in ('GO_GetPixelU32', 'getFPSScale')}; out = []
    for l in open(map_path, errors='replace'):
        w = l.split()
        if len(w) > 2 and w[1].startswith('?') and (n := want.get(w[1].partition('@@')[0] + '@@3')): out.append(f'{n}:{int(w[2], 16) - 0x140000000:x}')
    return ','.join(out)


def newest_map():
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), *'../../Barony/build-steam/Release/barony.map'.split('/'))


def spends(pid, seconds=5, rate=100, tid=None):
    g = Game(pid, Map(newest_map())); tid = tid or g.main_thread(); leaf, within, n = collections.Counter(), collections.Counter(), 0; end = time.time() + seconds
    while time.time() < end:
        s = g.stack(tid)
        if not s: break
        n += 1; leaf[s[0]] += 1; within.update(set(s)); time.sleep(1 / rate)
    g.close(); return n, leaf, within


if __name__ == '__main__':
    n, leaf, within = spends(int(sys.argv[1]), *map(float, sys.argv[2:4]))
    print(n, 'samples; in it, with all it calls:'); [print(f'  {100 * c / n:5.1f}%  {x}') for x, c in within.most_common(45)]
    print('in it, itself:'); [print(f'  {100 * c / n:5.1f}%  {x}') for x, c in leaf.most_common(20)]
