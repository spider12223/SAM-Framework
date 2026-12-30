"""Builds a small DLL with whatever Visual Studio is installed, when its sources are newer than it."""
import os, subprocess

def dll(folder, sources, out):
    at = lambda f: os.path.join(folder, f)
    if os.path.exists(at(out)) and os.path.getmtime(at(out)) >= max(os.path.getmtime(at(s)) for s in sources): return
    where = os.path.join(os.environ['ProgramFiles(x86)'], 'Microsoft Visual Studio', 'Installer', 'vswhere.exe')
    vs = subprocess.check_output([where, '-latest', '-products', '*', '-requires', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64', '-property', 'installationPath'], text=True).strip()
    bat = at('build.bat')
    with open(bat, 'w') as f:
        f.write(f'@call "{vs}\\VC\\Auxiliary\\Build\\vcvars64.bat" >nul\ncd /d "%~dp0"\ncl /nologo /LD /O1 {" ".join(sources)} /Fe:{out} /link kernel32.lib\n')
    subprocess.check_call(['cmd', '/c', bat])
    for junk in ('build.bat', *(s[:-2] + '.obj' for s in sources), out[:-4] + '.lib', out[:-4] + '.exp'):
        if os.path.exists(at(junk)): os.remove(at(junk))
