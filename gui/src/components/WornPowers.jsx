/* An item's "while_worn": what it gives whoever wears or holds it. `value` is that JSON object. */
import { useState } from 'react';
import { EFFECTS } from '@/data/samApi.js';
import { Panel, Field, TextInput, NumberInput, Select, GoldButton } from '@/components/ui.jsx';

export const WORN_STATS = ['STR', 'DEX', 'CON', 'INT', 'PER', 'CHR', 'AC', 'ATTACK', 'MAXHP', 'MAXMP', 'SPEED', 'VISION', 'SNEAK_VISION'];
const LISTS = { effects: 'Effect', immune: 'Immune to' };

export function wornOrNothing(value) {
  const out = {};
  if (Object.keys(value?.stats ?? {}).length) out.stats = value.stats;
  for (const list of Object.keys(LISTS)) if (value?.[list]?.length) out[list] = value[list];
  return Object.keys(out).length ? out : undefined;
}

export function WornPowers({ value, onChange, effectIds }) {
  const [what, setWhat] = useState('STR');
  const [amount, setAmount] = useState(1);
  const [effect, setEffect] = useState('');
  const isList = what in LISTS;

  const add = () => {
    if (isList) {
      const name = effect.trim();
      if (!name) return;
      onChange({ ...value, [what]: [...new Set([...(value[what] ?? []), name])] });
      setEffect('');
    } else if (amount !== '') {
      onChange({ ...value, stats: { ...value.stats, [what]: amount } });
    }
  };
  const chips = [
    ...Object.entries(value.stats ?? {}).map(([stat, n]) => ({
      key: stat, text: stat === 'SPEED' ? `${stat} x${n}` : `${stat} ${n > 0 ? '+' : ''}${n}`,
      drop: () => onChange({ ...value, stats: Object.fromEntries(Object.entries(value.stats).filter(([k]) => k !== stat)) }),
    })),
    ...Object.keys(LISTS).flatMap((list) => (value[list] ?? []).map((name) => ({
      key: `${list} ${name}`, text: `${LISTS[list]} ${name}`,
      drop: () => onChange({ ...value, [list]: value[list].filter((n) => n !== name) }),
    }))),
  ];

  return (
    <Panel title="While worn">
      <div className="text-xs mb-2" style={{ color: 'var(--color-ink-faint)' }}>
        What the item gives whoever wears or holds it, player or monster, for as long as it is on. No script needed, and the
        item's box in the game lists it. SPEED multiplies: 1.1 is 10% faster. Everything else is added.
      </div>
      <div className="flex flex-wrap gap-2 mb-3 min-h-8">
        {chips.length === 0 && <div className="text-sm" style={{ color: 'var(--color-ink-faint)' }}>Nothing yet.</div>}
        {chips.map((c) => (
          <span key={c.key} className="sam-well px-2 py-1 text-sm inline-flex items-center gap-2" style={{ color: 'var(--color-parchment)' }}>
            <span className="sam-mono">{c.text}</span>
            <button type="button" className="sam-step sam-remove" style={{ width: 18, height: 18, fontSize: '0.7rem' }}
              onClick={c.drop} aria-label={`remove ${c.text}`}>✕</button>
          </span>
        ))}
      </div>
      <div className="flex gap-2 items-end">
        <Field label="Gives" className="flex-1">
          <Select value={what} onChange={(v) => { setWhat(v); if (v === 'SPEED') setAmount(1.1); }}
            options={[...WORN_STATS, ...Object.entries(LISTS).map(([v, label]) => ({ value: v, label }))]} />
        </Field>
        {isList ? (
          <Field label="Which" className="w-56">
            <TextInput value={effect} onChange={setEffect} placeholder="LEVITATING" list="sam-item-worn-effects"
              onKeyDown={(e) => e.key === 'Enter' && add()} />
            <datalist id="sam-item-worn-effects">
              {effectIds.map((id) => <option key={id} value={id} />)}
              {EFFECTS.map((n) => <option key={n} value={n} />)}
            </datalist>
          </Field>
        ) : (
          <Field label="Amount" className="w-24">
            <NumberInput value={amount} onChange={setAmount} step={what === 'SPEED' ? 0.05 : 1}
              onKeyDown={(e) => e.key === 'Enter' && add()} />
          </Field>
        )}
        <GoldButton onClick={add}>Add</GoldButton>
      </div>
    </Panel>
  );
}
