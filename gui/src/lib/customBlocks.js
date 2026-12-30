/*
 * Custom blocks -- solidius's "lego pack edition".
 *
 * A custom block is a named brick you define once and reuse: a label, some params, and a
 * Lua template with {placeholders}. They live in localStorage and export/import as a JSON
 * "pack" so you can hand a friend a set of bricks and let them build without writing code.
 *
 * THE IMPORTANT PART -- a pack must not smuggle the bugs back in. The whole reason the
 * builder is safe is that it only emits real functions; a custom template is free-text
 * Lua, so it could easily call sam_bogus() and silently do nothing forever. So every
 * template is linted against the real API manifest before it can be saved or imported,
 * with the same linter the Advanced editor uses.
 *
 * Templates are substituted, never evaluated. Nothing here runs the pack's code in the
 * browser -- it only ever becomes text in the generated script.
 */
import { lintScript } from '@/lib/lintScript.js';

const KEY = 'sam.customBlocks.v1';
export const PARAM_TYPES = ['text', 'number', 'select'];

/** Fill {name} placeholders from params. Unknown placeholders are left visible on purpose
 *  so a broken template looks broken instead of silently emitting nothing. */
export function renderTemplate(tpl, params) {
  return String(tpl || '').replace(/\{(\w+)\}/g, (m, k) =>
    (params && params[k] !== undefined && params[k] !== '') ? String(params[k]) : m);
}

/**
 * The placeholders a template still has nothing to put in.
 *
 * A LEFT-OVER PLACEHOLDER IS NOT INERT. `{on}` is a Lua TABLE CONSTRUCTOR, so
 * `sam_set_camera_collision(player, {on})` parses, loads and runs -- and a table is truthy,
 * so `samBoolReq` (sam_lua_runtime.cpp:928, which falls through to lua_toboolean) reads it
 * as TRUE. An empty box therefore turns a toggle ON, which is the opposite of what an empty
 * box looks like it means, and nothing anywhere says a word about it. For a number it is
 * merely loud: luaL_checknumber raises at runtime.
 *
 * validateBlock can't catch this -- it lints the template with the DEFAULTS filled in, and
 * the case that bites is a param whose default is blank (CustomBlockEditor ships new params
 * with default: '') that is still blank when the block is used. So it has to be caught here,
 * where the line is actually generated.
 */
export function unresolvedParams(tpl, params) {
  return [...new Set([...String(tpl || '').matchAll(/\{(\w+)\}/g)].map((m) => m[1]))]
    .filter((k) => !params || params[k] === undefined || params[k] === '');
}

/** Lua chokes on a `]]` or a newline inside a comment, and a block label is free text. */
const safeComment = (s) => String(s ?? '').replace(/\s+/g, ' ').replace(/\]\]/g, '] ]').trim();

const missingList = (names) => names.map((n) => `"${n}"`).join(', ');

/**
 * Validate a block definition. Returns { ok, errors[] }.
 * Lints the template with placeholders filled by their defaults, so we check the shape of
 * the real emitted line rather than the raw template (where {x} would trip the parser).
 */
export function validateBlock(b) {
  // A pack is user-supplied JSON: a null or a number in its block list is reported, not a crash.
  if (!b || typeof b !== 'object') return { ok: false, errors: ['This entry is not a block.'] };
  const errors = [];
  if (!b?.label?.trim()) errors.push('Give the block a name.');
  if (!b?.lua?.trim()) errors.push('The Lua template is empty.');
  if (!['condition', 'action'].includes(b?.kind)) errors.push('Pick whether it is a condition or an action.');

  const names = (b?.params || []).map((p) => (p?.name || '').trim());
  if (names.some((n) => !n)) errors.push('Every parameter needs a name.');
  if (new Set(names).size !== names.length) errors.push('Two parameters share a name.');
  for (const n of names) {
    if (n && !/^[a-z][a-z0-9_]*$/i.test(n)) errors.push(`"${n}" is not a valid parameter name (letters, digits, _).`);
  }

  // Placeholders must resolve to a declared param, or the emitted Lua carries a literal {x}.
  const used = [...String(b.lua || '').matchAll(/\{(\w+)\}/g)].map((m) => m[1]);
  for (const u of new Set(used)) {
    if (!names.includes(u)) errors.push(`Template uses {${u}} but there is no parameter called "${u}".`);
  }

  // The real check: does the emitted line only call functions that exist?
  // A BLANK default stands in as "0" here rather than being left as {x}: a left-over
  // placeholder is a table constructor, so the probe would lint a line the block can never
  // actually emit, and would read as valid whatever the argument was supposed to be.
  const filled = renderTemplate(b.lua, Object.fromEntries(
    (b.params || []).map((p) => [p.name, (p.default === undefined || p.default === '') ? '0' : p.default])));
  const probe = b.kind === 'condition' ? `if ${filled} then end` : filled;
  for (const d of lintScript(probe)) {
    if (d.severity === 'warn') errors.push(d.message);
  }
  if (b.kind === 'condition' && /\bsam_set_|\bsam_grant_|\bsam_deal_/.test(filled)) {
    errors.push('A condition should only TEST something: this one changes game state. Make it an action.');
  }
  return { ok: errors.length === 0, errors };
}

/**
 * Turn a stored definition into the shape the builder's catalog expects.
 *
 * A block with an empty box REFUSES to generate rather than emitting the placeholder. The
 * refusal is a comment for an action and `false` for a condition -- a condition has to stay
 * an expression, because the codegen drops it into `if <expr> then`, and `false` is the
 * reading that does nothing instead of the reading that silently does everything. Both name
 * the block and the box, in the generated script, next to the </> peek the author is
 * already looking at, and `warn` puts the same sentence under the row in red.
 */
export function toCatalogEntry(b) {
  const label = String(b.label ?? 'this block');
  const refuse = (names) => (b.kind === 'condition'
    ? `false --[[ S.A.M: ${safeComment(label)} has nothing in ${missingList(names)} ]]`
    : `-- S.A.M: nothing generated -- ${safeComment(label)} has nothing in ${missingList(names)}.`);
  return {
    id: `custom:${b.id}`,
    label: `${b.label} (custom)`,
    negatable: b.kind === 'condition',
    custom: true,
    params: (b.params || []).map((p) => ({
      // Trimmed like validateBlock trims it: " x" passed validation but then never filled {x}.
      name: String(p.name ?? '').trim(),
      type: p.type || 'text',
      default: p.default ?? '',
      label: p.label || p.name,
      values: p.type === 'select'
        ? String(p.values || '').split(',').map((s) => s.trim()).filter(Boolean)
        : undefined,
    })),
    lua: (vals) => {
      const missing = unresolvedParams(b.lua, vals);
      return missing.length ? refuse(missing) : renderTemplate(b.lua, vals);
    },
    warn: (vals) => {
      const missing = unresolvedParams(b.lua, vals);
      if (!missing.length) return '';
      return `Fill in ${missingList(missing)}: ${missing.length === 1 ? 'an empty box' : 'empty boxes'} `
        + `cannot be written as Lua, so this block generates nothing. `
        + `(A blank there used to become {${missing[0]}}, which Lua reads as an empty table: `
        + `a true value, so a yes/no argument would have turned itself ON.)`;
    },
    note: b.note || 'Custom block.',
  };
}

export function loadBlocks() {
  try {
    const raw = JSON.parse(localStorage.getItem(KEY) || '[]');
    return Array.isArray(raw) ? raw : [];
  } catch { return []; }
}
export function saveBlocks(list) {
  try { localStorage.setItem(KEY, JSON.stringify(list)); return true; } catch { return false; }
}

/** Export as a shareable pack. */
export function exportPack(list, name = 'My Lego Pack') {
  return JSON.stringify({ sam_block_pack: 1, name, blocks: list }, null, 2);
}

/**
 * Import a pack. Every block is validated -- an invalid one is REPORTED, not silently
 * dropped and not silently accepted, because a pack you can't see the code of is exactly
 * where a broken brick would hide.
 */
export function importPack(text) {
  let data;
  try { data = JSON.parse(text); } catch { return { ok: false, errors: ['That is not valid JSON.'], blocks: [] }; }
  if (!data || data.sam_block_pack !== 1 || !Array.isArray(data.blocks)) {
    return { ok: false, errors: ['Not a S.A.M block pack (expected { "sam_block_pack": 1, "blocks": [...] }).'], blocks: [] };
  }
  const good = [], errors = [];
  for (const b of data.blocks) {
    const v = validateBlock(b);
    if (v.ok) good.push({ ...b, id: b.id || Math.random().toString(36).slice(2, 9) });
    else errors.push(`"${b?.label || 'unnamed'}": ${v.errors.join(' ')}`);
  }
  return { ok: good.length > 0, errors, blocks: good, name: data.name };
}
