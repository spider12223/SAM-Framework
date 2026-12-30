"""Functions whose docs promise an answer but whose code can only return nothing: every path is 'return 0'.

  python tests/tools/returns.py       exit code 1 when there is one
"""
import json, os, re, subprocess, sys
F = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
api = json.loads(subprocess.run(['node', '--input-type=module', '-e', "import(process.argv[1]).then(m=>console.log(JSON.stringify(Object.values(m).filter(Array.isArray).flat().filter(x=>x&&x.name&&x.returns).map(x=>[x.name,x.returns]))))",
    'file:///' + os.path.join(F, 'gui', 'src', 'data', 'samApi.js').replace('\\', '/')], capture_output=True, text=True, encoding='utf-8', check=True).stdout)
src = open(os.path.join(F, 'framework', 'sam_lua_runtime.cpp'), encoding='utf-8').read()
def body(fn):
    m = re.search(rf'^\t*(?:static )?int {fn}\([^;{{]*\)\s*\n(\t*)\{{', src, re.M)
    return m and src[m.end():src.find('\n' + m[1] + '}', m.end())]
bad = seen = 0
for name, returns in api:
    if returns.split()[0].strip(',;') in ('nothing', 'none', 'null'): continue
    r = re.search(r'samLuaRegister\(L, "%s", (\w+)' % name, src); b = r and body(r[1])
    if not b: continue
    seen += 1
    if set(re.findall(r'return [^;]*;', b)) == {'return 0;'}: bad += 1; print(f'{name} promises "{returns[:60]}" and returns nothing')
print(f'{seen} functions looked at, {bad} break their promise'); assert seen > 380, 'the source looks different: this check sees too little'; sys.exit(bool(bad))
