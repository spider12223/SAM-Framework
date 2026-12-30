"""Do hidden test games move the real mouse? python tests/tools/mouse_check.py [seconds]   while tests run.
Only reads where the mouse is, about a thousand times a second: a hand never moves it 150 pixels between two looks, a program does."""
import collections, ctypes, sys, time
from ctypes import wintypes
u = ctypes.windll.user32; u.SetProcessDPIAware(); ctypes.windll.winmm.timeBeginPeriod(1)
p, r = wintypes.POINT(), wintypes.RECT(); whole = (u.GetSystemMetrics(76), u.GetSystemMetrics(77), u.GetSystemMetrics(78), u.GetSystemMetrics(79))
end = time.time() + float(sys.argv[1] if len(sys.argv) > 1 else 30); last = None; looks = locked = 0; jumps = collections.Counter()
while time.time() < end:
    begun = time.perf_counter(); u.GetCursorPos(ctypes.byref(p)); now = (p.x, p.y); looks += 1
    if last and time.perf_counter() - seen < 0.004 and abs(now[0] - last[0]) + abs(now[1] - last[1]) > 150: jumps[now] += 1
    last, seen = now, begun
    u.GetClipCursor(ctypes.byref(r)); locked += (r.right - r.left, r.bottom - r.top) != whole[2:]
    time.sleep(0.001)
print(f'{looks} looks, {sum(jumps.values())} jumps {jumps.most_common(4)}, mouse locked in {locked} looks (a game the user plays does that too)'); sys.exit(bool(jumps))
