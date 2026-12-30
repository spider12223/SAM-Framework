"""Does run_all_tests.py say why a test failed? Fails on purpose in seven ways and looks for the reason in what it prints.

  python tests/tools/why_check.py <copies folder>
"""
import os, re, subprocess, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.argv = [sys.argv[0], sys.argv[1]]
sys.path.insert(0, os.path.dirname(HERE)); import run_all_tests as t, threading
WAYS = [('--seed 1', '', 'two and two make 4'), ('--seed 2', '', r'still runs(.|\n)*main\.lua:\d+.*nil value'), ('--seed 3', '', 'A PLAYER DIED: '), ('--seed 4 --timeout 20', '', r'last: .*WHYTEST way 4'),
        ('--seed 4', 'crash', r'CRASHED: wrote to address 8(.|\n)*GO_SwapBuffers'), ('--seed 4', 'throw', r'CRASHED: exception e0000001(.|\n)*GO_SwapBuffers'), ('--seed 4 --timeout 20', 'hang', 'HUNG in .*GO_SwapBuffers')]
t.VARS = t.stacks.variables(t.EXE, t.MAP); os.makedirs(t.OUT, exist_ok=True); games = [os.path.join(t.FOLDER, f'g{n + 1}') for n in range(len(WAYS))]; bad = []
for g in games: t.sync(g, [os.path.join(t.HERE, 'mods')])
subprocess.run([sys.executable, os.path.join(HERE, 'loopback_net', 'make.py'), *games], check=True, stdout=subprocess.DEVNULL)
def one(game, args, die, want):
    env = dict(os.environ, SAMLP_DIE=die, SAMLP_DEV='1', SAMLP_SPEED='100', SAMLP_VARS=t.VARS, SDL_WINDOW_NO_ACTIVATION_WHEN_SHOWN='1'); args = args.split()
    code, said, why = t.finish(t.launch(game, 'WhyTest', args, 100, env), game, args, os.path.join(t.OUT, f'why_{os.path.basename(game)}.log')); text = '\n      '.join(why)
    ok = code != 0 and re.search(want, text)
    if not ok: bad.append(want)
    print('ok  ' if ok else 'FAIL', args, die, f'[{code:#x}] {said}\n      {text}', flush=True)
ts = [threading.Thread(target=one, args=(g, *w)) for g, w in zip(games, WAYS)]
for x in ts: x.start()
for x in ts: x.join()
print(f'{len(WAYS) - len(bad)} of {len(WAYS)} reasons found'); sys.exit(bool(bad))
