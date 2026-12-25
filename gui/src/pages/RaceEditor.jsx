/*
 * Race Editor — build a custom playable race (race.schema.json). S.A.M registers it
 * into a reserved race id (200-255) so it appears in the character-select race picker,
 * renders as an existing monster body in BOTH third- and first-person, and applies flat
 * attribute/HP/MP bonuses at character creation. Only the 18 host bodies below have a
 * proper first-person arm, so both views stay correct.
 */
import { Fragment, useEffect, useMemo, useRef, useState } from 'react';
import { validate } from '@/lib/validate.js';
import { carryUnknown } from '@/lib/editorKeys.js';
import { assetPath } from '@/lib/assetPath.js';
import { useMod } from '@/state/ModContext.jsx';
import { Panel, Field, TextInput, NumberInput, Select, SearchSelect, GoldButton, ErrorList, SavedNote, PixelIcon } from '@/components/ui.jsx';
import ScriptEditor from '@/components/ScriptEditor.jsx';
import { MONSTERS, SPELLS } from '@/data/samApi.js';
import { CLASS_SPELL_REF_PATTERN, CATEGORIES } from '@/data/schemas.js';
import LoadoutBoard, { useItemCatalog, entriesFromJson } from '@/components/LoadoutBoard.jsx';
import { entryToJson } from '@/data/equipment.js';

const ATTRS = ['STR', 'DEX', 'CON', 'INT', 'PER', 'CHR'];
const ATTR_ICONS = { STR: 'str', DEX: 'dex', CON: 'con', INT: 'int', PER: 'per', CHR: 'chr' };  // <PixelIcon> names

// The 18 monster bodies with a dedicated first-person arm (correct in both views).
const HOST_BODIES = [
  'human', 'skeleton', 'vampire', 'succubus', 'incubus', 'goblin',
  'automaton', 'insectoid', 'goatman', 'gnome', 'gremlin', 'dryad',
  'myconid', 'salamander', 'troll', 'spider', 'imp', 'rat',
];
const cap = (s) => s.charAt(0).toUpperCase() + s.slice(1);

// The six limbs a race can supply its own model for. Order is head-down, so the panel
// reads like a body rather than like the engine's limb enum.
const LIMB_SLOTS = [
  ['head', 'Head', 'Always visible — no armour ever replaces it.'],
  ['torso', 'Torso', 'Covered by a breastplate.'],
  ['arm_right', 'Right arm', 'Covered by sleeves and gloves.'],
  ['arm_left', 'Left arm', 'Covered by sleeves and gloves.'],
  ['leg_right', 'Right leg', 'Covered by boots and greaves.'],
  ['leg_left', 'Left leg', 'Covered by boots and greaves.'],
];
// The two slots that have a second pose: the hand that holds a weapon, and the hand that holds
// a shield. Everything else is drawn the same whatever the player is carrying.
const MAX_ICON_BYTES = 256 * 1024; // a race icon is a small picture; anything bigger is a mistake
const ARM_SLOTS = ['arm_right', 'arm_left'];
const prettyMonster = (m) => m.split('_').map(cap).join(' ');
// Creatures no follower can be made of (a boss, a trader, a mimic, a hologram, a bat, a tinkering
// bot). The game drops them from a "recruits" list, so the editor does not offer them.
const NEVER_RECRUITS = ['shopkeeper', 'minotaur', 'lich', 'lichice', 'lichfire', 'devil', 'shadow', 'mimic',
  'minimimic', 'sentrybot', 'spellbot', 'gyrobot', 'dummybot', 'hologram', 'bat'];
const RECRUITABLE = MONSTERS.filter((m) => !NEVER_RECRUITS.includes(m));

// A removable chip list. Same shape the class editor uses for starting spells, so the two
// editors read the same way.
function Chips({ items, icon, label = (x) => x, onRemove, empty }) {
  if (!items.length) {
    return <div className="text-xs mb-3 min-h-8" style={{ color: 'var(--color-ink-faint)' }}>{empty}</div>;
  }
  return (
    <div className="flex flex-wrap gap-2 mb-3 min-h-8">
      {items.map((x) => (
        <span key={x} className="sam-well px-2 py-1 text-sm inline-flex items-center gap-2"
          style={{ color: 'var(--color-parchment)' }}>
          {icon && <PixelIcon name={icon} />} {label(x)}
          <button type="button" className="sam-step sam-remove"
            style={{ width: 18, height: 18, fontSize: '0.7rem' }}
            onClick={() => onRemove(x)} aria-label={`remove ${x}`}>✕</button>
        </span>
      ))}
    </div>
  );
}

function slugify(name) {
  return name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'unnamed';
}

export default function RaceEditor() {
  const { meta, races, items: modItems, spells: modSpells, sounds: modSounds, scripts, editing, dispatch } = useMod();
  const editDef = editing?.kind === 'race' ? races.find((r) => r.id === editing.id) : null;

  // The def as it was when this page opened. `editDef` is derived from `editing`, and the
  // effect below clears `editing` on mount -- so by the time Save is clicked `editDef` is
  // already null. Saving has to carry the fields this editor cannot show, so it needs the
  // definition it started from, captured once.
  const [openedDef] = useState(() => editDef ?? null);
  const existingScript = editDef ? scripts[editDef.id] : null;

  const [name, setName] = useState(editDef?.name ?? '');
  const [description, setDescription] = useState(editDef?.description ?? '');
  // The compendium page's text, when it should not be the description (a perks list reads oddly there).
  const [lore, setLore] = useState(editDef?.lore ?? '');
  // The race's own small picture (saved-game cards, other players' HUD bars). A PNG uploaded here ships
  // in the mod zip at the icon path.
  const [icon, setIcon] = useState(editDef?.icon ?? '');
  const [iconData, setIconData] = useState('');
  const [iconError, setIconError] = useState('');
  const iconFileRef = useRef(null);
  const [hostBody, setHostBody] = useState(editDef?.host_body ?? 'skeleton');
  const [mods, setMods] = useState(() =>
    Object.fromEntries([...ATTRS, 'HP', 'MP'].map((a) => [a, editDef?.stat_modifiers?.[a] ?? 0])));
  const [bloodDiet, setBloodDiet] = useState(editDef?.blood_diet ?? false);
  // Sight in the dark, in tiles of the player's own light radius. sneak_vision is the Gremlin's
  // "Improved Sneak Vision" (+2 in the engine).
  const [vision, setVision] = useState(editDef?.vision ?? 0);
  const [sneakVision, setSneakVision] = useState(editDef?.sneak_vision ?? 0);
  const [startingSpells, setStartingSpells] = useState(editDef?.starting_spells ?? []);
  // Items every character of this race starts with, on top of their class's (from 3.15.0).
  const { customItemMap, allTypes: allItemTypes, iconFor: iconForType, categoryFor: categoryForType } = useItemCatalog(modItems);
  const [startingItems, setStartingItems] = useState(() => entriesFromJson(editDef?.starting_items, customItemMap));
  // Sound ids this race says on a Use that hits nothing, in place of its host body's noise.
  const [emoteSounds, setEmoteSounds] = useState(editDef?.emote_sounds ?? []);
  const [emoteError, setEmoteError] = useState('');
  // Declared allegiance. Empty is not "no allies" — it means "inherit the host body's
  // relations", which is why neither list is written to the JSON when it is empty.
  const [allies, setAllies] = useState(editDef?.allies ?? []);
  // A limb is either a bare model reference or an object carrying a transform and, for the two
  // arms, the bent pose. Read both forms, and keep whatever else the object held so reopening a
  // race in the editor cannot quietly drop a scale or an offset it does not show.
  // From openedDef, not editDef: editDef is null after the first render (see openedDef above), and
  // reading it here dropped a limb's scale and offset on the first change.
  const limbRaw = (k) => openedDef?.limb_models?.[k];
  const limbModelOf = (k) => { const v = limbRaw(k); return typeof v === 'string' ? v : (v?.model ?? ''); };
  const [limbModels, setLimbModels] = useState(() =>
    Object.fromEntries(LIMB_SLOTS.map(([k]) => [k, limbModelOf(k)])));
  const [limbBent, setLimbBent] = useState(() =>
    Object.fromEntries(ARM_SLOTS.map((k) => [k, (typeof limbRaw(k) === 'object' && limbRaw(k)?.bent) || ''])));
  const [enemies, setEnemies] = useState(editDef?.enemies ?? []);
  // Neither: not hostile, not an ally (the Gremlin and the Goblins). The only way to take a type
  // out of the host body's allies without making it an enemy.
  const [neutral, setNeutral] = useState(editDef?.neutral ?? []);
  // Types this race recruits by pressing Use. Implies an ally; the game takes a type that is also
  // an enemy or neutral off this list.
  const [recruits, setRecruits] = useState(editDef?.recruits ?? []);
  const [canOpenTins, setCanOpenTins] = useState(editDef?.can_open_tins ?? false);
  const [canPushBoulders, setCanPushBoulders] = useState(editDef?.can_push_boulders ?? false);
  const [spellError, setSpellError] = useState('');
  const [scriptLang, setScriptLang] = useState(existingScript?.lang ?? 'lua');
  const [scriptCode, setScriptCode] = useState(existingScript?.code ?? '');
  // Visual block-builder rules, so reopening restores the bricks. Editor-only (not exported).
  const [scriptBlocks, setScriptBlocks] = useState(existingScript?.blocks ?? null);
  const [errors, setErrors] = useState([]);
  const [savedAs, setSavedAs] = useState('');

  useEffect(() => {
    if (editing?.kind === 'race') dispatch({ type: 'clearEditing' });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const namespace = meta.namespace || 'mymod';
  const raceId = `${namespace}:${slugify(name)}`;
  // Where the icon PNG ships, or '' when none does. Used by the JSON, the save, and the note under Upload.
  const iconPath = assetPath(icon, Boolean(iconData), `races/${slugify(name)}.png`);
  const num = (v) => (v === '' || v == null ? undefined : Number(v));

  const buildDef = () => {
    const def = { id: raceId, name: name.trim(), host_body: hostBody };
    if (description.trim()) def.description = description.trim();
    if (lore.trim()) def.lore = lore.trim();
    if (iconPath) def.icon = iconPath;
    const sm = {};
    for (const a of [...ATTRS, 'HP', 'MP']) { const v = num(mods[a]); if (v != null && v !== 0) sm[a] = v; }
    if (Object.keys(sm).length) def.stat_modifiers = sm;
    if (bloodDiet) def.blood_diet = true;
    if (canOpenTins) def.can_open_tins = true;
    if (canPushBoulders) def.can_push_boulders = true;
    const vis = num(vision), sneakVis = num(sneakVision);
    if (vis) def.vision = vis;
    if (sneakVis) def.sneak_vision = sneakVis;
    if (startingSpells.length) def.starting_spells = startingSpells;
    if (startingItems.length) def.starting_items = startingItems.map(entryToJson);
    if (emoteSounds.length) def.emote_sounds = emoteSounds;
    const lm = {};
    for (const [k] of LIMB_SLOTS) {
      const v = (limbModels[k] ?? '').trim();
      if (!v) continue;
      const was = limbRaw(k);
      const rest = (typeof was === 'object' && was) ? { ...was } : {};
      delete rest.model; delete rest.bent;
      const bent = (limbBent[k] ?? '').trim();
      lm[k] = (bent || Object.keys(rest).length) ? { model: v, ...rest, ...(bent ? { bent } : {}) } : v;
    }
    if (Object.keys(lm).length) def.limb_models = lm;
    if (allies.length) def.allies = allies;
    if (enemies.length) def.enemies = enemies;
    if (neutral.length) def.neutral = neutral;
    if (recruits.length) def.recruits = recruits;
    // Carry anything this editor has no control for straight through -- a field the
    // author hand-wrote, or one a later schema adds, must survive a save here.
    return carryUnknown(openedDef, def, 'race');
  };

  // A type in both lists is an enemy in game (the engine says so in the log). Say it here
  // instead, while it is still one click to fix.
  const conflicts = [...new Set([...allies, ...enemies, ...neutral])]
    .filter((m) => [allies, enemies, neutral].filter((l) => l.includes(m)).length > 1);
  // A recruitable type is an ally already, so being under enemies or neutral too contradicts it.
  const recruitConflicts = recruits.filter((m) => enemies.includes(m) || neutral.includes(m));

  const addSpell = (raw) => {
    const input = String(raw ?? '').trim();
    if (!input) return;
    const sp = input.includes(':') ? input.toLowerCase() : input.toUpperCase();
    if (!CLASS_SPELL_REF_PATTERN.test(sp)) {
      setSpellError('Use a SPELL_X constant or a custom "namespace:spell" id.');
      return;
    }
    setSpellError('');
    setStartingSpells((prev) => (prev.includes(sp) ? prev : [...prev, sp]));
  };

  // A sound id: one of this mod's own by bare name ("purr"), or any mod's as "namespace:name".
  const addEmoteSound = (raw) => {
    const input = String(raw ?? '').trim().toLowerCase();   // sound ids match without case in game
    if (!input) return;
    if (!/^([a-z0-9_]+:)?[a-z0-9_]+$/.test(input)) {   // race.schema.json's pattern
      setEmoteError('Use a sound name ("purr") or "namespace:name": letters, digits and _ only.');
      return;
    }
    setEmoteError('');
    setEmoteSounds((prev) => (prev.includes(input) ? prev : [...prev, input]));
  };
  const modSoundIds = (modSounds ?? []).map((s) => s?.id).filter(Boolean);

  const onIconFile = (e) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    if (file.size > MAX_ICON_BYTES) {
      setIconError(`That PNG is ${Math.round(file.size / 1024)} KB. A race icon is a small picture; keep it under 256 KB.`);
      return;
    }
    const reader = new FileReader();
    reader.onload = () => {
      setIconError('');
      setIcon((p) => assetPath(p, true, `races/${slugify(name)}.png`));
      setIconData(String(reader.result ?? ''));
    };
    reader.readAsDataURL(file);
  };

  const save = () => {
    setSavedAs('');
    const def = buildDef();
    const res = validate('race', def);
    if (!res.valid) { setErrors(res.errors); return; }
    setErrors([]);
    // Ship the uploaded PNG as a mod asset at the icon path.
    if (def.icon && iconData) dispatch({ type: 'setAsset', path: def.icon, dataUrl: iconData });
    dispatch({ type: 'saveRace', def });
    dispatch({ type: 'saveScript', classId: def.id, lang: scriptLang, code: scriptCode, blocks: scriptBlocks });
    setSavedAs(def.id);
  };

  const def = useMemo(buildDef,
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [name, description, lore, icon, iconData, hostBody, mods, bloodDiet, canOpenTins, canPushBoulders, vision, sneakVision, startingSpells, startingItems, emoteSounds, allies, enemies, neutral, recruits, limbModels, limbBent, namespace]);
  const preview = useMemo(() => JSON.stringify(def, null, 2), [def]);
  const setMod = (a, v) => setMods((prev) => ({ ...prev, [a]: v }));

  return (
    <div className="space-y-4 max-w-5xl">
      <div>
        <TextInput value={name} onChange={setName} placeholder="Race name — e.g. Frostborn"
          style={{ fontSize: '1.5rem', padding: '0.7rem 1rem' }} aria-label="Race name" />
        <div className="mt-1 text-xs" style={{ color: 'var(--color-ink-faint)' }}>
          id: <span className="sam-mono">{raceId}</span> · assigned a race id 200-255 · appears in the
          {' '}character-select race picker
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Body & flavour">
          <Field label="Host body" hint="The existing monster whose model this race wears — in both third- and first-person. These 18 are the fully-supported bodies.">
            <Select value={hostBody} onChange={setHostBody}
              options={HOST_BODIES.map((b) => ({ value: b, label: cap(b) }))} />
          </Field>
          <Field label="Description" hint="Shown in the picker's info panel and in the tooltip of the race line on the character sheet in game.">
            <textarea className="sam-input" rows={3} value={description} onChange={(e) => setDescription(e.target.value)} placeholder="A nimble undead wanderer…" />
          </Field>
          <Field label="Compendium text" hint="Shown in the box under the model on this race's page in the Dungeon Compendium, in place of the description. Leave it empty to show the description there. A new line starts a new line, and a long line is wrapped; the box fits about six short lines.">
            <textarea className="sam-input" rows={3} value={lore} onChange={(e) => setLore(e.target.value)} placeholder="Territorial and aloof by nature…" />
          </Field>
          <Field
            label="Icon path (mod-relative)"
            hint="A small PNG, about 32 by 32 pixels, used as this race's picture on saved-game cards and, in a co-op game, on the status bars of the other players, in place of the host body's head. Write the path from the folder that holds mod.json (races/frostborn.png), with no leading slash and no mods/yourfolder/ in front. If the game cannot find the file it keeps the body's icon and sam_log.txt names the path it looked for. Restart the game after changing the picture."
          >
            <TextInput value={icon} onChange={setIcon} placeholder="races/frostborn.png" />
          </Field>
          <div className="flex items-center gap-3 mt-2">
            <GoldButton onClick={() => iconFileRef.current?.click()}>Upload PNG</GoldButton>
            <input ref={iconFileRef} type="file" accept="image/png" className="hidden" onChange={onIconFile} />
            {iconData && <img src={iconData} alt="Race icon" style={{ width: 40, height: 40, imageRendering: 'pixelated' }} />}
            {iconData && (
              <span className="text-xs" style={{ color: 'var(--color-ink-faint)' }}>
                PNG loaded. It will export at <span className="sam-mono">{iconPath}</span>.
              </span>
            )}
          </div>
          {iconError && <div className="sam-error text-sm mt-1">{iconError}</div>}
          <label className="flex items-center gap-2 mt-3 cursor-pointer text-sm" style={{ color: 'var(--color-parchment)' }}>
            <input type="checkbox" className="sam-check" checked={bloodDiet} onChange={(e) => setBloodDiet(e.target.checked)} />
            Blood diet (sustains on blood instead of food, like a vampire)
          </label>
          <label className="flex items-center gap-2 mt-2 cursor-pointer text-sm" style={{ color: 'var(--color-parchment)' }}>
            <input type="checkbox" className="sam-check" checked={canOpenTins} onChange={(e) => setCanOpenTins(e.target.checked)} />
            Opens tins without a tin opener, to eat and at the cooking screen (the game's own goatman and automaton only eat them)
          </label>
          <label className="flex items-center gap-2 mt-2 cursor-pointer text-sm" style={{ color: 'var(--color-parchment)' }}>
            <input type="checkbox" className="sam-check" checked={canPushBoulders} onChange={(e) => setCanPushBoulders(e.target.checked)} />
            Pushes boulders by hand (needs the version of S.A.M after 3.16.0)
          </label>
          <div className="grid grid-cols-2 gap-3 mt-3">
            <Field label="Vision" hint="Extra tiles of sight in the dark, always, added on top of Perception's own light bonus. -4 to 6; 0 = normal.">
              <NumberInput value={vision} min={-4} max={6} onChange={setVision} />
            </Field>
            <Field label="Sneak vision" hint="Extra tiles of sight while sneaking without a torch or lantern. The Gremlin has 2, and a race on the gremlin body already gets that 2, so this adds to it. -6 to 6.">
              <NumberInput value={sneakVision} min={-6} max={6} onChange={setSneakVision} />
            </Field>
          </div>
        </Panel>

        <Panel title="Attribute bonuses">
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-dim)' }}>
            Added at character creation on top of the class (may be negative). Vanilla races give no
            attribute bonuses, so these are the race's whole identity. 0 = no change.
          </div>
          <div className="grid grid-cols-2 gap-3">
            {ATTRS.map((a) => (
              <Field key={a} label={<><PixelIcon name={ATTR_ICONS[a]} /> {a}</>}>
                <NumberInput value={mods[a]} onChange={(v) => setMod(a, v)} />
              </Field>
            ))}
            <Field label={<><PixelIcon name="con" /> HP</>}>
              <NumberInput value={mods.HP} onChange={(v) => setMod('HP', v)} />
            </Field>
            <Field label={<><PixelIcon name="mana" /> MP</>}>
              <NumberInput value={mods.MP} onChange={(v) => setMod('MP', v)} />
            </Field>
          </div>
        </Panel>
      </div>

      <Panel title="Body (optional)">
        <div className="text-xs mb-3" style={{ color: 'var(--color-ink-dim)' }}>
          Leave these blank and you wear the host body's own models, which is what most
          races want. Fill one in to replace just that limb, or all six for a body of your
          own. The host body still decides the skeleton: the animation, the limb positions,
          and which slots exist — these only change what is drawn in each slot.
          <br />
          The simplest thing that works is the model's own filename:{' '}
          <span className="sam-mono">gharbad_head.vox</span>. If several creatures ship a file
          with that name you will be told, and can give the folder too{' '}
          (<span className="sam-mono">models/creatures/goatman/goatman_named/gharbad_head.vox</span>).
          Your own models work as an id you declared in{' '}
          <span className="sam-mono">mod.json</span> (<span className="sam-mono">{namespace}:name</span>)
          or a path to the .vox. A raw index still works, but nothing in the file will say what
          it was.
        </div>
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          {LIMB_SLOTS.map(([key, label, hint]) => (
            <Fragment key={key}>
              <Field label={label} hint={hint}>
                <TextInput value={limbModels[key]}
                  onChange={(v) => setLimbModels((p) => ({ ...p, [key]: v }))}
                  placeholder="blank = host body" />
              </Field>
              {ARM_SLOTS.includes(key) && limbModels[key] ? (
                <Field label={label + ' (holding something)'}
                  hint={key === 'arm_right'
                    ? 'Drawn while this hand holds a weapon, and during a spell windup. Blank keeps one pose.'
                    : 'Drawn while this hand holds a shield, lantern or quiver. Blank keeps one pose.'}>
                  <TextInput value={limbBent[key]}
                    onChange={(v) => setLimbBent((p) => ({ ...p, [key]: v }))}
                    placeholder="blank = the arm never bends" />
                </Field>
              ) : null}
            </Fragment>
          ))}
        </div>
        <div className="text-xs mt-3" style={{ color: 'var(--color-ink-faint)' }}>
          First-person view keeps the host body's arm — the game has no first-person model
          for most creatures, so there is nothing to swap it for.
        </div>
      </Panel>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Allegiance">
          <div className="text-xs mb-3" style={{ color: 'var(--color-ink-dim)' }}>
            Your race already inherits its host body's relations: a Goatman-bodied race is
            left alone by goatmen without doing anything here, and hated by humans and
            shopkeepers for the same reason. These lists are for relations the host body
            does <b>not</b> have. Leave them empty to inherit its relations unchanged.
          </div>

          <div className="sam-label mb-1" style={{ color: 'var(--color-gold-dim)' }}>Won't attack you</div>
          <Chips items={allies} label={prettyMonster}
            onRemove={(m) => setAllies((p) => p.filter((x) => x !== m))}
            empty="Nothing added — the host body decides." />
          <SearchSelect
            options={MONSTERS.filter((m) => !allies.includes(m))}
            onPick={(m) => setAllies((p) => (p.includes(m) ? p : [...p, m]))}
            placeholder="Search creatures… e.g. gnome" />

          <div className="sam-label mb-1 mt-4" style={{ color: 'var(--color-gold-dim)' }}>Always hostile</div>
          <Chips items={enemies} label={prettyMonster}
            onRemove={(m) => setEnemies((p) => p.filter((x) => x !== m))}
            empty="Nothing added — the host body decides." />
          <SearchSelect
            options={MONSTERS.filter((m) => !enemies.includes(m))}
            onPick={(m) => setEnemies((p) => (p.includes(m) ? p : [...p, m]))}
            placeholder="Search creatures… e.g. shopkeeper" />

          <div className="sam-label mb-1 mt-4" style={{ color: 'var(--color-gold-dim)' }}>Neutral: leaves you alone, not your ally</div>
          <Chips items={neutral} label={prettyMonster}
            onRemove={(m) => setNeutral((p) => p.filter((x) => x !== m))}
            empty="Nothing added — the host body decides." />
          <SearchSelect
            options={MONSTERS.filter((m) => !neutral.includes(m))}
            onPick={(m) => setNeutral((p) => (p.includes(m) ? p : [...p, m]))}
            placeholder="Search creatures… e.g. human" />
          <div className="text-xs mt-1" style={{ color: 'var(--color-ink-dim)' }}>
            Like a Gremlin and the Goblins: no attack on sight, but they won't join you either
            (until Legendary Leadership, which recruits by body type), and one you hit fights back.
            The way to make a human-bodied race that humans leave alone without being its allies.
            A shopkeeper here will trade, except while you are shapeshifted.
          </div>

          <div className="sam-label mb-1 mt-4" style={{ color: 'var(--color-gold-dim)' }}>Can recruit: press Use to make a follower</div>
          <Chips items={recruits} label={prettyMonster}
            onRemove={(m) => setRecruits((p) => p.filter((x) => x !== m))}
            empty="Nothing added — your body's own recruiting rules apply." />
          <SearchSelect
            options={RECRUITABLE.filter((m) => !recruits.includes(m))}
            onPick={(m) => setRecruits((p) => (p.includes(m) ? p : [...p, m]))}
            placeholder="Search creatures… e.g. rat" />
          <div className="text-xs mt-1" style={{ color: 'var(--color-ink-dim)' }}>
            The game decides who you may recruit from your body (a spider body recruits spiders, scarabs
            and scorpions). This adds creatures for any body, and keeps working at Legendary Leadership.
            A creature here also counts as your ally. Your Leadership still caps how many
            followers you can have. Bosses, shopkeepers, mimics, bats, the tinkering bots and holograms can
            never be followers, so they are not offered.
          </div>
          {recruitConflicts.length > 0 && (
            <div className="sam-error text-sm mt-3">
              {recruitConflicts.map(prettyMonster).join(', ')} {recruitConflicts.length === 1 ? 'is' : 'are'} also
              hostile or neutral. In game that wins and the creature is dropped from this list — remove it from
              the other list to recruit it.
            </div>
          )}

          {conflicts.length > 0 && (
            <div className="sam-error text-sm mt-3">
              {conflicts.map(prettyMonster).join(', ')} {conflicts.length === 1 ? 'is' : 'are'} in
              more than one list. In game the least friendly wins (hostile, then neutral, then
              ally) — remove it from the others to be sure.
            </div>
          )}
        </Panel>

        <Panel title="Innate Spells">
          <div className="text-xs mb-3" style={{ color: 'var(--color-ink-dim)' }}>
            Known from character creation, whatever class you pick — the racial half of a
            spellbook. Vanilla races use this for things like a vampire's Bleed.
          </div>
          <Chips items={startingSpells} icon="sparkle"
            onRemove={(sp) => setStartingSpells((p) => p.filter((x) => x !== sp))}
            empty="No innate spells." />
          <SearchSelect
            options={SPELLS.filter((sp) => !startingSpells.includes(sp))}
            onPick={addSpell}
            placeholder="Search spells… (or type mymod:spell)"
            allowCustom />
          {spellError && <div className="sam-error text-sm mt-1">{spellError}</div>}
          {modSpells.length > 0 && (
            <div className="mt-3">
              <div className="sam-label mb-1" style={{ color: 'var(--color-gold-dim)' }}>Your custom spells</div>
              <div className="flex flex-wrap gap-1">
                {modSpells.map((sp) => (
                  <button key={sp.id} type="button" className="sam-btn"
                    style={{ padding: '0.2rem 0.5rem', fontSize: '0.75rem' }}
                    onClick={() => addSpell(sp.id)} title={`add ${sp.id}`}>{sp.name}</button>
                ))}
              </div>
            </div>
          )}
        </Panel>

        <Panel title="Emote Sounds">
          <div className="text-xs mb-3" style={{ color: 'var(--color-ink-dim)' }}>
            What this race says when its player presses Use on nothing, in place of its body&apos;s noise
            (a salamander growls, a dryad creaks, a human says nothing). One plays at random, at most once
            every five seconds, and the other players hear one too. Not with &quot;disable monster
            abilities&quot; ticked, or while polymorphed or shapeshifted. A name no mod has is silent.
          </div>
          <Chips items={emoteSounds}
            onRemove={(s) => setEmoteSounds((p) => p.filter((x) => x !== s))}
            empty="None: the body's own noise." />
          <SearchSelect
            options={modSoundIds.filter((s) => !emoteSounds.includes(s))}
            onPick={addEmoteSound}
            placeholder="Your sounds… (or type mymod:sound)"
            allowCustom />
          {emoteError && <div className="sam-error text-sm mt-1">{emoteError}</div>}
          {modSoundIds.length === 0 && (
            <div className="text-xs mt-2" style={{ color: 'var(--color-ink-faint)' }}>
              Add a sound in the Sound Editor first, then pick it here.
            </div>
          )}
        </Panel>
      </div>

      {/* Starting items of the race's own (from 3.15.0): the Class Editor's board, without gold. */}
      <div className="text-xs -mb-2" style={{ color: 'var(--color-ink-dim)' }}>
        Race starting items: every character of this race starts with these, whatever class they pick,
        after the class&apos;s own kit. Not for a character who picked the race for its look alone.
      </div>
      <LoadoutBoard
        items={startingItems}
        onChange={setStartingItems}
        allTypes={allItemTypes}
        iconFor={iconForType}
        categoryFor={categoryForType}
        categories={CATEGORIES}
      />

      <Panel title="Behavior Script (optional)">
        <div className="text-xs mb-2" style={{ color: 'var(--color-ink-dim)' }}>
          Ships as <span className="sam-mono">races/{slugify(name)}.{scriptLang}</span> next to the race JSON and auto-loads
          in-game, with the same freedom class scripts have. React to any event hook and gate to this race with{' '}
          <span className="sam-mono">sam_get_race(player) == "{raceId}"</span>.
        </div>
        <ScriptEditor code={scriptCode} onCode={setScriptCode} lang={scriptLang} onLang={setScriptLang} pathHint="races/<race>"
          blocks={scriptBlocks} onBlocks={setScriptBlocks} self={{ kind: 'race', id: raceId }} />
      </Panel>

      <ErrorList errors={errors} />
      <div className="flex items-center justify-end gap-3">
        {savedAs && <SavedNote>Saved <span className="sam-mono">{savedAs}</span> — see Mod Builder.</SavedNote>}
        <GoldButton tone="green" onClick={save} disabled={!name.trim()}>Save Race</GoldButton>
      </div>

      <Panel title="Live JSON Preview" bodyClassName="p-0">
        <pre className="sam-mono m-0 p-4 overflow-x-auto text-xs" style={{ color: 'var(--color-ink-dim)' }}>{preview}</pre>
      </Panel>
    </div>
  );
}
