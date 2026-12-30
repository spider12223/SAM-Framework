/*
 * Item Editor -- mirrors the S.A.M design reference (see ClassEditor):
 * identified/unidentified name up top; CLASSIFICATION / PROPERTIES /
 * APPEARANCE / ATTRIBUTES panels; SAVE ITEM at the bottom with a live JSON
 * preview. Category + slot lists come from the schemas at runtime.
 */
import { useEffect, useMemo, useState } from 'react';
import { CATEGORIES, SLOTS, ITEM_TYPES } from '@/data/schemas.js';
import { itemsForSlot } from '@/data/equipment.js';

/* Melee only. A bow-like weapon is declared with the "ranged" trait instead, and a throwable
 * with category THROWN, which already works. */
const WEAPON_SKILLS = ['sword', 'axe', 'mace', 'polearm'];
// "attack_like": the game's weapons whose moves a mod's weapon can have.
const SHOOTS_LIKE = ['SLING', 'SHORTBOW', 'LONGBOW', 'COMPOUND_BOW', 'CROSSBOW', 'HEAVY_CROSSBOW'];
const SWINGS_LIKE = ['IRON_SPEAR', 'STEEL_HALBERD', 'RAPIER', 'CLAYMORE_SWORD', 'STEEL_FLAIL', 'TOOL_WHIP'];
const weaponLabel = (k) => k.replace(/^TOOL_/, '').split('_').map((w) => w[0] + w.slice(1).toLowerCase()).join(' ');
// The slots "worn_like" works in, and the paperdoll slot whose vanilla items it may name.
const WORN_SLOTS = {
  EQUIPPABLE_IN_SLOT_HELM: 'helmet',
  EQUIPPABLE_IN_SLOT_MASK: 'mask',
  EQUIPPABLE_IN_SLOT_GLOVES: 'gloves',
  EQUIPPABLE_IN_SLOT_BOOTS: 'boots',
};

/* Engine traits an item can opt into. Barony decides what an item IS from hardcoded lists
 * of vanilla items, and a custom item is never on them -- these put it on. */
const ITEM_TRAITS = [
  ['usable',           'Offers a "Use" option in the inventory'],
  ['tinker_throwable', 'Can be thrown and deployed, like a bomb or trap'],
  ['ranged',           'Fires like a bow (trains Ranged)'],
  ['quiver',           'Holds ammo'],
  ['foci',             'Acts as a spell focus'],
  ['instrument',       'Playable instrument'],
  ['thrown_ball',      'A throwable ball'],
  ['shield_slot',      'Goes in the shield hand'],
  ['potion_bad',       'Recognised as a harmful potion'],
  ['automaton_food',   'An automaton can eat it'],
  ['beatitude_ac',     'Blessing or cursing it changes its AC (needed for custom masks)'],
  ['unbreakable',      'Never loses condition from use, hits, blocks or burning'],
  ['cannot_unequip',   'Cannot be taken off once worn, without being cursed'],
  ['hides_identity',   "Hides who you are from shopkeepers, like a bandit's mask"],
  ['dual_wield',       'A second one goes in the other hand'],
];
import { validate } from '@/lib/validate.js';
import { carryUnknown } from '@/lib/editorKeys.js';
import { checkBalance } from '@/lib/balance.js';
import { EFFECTS } from '@/data/samApi.js';
import { checkOnHitEffect, describeOnHitEffect } from '@/lib/spellEffectRef.js';
import { useMod } from '@/state/ModContext.jsx';
import {
  Panel, Field, TextInput, NumberInput, Select, SearchSelect, GoldButton,
  ErrorList, SavedNote, BalanceHints, Gem,
} from '@/components/ui.jsx';
import { itemIconUrl, CATEGORY_ICON_FILE } from '@/data/fallbackIcons.js';
import { WornPowers, wornOrNothing } from '@/components/WornPowers.jsx';
import { SoundMapEditor, soundMapToRows, rowsToSoundMap } from '@/components/AudioParts.jsx';

function slugify(name) {
  return name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'unnamed';
}

/** Coerce a NumberInput value ('' when cleared) to a fallback number. */
const numOr = (v, d) => (v === '' || v === null || v === undefined ? d : v);
// These four attributes name a SPELL (a "namespace:spell" or SPELL_X), not a number.
const SPELL_ATTR_KEYS = ['spellbook_spell', 'foci_spell', 'tome_spell', 'magicstaff_spell'];

export default function ItemEditor() {
  const { meta, items, effects = [], sounds = [], spells = [], editing, dispatch } = useMod();

  // "Edit" handoff from the Mod Builder: seed the form from a saved item.
  const editDef = editing?.kind === 'item' ? items.find((it) => it.id === editing.id) : null;

  // The def as it was when this page opened. `editDef` is derived from `editing`, and the
  // effect below clears `editing` on mount -- so by the time Save is clicked `editDef` is
  // already null. Saving has to carry the fields this editor cannot show, so it needs the
  // definition it started from, captured once.
  const [openedDef] = useState(() => editDef ?? null);

  const [nameId, setNameId] = useState(editDef?.name_identified ?? '');
  const [nameUnid, setNameUnid] = useState(editDef?.name_unidentified ?? '');
  const [description, setDescription] = useState(editDef?.description ?? '');
  const [category, setCategory] = useState(editDef?.category ?? CATEGORIES[0]);
  const [slot, setSlot] = useState(editDef?.slot ?? 'NO_EQUIP');
  const [weaponSkill, setWeaponSkill] = useState(editDef?.weapon_skill ?? (editDef?.attack_like ? '' : 'sword'));
  const [attackLike, setAttackLike] = useState(editDef?.attack_like ?? '');
  const [traits, setTraits] = useState(editDef?.traits ?? []);
  const [weight, setWeight] = useState(editDef?.weight ?? 0);
  const [goldValue, setGoldValue] = useState(editDef?.gold_value ?? 0);
  const [level, setLevel] = useState(editDef?.level ?? 0);
  const [stackable, setStackable] = useState(editDef?.stackable ?? false);
  const [magicLevel, setMagicLevel] = useState(editDef?.magic_level ?? 0);
  const [model, setModel] = useState(editDef?.model ?? '');
  const [modelFp, setModelFp] = useState(editDef?.model_fp ?? '');
  const [modelFromItem, setModelFromItem] = useState(editDef?.model_from_item ?? '');
  const [wornLike, setWornLike] = useState(editDef?.worn_like ?? '');
  // A weapon's own on-hit effect. The chance is kept as a percent in the form and written as the
  // 0.0 to 1.0 fraction the JSON takes; blank means every hit.
  const [onHitEffect, setOnHitEffect] = useState(editDef?.on_hit_effect ?? '');
  const [onHitChance, setOnHitChance] = useState(
    editDef?.on_hit_chance != null ? Math.round(editDef.on_hit_chance * 10000) / 100 : '');
  const [onHitDuration, setOnHitDuration] = useState(editDef?.on_hit_duration ?? '');
  const [worn, setWorn] = useState(editDef?.while_worn ?? {});
  const [icon, setIcon] = useState(editDef?.icon ?? '');
  const [attribs, setAttribs] = useState(() =>
    Object.entries(editDef?.attributes ?? {}).map(([key, value]) => ({ key, value }))
  );
  const [attrKey, setAttrKey] = useState('');
  const [attrVal, setAttrVal] = useState(0);
  const [attrText, setAttrText] = useState('');
  // "sounds": { vanilla name/group -> sound id }, played for whoever holds or wears the item.
  const [soundRows, setSoundRows] = useState(() => soundMapToRows(editDef?.sounds));
  const [errors, setErrors] = useState([]);
  const [savedAs, setSavedAs] = useState('');

  useEffect(() => {
    if (editing?.kind === 'item') dispatch({ type: 'clearEditing' });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const namespace = meta.namespace || 'mymod';
  const itemId = `${namespace}:${slugify(nameId)}`;

  const addAttr = () => {
    const k = attrKey.trim();
    if (!k) return;
    const isSpellKey = SPELL_ATTR_KEYS.includes(k);
    const v = isSpellKey ? attrText.trim() : Math.trunc(numOr(attrVal, 0));
    if (isSpellKey && !v) return;
    setAttribs((prev) => {
      const i = prev.findIndex((a) => a.key === k);
      if (i >= 0) return prev.map((a, j) => (j === i ? { key: k, value: v } : a));
      return [...prev, { key: k, value: v }];
    });
    setAttrKey('');
    setAttrVal(0);
    setAttrText('');
  };

  const buildDef = () => {
    const def = {
      id: itemId,
      name_identified: nameId.trim(),
      category,
      slot,
      weight: numOr(weight, 0),
      gold_value: numOr(goldValue, 0),
      level: numOr(level, 0),
    };
    // Only meaningful for a wielded weapon. Without it the engine gives a custom weapon no
    // skill at all: no skill increase from use, no damage variance, no durability scaling.
    if (slot === 'EQUIPPABLE_IN_SLOT_WEAPON' && weaponSkill) def.weapon_skill = weaponSkill;
    if (slot === 'EQUIPPABLE_IN_SLOT_WEAPON' && attackLike) def.attack_like = attackLike;
    if (slot === 'EQUIPPABLE_IN_SLOT_WEAPON' && onHitEffect.trim()) {
      def.on_hit_effect = onHitEffect.trim();
      if (onHitChance !== '' && onHitChance != null) def.on_hit_chance = Math.min(100, Math.max(0, Number(onHitChance))) / 100;
      if (onHitDuration !== '' && onHitDuration != null && Number(onHitDuration) > 0) def.on_hit_duration = Number(onHitDuration);
    }
    if (slot !== 'NO_EQUIP' && wornOrNothing(worn)) def.while_worn = wornOrNothing(worn);
    if (traits.length) def.traits = traits;
    if (nameUnid.trim()) def.name_unidentified = nameUnid.trim();
    if (description.trim()) def.description = description.trim();
    if (model.trim()) def.model = model.trim();
    if (modelFp.trim()) def.model_fp = modelFp.trim();
    if (modelFromItem.trim()) def.model_from_item = modelFromItem.trim();
    // Only a hat, mask, gloves or boots is worn by matching it against vanilla items.
    if (WORN_SLOTS[slot] && wornLike.trim()) def.worn_like = wornLike.trim();
    if (icon.trim()) def.icon = icon.trim();
    if (attribs.length) {
      def.attributes = Object.fromEntries(attribs.map((a) => [a.key, a.value]));
    }
    if (stackable) def.stackable = true;
    const mag = numOr(magicLevel, 0);
    if (mag !== 0) def.magic_level = mag;
    const sm = rowsToSoundMap(soundRows);
    if (sm) def.sounds = sm;
    // Carry anything this editor has no control for straight through -- a field the
    // author hand-wrote, or one a later schema adds, must survive a save here.
    return carryUnknown(openedDef, def, 'item');
  };

  const save = () => {
    setSavedAs('');
    const def = buildDef();
    const result = validate('item', def);
    if (!result.valid) {
      setErrors(result.errors);
      return;
    }
    setErrors([]);
    dispatch({ type: 'saveItem', def });
    setSavedAs(def.id);
  };

  const def = useMemo(buildDef,
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [nameId, nameUnid, description, category, slot, weaponSkill, attackLike, traits, weight, goldValue, level, stackable,
      magicLevel, model, modelFp, modelFromItem, wornLike, onHitEffect, onHitChance, onHitDuration, worn, icon, attribs, soundRows, namespace]);
  const customEffectIds = useMemo(() => effects.map((e) => e.id), [effects]);
  const onHitNote = describeOnHitEffect(checkOnHitEffect(onHitEffect, customEffectIds));
  const ownSoundIds = useMemo(() => sounds.filter((s) => s.id).map((s) => s.id), [sounds]);
  const preview = useMemo(() => JSON.stringify(def, null, 2), [def]);
  const hints = useMemo(() => checkBalance('item', def), [def]);

  return (
    <div className="space-y-4 max-w-7xl">
      {/* --------------------------------------------- names + emblem */}
      <div className="flex items-center gap-4">
        <div
          className="sam-panel flex items-center justify-center shrink-0"
          style={{ width: 92, height: 92 }}
          title="The icon of a vanilla item of this category"
          aria-hidden
        >
          <img src={itemIconUrl(CATEGORY_ICON_FILE[category] || 'SteelSword.png')} alt="" className="sam-px" style={{ width: 72, height: 72 }} draggable={false} />
        </div>
        <div className="flex-1 space-y-2">
          <TextInput
            value={nameId}
            onChange={setNameId}
            placeholder="Item name, for example Shadowblade"
            style={{ fontSize: '1.5rem', padding: '0.7rem 1rem' }}
            aria-label="Identified item name"
          />
          <TextInput
            value={nameUnid}
            onChange={setNameUnid}
            placeholder="dark sword"
            aria-label="Unidentified item name"
          />
          <div className="text-xs" style={{ color: 'var(--color-ink-faint)' }}>
            id: <span className="sam-mono">{itemId}</span>
            {' '}(namespace comes from the Mod Builder)
          </div>
        </div>
      </div>

      {/* --------------------------------------------- main panels */}
      <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 items-start">
        <Panel title="Classification">
          <div className="space-y-3">
            <Field label="Category">
              <Select value={category} onChange={setCategory} options={CATEGORIES} />
            </Field>
            <Field label="Equip Slot" hint="NO_EQUIP for items that can't be worn or wielded.">
              <Select
                value={slot}
                onChange={(s) => {
                  // A worn_like names an item from ONE slot; carried into another it would be
                  // refused in game, so it does not survive a change of worn slot.
                  if (WORN_SLOTS[s] !== WORN_SLOTS[slot]) setWornLike('');
                  setSlot(s);
                }}
                options={SLOTS}
              />
            </Field>
            <Field
              label="Engine traits"
              hint="What the game should treat this item AS. Without these a custom item can never be a bow, hold arrows, or be thrown as a gadget, however you configure it."
            >
              <div className="space-y-1">
                {ITEM_TRAITS.map(([key, blurb]) => (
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
            {slot === 'EQUIPPABLE_IN_SLOT_WEAPON' && (
              <Field
                label="Attacks like"
                hint="The game's weapon whose moves this one has: drawing a bow, a rapier's thrust, a whip's crack. A bow or whip trains Ranged."
              >
                <Select
                  value={attackLike}
                  onChange={(v) => { setAttackLike(v); setWeaponSkill(v ? '' : 'sword'); }}
                  options={[{ value: '', label: 'A plain weapon' }, ...[...SHOOTS_LIKE, ...SWINGS_LIKE].map((k) => ({ value: k, label: weaponLabel(k) }))]}
                />
              </Field>
            )}
            {slot === 'EQUIPPABLE_IN_SLOT_WEAPON' && !SHOOTS_LIKE.includes(attackLike) && (
              <Field
                label="Weapon skill"
                hint="Which skill this trains and scales off. Without it the game treats a custom weapon as having no skill at all: using it raises nothing, and the tooltip claims Sword whatever it is. For a throwable, set Category to THROWN instead."
              >
                <Select
                  value={weaponSkill}
                  onChange={setWeaponSkill}
                  options={[
                    ...(attackLike ? [{ value: '', label: `The same as a ${weaponLabel(attackLike).toLowerCase()}` }] : []),
                    ...WEAPON_SKILLS.map((k) => ({ value: k, label: k[0].toUpperCase() + k.slice(1) })),
                  ]}
                />
              </Field>
            )}
            {slot === 'EQUIPPABLE_IN_SLOT_WEAPON' && (
              <div className="col-span-2 space-y-3">
                <Field
                  label="On-hit effect"
                  hint={(
                    <>
                      A status this weapon puts on whatever it hits in melee: pick one of your own effects (they look like{' '}
                      <span className="sam-mono">{namespace}:plague</span>) or a built-in one like{' '}
                      <span className="sam-mono">EFF_POISONED</span>.
                      {onHitNote && (
                        <span className={onHitNote.tone === 'warn' ? 'sam-error block mt-1' : 'block mt-1'}
                          style={onHitNote.tone === 'ok' ? { color: 'var(--color-emerald-text)' } : undefined}>
                          {onHitNote.tone === 'ok' ? '\u2713 ' : '\u26a0 '}{onHitNote.text}
                        </span>
                      )}
                    </>
                  )}
                >
                  <TextInput value={onHitEffect} onChange={setOnHitEffect} placeholder="EFF_SLOW" list="sam-item-onhit-effects" />
                  <datalist id="sam-item-onhit-effects">
                    {customEffectIds.map((id) => <option key={id} value={id} />)}
                    {EFFECTS.map((n) => <option key={n} value={`EFF_${n}`} />)}
                  </datalist>
                </Field>
                {onHitEffect.trim() && (
                  <div className="grid grid-cols-2 gap-3">
                    <Field label="Effect chance (%)" hint="Blank means every hit.">
                      <NumberInput value={onHitChance} min={0} max={100} onChange={setOnHitChance} />
                    </Field>
                    <Field label="Effect duration (ticks)" hint="50 ticks = 1 second. Blank (or 0) uses a custom effect's own duration, or 5 seconds for a built-in one.">
                      <NumberInput value={onHitDuration} min={0} onChange={setOnHitDuration} />
                    </Field>
                  </div>
                )}
              </div>
            )}
          </div>
        </Panel>

        <Panel title="Properties">
          <div className="grid grid-cols-2 gap-3">
            <Field label="Weight">
              <NumberInput value={weight} min={0} onChange={setWeight} />
            </Field>
            <Field label="Gold Value">
              <NumberInput value={goldValue} min={0} onChange={setGoldValue} />
            </Field>
            <Field
              label="Dungeon level"
              hint="Which depth this can start appearing at in chests, shops, floor loot and monster inventories. Set -1 to keep it out of random generation entirely: right for quest items and class starting gear."
            >
              <NumberInput value={level} min={-1} onChange={setLevel} />
            </Field>
            <Field label="Magic Level">
              <NumberInput value={magicLevel} onChange={setMagicLevel} />
            </Field>
          </div>
          <div className="sam-divider" />
          <Field label="Description" hint="Hover tooltip text: one line per row">
            <textarea
              className="sam-input"
              rows={2}
              value={description}
              onChange={(e) => setDescription(e.target.value)}
              placeholder="A shield that answers a blow with one of its own."
            />
          </Field>
          <div className="sam-divider" />
          <Field label="Stackable">
            <GoldButton
              tone={stackable ? 'green' : 'gold'}
              onClick={() => setStackable((s) => !s)}
            >
              {stackable ? 'Stacks in one slot' : 'Does not stack'}
            </GoldButton>
          </Field>
        </Panel>

        <Panel title="Appearance">
          <div className="mb-3 text-xs" style={{ color: 'var(--color-emerald-text)' }}>
            <Gem kind="emerald" /> Ship your OWN <span className="sam-mono">.vox</span> model, borrow a vanilla one, or set a custom
            2D icon: all load in-game (custom models: v1.3.3+).
          </div>
          <div className="space-y-3">
            <Field
              label="Custom 3D Model: your own .vox"
              hint="A mod-relative path to a .vox you bundle, e.g. models/mymod/blade.vox. Loaded at runtime as the item's world + inventory model (wins over the vanilla model below). Must be Barony SLAB .vox format: MagicaVoxel exports are rejected, so export/convert to slab."
            >
              <TextInput value={model} onChange={setModel} placeholder="models/mymod/blade.vox" />
            </Field>
            <Field
              label="First-Person Model (optional)"
              hint="A separate .vox for the held / first-person view. Leave blank to reuse the model above."
            >
              <TextInput value={modelFp} onChange={setModelFp} placeholder="models/mymod/blade_fp.vox" />
            </Field>
            <div className="sam-divider" />
            <Field
              label="…or reuse a vanilla item's model"
              hint='No custom .vox? Borrow an existing item model instead (world + first-person), e.g. SILVER_SHIELD. Leave blank to auto-pick by equip slot (a shield looks like a shield, boots like boots…). A custom model above replaces it, except on gloves and boots: there it still picks the pair drawn on the body unless Worn like is set.'
            >
              <SearchSelect
                options={ITEM_TYPES}
                value={modelFromItem}
                onPick={setModelFromItem}
                placeholder="SILVER_SHIELD"
                allowCustom
              />
              {modelFromItem && (
                <button type="button" className="mt-1 text-xs underline" style={{ color: 'var(--color-ruby)' }} onClick={() => setModelFromItem('')}>clear</button>
              )}
            </Field>
            {WORN_SLOTS[slot] && (
              <Field
                label="Worn like (vanilla item)"
                hint={WORN_SLOTS[slot] === 'helmet' || WORN_SLOTS[slot] === 'mask'
                  ? `The game places a hat or mask by matching its model against its own, so your own .vox is worn exactly as built. One built lying on its side, the way the game's hats are, sits sideways on the head. Pick the vanilla item it should sit like (e.g. ${WORN_SLOTS[slot] === 'mask' ? 'MASK_BANDIT' : 'HAT_BOUNTYHUNTER'}) and it sits there on every body. Every item that uses the same .vox sits the same way. Not needed without a custom model.`
                  : 'The game draws gloves and boots by swapping in whole arm and leg models, so your own .vox only shows on the floor. Pick which vanilla pair is drawn on the body. Blank: the pair your vanilla model above names, or plain gloves / leather boots.'}
              >
                <SearchSelect
                  options={itemsForSlot(WORN_SLOTS[slot], ITEM_TYPES)}
                  value={wornLike}
                  onPick={setWornLike}
                  placeholder={WORN_SLOTS[slot] === 'helmet' ? 'HAT_BOUNTYHUNTER' : (WORN_SLOTS[slot] === 'mask' ? 'MASK_BANDIT' : (WORN_SLOTS[slot] === 'gloves' ? 'GAUNTLETS' : 'IRON_BOOTS'))}
                  allowCustom
                />
                {wornLike && (
                  <button type="button" className="mt-1 text-xs underline" style={{ color: 'var(--color-ruby)' }} onClick={() => setWornLike('')}>clear</button>
                )}
              </Field>
            )}
            <Field label="Inventory Icon (2D)" hint="Path to a PNG in your mod folder (e.g. items/shadowblade.png). Separate from the 3D model: this is the flat hotbar/inventory icon.">
              <TextInput value={icon} onChange={setIcon} placeholder="items/shadowblade.png" />
            </Field>
          </div>
        </Panel>

        <Panel title="Attributes">
          <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>
            Whole numbers the game reads: <span className="sam-mono">ATK</span> and <span className="sam-mono">AC</span>,
            the two <span className="sam-mono">TINKER_SALVAGE_</span> keys, and the spell keys{' '}
            (<span className="sam-mono">spellbook_spell</span>, <span className="sam-mono">tome_spell</span>,{' '}
            <span className="sam-mono">foci_spell</span>, <span className="sam-mono">magicstaff_spell</span>), which take a spell
            such as <span className="sam-mono">{namespace}:frostbolt</span>. The game reads a few other keys on its own items
            (for example <span className="sam-mono">UNSELLABLE</span>), which S.A.M has not tested on a mod item; a key the game
            never reads does nothing. Careful: a stat key like <span className="sam-mono">CHR</span> on armor or a ring is
            printed in the tooltip as a stat line but gives no bonus; "While worn" is for that.
          </div>
          <div className="flex flex-wrap gap-2 mb-3 min-h-8">
            {attribs.length === 0 && (
              <div className="text-sm" style={{ color: 'var(--color-ink-faint)' }}>No attributes yet.</div>
            )}
            {attribs.map((a) => (
              <span
                key={a.key}
                className="sam-well px-2 py-1 text-sm inline-flex items-center gap-2"
                style={{ color: 'var(--color-parchment)' }}
              >
                <span className="sam-mono">{a.key}</span> {a.value}
                <button
                  type="button"
                  className="sam-step sam-remove"
                  style={{ width: 18, height: 18, fontSize: '0.7rem' }}
                  onClick={() => setAttribs((prev) => prev.filter((x) => x.key !== a.key))}
                  aria-label={`remove ${a.key}`}
                >✕</button>
              </span>
            ))}
          </div>
          <div className="flex gap-2 items-end">
            <Field label="Key" className="flex-1">
              <TextInput
                value={attrKey}
                onChange={setAttrKey}
                placeholder="ATK"
                onKeyDown={(e) => e.key === 'Enter' && addAttr()}
              />
            </Field>
            {SPELL_ATTR_KEYS.includes(attrKey.trim()) ? (
              <Field label="Spell" className="w-56">
                <TextInput
                  value={attrText}
                  onChange={setAttrText}
                  placeholder={`${namespace}:frostbolt`}
                  list="sam-attr-spells"
                  onKeyDown={(e) => e.key === 'Enter' && addAttr()}
                />
                <datalist id="sam-attr-spells">
                  {spells.map((sp) => <option key={sp.id} value={sp.id} />)}
                </datalist>
              </Field>
            ) : (
              <Field label="Value" className="w-24">
                <NumberInput
                  value={attrVal}
                  onChange={setAttrVal}
                  onKeyDown={(e) => e.key === 'Enter' && addAttr()}
                />
              </Field>
            )}
            <GoldButton onClick={addAttr}>Add</GoldButton>
          </div>
        </Panel>

        {slot !== 'NO_EQUIP' && <WornPowers value={worn} onChange={setWorn} effectIds={customEffectIds} />}

        <Panel title="Sounds" className="lg:col-span-2">
          <SoundMapEditor
            rows={soundRows}
            onChange={setSoundRows}
            ownSounds={ownSoundIds}
            hint="Whoever holds or wears this item plays your sound instead of the game's: a sword with its own swing (SwingWeapon), boots with their own footsteps (LeatherSteps)."
          />
        </Panel>
      </div>

      {/* --------------------------------------------------- save row */}
      <BalanceHints hints={hints} />
      <ErrorList errors={errors} />
      <div className="flex items-center justify-end gap-3">
        {savedAs && (
          <SavedNote>
            Saved <span className="sam-mono">{savedAs}</span> to this session's mod: see Mod Builder.
          </SavedNote>
        )}
        <GoldButton tone="red" onClick={save} disabled={!nameId.trim()}>
          Save Item
        </GoldButton>
      </div>

      {/* --------------------------------------------------- preview card */}
      <Panel title="Preview">
        <div className="sam-well p-3 flex gap-3 items-start" style={{ maxWidth: 440 }}>
          <div className="sam-panel flex items-center justify-center shrink-0" style={{ width: 56, height: 56, padding: 0 }} aria-hidden><img src={itemIconUrl(CATEGORY_ICON_FILE[category] || 'SteelSword.png')} alt="" className="sam-px" style={{ width: 36, height: 36 }} draggable={false} /></div>
          <div className="flex-1 min-w-0">
            <div style={{ color: 'var(--color-gold-bright)', fontSize: '1.05rem' }}>{def.name_identified || 'Unnamed item'}</div>
            {def.name_unidentified && <div className="text-xs" style={{ color: 'var(--color-ink-faint)' }}>unidentified: “{def.name_unidentified}”</div>}
            <div className="text-xs mt-1" style={{ color: 'var(--color-parchment)' }}>
              {def.category}{def.slot && def.slot !== 'NO_EQUIP' ? ` · ${def.slot.replace('EQUIPPABLE_IN_SLOT_', '').toLowerCase()}` : ''}
              {def.stackable ? ' · stackable' : ''}{def.magic_level ? ` · magic ${def.magic_level}` : ''}
            </div>
            <div className="text-xs mt-1 sam-mono" style={{ color: 'var(--color-ink-dim)' }}>wgt {def.weight} · {def.gold_value}g · lvl {def.level}</div>
            <div className="text-xs mt-1" style={{ color: 'var(--color-emerald-text)' }}>
              model: {def.model_from_item || (def.slot && def.slot !== 'NO_EQUIP' ? `auto (${def.slot.replace('EQUIPPABLE_IN_SLOT_', '').toLowerCase()} placeholder)` : 'category placeholder')}
            </div>
            {def.attributes && (
              <div className="flex flex-wrap gap-1 mt-2">
                {Object.entries(def.attributes).map(([k, v]) => (
                  <span key={k} className="sam-well px-2 py-0.5 text-xs" style={{ color: 'var(--color-parchment)' }}><span className="sam-mono">{k}</span> {v > 0 ? `+${v}` : v}</span>
                ))}
              </div>
            )}
          </div>
        </div>
      </Panel>

      {/* -------------------------------------------------- live JSON */}
      <Panel title="Live JSON Preview" bodyClassName="p-0">
        <pre className="sam-mono m-0 p-4 overflow-x-auto text-xs" style={{ color: 'var(--color-ink-dim)' }}>
          {preview}
        </pre>
      </Panel>
    </div>
  );
}
