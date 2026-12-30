// node tests/tools/doc.mjs <name> [...]: what samApi.js promises about functions and events, one short block each
const m = await import(new URL('../../gui/src/data/samApi.js', import.meta.url))
const all = Object.values(m).filter(Array.isArray).flat().filter(x => x && x.name)
for (const n of process.argv.slice(2)) {
  const d = all.find(x => x.name === n); if (!d) { console.log(n, '??'); continue }
  const f = (d.fields || d.params || []).map(p => typeof p === 'string' ? p : p.name + ':' + p.type + (p.optional ? '?' : '')).join(', ')
  console.log(`${n}(${f}) -> ${d.returns || ''} | ${(d.desc || '').slice(0, 330)}${d.gotcha ? ' !! ' + d.gotcha.slice(0, 220) : ''}`)
}
