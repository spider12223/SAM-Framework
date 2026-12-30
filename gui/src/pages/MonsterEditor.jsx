/*
 * Monster Editor -- build a custom monster variant (monster.schema.json).
 * Mirrors ClassEditor: identity up top, schema-driven panels, live JSON preview,
 * advisory balance hints, Save at the bottom. A monster is a VARIANT of an
 * existing base_type -- its stats/gear/behaviour override the base creature.
 * Every enum here comes from the schema at runtime (see data/schemas.js).
 */
import { useEffect, useMemo, useState } from 'react';
import {
  MONSTER_BASE_TYPES, MONSTER_STAT_KEYS, MONSTER_RANDOM_STAT_KEYS,
  MONSTER_PROFICIENCIES, MONSTER_EQUIP_SLOTS, MONSTER_ITEM_STATUSES,
  MONSTER_FLAG_KEYS, STORE_TYPES, SPAWN_MODES, ITEM_TYPES_LOWER,
} from '@/data/schemas.js';
import { validate } from '@/lib/validate.js';
import { carryUnknown } from '@/lib/editorKeys.js';
import { checkBalance } from '@/lib/balance.js';
import { useMod } from '@/state/ModContext.jsx';

/* Engine traits a monster can opt into. A custom monster is a variant of a vanilla
 * creature, so it inherits that creature's type -- traits are how you say it is something
 * else. */
const MONSTER_TRAITS = [
  ['boss',            'Treated as a boss (music, health bar, death presentation)'],
  ['trader',          'Can be traded with, like a shopkeeper'],
  ['untargetable',    'Ignored by autoaim and monster AI: decorative scenery'],
  ['immobile_turret', 'Rooted in place like a sentry bot'],
  ['never_retreat',   'Fights to the death instead of fleeing'],
  ['water_walking',   'Can cross water and lava'],
  ['undead',          'Weak to smite and holy damage'],
  ['ally_recolour',   'Gets recoloured when it becomes your ally'],
  ['tinker_construct','A tinkering construct: salvageable and repairable. Worth NO experience to kill'],
  ['no_digestion',    'Has no gut, so it never vomits and cannot be made nauseous'],
  ['pass_through',    'You walk through it, but it can still be hit and killed'],
];
import {
  Panel, Field, TextInput, NumberInput, Select, Stepper, GoldButton,
  SearchSelect, ErrorList, SavedNote, BalanceHints, Gem,
} from '@/components/ui.jsx';
import { itemIconUrl } from '@/data/fallbackIcons.js';
import { SoundMapEditor, soundMapToRows, rowsToSoundMap } from '@/components/AudioParts.jsx';

function slugify(name) {
  return name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'unnamed';
}

/** Prettify a snake_case flag key: force_player_enemy -> "Force player enemy". */
function flagLabel(k) {
  const s = k.replace(/_/g, ' ');
  return s.charAt(0).toUpperCase() + s.slice(1);
}

/** Only the keys whose value is a real number (drops '' and null). */
function numericMap(obj) {
  const out = {};
  for (const [k, v] of Object.entries(obj)) {
    if (v !== '' && v !== null && v !== undefined && !Number.isNaN(v)) out[k] = v;
  }
  return out;
}

/** An item row's type as the JSON wants it: one name, or (written "a, b") a list for a random pick. */
function entryType(e) {
  const names = String(e.type ?? '').split(',').map((s) => s.trim()).filter(Boolean);
  return names.length > 1 ? names : (names[0] ?? '');
}
// The base creatures the game builds from separate limbs: body.limb_models works on these only
// (SAMMonsters::hasHumanoidLimbs in the framework).
const LIMBED_BASES = ['human', 'skeleton', 'goblin', 'goatman', 'gnome', 'kobold', 'insectoid', 'automaton', 'incubus',
  'succubus', 'vampire', 'shadow', 'shopkeeper', 'dryad', 'gremlin', 'myconid', 'salamander'];
const BODY_PARTS = [
  ['head', 'Head'], ['torso', 'Torso'],
  ['arm_right', 'Right arm'], ['arm_right_bent', 'Right arm, holding'],
  ['arm_left', 'Left arm'], ['arm_left_bent', 'Left arm, holding'],
  ['leg_right', 'Right leg'], ['leg_left', 'Left leg'],
];
const partsFromBody = (limbs = {}) => Object.fromEntries(BODY_PARTS.map(([key]) => {
  const slot = limbs[key.replace('_bent', '')];
  if (key.endsWith('_bent')) return [key, slot?.bent ?? ''];
  return [key, typeof slot === 'string' ? slot : slot?.model ?? ''];
}));
const partsToBody = (parts) => {
  const out = {};
  for (const [key] of BODY_PARTS) {
    const model = parts[key].trim();
    if (!model || key.endsWith('_bent')) continue;
    const bent = parts[`${key}_bent`]?.trim();
    out[key] = bent ? { model, bent } : model;
  }
  return out;
};
const hasType = (e) => entryType(e) !== '';

/** Turn an editor item row into a clean itemEntry (drops empty fields). */
function cleanEntry(e) {
  const o = {};
  if (hasType(e)) o.type = entryType(e);
  if (e.status) o.status = e.status;
  if (e.count !== '' && e.count != null) o.count = e.count;
  if (e.beatitude !== '' && e.beatitude != null) o.beatitude = e.beatitude;
  if (e.spawn_percent_chance !== '' && e.spawn_percent_chance != null) o.spawn_percent_chance = e.spawn_percent_chance;
  if (e.drop_percent_chance !== '' && e.drop_percent_chance != null) o.drop_percent_chance = e.drop_percent_chance;
  if (e.slot_weighted_chance !== '' && e.slot_weighted_chance != null) o.slot_weighted_chance = e.slot_weighted_chance;
  // No control for these two; carried so a save does not drop them.
  if (e.appearance !== undefined) o.appearance = e.appearance;
  if (e.identified !== undefined) o.identified = e.identified;
  return o;
}

const blankEntry = (slot) => ({
  slot, type: '', status: '', count: '', beatitude: '',
  spawn_percent_chance: '', drop_percent_chance: '', slot_weighted_chance: '',
});

const blankSpawn = () => ({
  level_name: '', mode: 'random', base_species: '',
  weighted_chance: 1, dungeon_depth_minimum: 0, dungeon_depth_maximum: 99,
  variant_weight: 1, default_weight: 1,
});

/** Compact editor for one item entry (used for equipment + inventory). */
function EntryRow({ entry, showSlot, onChange, onRemove }) {
  const { items = [] } = useMod();
  const set = (patch) => onChange({ ...entry, ...patch });
  return (
    <div className="sam-well p-2 space-y-2">
      <div className="flex items-center gap-2">
        {showSlot && (
          <Select
            className="w-32 shrink-0"
            value={entry.slot}
            onChange={(v) => set({ slot: v })}
            options={MONSTER_EQUIP_SLOTS}
          />
        )}
        <div className="flex-1 min-w-0">
          <SearchSelect
            options={[...items.map((it) => it.id), ...ITEM_TYPES_LOWER]}
            value={entry.type}
            onPick={(v) => set({ type: v })}
            placeholder="item, for example steel_sword"
            allowCustom
          />
        </div>
        <button type="button" className="sam-step sam-remove shrink-0" onClick={onRemove} aria-label="remove item">✕</button>
      </div>
      <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">

        <Field label="Status">
          <Select
            value={entry.status}
            onChange={(v) => set({ status: v })}
            options={['', ...MONSTER_ITEM_STATUSES]}
          />
        </Field>
        <Field label="Count">
          <NumberInput value={entry.count} min={1} onChange={(v) => set({ count: v })} />
        </Field>
        <Field label="Beatitude">
          <NumberInput value={entry.beatitude} onChange={(v) => set({ beatitude: v })} />
        </Field>
        <Field label="Spawn %">
          <NumberInput value={entry.spawn_percent_chance} min={0} max={100} onChange={(v) => set({ spawn_percent_chance: v })} />
        </Field>
        <Field label="Drop %">
          <NumberInput value={entry.drop_percent_chance} min={0} max={100} onChange={(v) => set({ drop_percent_chance: v })} />
        </Field>
        <Field label="Pick weight" hint="for alternatives">
          <NumberInput value={entry.slot_weighted_chance} min={1} onChange={(v) => set({ slot_weighted_chance: v })} />
        </Field>
      </div>
    </div>
  );
}

export default function MonsterEditor() {
  const { meta, monsters, sounds = [], music = [], editing, dispatch } = useMod();

  // "Edit" handoff from the Mod Builder: seed the (deep) form from a saved monster.
  const editDef = editing?.kind === 'monster' ? monsters.find((m) => m.id === editing.id) : null;

  // The def as it was when this page opened. `editDef` is derived from `editing`, and the
  // effect below clears `editing` on mount -- so by the time Save is clicked `editDef` is
  // already null. Saving has to carry the fields this editor cannot show, so it needs the
  // definition it started from, captured once.
  const [openedDef] = useState(() => editDef ?? null);
  const entryFrom = (o, slot) => ({
    ...blankEntry(slot ?? o.slot ?? ''),
    type: Array.isArray(o.type) ? o.type.join(', ') : (o.type ?? ''), status: o.status ?? '',
    appearance: o.appearance, identified: o.identified,
    count: o.count ?? '', beatitude: o.beatitude ?? '',
    spawn_percent_chance: o.spawn_percent_chance ?? '',
    drop_percent_chance: o.drop_percent_chance ?? '',
    slot_weighted_chance: o.slot_weighted_chance ?? '',
  });
  const equipInit = () => {
    const rows = [];
    for (const [slot, val] of Object.entries(editDef?.equipped_items ?? {})) {
      for (const o of Array.isArray(val) ? val : [val]) rows.push(entryFrom(o, slot));
    }
    return rows;
  };

  const [name, setName] = useState(editDef?.name ?? '');
  const [baseType, setBaseType] = useState(editDef?.base_type ?? MONSTER_BASE_TYPES[0]);
  const [traits, setTraits] = useState(editDef?.traits ?? []);
  const [bodyModel, setBodyModel] = useState(editDef?.body?.model ?? '');
  const [bodyParts, setBodyParts] = useState(() => partsFromBody(editDef?.body?.limb_models));
  const [bodyFly, setBodyFly] = useState((editDef?.body?.fly ?? []).join(', '));
  const [bodyAttack, setBodyAttack] = useState(editDef?.body?.attack ?? '');
  const [bodyFrameTicks, setBodyFrameTicks] = useState(editDef?.body?.frame_ticks ?? '');
  const [bodyYaw, setBodyYaw] = useState(editDef?.body?.yaw_offset ?? '');
  const [bodyHitbox, setBodyHitbox] = useState(editDef?.body?.hitbox ?? '');
  const [bodyOffset, setBodyOffset] = useState({
    forward: editDef?.body?.offset?.forward ?? '',
    side: editDef?.body?.offset?.side ?? '',
    up: editDef?.body?.offset?.up ?? '',
  });
  const [sex, setSex] = useState(editDef?.sex != null ? String(editDef.sex) : '');
  const [appearance, setAppearance] = useState(editDef?.appearance ?? '');
  const [stats, setStats] = useState(editDef?.stats ?? {});
  const [randomStats, setRandomStats] = useState(editDef?.random_stats ?? {});
  const [profs, setProfs] = useState(() => Object.fromEntries(MONSTER_PROFICIENCIES.map((s) => [s, editDef?.proficiencies?.[s] ?? 0])));
  const [flags, setFlags] = useState(() => Object.fromEntries(MONSTER_FLAG_KEYS.map((f) => [f, !!editDef?.properties?.[f]])));
  const [propNums, setPropNums] = useState({
    xp_award_percent: editDef?.properties?.xp_award_percent ?? '',
    spellbook_cast_cooldown: editDef?.properties?.spellbook_cast_cooldown ?? '',
  });
  const [equip, setEquip] = useState(equipInit);
  const [inventory, setInventory] = useState(() => (editDef?.inventory_items ?? []).map((o) => entryFrom(o)));
  const [numFollowers, setNumFollowers] = useState(editDef?.followers?.num_followers ?? 0);
  const [followerVariants, setFollowerVariants] = useState(() =>
    Object.entries(editDef?.followers?.follower_variants ?? {}).map(([key, weight]) => ({ key, weight }))
  );
  const [shop, setShop] = useState(() => {
    const sp = editDef?.shopkeeper_properties ?? {};
    return {
      store_types: Object.entries(sp.store_type_chances ?? {}).map(([key, weight]) => ({ key, weight })),
      generate_default_shop_items: sp.generate_default_shop_items ?? false,
      num_generated_items_min: sp.num_generated_items_min ?? '',
      num_generated_items_max: sp.num_generated_items_max ?? '',
      generated_item_blessing_max: sp.generated_item_blessing_max ?? '',
    };
  });
  const [spawn, setSpawn] = useState(() => (editDef?.spawn ?? []).map((b) => ({ ...blankSpawn(), ...b, base_species: b.base_species ?? '' })));
  // "sounds": { vanilla name/group -> sound id }, and "music": a track id or { track, range }.
  const [soundRows, setSoundRows] = useState(() => soundMapToRows(editDef?.sounds));
  const [theme, setTheme] = useState(() => (typeof editDef?.music === 'string' ? editDef.music : editDef?.music?.track ?? ''));
  const [themeRange, setThemeRange] = useState(() => (editDef?.music && typeof editDef.music === 'object' ? editDef.music.range ?? '' : ''));
  const [errors, setErrors] = useState([]);
  const [savedAs, setSavedAs] = useState('');

  useEffect(() => {
    if (editing?.kind === 'monster') dispatch({ type: 'clearEditing' });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const namespace = meta.namespace || 'mymod';
  const monsterId = `${namespace}:${slugify(name)}`;

  const buildDef = () => {
    const def = { id: monsterId, name: name.trim(), base_type: baseType };
    if (sex !== '') def.sex = Number(sex);
    if (appearance !== '') def.appearance = appearance;

    const s = numericMap(stats);
    if (Object.keys(s).length) def.stats = s;
    const rs = numericMap(randomStats);
    if (Object.keys(rs).length) def.random_stats = rs;

    const p = Object.fromEntries(Object.entries(profs).filter(([, v]) => v > 0));
    if (Object.keys(p).length) def.proficiencies = p;

    const props = {};
    for (const f of MONSTER_FLAG_KEYS) if (flags[f]) props[f] = true;
    if (propNums.xp_award_percent !== '') props.xp_award_percent = propNums.xp_award_percent;
    if (propNums.spellbook_cast_cooldown !== '') props.spellbook_cast_cooldown = propNums.spellbook_cast_cooldown;
    if (Object.keys(props).length) def.properties = props;
    if (traits.length) def.traits = traits;
    if (bodyModel.trim()) {
      const body = { model: bodyModel.trim() };
      const fly = bodyFly.split(',').map((s) => s.trim()).filter(Boolean);
      if (fly.length) body.fly = fly;
      if (bodyAttack.trim()) body.attack = bodyAttack.trim();
      if (bodyFrameTicks !== '') body.frame_ticks = Number(bodyFrameTicks);
      if (bodyYaw !== '') body.yaw_offset = Number(bodyYaw);
      if (bodyHitbox !== '') body.hitbox = Number(bodyHitbox);
      const off = {};
      for (const k of ['forward', 'side', 'up']) {
        if (bodyOffset[k] !== '') off[k] = Number(bodyOffset[k]);
      }
      if (Object.keys(off).length) body.offset = off;
      // No control for the cast and death animations; carried so a save does not drop them.
      for (const k of ['cast', 'death']) {
        if (openedDef?.body?.[k] !== undefined) body[k] = openedDef.body[k];
      }
      def.body = body;
    } else if (LIMBED_BASES.includes(baseType) && Object.keys(partsToBody(bodyParts)).length) {
      def.body = { limb_models: partsToBody(bodyParts) };
      if (bodyHitbox !== '') def.body.hitbox = Number(bodyHitbox);
    }

    const equipped = {};
    for (const slot of MONSTER_EQUIP_SLOTS) {
      const entries = equip.filter((e) => e.slot === slot && hasType(e)).map(cleanEntry);
      if (entries.length === 1) equipped[slot] = entries[0];
      else if (entries.length > 1) equipped[slot] = entries; // weighted array
    }
    if (Object.keys(equipped).length) def.equipped_items = equipped;

    const inv = inventory.filter(hasType).map(cleanEntry);
    if (inv.length) def.inventory_items = inv;

    const fv = {};
    for (const r of followerVariants) if (r.key.trim()) fv[r.key.trim()] = r.weight;
    if (numFollowers > 0 || Object.keys(fv).length) {
      def.followers = { num_followers: numFollowers };
      if (Object.keys(fv).length) def.followers.follower_variants = fv;
    }

    if (baseType === 'shopkeeper') {
      const sp = {};
      const st = {};
      for (const r of shop.store_types) if (r.key) st[r.key] = r.weight;
      if (Object.keys(st).length) sp.store_type_chances = st;
      if (shop.generate_default_shop_items) sp.generate_default_shop_items = true;
      if (shop.num_generated_items_min !== '') sp.num_generated_items_min = shop.num_generated_items_min;
      if (shop.num_generated_items_max !== '') sp.num_generated_items_max = shop.num_generated_items_max;
      if (shop.generated_item_blessing_max !== '') sp.generated_item_blessing_max = shop.generated_item_blessing_max;
      if (Object.keys(sp).length) def.shopkeeper_properties = sp;
    }

    const spawns = spawn.filter((b) => b.level_name.trim()).map((b) => {
      const o = {
        level_name: b.level_name.trim(),
        mode: b.mode,
        weighted_chance: b.weighted_chance,
        dungeon_depth_minimum: b.dungeon_depth_minimum,
        dungeon_depth_maximum: b.dungeon_depth_maximum,
        variant_weight: b.variant_weight,
        default_weight: b.default_weight,
      };
      if (b.base_species.trim()) o.base_species = b.base_species.trim();
      return o;
    });
    if (spawns.length) def.spawn = spawns;

    const sm = rowsToSoundMap(soundRows);
    if (sm) def.sounds = sm;
    if (theme.trim()) {
      def.music = themeRange === '' || themeRange == null
        ? theme.trim()
        : { track: theme.trim(), range: Math.max(0, Math.trunc(Number(themeRange) || 0)) };
    }

    // Carry anything this editor has no control for straight through -- a field the
    // author hand-wrote, or one a later schema adds, must survive a save here.
    return carryUnknown(openedDef, def, 'monster');
  };

  const save = () => {
    setSavedAs('');
    const def = buildDef();
    const result = validate('monster', def);
    if (!result.valid) {
      setErrors(result.errors);
      return;
    }
    setErrors([]);
    dispatch({ type: 'saveMonster', def });
    setSavedAs(def.id);
  };

  const def = useMemo(buildDef,
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [name, baseType, sex, appearance, stats, randomStats, profs, flags, propNums, traits, bodyModel, bodyParts,
      bodyFly, bodyAttack, bodyFrameTicks, bodyYaw, bodyHitbox, bodyOffset,
      equip, inventory, numFollowers, followerVariants, shop, spawn, soundRows, theme, themeRange, namespace]);
  const ownSoundIds = useMemo(() => sounds.filter((s) => s.id).map((s) => s.id), [sounds]);
  const ownTrackIds = useMemo(() => music.filter((m) => m.id).map((m) => m.id), [music]);
  const preview = useMemo(() => JSON.stringify(def, null, 2), [def]);
  const hints = useMemo(() => checkBalance('monster', def), [def]);

  return (
    <div className="space-y-4 max-w-7xl">
      {/* ------------------------------------------------ name + emblem */}
      <div className="flex items-center gap-4">
        <div
          className="sam-panel flex items-center justify-center shrink-0"
          style={{ width: 92, height: 92 }}
          aria-hidden
        >
          <img src={itemIconUrl('skull_mask.png')} alt="" className="sam-px" style={{ width: 72, height: 72 }} draggable={false} />
        </div>
        <div className="flex-1">
          <TextInput
            value={name}
            onChange={setName}
            placeholder="Monster name, for example Goblin Captain"
            style={{ fontSize: '1.5rem', padding: '0.7rem 1rem' }}
            aria-label="Monster name"
          />
          <div className="mt-1 text-xs" style={{ color: 'var(--color-ink-faint)' }}>
            id: <span className="sam-mono">{monsterId}</span>{' '}(namespace comes from the Mod Builder)
          </div>
        </div>
      </div>

      {/* ------------------------------------------------ identity + stats */}
      <div className="grid grid-cols-1 lg:grid-cols-3 gap-4 items-start">
        <Panel title="Identity">
          <Field label="Base creature" hint="sprite, AI & limbs come from this vanilla type">
            <Select value={baseType} onChange={setBaseType} options={MONSTER_BASE_TYPES} />
          </Field>
          <Field
            label="Engine traits"
            hint="What the game should treat this monster AS. Yours is a variant of the base creature above, so without these the game only ever knows it as that creature."
          >
            <div className="space-y-1">
              {MONSTER_TRAITS.map(([key, blurb]) => (
                <label key={key} className="flex items-start gap-2 text-sm" style={{ color: 'var(--color-parchment)' }}>
                  <input
                    type="checkbox"
                    checked={traits.includes(key)}
                    onChange={(ev) => setTraits(
                      ev.target.checked ? [...traits, key] : traits.filter((t) => t !== key),
                    )}
                    style={{ marginTop: 3 }}
                  />
                  <span>
                    <span className="sam-mono">{key}</span>
                    <span style={{ color: 'var(--color-ink-dim)' }}> - {blurb}</span>
                  </span>
                </label>
              ))}
            </div>
          </Field>
          <Field
            label="Custom body model"
            hint="Optional. A model id from this mod's models list, e.g. mymod:rathalos. Changes only how the creature LOOKS: its behaviour, AI and attacks still come from the base creature above."
          >
            <TextInput value={bodyModel} onChange={setBodyModel} placeholder="mymod:rathalos" />
          </Field>
          {bodyModel.trim() ? (
            <div
              style={{
                marginTop: 10, padding: '10px 12px 12px',
                border: '1px solid var(--color-gold-dim)', borderRadius: 4,
              }}
            >
              <Field
                label="Movement frames"
                hint="Optional. Model ids separated by commas, cycled while the creature is moving. Barony has no skeletal animation, so creatures animate by swapping whole models. Two frames is already enough to read as a walk or a wingbeat. Every frame should be the same size and centred the same way, or the creature will jump as it animates."
              >
                <TextInput
                  value={bodyFly}
                  onChange={setBodyFly}
                  placeholder="mymod:flap_low, mymod:flap_mid, mymod:flap_high, mymod:flap_mid"
                />
              </Field>
              <div className="grid grid-cols-2 gap-3 mt-3">
                <Field label="Attack frame" hint="Shown while the creature is attacking. Leave empty to keep the idle model.">
                  <TextInput value={bodyAttack} onChange={setBodyAttack} placeholder="mymod:attack" />
                </Field>
                <Field label="Ticks per frame" hint="How long each movement frame is held. Vanilla's rat uses 10; lower is faster.">
                  <NumberInput value={bodyFrameTicks} min={1} onChange={setBodyFrameTicks} placeholder="10" />
                </Field>
              </div>
              <div className="grid grid-cols-2 gap-3 mt-3">
                <Field label="Rotation (degrees)" hint="For a model built facing a different way than Barony expects. Try 90, 180 or 270 if your creature renders sideways or backwards.">
                  <NumberInput value={bodyYaw} onChange={setBodyYaw} placeholder="0" />
                </Field>
                <Field label="Hitbox size" hint="How big the creature is to hit and to walk into. Empty keeps the base creature's size. A bat is 2 and the devil, the largest vanilla monster, is 20. A big model needs a bigger number or players swing at empty air, but this also blocks movement, so a value near the model's full width will wall off a corridor. Maximum 127.">
                  <NumberInput value={bodyHitbox} min={0} max={127} onChange={setBodyHitbox} placeholder="0" />
                </Field>
              </div>
              <Field
                label="Model offset (voxels)"
                hint="Slides the model relative to the creature's real position, along its own facing. That position is where the game spawns attacks from, and on a long creature it sits mid-body, so it looks like it bites with its belly. Push the model back (negative forward) to put its head there instead. Up lifts a flying creature off the floor."
              >
                <div className="grid grid-cols-3 gap-3">
                  {[['forward', 'Forward'], ['side', 'Side'], ['up', 'Up']].map(([key, label]) => (
                    <label key={key} style={{ display: 'block' }}>
                      <span style={{ fontSize: 11, color: 'var(--color-ink-dim)' }}>{label}</span>
                      <NumberInput
                        value={bodyOffset[key]}
                        onChange={(v) => setBodyOffset({ ...bodyOffset, [key]: v })}
                        placeholder="0"
                      />
                    </label>
                  ))}
                </div>
              </Field>
            </div>
          ) : LIMBED_BASES.includes(baseType) ? (
            <Field
              label="Or its own body parts"
              hint="Optional model ids, one per part. The game keeps walking and swinging them like the base creature's, and still shows its weapon, shield, helmet and cloak. A part left empty stays the base creature's. The holding model is used while that hand holds something, and needs the plain arm model beside it."
            >
              <div className="grid grid-cols-2 gap-3">
                {BODY_PARTS.map(([key, label]) => (
                  <Field key={key} label={label}>
                    <TextInput
                      value={bodyParts[key]}
                      onChange={(v) => setBodyParts({ ...bodyParts, [key]: v })}
                      placeholder={`mymod:${key}`}
                    />
                  </Field>
                ))}
              </div>
            </Field>
          ) : null}
          <div className="grid grid-cols-2 gap-3 mt-3">
            <Field label="Sex">
              <Select
                value={sex}
                onChange={setSex}
                options={[{ value: '', label: '- default -' }, { value: '0', label: 'Male' }, { value: '1', label: 'Female' }]}
              />
            </Field>
            <Field label="Appearance">
              <NumberInput value={appearance} min={0} onChange={setAppearance} />
            </Field>
          </div>
        </Panel>

        <Panel title="Stats" bodyClassName="max-h-[460px] overflow-y-auto">
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>Leave blank to keep the base type's value.</div>
          <div className="grid grid-cols-2 gap-2">
            {MONSTER_STAT_KEYS.map((k) => (
              <Field key={k} label={k}>
                <NumberInput value={stats[k] ?? ''} onChange={(v) => setStats((p) => ({ ...p, [k]: v }))} />
              </Field>
            ))}
          </div>
        </Panel>

        <Panel title="Random Variance" bodyClassName="max-h-[460px] overflow-y-auto">
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>Adds a random 0..N to the stat on spawn.</div>
          <div className="grid grid-cols-2 gap-2">
            {MONSTER_RANDOM_STAT_KEYS.map((k) => (
              <Field key={k} label={k.replace('RANDOM_', '')}>
                <NumberInput value={randomStats[k] ?? ''} min={0} onChange={(v) => setRandomStats((p) => ({ ...p, [k]: v }))} />
              </Field>
            ))}
          </div>
        </Panel>
      </div>

      {/* ------------------------------------------- proficiencies + properties */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Proficiencies" bodyClassName="max-h-[420px] overflow-y-auto">
          {MONSTER_PROFICIENCIES.map((s) => (
            <Stepper
              key={s}
              label={s}
              value={profs[s]}
              min={0}
              max={100}
              step={5}
              onChange={(v) => setProfs((p) => ({ ...p, [s]: v }))}
            />
          ))}
        </Panel>

        <Panel title="Behaviour">
          <div className="grid grid-cols-1 sm:grid-cols-2 gap-2">
            {MONSTER_FLAG_KEYS.map((f) => (
              <GoldButton
                key={f}
                tone={flags[f] ? 'green' : 'gold'}
                className="justify-start text-left"
                onClick={() => setFlags((p) => ({ ...p, [f]: !p[f] }))}
              >
                {flags[f] && <Gem kind="emerald" />} {flagLabel(f)}
              </GoldButton>
            ))}
          </div>
          <div className="sam-divider" />
          <div className="grid grid-cols-2 gap-3">
            <Field label="XP award %" hint="0-100">
              <NumberInput value={propNums.xp_award_percent} min={0} max={100} onChange={(v) => setPropNums((p) => ({ ...p, xp_award_percent: v }))} />
            </Field>
            <Field label="Spellbook cooldown" hint="ticks">
              <NumberInput value={propNums.spellbook_cast_cooldown} min={0} onChange={(v) => setPropNums((p) => ({ ...p, spellbook_cast_cooldown: v }))} />
            </Field>
          </div>
        </Panel>
      </div>

      {/* ------------------------------------------------ sounds + theme music */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Sounds">
          <SoundMapEditor
            rows={soundRows}
            onChange={setSoundRows}
            ownSounds={ownSoundIds}
            initialQuery={baseType}
            hint={`Give this monster its own voice: when its base creature (${baseType}) would play a game sound, it plays one of yours instead. Pick the game sound on the left: an exact name like RatDie or a whole group like GoblinSpot.`}
          />
        </Panel>
        <Panel title="Theme Music">
          <div className="grid grid-cols-[minmax(0,1fr)_8rem] gap-3 items-start">
            <Field label="Track" hint="Plays while this monster is alive on the floor, the way Herx and the devil have theirs. Make tracks in the Music Editor.">
              <SearchSelect options={ownTrackIds} value={theme} onPick={setTheme} allowCustom
                placeholder={ownTrackIds.length ? 'pick one of your tracks' : 'make one in the Music Editor'} />
              {theme && (
                <button type="button" className="mt-1 text-xs underline" style={{ color: 'var(--color-ruby)' }} onClick={() => { setTheme(''); setThemeRange(''); }}>clear</button>
              )}
            </Field>
            <Field label="Within (tiles)" hint="Empty = anywhere on the floor.">
              <NumberInput value={themeRange} min={0} onChange={setThemeRange} placeholder="12" />
            </Field>
          </div>
        </Panel>
      </div>

      {/* ------------------------------------------------ equipment + inventory */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Equipped Items">
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>
            Two+ entries in the same slot become a weighted random pick.
          </div>
          <div className="space-y-2 mb-3">
            {equip.length === 0 && (
              <div className="text-sm py-2 text-center" style={{ color: 'var(--color-ink-faint)' }}>No equipment yet.</div>
            )}
            {equip.map((e, i) => (
              <EntryRow
                key={i}
                entry={e}
                showSlot
                onChange={(next) => setEquip((prev) => prev.map((x, j) => (j === i ? next : x)))}
                onRemove={() => setEquip((prev) => prev.filter((_, j) => j !== i))}
              />
            ))}
          </div>
          <GoldButton onClick={() => setEquip((prev) => [...prev, blankEntry('weapon')])}>+ Add equipment</GoldButton>
        </Panel>

        <Panel title="Inventory">
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>
            Carried items, for example spellbooks it casts, potions, loot to drop.
          </div>
          <div className="space-y-2 mb-3">
            {inventory.length === 0 && (
              <div className="text-sm py-2 text-center" style={{ color: 'var(--color-ink-faint)' }}>No inventory yet.</div>
            )}
            {inventory.map((e, i) => (
              <EntryRow
                key={i}
                entry={e}
                showSlot={false}
                onChange={(next) => setInventory((prev) => prev.map((x, j) => (j === i ? next : x)))}
                onRemove={() => setInventory((prev) => prev.filter((_, j) => j !== i))}
              />
            ))}
          </div>
          <GoldButton onClick={() => setInventory((prev) => [...prev, blankEntry()])}>+ Add inventory item</GoldButton>
        </Panel>
      </div>

      {/* ------------------------------------------------ followers + shopkeeper */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Followers">
          <Field label="Number of followers">
            <NumberInput value={numFollowers} min={0} onChange={(v) => setNumFollowers(v === '' ? 0 : v)} />
          </Field>
          <div className="sam-divider" />
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>
            Weighted picks. Reference other monsters as <span className="sam-mono">namespace:monster</span>, or <span className="sam-mono">default</span> for a vanilla one.
          </div>
          <div className="space-y-2 mb-3">
            {followerVariants.map((r, i) => (
              <div key={i} className="flex items-center gap-2">
                <div className="flex-1">
                  <TextInput
                    value={r.key}
                    onChange={(v) => setFollowerVariants((prev) => prev.map((x, j) => (j === i ? { ...x, key: v } : x)))}
                    placeholder="mymod:rat_swarm"
                  />
                </div>
                <NumberInput
                  className="w-20"
                  value={r.weight}
                  min={0}
                  onChange={(v) => setFollowerVariants((prev) => prev.map((x, j) => (j === i ? { ...x, weight: v === '' ? 0 : v } : x)))}
                />
                <button type="button" className="sam-step sam-remove" onClick={() => setFollowerVariants((prev) => prev.filter((_, j) => j !== i))} aria-label="remove follower">✕</button>
              </div>
            ))}
          </div>
          <GoldButton onClick={() => setFollowerVariants((prev) => [...prev, { key: '', weight: 1 }])}>+ Add follower type</GoldButton>
        </Panel>

        {baseType === 'shopkeeper' ? (
          <Panel title="Shopkeeper">
            <div className="space-y-2 mb-3">
              {shop.store_types.map((r, i) => (
                <div key={i} className="flex items-center gap-2">
                  <Select
                    className="flex-1"
                    value={r.key}
                    onChange={(v) => setShop((s) => ({ ...s, store_types: s.store_types.map((x, j) => (j === i ? { ...x, key: v } : x)) }))}
                    options={['', ...STORE_TYPES]}
                  />
                  <NumberInput
                    className="w-20"
                    value={r.weight}
                    min={0}
                    onChange={(v) => setShop((s) => ({ ...s, store_types: s.store_types.map((x, j) => (j === i ? { ...x, weight: v === '' ? 0 : v } : x)) }))}
                  />
                  <button type="button" className="sam-step sam-remove" onClick={() => setShop((s) => ({ ...s, store_types: s.store_types.filter((_, j) => j !== i) }))} aria-label="remove store type">✕</button>
                </div>
              ))}
            </div>
            <GoldButton onClick={() => setShop((s) => ({ ...s, store_types: [...s.store_types, { key: '', weight: 1 }] }))}>+ Add store type</GoldButton>
            <div className="sam-divider" />
            <Field label="Generate default shop items">
              <GoldButton
                tone={shop.generate_default_shop_items ? 'green' : 'gold'}
                onClick={() => setShop((s) => ({ ...s, generate_default_shop_items: !s.generate_default_shop_items }))}
              >
                {shop.generate_default_shop_items ? 'Yes' : 'No'}
              </GoldButton>
            </Field>
            <div className="grid grid-cols-3 gap-2 mt-3">
              <Field label="Min items"><NumberInput value={shop.num_generated_items_min} min={0} onChange={(v) => setShop((s) => ({ ...s, num_generated_items_min: v }))} /></Field>
              <Field label="Max items"><NumberInput value={shop.num_generated_items_max} min={0} onChange={(v) => setShop((s) => ({ ...s, num_generated_items_max: v }))} /></Field>
              <Field label="Max bless"><NumberInput value={shop.generated_item_blessing_max} onChange={(v) => setShop((s) => ({ ...s, generated_item_blessing_max: v }))} /></Field>
            </div>
          </Panel>
        ) : (
          <Panel title="World Spawns">
            <SpawnEditor spawn={spawn} setSpawn={setSpawn} />
          </Panel>
        )}
      </div>

      {/* Spawns get their own row when the shopkeeper panel took the slot above */}
      {baseType === 'shopkeeper' && (
        <Panel title="World Spawns">
          <SpawnEditor spawn={spawn} setSpawn={setSpawn} />
        </Panel>
      )}

      {/* ------------------------------------------------------- save row */}
      <BalanceHints hints={hints} />
      <ErrorList errors={errors} />
      <div className="flex items-center justify-end gap-3">
        {savedAs && <SavedNote>Saved <span className="sam-mono">{savedAs}</span> to this session's mod: see Mod Builder.</SavedNote>}
        <GoldButton tone="red" onClick={save} disabled={!name.trim()}>
          Save Monster
        </GoldButton>
      </div>

      {/* ------------------------------------------------------ live JSON */}
      <Panel title="Live JSON Preview" bodyClassName="p-0">
        <pre className="sam-mono m-0 p-4 overflow-x-auto text-xs" style={{ color: 'var(--color-ink-dim)' }}>
          {preview}
        </pre>
      </Panel>
    </div>
  );
}

/** The spawn-block list editor (shared between the two layouts). */
function SpawnEditor({ spawn, setSpawn }) {
  const set = (i, patch) => setSpawn((prev) => prev.map((x, j) => (j === i ? { ...x, ...patch } : x)));
  return (
    <>
      <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>
        Listing a level makes S.A.M manage its random spawns: keep <span className="sam-mono">default weight</span> &gt; 0 so vanilla monsters still appear.
      </div>
      <div className="space-y-3 mb-3">
        {spawn.length === 0 && (
          <div className="text-sm py-2 text-center" style={{ color: 'var(--color-ink-faint)' }}>
            No spawns: this monster will only appear via followers, map editor, or the console.
          </div>
        )}
        {spawn.map((b, i) => (
          <div key={i} className="sam-well p-2 space-y-2">
            <div className="flex items-center gap-2">
              <div className="flex-1">
                <TextInput value={b.level_name} onChange={(v) => set(i, { level_name: v })} placeholder="Level, for example The Mines" />
              </div>
              <Select className="w-28" value={b.mode} onChange={(v) => set(i, { mode: v })} options={SPAWN_MODES} />
              <button type="button" className="sam-step sam-remove" onClick={() => setSpawn((prev) => prev.filter((_, j) => j !== i))} aria-label="remove spawn">✕</button>
            </div>
            <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
              <Field label="Base species" hint="defaults to base type"><TextInput value={b.base_species} onChange={(v) => set(i, { base_species: v })} placeholder="goblin" /></Field>
              <Field label="Species weight"><NumberInput value={b.weighted_chance} min={1} onChange={(v) => set(i, { weighted_chance: v === '' ? 1 : v })} /></Field>
              <Field label="Depth min"><NumberInput value={b.dungeon_depth_minimum} min={0} onChange={(v) => set(i, { dungeon_depth_minimum: v === '' ? 0 : v })} /></Field>
              <Field label="Depth max"><NumberInput value={b.dungeon_depth_maximum} min={0} onChange={(v) => set(i, { dungeon_depth_maximum: v === '' ? 99 : v })} /></Field>
              <Field label="Variant weight"><NumberInput value={b.variant_weight} min={1} onChange={(v) => set(i, { variant_weight: v === '' ? 1 : v })} /></Field>
              <Field label="Default weight" hint="vanilla version"><NumberInput value={b.default_weight} min={0} onChange={(v) => set(i, { default_weight: v === '' ? 0 : v })} /></Field>
            </div>
          </div>
        ))}
      </div>
      <GoldButton onClick={() => setSpawn((prev) => [...prev, blankSpawn()])}>+ Add spawn level</GoldButton>
    </>
  );
}
