"""Every test there is, in the real game, in about six minutes: python tests/run_all_tests.py [copies folder] [options]

  --game DIR    the installed Barony (default: $BARONY_DIR, else Steam's usual folder); it is only ever read
  --exe FILE    the barony.exe to test (default: ../Barony/build-steam/Release, else the installed one)
  --also LIST   a second list with tests of your own; may be given more than once (see the end of all_tests.txt)

  --copies N    how many game copies to use at once (default 6)
  --only TEXT   only the lines of all_tests.txt with TEXT in them (a regular expression); the rest are not run
  --try LINE    a line that is not in all_tests.txt (yet), written the same way; may be given more than once
  --first N     the first copy to use (default 1), to try something while another run has the copies before it
  --speed N     how many times faster than real time the games may run (default 100: as fast as the PC can)
  --draw        draw every picture, as in the real game (the default skips that, see loopback_net/dev.c)
  --repeat N    each line N times, to see whether a failure comes back
  --no-sync     leave the copies as they are (default: put the newest exe and every mod into them first)

The tests are the lines of tests/all_tests.txt. The games are hidden, muted and at low priority, and run from
copies of the game (g1, g2, ...) that this script makes itself; the installed game is only ever read.
A game Windows refused to start is no result and is started again. Exit code 0 only when every line passed.
A failed line says why: the check, the crash with its calls, where a hung game is, who died of what, the errors in the log.
"""
import _winapi, argparse, ctypes, filecmp, json, os, pathlib, re, shutil, subprocess, sys, threading, time, zlib

HERE = os.path.dirname(os.path.abspath(__file__)); REPO = os.path.dirname(HERE)
BASH = next((b for up in pathlib.Path(shutil.which('git') or '.').parents if (b := up / 'bin' / 'bash.exe').exists() and (up / 'cmd').exists()), 'bash')   # Git's own, not WSL's
SHARED = ('sound', 'music', 'images', 'models', 'themes', 'maps', 'fonts', 'lang')   # only ever read: one set on disk and in memory
sys.path.insert(0, os.path.join(HERE, 'tools')); import stacks
LOW = subprocess.BELOW_NORMAL_PRIORITY_CLASS | subprocess.CREATE_NO_WINDOW

ap = argparse.ArgumentParser()
ap.add_argument('folder', nargs='?', default=os.path.join(REPO, '..', 'SAM-test-copies'))
ap.add_argument('--game', default=os.environ.get('BARONY_DIR', r'C:\Program Files (x86)\Steam\steamapps\common\Barony')); ap.add_argument('--exe'); ap.add_argument('--also', action='append', default=[])
ap.add_argument('--copies', type=int, default=6); ap.add_argument('--only', default=''); ap.add_argument('--speed', type=int, default=100)
ap.add_argument('--repeat', type=int, default=1); ap.add_argument('--no-sync', action='store_true'); ap.add_argument('--draw', action='store_true')
ap.add_argument('--try', dest='tries', action='append', default=[]); ap.add_argument('--first', type=int, default=1)
opt = ap.parse_args(); sys.stdout.reconfigure(encoding='utf-8', errors='replace')
BUILT = os.path.join(REPO, '..', 'Barony', 'build-steam', 'Release', 'barony.exe')
EXE = os.path.abspath(opt.exe or (BUILT if os.path.exists(BUILT) else os.path.join(opt.game, 'barony.exe')))
MAP = EXE[:-3] + 'map'   # the linker's names for this exe: crashes and hangs are told by function
FOLDER = os.path.abspath(opt.folder); OUT = os.path.join(FOLDER, 'results'); TIMES = os.path.join(FOLDER, 'times.json')
assert 'steamapps' not in FOLDER.lower(), 'not in the Steam folder'


def patiently(start, *args, **how):
    """Windows sometimes refuses to start a program for a moment ("Access is denied"): asks again for a minute."""
    for again in range(20):
        try: return start(*args, creationflags=LOW, **how)
        except PermissionError: time.sleep(3)
    raise RuntimeError(f'Windows would not start {args[0][0]}')


# ---- the copies --------------------------------------------------------------------------------------------------

def make_copy(game):
    """The first copy comes from the installed game. The others share its big read-only folders."""
    first = os.path.join(FOLDER, 'g1')
    if game == first:
        shutil.copytree(opt.game, game, ignore=shutil.ignore_patterns('mods', 'savegames', 'logfiles', 'sam_*'))
    else:
        top = lambda d, names: [n for n in names if d == first and (n in SHARED or n in ('mods', 'savegames', 'logfiles') or n.startswith(('sam_', 'mp_')))]
        shutil.copytree(first, game, ignore=top)
    os.makedirs(os.path.join(game, 'mods'), exist_ok=True)
    print('made', game, flush=True)


def share(game):
    """Swaps a copy's own read-only folders for links to the first copy's."""
    for d in SHARED:
        ours, theirs = os.path.join(game, d), os.path.join(FOLDER, 'g1', d)
        if os.path.isjunction(ours): continue
        if os.path.isdir(ours): shutil.rmtree(ours)
        _winapi.CreateJunction(theirs, ours)
    ours, theirs = os.path.join(game, 'models.cache'), os.path.join(FOLDER, 'g1', 'models.cache')
    if not (os.path.exists(ours) and os.path.samefile(ours, theirs)):
        if os.path.exists(ours): os.remove(ours)
        os.link(theirs, ours)


def quiet(game):
    """No sound, a small window, no holiday theme."""
    path = os.path.join(game, 'config', 'config.json'); text = open(path, encoding='utf-8').read()
    new = re.sub(r'("\w+_volume": )[\d.]+', r'\g<1>0.0', text)
    for key, value in (('holiday_themes_enabled', 'false'), ('vsync_enabled', 'false'), ('fps', '60.0'), ('resolution_x', '640'), ('resolution_y', '480')):
        new = re.sub(rf'("{key}": )[^,\n]+', rf'\g<1>{value}', new)
    if new != text: open(path, 'w', encoding='utf-8').write(new)
    left = [v for v in re.findall(r'"\w+_volume": ([\d.]+)', new) if float(v)]
    assert '_volume"' in new and not left, 'not muted: ' + game


def files(d): return {os.path.relpath(os.path.join(a, f), d) for a, _, fs in os.walk(d) for f in fs}


def sync(game, tops):
    if not filecmp.cmp(EXE, os.path.join(game, 'barony.exe'), False): shutil.copy2(EXE, os.path.join(game, 'barony.exe'))
    for top in tops:
        for name in os.listdir(top):
            src, dst = os.path.join(top, name), os.path.join(game, 'mods', name)
            if not os.path.isfile(os.path.join(src, 'mod.json')): continue
            want, have = files(src), files(dst)
            for f in have - want: os.remove(os.path.join(dst, f))
            for f in want:
                if f not in have or not filecmp.cmp(os.path.join(src, f), os.path.join(dst, f), False):
                    os.makedirs(os.path.dirname(os.path.join(dst, f)), exist_ok=True); shutil.copy2(os.path.join(src, f), os.path.join(dst, f))


# ---- one game ----------------------------------------------------------------------------------------------------

class Memory(ctypes.Structure):
    _fields_ = [('size', ctypes.c_ulong), ('load', ctypes.c_ulong)] + [(n, ctypes.c_ulonglong) for n in ('total', 'free', 'commit', 'commit_free', 'v', 'v_free', 'x')]


def room(gigabytes=3):
    """Waits until the PC has the memory for one more game."""
    while True:
        m = Memory(); m.size = ctypes.sizeof(m); ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
        if m.free > 1.5 * 2**30 and m.commit_free > gigabytes * 2**30: return
        time.sleep(1)


FLAGS = {'--continue': 'continue'}   # the runner's options that take no value
SILENT = 45   # seconds without a new line in either log; a healthy test says something at least every 12
NOT_STARTED = (0xC0000142, 0xC0000017, 0xC000012D)   # a DLL would not start, no memory, no commit left
running, lock, starting = set(), threading.Lock(), threading.Lock()


def launch(game, mods, args, speed, env):
    """Starts the game with run_mod_test.sh's own options, as the flags they stand for."""
    cmd = [os.path.join(game, 'barony.exe'), '-samtest=' + mods, '-windowed', '-size=640x480', f'-samtestfast={speed}']
    args = list(args)
    if '--timeout' not in args: args += ['--timeout', '180']
    while args:
        a = args.pop(0)
        cmd.append('-samtest' + (FLAGS[a] if a in FLAGS else a[2:] + '=' + args.pop(0)))
    for f in ('sam_log.txt', 'log.txt', 'crash.txt'):
        if os.path.exists(os.path.join(game, f)): os.remove(os.path.join(game, f))
    with starting:   # one at a time, so each sees the memory the one before it took
        room()
        p = patiently(subprocess.Popen, cmd, cwd=game, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        time.sleep(0.7)
    with lock: running.add(p)
    return p


def finish(p, game, args, log):
    """Its exit code, what its log says, and why it failed."""
    limit = int(args[args.index('--timeout') + 1]) if '--timeout' in args else 180; stuck = ''; began = heard = time.time(); size = 0
    while p.poll() is None:   # the game's own watchdog ends a test that goes on too long; this ends one that hangs or has nothing more to say
        time.sleep(0.2); now = sum(os.path.getsize(f) for f in (os.path.join(game, n) for n in ('sam_log.txt', 'log.txt')) if os.path.exists(f))
        if now != size: size = now; heard = time.time()
        if time.time() - heard > SILENT or time.time() - began > limit + 30: stuck = f'NOTHING NEW for {time.time() - heard:.0f} s. ' + where(p.pid); p.kill(); p.wait()
    code = p.returncode
    with lock: running.discard(p)
    text = ''
    if os.path.exists(os.path.join(game, 'sam_log.txt')):
        shutil.copy2(os.path.join(game, 'sam_log.txt'), log); text = open(log, encoding='utf-8', errors='replace').read()
    if os.path.exists(os.path.join(game, 'log.txt')): shutil.copy2(os.path.join(game, 'log.txt'), log[:-4] + '.game.log')
    said = re.findall(r'The mod reported .*', text)[-1:] or re.findall(r'RESULT.*', text)[-1:] or [l for l in text.splitlines() if 'TEST' in l][-2:-1]
    return code & 0xFFFFFFFF, ' '.join(s.replace('The mod reported ', '') for s in said), why(game, code & 0xFFFFFFFF, text, stuck) if code else []


names = None
def named(offset):
    global names
    with lock:
        if names is None: names = stacks.Map(MAP) if VARS else lambda o: f'barony.exe+{o:x}'
    return names(offset)


def where(pid):
    """What a hung game's main thread is doing: the calls that every one of ten looks saw."""
    try:
        named(0); g = stacks.Game(pid, names); looks = []
        for _ in range(10): looks.append(g.stack(g.main_thread())); time.sleep(0.1)
        g.close(); always = [n for n in looks[0] if all(n in l for l in looks)]
        if next((n for n in always if not n.endswith('.dll')), '') == 'SDL_main': return 'The game still runs, but the test has stopped'
        return 'HUNG in ' + ' < '.join(always[:9])
    except Exception as e: return f'HUNG, and could not be looked into: {e!r}'


def why(game, code, text, stuck):
    out = [stuck] if stuck else []
    crash = read(game, 'crash.txt').splitlines()
    if crash:
        calls = [named(int(l[11:], 16)) if l.startswith('barony.exe+') else l.split('+')[0] for l in crash[1:]]
        out.append('CRASHED: ' + crash[0]); out.append('   in ' + ' < '.join([c for i, c in enumerate(calls) if c != (calls[i - 1] if i else '')][:12]))
    elif code > 9 and not stuck: out.append(f'ended with code {code:#x} and no crash report')
    out += re.findall(r'(?:failed: |FAIL  ).*', text)[:6]
    out += ['log: ' + e for e in dict.fromkeys(re.sub(r'^.*?ERROR\s*', '', l).strip() for l in text.splitlines() if l.startswith('!!!'))][:6]
    game_log = [re.sub(r'^\[[\d-]+\] ', '', l) for l in read(game, 'log.txt').splitlines()]
    for i, l in enumerate(game_log):
        if l.startswith('You die...'): out.append('A PLAYER DIED: ' + ' | '.join([x for x in game_log[:i] if x.strip() and not x.startswith(('loading ', 'initialized mesh'))][-3:])); break
    if code == 2 or stuck:   # it never finished: the last things it said
        said = [l for l in text.split('SESSION SUMMARY')[0].splitlines() if l.strip() and 'TEST    ' not in l]
        out += ['last: ' + l[:200] for l in said[-5:]]
    return out


# ---- one line of the list ----------------------------------------------------------------------------------------

class Line:
    def __init__(self, text, home=REPO):
        self.text = text; self.home = home; self.then = self.online = self.pc = self.errors = False; self.sound = False; self.loss = self.eat = self.late = ''; self.speed = 0
        text, _, self.check = (s.strip() for s in text.partition('@@'))
        words = text.split()
        while True:
            w = words[0]
            if w == 'then': self.then = True
            elif w == 'online': self.online = True
            elif w == 'errors': self.errors = True   # script errors are part of the test
            elif w == 'pc': self.pc = True   # a command that needs no game
            elif w == 'real': self.speed = -1   # the test measures real time
            elif w == 'sound': self.sound = True   # it listens: sounds are really loaded
            elif w.startswith(('loss=', 'eat=', 'late=')): setattr(self, *w.split('=', 1))
            elif w.startswith('speed='): self.speed = int(w[6:])
            else: break
            words.pop(0)
        self.copies = 0 if self.pc else 2 if self.online else 1
        self.mods, rest = words[0], words[1:]; cut = rest.index('--') if '--' in rest else len(rest)
        self.args, self.join_args = rest[:cut], rest[cut + 1:]
        self.name = re.sub(r'\W+', '_', self.text.split('@@')[0]).strip('_')[:90]

    def run(self, games):
        if self.pc:
            began = time.time(); c = shell(self.text[3:], self.home); said = [l for l in (c.stdout + c.stderr).splitlines() if l.strip()]
            return c.returncode == 0, f'[{c.returncode}] ' + ('\n      '.join(l[:200] for l in said[-1 if c.returncode == 0 else -8:])), time.time() - began
        speed = 0 if self.speed < 0 else self.speed or opt.speed
        env = dict(os.environ, SDL_WINDOW_NO_ACTIVATION_WHEN_SHOWN='1', BARONY_DIR=games[0].replace('\\', '/'), SAMLP_DEV='1', SAMLP_SPEED=str(speed),
                   SAMLP_VARS=VARS, SAMLP_SOUND=str(int(self.sound)), SAMLP_DRAW=str(int(opt.draw)))
        if self.loss: env['SAMLP_LOSS'] = self.loss
        if self.eat: env['SAMLP_EAT'] = self.eat
        if self.late: env['SAMLP_LATE'] = self.late
        logs = [os.path.join(OUT, f'{self.name}_{os.path.basename(games[0])}{s}.log') for s in (('_host', '_joiner') if self.online else ('',))]
        for again in range(5):
            begun = os.path.join(OUT, f'{self.name}_{os.path.basename(games[0])}.start'); open(begun, 'w').close(); began = time.time()
            if self.online:
                port = 57200 + zlib.crc32(FOLDER.lower().encode()) % 500 * 16 + int(os.path.basename(games[0])[1:])   # two folders at the same time must not meet
                for g in games:
                    if os.path.exists(os.path.join(g, 'samlp.txt')): os.remove(os.path.join(g, 'samlp.txt'))
                pair = {'SAMLP_RUN': str(os.getpid() * 1000 + int(time.time() * 10) % 1000)}   # they start together: the joiner knocks when the host's door is open
                host = launch(games[0], self.mods, ['--host', str(port)] + self.args, speed, dict(env, **pair, SAMLP_PAIR=f'{port}:0'))
                join = launch(games[1], self.mods, ['--join', f'127.0.0.1:{port}'] + self.join_args, speed, dict(env, **pair, SAMLP_PAIR=f'{port}:1'))
                ends = [finish(join, games[1], self.join_args, logs[1])]; ends.insert(0, finish(host, games[0], self.args, logs[0]))
            else: ends = [finish(launch(games[0], self.mods, self.args, speed, env), games[0], self.args, logs[0])]
            if not any(e[0] in NOT_STARTED for e in ends): break
            time.sleep(5)
        ok = all(e[0] == 0 for e in ends); note = ' / '.join(f'[{e[0]:#x}] {e[1]}' if e[0] > 9 else f'[{e[0]}] {e[1]}' for e in ends)
        for who, e in zip(('host: ', 'joiner: ') if self.online else ('',), ends): note += ''.join('\n      ' + who + f[:400] for f in e[2])
        for l in () if self.errors else logs:   # what comes after a script error in a test is never checked
            broken = list(dict.fromkeys(re.findall(r'(?:Error in \[|Watchdog killed ).*', read(os.path.dirname(l), os.path.basename(l)))))
            if broken and ok: ok = False; note += ''.join('\n      SCRIPT ERROR: ' + b[:300] for b in broken[:3])
        if self.loss:   # a run that lost nothing proves nothing
            lost = [read(g, 'samlp.txt').split()[1:4:2] for g in games]; note += ' | lost ' + ', '.join('/'.join(x) for x in lost)
            if not any(len(x) == 2 and int(x[0]) >= 20 for x in lost): ok = False; note += ' TOO LITTLE LOST'
        if self.check:
            c = shell(' '.join(f'"{a}"' for a in (*self.check.split(), logs[-1].replace('\\', '/'), begun.replace('\\', '/'))).replace('"', 'bash "', 1), self.home, env)
            ok = ok and c.returncode == 0; note += f' | log check {c.returncode}'
            if c.returncode: note += ''.join('\n      ' + l for l in (c.stdout + c.stderr).splitlines() if 'FAIL' in l)[:1200] or '\n      ' + (c.stdout + c.stderr)[-300:]
        if not ok:   # the next run of the same line writes over its log
            os.makedirs(os.path.join(OUT, 'failed'), exist_ok=True)
            for l in [l[:-4] + end for l in logs for end in ('.log', '.game.log')]:
                if os.path.exists(l): shutil.copy2(l, os.path.join(OUT, 'failed', time.strftime('%H%M%S_') + os.path.basename(l)))
        return ok, note, time.time() - began


def shell(command, home, env=None):
    """In Git's bash, again when Windows would not let it start something."""
    for again in range(4):
        c = patiently(subprocess.run, [BASH, '-c', command], cwd=home, env=env, capture_output=True, text=True, encoding='utf-8', errors='replace')
        refused = 'fork' in c.stderr or c.returncode in (254, 126) or re.search(r'spawnSync .*(EACCES|EPERM|UNKNOWN|ENOMEM)|WinError 5\b', c.stdout + c.stderr)
        if c.returncode == 0 or not refused: break
        time.sleep(3)
    return c


def read(game, name):
    try: return open(os.path.join(game, name), encoding='utf-8', errors='replace').read()
    except OSError: return ''


# ---- all of them -------------------------------------------------------------------------------------------------

def main():
    global VARS
    begun = time.time(); os.makedirs(OUT, exist_ok=True)
    VARS = stacks.variables(EXE, MAP)
    if not VARS: print('NOTE: barony.map does not belong to this exe (build with tests/tools/build.sh): slower, and crashes without names', flush=True)
    games = [os.path.join(FOLDER, f'g{n + opt.first}') for n in range(opt.copies)]
    lines, tops, before, after = [], [os.path.join(HERE, 'mods'), os.path.join(REPO, 'examples')], [], []
    for path in [os.path.join(HERE, 'all_tests.txt')] + [os.path.abspath(p) for p in opt.also]:
        home = os.path.dirname(os.path.dirname(path))
        for text in open(path, encoding='utf-8'):
            text = text.split('#')[0].strip(); word, _, rest = text.partition(' ')
            if word == 'mods': tops.append(os.path.join(home, rest))
            elif word in ('before', 'after'): (before if word == 'before' else after).append((rest, home))
            elif text: lines.append((text, home))
    def prepare(commands, more=''):
        for command, home in commands:
            c = shell(command + more, home)
            if c.returncode: raise SystemExit(f'{command}: {c.stdout}{c.stderr}')
    if not opt.no_sync and not opt.tries: prepare(before)
    for g in games:
        if not os.path.isdir(g): make_copy(g)
        if os.path.basename(g) != 'g1': share(g)
        quiet(g)
        if not opt.no_sync: sync(g, tops)
    if not opt.no_sync:
        patiently(subprocess.run, [sys.executable, os.path.join(HERE, 'tools', 'loopback_net', 'make.py'), *games], check=True, stdout=subprocess.DEVNULL)
        prepare(after, ''.join(f' "{g}"' for g in games).replace('\\', '/'))

    chains = []   # lines that follow each other in one copy
    for text, home in [(t, REPO) for t in opt.tries] or lines:
        line = Line(text, home)
        if line.then: chains[-1].append(line)
        else: chains.append([line])
    chains = [c for c in chains if any(re.search(opt.only, l.text) for l in c)] * opt.repeat
    total = sum(map(len, chains))
    try: times = json.load(open(TIMES))
    except (OSError, ValueError): times = {}
    cost = lambda c: sum(times.get(l.text, 60) * l.copies for l in c)
    chains.sort(key=cost, reverse=True)   # the longest first, so nothing long is left over at the end
    print(f'{total} runs on {len(games)} copies, set up in {time.time() - begun:.0f} s', flush=True)

    free, done, bad, ready, threads = list(games), [0], [], threading.Condition(), []

    def work(chain, mine):
        try:
            for l in chain:
                try: ok, note, took = l.run(mine)
                except Exception as e: ok, note, took = False, f'the runner: {e!r}', 0
                with ready:
                    done[0] += 1; times[l.text] = round(took, 1)
                    if not ok: bad.append(l.text)
                    print(f'{"ok  " if ok else "FAIL"} {done[0]:3}/{total} {time.time() - begun:4.0f} s  {l.text[:110]}  ({took:.0f} s) {note}', flush=True)
        finally:
            with ready: free.extend(mine); ready.notify()

    try:
        while chains:
            with ready:
                while not (pick := next((c for c in chains if c[0].copies <= len(free)), None)): ready.wait(1)
                chains.remove(pick); mine = [free.pop(0) for _ in range(pick[0].copies)]
            threads.append(threading.Thread(target=work, args=(pick, mine), daemon=True)); threads[-1].start()
        for t in threads:
            while t.is_alive(): t.join(1)
    finally:
        with lock:
            for p in running: p.kill()
        if not opt.tries: json.dump(times, open(TIMES, 'w'), indent=0)
    took = time.time() - begun
    print(f'\n{total - len(bad)} of {total} passed in {took / 60:.1f} minutes' + ''.join('\n  FAILED: ' + b for b in bad), flush=True)
    return 1 if bad or not total else 0


if __name__ == '__main__': sys.exit(main())
