"""Which functions and events no test of all_tests.txt uses: python tests/tools/coverage.py   (reads the scripts, runs nothing)"""
import os, re, sys
S = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
api = open(os.path.join(S, 'gui', 'src', 'data', 'samApi.js'), encoding='utf-8').read()
funcs = sorted(set(re.findall(r'name: "(sam_\w+)"', api))); events = sorted(set(re.findall(r'name: "((?:\w+\.)?on_\w+)"', api)))
used = set()
for l in open(os.path.join(S, 'tests', 'all_tests.txt'), encoding='utf-8'):
    w = [x for x in l.split('#')[0].split('@@')[0].split() if not re.match(r'(then|online|real|pc|cd|\w+=.*)$', x)]
    if w and not l.startswith('pc '): used.update(w[0].split(','))
text = {}
for top in (os.path.join(S, 'tests', 'mods'), os.path.join(S, 'examples')):
    for m in os.listdir(top):
        t = ''
        for a, _, fs in os.walk(os.path.join(top, m)):
            for f in fs:
                if f.endswith(('.lua', '.js', '.ts')): t += open(os.path.join(a, f), encoding='utf-8', errors='replace').read()
        if t: text[m] = t
run = '\n'.join(t for m, t in text.items() if m in used)
print('test mods never run by the list:', ', '.join(sorted(m for m in text if m not in used and os.path.isdir(os.path.join(S, 'tests', 'mods', m)))))
print('mods in the list without a script here:', ', '.join(sorted(m for m in used if m not in text)))
for kind, names in (('functions', funcs), ('events', events)):
    miss = [n for n in names if not re.search(r'\b' + re.escape(n) + r'\b', run)]
    print(f'{kind}: {len(names) - len(miss)} of {len(names)} used by a test; never:', ', '.join(miss))
