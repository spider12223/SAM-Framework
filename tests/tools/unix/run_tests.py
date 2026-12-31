#!/usr/bin/env python3
"""The tests of ../../all_tests.txt on Linux or macOS: python3 run_tests.py --game <folder> --exe <barony> [options]

  --game DIR    a folder with Barony's own data (books, data, images, ...); it is only ever read
  --exe FILE    the program built by tools/unix/build.sh
  --libs DIR    where its libraries are (default: next to the program); tools/unix/stand_ins.py makes some for tests
  --work DIR    where the copies' own folders go (default: ./sam-tests)
  --copies N    how many games at once (default 4)
  --only TEXT   only the lines with TEXT in them (a regular expression);   --repeat N;   --also LIST
  --draw        really draw every picture (Linux; slower)
  --list FILE   only the lines that are in this file too
  --speed N     how many times faster than real time (default 100: as fast as it goes)

Each copy has a home folder of its own, so it has its own ~/.barony: mods, saves and logs. Lines that start with pc need
no game and are left to run_all_tests.py, which also explains how a line is written.
"""
import argparse, os, re, shutil, subprocess, sys, threading, time, zlib
HERE = os.path.dirname(os.path.abspath(__file__)); REPO = os.path.abspath(os.path.join(HERE, '..', '..', '..')); MAC = sys.platform == 'darwin'
ap = argparse.ArgumentParser()
for a in ('--game', '--exe'): ap.add_argument(a, required=True)
ap.add_argument('--libs'); ap.add_argument('--work', default='sam-tests'); ap.add_argument('--copies', type=int, default=4)
ap.add_argument('--only', default=''); ap.add_argument('--repeat', type=int, default=1); ap.add_argument('--also', action='append', default=[])
ap.add_argument('--speed', type=int, default=100); ap.add_argument('--draw', action='store_true'); ap.add_argument('--list'); ap.add_argument('--try', dest='tries', action='append', default=[])
opt = ap.parse_args(); GAME, EXE, WORK = (os.path.abspath(p) for p in (opt.game, opt.exe, opt.work)); OUT = os.path.join(WORK, 'results')
LIBS = os.path.abspath(opt.libs or os.path.dirname(EXE)); os.makedirs(OUT, exist_ok=True)
BIN = os.path.join(WORK, 'bin'); os.makedirs(BIN, exist_ok=True)   # the log checks say python
if not shutil.which('python'): shutil.rmtree(BIN); os.makedirs(BIN); os.symlink(sys.executable, os.path.join(BIN, 'python')); os.environ['PATH'] = BIN + os.pathsep + os.environ['PATH']
DEV = os.path.join(WORK, 'dev.dylib' if MAC else 'dev.so')
subprocess.run([os.environ.get('CC', 'cc'), '-O1', '-w', '-shared', '-fPIC', '-o', DEV, os.path.join(HERE, 'dev.c'), *(['-undefined', 'dynamic_lookup'] if MAC else ['-ldl'])], check=True)

names = '' if MAC else subprocess.run(['nm', '-C', EXE], capture_output=True, text=True).stdout
at = lambda f: next((l.split()[0] for l in names.splitlines() if f' {f}(' in l), '')
if MAC:   # as on a player's Mac: an app with the game's data and libraries in it, signed for this Mac after the program was put in
    app = os.path.join(WORK, 'Barony.app', 'Contents'); shutil.rmtree(os.path.dirname(app), ignore_errors=True); os.makedirs(os.path.join(app, 'MacOS'))
    shutil.copy2(EXE, os.path.join(app, 'MacOS', 'Barony')); shutil.copytree(GAME, os.path.join(app, 'Resources')); os.makedirs(os.path.join(app, 'Frameworks'))
    for n in os.listdir(LIBS):
        if n.endswith('.dylib') and n != os.path.basename(DEV): shutil.copy2(os.path.join(LIBS, n), os.path.join(app, 'Frameworks', n))
        elif n.endswith('.framework'): shutil.copytree(os.path.join(LIBS, n), os.path.join(app, 'Frameworks', n), symlinks=True)
    open(os.path.join(app, 'Info.plist'), 'w').write('<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleExecutable</key><string>Barony</string><key>CFBundleIdentifier</key><string>sam.test</string></dict></plist>')
    subprocess.run(['codesign', '--force', '--deep', '--sign', '-', os.path.dirname(app)], check=True)
    GAME = os.path.join(app, 'Resources'); EXE = os.path.join(app, 'MacOS', 'Barony')
PIXEL, SLIDE = at('GO_GetPixelU32'), at('getFPSScale')

FLAGS = {'--continue': 'continue'}; SILENT = 90
read = lambda p: open(p, encoding='utf-8', errors='replace').read() if os.path.exists(p) else ''


class Copy:
    def __init__(self, n, tops):
        self.n = n; self.home = os.path.join(WORK, f'home{n}'); self.dir = os.path.join(self.home, '.barony')
        os.makedirs(os.path.join(self.dir, 'config'), exist_ok=True); mods = os.path.join(self.dir, 'mods'); shutil.rmtree(mods, ignore_errors=True); os.makedirs(mods)
        for top in tops:
            for m in os.listdir(top):
                if os.path.isfile(os.path.join(top, m, 'mod.json')): shutil.copytree(os.path.join(top, m), os.path.join(mods, m))
        if os.path.exists(os.path.join(GAME, 'config', 'config.json')): shutil.copy2(os.path.join(GAME, 'config', 'config.json'), os.path.join(self.dir, 'config'))   # quiet settings, without the holiday theme
        for f, at in (('models.cache', GAME), ('typescript.js', LIBS)):
            if os.path.exists(os.path.join(at, f)) and not os.path.exists(os.path.join(self.dir, f)): shutil.copy2(os.path.join(at, f), os.path.join(self.dir, f))

    def start(self, mods, args, speed, more):
        args = list(args) + ([] if '--timeout' in args else ['--timeout', '180'])
        cmd = [EXE, '-samtest=' + mods, '-windowed', '-size=640x480', f'-samtestfast={speed}']; self.limit = 180
        while args:
            a = args.pop(0)
            if a == '--timeout': self.limit = int(args[0])
            cmd.append('-samtest' + (FLAGS[a] if a in FLAGS else a[2:] + '=' + args.pop(0)))
        for f in ('sam_log.txt', 'log.txt'):
            if os.path.exists(os.path.join(self.dir, f)): os.remove(os.path.join(self.dir, f))
        env = dict(os.environ, HOME=self.home, SDL_AUDIODRIVER='dummy', SteamAppId='371970', **more); env.pop('WAYLAND_DISPLAY', None)
        if MAC: env.update(DYLD_INSERT_LIBRARIES=DEV)
        else:   # a screen of its own that nobody sees, drawn by the processor
            env.update(LD_LIBRARY_PATH=LIBS + os.pathsep + env.get('LD_LIBRARY_PATH', ''), LIBGL_ALWAYS_SOFTWARE='1', LP_NUM_THREADS='2', SDL_VIDEODRIVER='x11', SAMLP_PIXEL='' if opt.draw else PIXEL, SAMLP_SLIDE=SLIDE if speed else '')
            cmd = ['xvfb-run', '-a', '-s', '-screen 0 640x480x24', 'env', 'LD_PRELOAD=' + DEV, *cmd]
        self.began = time.time(); self.out = open(os.path.join(self.home, 'out.txt'), 'w+')
        self.p = subprocess.Popen(cmd, cwd=GAME, env=env, stdout=self.out, stderr=subprocess.STDOUT, start_new_session=True)

    def finish(self, log):
        heard = time.time(); size = 0; stuck = ''
        while self.p.poll() is None:
            time.sleep(0.1); now = sum(os.path.getsize(f) for f in (os.path.join(self.dir, n) for n in ('sam_log.txt', 'log.txt')) if os.path.exists(f))
            if now != size: size = now; heard = time.time()
            if time.time() - heard > SILENT or time.time() - self.began > self.limit + 60:
                stuck = 'NOTHING NEW, stopped'; os.killpg(self.p.pid, 9); self.p.wait(); time.sleep(3)   # until its log is free
        text = read(os.path.join(self.dir, 'sam_log.txt')); open(log, 'w', encoding='utf-8').write(text)
        shutil.copy2(os.path.join(self.dir, 'log.txt'), log[:-4] + '.game.log') if os.path.exists(os.path.join(self.dir, 'log.txt')) else None
        self.out.seek(0, 2); said = read(self.out.name); self.out.close(); code = self.p.returncode; bad = [stuck] if stuck else []
        # The game's own crash handler prints the calls and ends with code 0.
        if 'Caught segfault' in said or 'dumping stack' in said: code = 139; bad += ['CRASHED: ' + ' < '.join(re.findall(r'(\S+\([^)]*\)|\S+\[0x[0-9a-f]+\])', said)[:14])]
        elif 'TEST    ] Test run finished' not in text and not code: code = 3; bad += ['it ended without a verdict: ' + ' | '.join(said.splitlines()[-4:])[:400]]
        if code and not text: bad += ['it said: ' + ' | '.join(l for l in said.splitlines() if l.strip())[-500:]]
        if code: bad += re.findall(r'(?:failed: |FAIL  ).*', text)[:6] + list(dict.fromkeys(re.sub(r'^.*?ERROR\s*', 'log: ', l) for l in text.splitlines() if l.startswith('!!!')))[:5]
        note = (re.findall(r'The mod reported (.*)', text) or re.findall(r'RESULT.*', text) or [''])[-1]
        return code, note, bad, text


def run(text, home, copies):
    text, _, check = (s.strip() for s in text.partition('@@')); words = text.split(); env = {}; speed = opt.speed; errors = online = loss = False
    while words[0] in ('then', 'online', 'errors', 'real', 'sound') or '=' in words[0]:
        w = words.pop(0)
        if w == 'real': speed = 0
        elif w == 'errors': errors = True
        elif w == 'online': online = True
        elif w.startswith('speed='): speed = int(w[6:])
        elif '=' in w: k, v = w.split('=', 1); env['SAMLP_' + k.upper()] = v; loss |= k == 'loss'
    cut = words.index('--') if '--' in words else len(words); mods, host, join = words[0], words[1:cut], words[cut + 1:]
    name = re.sub(r'\W+', '_', text).strip('_')[:90] + f'_{copies[0].n}'; logs = [os.path.join(OUT, name + s + '.log') for s in (('_host', '_joiner') if online else ('',))]
    begun = os.path.join(OUT, name + '.start'); open(begun, 'w').close()
    if online:
        port = 57200 + zlib.crc32(WORK.encode()) % 500 * 16 + copies[0].n; meet = os.path.join(WORK, f'pair{copies[0].n}')
        for f in [meet] + [os.path.join(c.home, 'samlp.txt') for c in copies]:
            if os.path.exists(f): os.remove(f)
        copies[0].start(mods, ['--host', str(port)] + host, speed, dict(env, SAMLP_PAIR=meet + ':0'))
        copies[1].start(mods, ['--join', f'127.0.0.1:{port}'] + join, speed, dict(env, SAMLP_PAIR=meet + ':1'))
        ends = [c.finish(l) for c, l in zip(copies[::-1], logs[::-1])][::-1]
    else: copies[0].start(mods, host, speed, env); ends = [copies[0].finish(logs[0])]
    ok = all(e[0] == 0 for e in ends); note = ' / '.join(f'[{e[0]}] {e[1]}' for e in ends) + ''.join('\n      ' + b[:400] for e in ends for b in e[2])
    for e in () if errors else ends:
        broken = list(dict.fromkeys(re.findall(r'(?:Error in \[|Watchdog killed ).*', e[3])))
        if broken: ok = False; note += ''.join('\n      SCRIPT ERROR: ' + b[:300] for b in broken[:3])
    if loss:
        lost = [read(os.path.join(c.home, 'samlp.txt')).split()[1:4:2] for c in copies]; note += ' | lost ' + ', '.join('/'.join(x) for x in lost)
        if not any(len(x) == 2 and int(x[0]) >= 20 for x in lost): ok = False; note += ' TOO LITTLE LOST'
    if check:
        c = subprocess.run(['bash', *check.split(), logs[-1], begun], cwd=home, env=dict(os.environ, BARONY_DIR=copies[0].dir), capture_output=True, text=True, errors='replace')
        ok = ok and c.returncode == 0; note += f' | log check {c.returncode}'
        if c.returncode: note += ''.join('\n      ' + l for l in (c.stdout + c.stderr).splitlines() if 'FAIL' in l)[:900] or '\n      ' + (c.stdout + c.stderr)[-300:]
    return ok, note


lines, tops = [], [os.path.join(REPO, 'tests', 'mods'), os.path.join(REPO, 'examples')]
for path in [os.path.join(REPO, 'tests', 'all_tests.txt')] + [os.path.abspath(p) for p in opt.also]:
    home = os.path.dirname(os.path.dirname(path))
    for t in open(path, encoding='utf-8'):
        t = t.split('#')[0].strip(); w = t.partition(' ')
        if w[0] == 'mods': tops.append(os.path.join(home, w[2]))
        elif t and w[0] not in ('before', 'after', 'pc'): lines.append((t, home))
chains = []
for t, home in [(t, REPO) for t in opt.tries] or lines:
    if t.startswith('then '): chains[-1].append((t, home))
    else: chains.append([(t, home)])
only = {l.strip() for l in open(opt.list, encoding='utf-8')} if opt.list else None
chains = [c for c in chains if any(re.search(opt.only, t) for t, _ in c) and (only is None or all(t in only for t, _ in c))] * opt.repeat; chains.sort(key=lambda c: -len(c) - ('online' in c[0][0]) * 3)
total = sum(map(len, chains)); begun = time.time(); free = [Copy(n + 1, tops) for n in range(opt.copies)]; ready = threading.Condition(); done = [0]; bad = []
print(f'{total} runs on {opt.copies} copies', flush=True)

def work(chain, mine):
    try:
        for t, home in chain:
            since = time.time()
            try: ok, note = run(t, home, mine)
            except Exception as e: ok, note = False, f'the runner: {e!r}'
            with ready:
                done[0] += 1; bad.extend([] if ok else [t])
                print(f"{'ok  ' if ok else 'FAIL'} {done[0]:3}/{total} {time.time() - begun:5.0f} s  {t}  ({time.time() - since:.0f} s) {note}", flush=True)
    finally:
        with ready: free.extend(mine); ready.notify_all()

threads = []
for c in chains:
    need = 2 if any('online' in t.split()[:3] for t, _ in c) else 1
    with ready:
        ready.wait_for(lambda: len(free) >= need); mine = [free.pop(0) for _ in range(need)]
    threads.append(threading.Thread(target=work, args=(c, mine))); threads[-1].start()
for t in threads: t.join()
print(f'\n{total - len(bad)} of {total} passed in {(time.time() - begun) / 60:.1f} minutes' + ''.join('\n  FAILED: ' + b for b in bad)); sys.exit(1 if bad else 0)
