"""Stand-ins for the two libraries S.A.M may not ship: FMOD (sound) and Steam. Barony's own Linux and Mac versions bring the real ones.

  python3 stand_ins.py <folder with the compiled .o files> <folder for the libraries> <folder with fmod.hpp>

The linker only wants to know which functions exist, so each one is made here, by the names the game asks for, and
answers "fine" or nothing. The finished program then loads the real libraries next to the game. Put next to a game, the
stand-ins make it run into silence (no_sound.cpp) and without Steam (no_steam.c), which is how the tests run.
"""
import os, re, subprocess, sys
objects, out = sys.argv[1:3]; mac = sys.platform == 'darwin'
files = [os.path.join(d, f) for d, _, fs in os.walk(objects) for f in fs if f.endswith('.o')]
files = [f for f in files if '.first.o' not in f]; assert files, 'no .o files in ' + objects
names = set()
for i in range(0, len(files), 100):
    for l in subprocess.run(['nm', '-u', *files[i:i + 100]], capture_output=True, text=True, check=True).stdout.splitlines():
        n = l.split()[-1:] or ['']; names.add(n[0][1:] if mac and n[0].startswith('_') else n[0])
fmod = sorted(n for n in names if re.match(r'(_ZNK?4FMOD|FMOD_)', n))
steam = sorted(n for n in names if re.match(r'Steam(API|Internal|GameServer)_', n) and n != 'SteamInternal_SteamAPI_Init')   # S.A.M has its own, sam_unix.cpp
assert 'FMOD_System_Create' in fmod and 'SteamAPI_RunCallbacks' in steam, 'this is not a build with FMOD and Steam'
os.makedirs(out, exist_ok=True)
here = os.path.dirname(os.path.abspath(__file__))

cc, archs = os.environ.get('CC', 'cc').split(), os.environ.get('SAM_ARCHS', '').split()
fmod_headers = sys.argv[3]

def build(lib, source, names, soname, compiler, *more):
    made = os.path.join(out, lib + '.first.o'); subprocess.run([*compiler, *archs, '-w', '-O1', '-fPIC', '-c', os.path.join(here, source), '-o', made, *more], check=True)
    have = {l.split()[-1] for l in subprocess.run(['nm', made], capture_output=True, text=True, check=True).stdout.splitlines() if ' T ' in l}
    if mac: have = {n[1:] for n in have}
    c = os.path.join(out, lib + '.rest.c')   # what the source above does not have
    with open(c, 'w') as f: f.write(''.join(f'int {n}(void) {{ return 0; }}\n' for n in names if n not in have) or 'int nothing_missing;\n')
    file = os.path.join(out, lib + ('.dylib' if mac else '.so'))
    how = ['-dynamiclib', '-install_name', soname] if mac else ['-shared', '-fPIC', '-Wl,-soname,' + soname]
    subprocess.run([*compiler, *archs, '-w', '-O1', *how, '-o', file, made, '-x', 'c', c], check=True); return file

# The names the real libraries go by: FMOD 2.02 and any Steamworks SDK.
a = build('libfmod', 'no_sound.cpp', fmod, '@rpath/libfmod.dylib' if mac else 'libfmod.so.13', os.environ.get('CXX', 'c++').split(), '-std=c++17', '-fno-delete-null-pointer-checks', '-I' + fmod_headers)
b = build('libsteam_api', 'no_steam.c', steam, '@rpath/libsteam_api.dylib' if mac else 'libsteam_api.so', cc)
if not mac:
    link = os.path.join(out, 'libfmod.so.13')
    if not os.path.lexists(link): os.symlink('libfmod.so', link)
print(f'{a}: {len(fmod)} functions\n{b}: {len(steam)} functions')
