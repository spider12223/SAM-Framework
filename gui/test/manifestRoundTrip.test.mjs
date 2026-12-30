/*
 * A mod imported into the Mod Builder and exported again must keep its mod.json. The bug this pins:
 * the importer kept only `models` from the manifest's extra lists, and the exporter wrote
 * `plugins: []` always, so an import/export cycle silently deleted a mod's declared `images`
 * (sam_show_image / sam_hud_image ids stopped resolving), its `rooms` (prefab rooms never loaded)
 * and its `plugins` list.
 */
import fs from 'node:fs';
import path from 'node:path';
import JSZip from 'jszip';
import { parseModZip } from '../src/lib/importZip.js';
import { buildModFiles } from '../src/lib/exportZip.js';
import { reducer } from '../src/state/modReducer.js';
import { writeModToDir } from '../src/lib/fsAccess.js';

let pass = 0, fail = 0;
function eq(name, got, want) {
  const g = JSON.stringify(got), w = JSON.stringify(want);
  if (g === w) { pass++; } else { fail++; console.log(`FAIL: ${name}\n  got  ${g}\n  want ${w}`); }
}

const manifest = {
  namespace: 'roundtrip',
  name: 'Round Trip',
  author: 'test',
  version: '1.0.0',
  framework_min_version: '3.9.0',
  dependencies: [],
  classes: [],
  items: [],
  models: [{ id: 'roundtrip:statue', file: 'models/statue.vox' }],
  images: [{ id: 'roundtrip:jumpscare', file: 'art/jumpscare.png' }],
  rooms: { mine: ['rooms/mine_shrine.lmp'], swamp: ['rooms/swamp_hut.lmp', 'rooms/swamp_pond.lmp'] },
  tiles: [{ id: 'roundtrip:wall', file: 'tiles/wall.png' }],
  paint_maps: { mine: { GrayBrick: 'roundtrip:wall' } },
  plugins: [],
  description: 'A mod that declares pictures and rooms.',
};

const zip = new JSZip();
zip.file('mod.json', JSON.stringify(manifest, null, 2));
zip.file('art/jumpscare.png', 'not really a png');
zip.file('rooms/mine_shrine.lmp', 'room');
zip.file('rooms/swamp_hut.lmp', 'room');
zip.file('rooms/swamp_pond.lmp', 'room');
zip.file('models/statue.vox', 'vox');
const bytes = await zip.generateAsync({ type: 'uint8array' });

const mod = await parseModZip(bytes);
const files = buildModFiles(mod);
const out = JSON.parse(files.find((f) => f.path === 'mod.json').text);

eq('models survive an import and export', out.models, manifest.models);
eq('images survive an import and export', out.images, manifest.images);
eq('rooms survive an import and export', out.rooms, manifest.rooms);
eq('tiles survive an import and export', out.tiles, manifest.tiles);
eq('paint_maps survive an import and export', out.paint_maps, manifest.paint_maps);
eq('the description survives', out.description, manifest.description);
eq('the room files still ship', ['rooms/mine_shrine.lmp', 'rooms/swamp_hut.lmp', 'rooms/swamp_pond.lmp'].every((p) => files.some((f) => f.path === p)), true);
eq('the picture still ships', files.some((f) => f.path === 'art/jumpscare.png'), true);

// A mod without the optional lists gets none written (no empty "images": [] noise).
const plain = await parseModZip(await (() => {
  const z = new JSZip();
  z.file('mod.json', JSON.stringify({ namespace: 'plain', name: 'Plain', author: '', version: '1.0.0', framework_min_version: '3.9.0', dependencies: [], classes: [], items: [] }));
  return z.generateAsync({ type: 'uint8array' });
})());
const plainOut = JSON.parse(buildModFiles(plain).find((f) => f.path === 'mod.json').text);
eq('no images key when the mod had none', 'images' in plainOut, false);
eq('no rooms key when the mod had none', 'rooms' in plainOut, false);
eq('no tiles or paint_maps key when the mod had none', 'tiles' in plainOut || 'paint_maps' in plainOut, false);

// Every example and test mod, in and out again (but the ones with mistakes in their files on purpose). Nothing may go missing: main.lua, item scripts and files the builder
// cannot edit used to be dropped without a word.
const examples = ['../../examples', '../../tests/mods'].map(d => path.resolve(import.meta.dirname, d));
const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(path.join(dir, e.name)) : [path.join(dir, e.name)]));
const bare = (json) => { const { $schema, ...rest } = JSON.parse(json); return rest; };
let mods = 0;
for (const root of examples.flatMap(d => fs.readdirSync(d).map(name => path.join(d, name)))) {
  const name = path.basename(root);
  if (!fs.existsSync(path.join(root, 'mod.json')) || ['AttackLikeTest', 'ProblemsTest', 'QuickWinsTest', 'RootSwayTest', 'SwayTest', 'WornTest'].includes(name)) continue;
  mods++;
  const z = new JSZip();
  const was = new Map(walk(root).map((f) => [path.relative(root, f).replaceAll('\\', '/'), fs.readFileSync(f)]));
  for (const [p, data] of was) z.file(p, data);
  const back = await parseModZip(await z.generateAsync({ type: 'uint8array' }));
  const now = new Map(buildModFiles(back).map((f) => [f.path, f.base64 !== undefined ? Buffer.from(f.base64, 'base64') : Buffer.from(f.text)]));
  const before = bare(was.get('mod.json')), after = bare(now.get('mod.json'));
  eq(`${name}: nothing to complain about`, back.report.filter((r) => /kept as it is|skipped/.test(r.message)), []);
  for (const list of ['classes', 'items', 'monsters', 'spells', 'effects', 'races', 'recipes', 'patches']) {
    eq(`${name}: as many ${list}`, (after[list] ?? []).length, (before[list] ?? []).length);
    // Same content in the same order, whatever the file is called now, with its scripts beside it.
    (before[list] ?? []).forEach((p, i) => {
      eq(`${name}: ${p} reads the same`, bare(now.get(after[list][i])), bare(was.get(p)));
      for (const ext of ['.lua', '.js', '.ts']) {
        const s = p.replace(/\.json$/, ext);
        if (was.has(s)) eq(`${name}: ${s} is kept`, now.get(after[list][i].replace(/\.json$/, ext))?.toString().trimEnd(), was.get(s).toString().trimEnd());
      }
    });
  }
  const beside = new Set(['classes', 'items', 'races'].flatMap((l) => before[l] ?? []).map((p) => p.replace(/\.json$/, '')));
  const lists = new Set(['classes', 'items', 'monsters', 'spells', 'effects', 'races', 'recipes', 'patches', 'sounds'].flatMap((l) => before[l] ?? []));
  for (const [p, data] of was) {
    if (p === 'mod.json' || lists.has(p) || beside.has(p.replace(/\.(lua|js|ts)$/, ''))) continue;
    eq(`${name}: ${p} is kept`, now.get(p)?.equals(data) ?? 'missing', true);
  }
}
eq('the mods were found', mods > 100, true);

// A JSON the builder cannot read stays in the mod and stays listed; a script moves with a renamed JSON.
const odd = await parseModZip(await (() => {
  const z = new JSZip();
  z.file('mod.json', JSON.stringify({ namespace: 'odd', name: 'Odd', version: '1.0.0', framework_min_version: '3.9.0', items: ['items/a.json', 'items/broken.json'], sounds: ['sounds/old.json'] }));
  z.file('sounds/old.json', '{ not json');
  z.file('items/a.json', JSON.stringify({ id: 'odd:sword', name_identified: 'sword', name_unidentified: 'sword', category: 'WEAPON', slot: 'EQUIPPABLE_IN_SLOT_WEAPON', weight: 1, gold_value: 1 }));
  z.file('items/a.lua', 'function on_event() end');
  z.file('items/broken.json', '{ not json');
  z.file('main.lua', '');
  return z.generateAsync({ type: 'uint8array' });
})());
const oddOut = new Map(buildModFiles(odd).map((f) => [f.path, f]));
eq('the unreadable item stays listed', JSON.parse(oddOut.get('mod.json').text).items, ['items/sword.json', 'items/broken.json']);
eq('and stays in the mod', Buffer.from(oddOut.get('items/broken.json')?.base64 ?? '', 'base64').toString(), '{ not json');
eq('so does an unreadable sound file', oddOut.has('sounds/old.json'), true);
eq('the person is told', odd.report.some((r) => r.path === 'items/broken.json' && /cannot be edited/.test(r.message)), true);
eq('an item script follows its renamed item', oddOut.has('items/sword.lua') && !oddOut.has('items/a.lua'), true);
eq('an empty main.lua is kept', oddOut.has('main.lua'), true);

// Saving again after the namespace changed replaces the entry instead of adding a second one.
const saved = ['old:sword', 'new:sword', 'new:shield'].reduce((s, id) => reducer(s, { type: 'saveItem', def: { id } }), { items: [] });
eq('a new namespace makes no double', saved.items.map((x) => x.id), ['new:sword', 'new:shield']);

// "Test in Barony": what the builder wrote and no longer has goes away; the person's own files never do.
let clock = 0;
const missing = () => { throw new Error('NotFoundError'); };
const fakeDir = () => {
  const dirs = {}, held = {};
  return {
    held, dirs,
    getDirectoryHandle: async (n, o) => (dirs[n] ??= o?.create ? fakeDir() : undefined) ?? missing(),
    getFileHandle: async (n, o) => {
      if (!held[n]) { if (!o?.create) missing(); held[n] = { lastModified: 0 }; }
      return {
        getFile: async () => held[n],
        createWritable: async () => ({ write: async () => {}, close: async () => { held[n].lastModified = ++clock; } }),
      };
    },
    removeEntry: async (n) => { delete held[n]; },
  };
};
const mem = {}, disk = fakeDir();
const store = { get: async (k) => mem[k], set: async (k, v) => { mem[k] = v; } };
const write = (...paths) => writeModToDir(disk, 'm', paths.map((p) => ({ path: p, text: 'x' })), store);
await write('mod.json', 'classes/knight.json', 'classes/knight.lua', 'classes/edited.lua');
const onDisk = disk.dirs.m.dirs.classes.held;
onDisk['mine.lua'] = { lastModified: 5 };        // put there by hand
onDisk['edited.lua'].lastModified = 999;         // written by the builder, changed by hand since
await write('mod.json', 'classes/paladin.json');
eq('only its own untouched files are removed', Object.keys(onDisk).sort(), ['edited.lua', 'mine.lua', 'paladin.json']);

console.log(`${pass} passed, ${fail} failed  (manifestRoundTrip)`);
process.exit(fail ? 1 : 0);
