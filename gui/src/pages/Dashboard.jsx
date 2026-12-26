/*
 * Dashboard — the Great Hall of the S.A.M Framework.
 * Welcomes the modder, shows live session status from the mod being built,
 * and offers quick travel to the editors. Every count shown here is derived
 * from the schemas at runtime (see data/schemas.js) — never hardcoded.
 */
import { useNavigate } from 'react-router-dom';
import { ITEM_TYPES, SKILLS, CATEGORIES, SLOTS } from '@/data/schemas.js';
import { useMod } from '@/state/ModContext.jsx';
import { Panel, GoldButton } from '@/components/ui.jsx';
import { NAV_ICONS } from '@/data/navIcons.js';

/** The framework's own version (mods declare their own framework_min_version). */
const SAM_FRAMEWORK_VERSION = '3.18.0';

/** Where players get S.A.M itself (the framework is a dependency, not a mod). */
const WORKSHOP_URL = 'https://steamcommunity.com/sharedfiles/filedetails/?id=3763844472';
const INSTALLER_URL = 'https://github.com/spider12223/SAM-Framework/releases/latest';

const TRAVELS = [
  { to: '/class-editor', label: 'Class Editor', desc: 'Forge a playable class — attributes, skills, starting gear.' },
  { to: '/item-editor', label: 'Item Editor', desc: 'Define a custom item — category, slot, stats and effects.' },
  { to: '/monster-editor', label: 'Monster Editor', desc: 'Craft a monster variant — stats, gear, followers, world spawns.' },
  { to: '/mod-builder', label: 'Mod Builder', desc: 'Set the manifest, import/export zips, test in Barony, see changes.' },
  { to: '/validator', label: 'Validator', desc: 'Check any class, item, monster or mod against the draft-07 schemas.' },
];

/* What landed in this release. Kept short and in plain language: this panel is the first
 * thing a returning modder sees, and the point is 'here is what you can do now that you
 * could not before', not a changelog. */
const WHATS_NEW = [
  ["Your own things inside the game's windows (3.18.0)",
   "Put a picture button in the inventory, the shop or any other window, ask a player to choose an item, or take one they drop on your button. sam_customize_item now draws an item's whole box: rows with icons, a border, a label and its own menu entries. The RuneForge example does all of it."],
  ["Shots that do more than fly (3.18.0)",
   "sam_spawn_projectile can make shots that bounce, go through enemies, chase them, come back or circle you, and sam_set_projectile changes one in the air. sam_set_glow makes anything shine and leave sparks."],
  ["Two whole mods to start from (3.18.0)",
   "CardChooser deals three cards at every level up, with a mouse or a controller. EndlessMode lets you go on below the last floor. Both work online."],
  ["Steadier online games (3.18.0)",
   "On a bad connection, windows, colours, followers and a mod's own messages could get lost. Lost messages are now asked for again. Everybody in a party should run the same version."],
  ["Towns, exits and safe places (3.17.0)",
   "Send the party to any map by name, put a labelled way there on any tile, and bring them back to the same rooms. player.on_before_exit can refuse any way off a floor or lead it somewhere else. A run saved in town continues in town. The TownHub example is all of it."],
  ["Press Use on anything (3.17.0)",
   "sam_set_usable puts a prompt on a townsperson, a bench or an altar, and Use on it fires player.on_use_entity. And a map can call your script: put @sam=mymod:name in a Text Source."],
  ["Items that remember (3.17.0)",
   "sam_set_item_data writes on one item, and it stays with that item through trades, drops, floors and saves. sam_customize_item gives one item its own name, tooltip lines and weight."],
  ["Classes that play by their own rules (3.17.0)",
   "Attack speed, weightless armour, a bigger body, a second blade in the other hand, a class that starts as one race, and a monster with its own arms and legs. sam_deal_damage can give a player the kill and its XP."],
  ["Scripts and saves that hold up (3.17.0)",
   "One script error now skips one call instead of stopping the whole script, and the log suggests the right name for a misspelt function. A save made from now on keeps what a missing mod added. Importing a mod here keeps every file."],
];

/** sam-well stat box: big gold number over a small-caps label. */
function StatTile({ value, label }) {
  return (
    <div className="sam-well px-4 py-3 text-center">
      <div style={{ color: 'var(--color-gold-bright)', fontSize: '2rem', lineHeight: 1.1 }}>
        {value}
      </div>
      <div className="sam-label mt-1">{label}</div>
    </div>
  );
}

export default function Dashboard() {
  const navigate = useNavigate();
  const { meta, classes, items, monsters } = useMod();

  const hasMod = Boolean(meta.name.trim() || meta.namespace.trim());

  return (
    <div className="space-y-4 max-w-7xl">
      {/* ------------------------------------------------- get S.A.M banner */}
      <Panel title="Get S.A.M Framework">
        <p className="m-0" style={{ color: 'var(--color-parchment)' }}>
          <strong style={{ color: 'var(--color-gold)' }}>S.A.M is the engine your mods run on.</strong>{' '}
          Players install it once — then every mod built with S.A.M just works. It's a dependency, not a
          playable mod on its own.
        </p>
        <div className="mt-3 flex flex-wrap gap-3">
          <a className="sam-btn" href={INSTALLER_URL} target="_blank" rel="noreferrer">Download Installer</a>
          <a className="sam-btn" href={WORKSHOP_URL} target="_blank" rel="noreferrer">Steam Workshop</a>
        </div>
        <div className="sam-divider" />
        <div>
          <h3 className="sam-label m-0">Building a mod? Tell your players where to get S.A.M</h3>
          <p className="mt-1 mb-0 text-sm" style={{ color: 'var(--color-parchment)' }}>
            Point them to the{' '}
            <a href={INSTALLER_URL} target="_blank" rel="noreferrer" style={{ color: 'var(--color-gold)' }}>installer from GitHub Releases</a>{' '}
            (it finds Barony and sets S.A.M up), then have them enable your mod in Barony's{' '}
            <span className="sam-label">Mods</span> menu. It's on the{' '}
            <a href={WORKSHOP_URL} target="_blank" rel="noreferrer" style={{ color: 'var(--color-gold)' }}>Steam Workshop</a>{' '}
            too, but Steam can't replace the game's program by itself, so they still run the installer.
          </p>
        </div>
      </Panel>

      {/* --------------------------------------------------- what is new */}
      <Panel title={`New in ${SAM_FRAMEWORK_VERSION}`}>
        <p className="m-0" style={{ color: 'var(--color-parchment)' }}>
          <strong style={{ color: 'var(--color-gold)' }}>
            A race can have its own noise, and a script can stop a player dead.
          </strong>{' '}
          One new race field and one new script function.
        </p>
        <ul className="mt-1 mb-0" style={{ listStyle: 'none', padding: 0 }}>
          {WHATS_NEW.map(([title, blurb]) => (
            <li key={title}>
              <div className="sam-divider" />
              <h3 className="sam-label m-0">{title}</h3>
              <p className="mt-1 mb-0 text-sm" style={{ color: 'var(--color-parchment)' }}>{blurb}</p>
            </li>
          ))}
        </ul>
        <div className="sam-divider" />
        <div className="text-sm" style={{ color: 'var(--color-ink-dim)' }}>
          Two complete example mods ship with the framework: one uses every capability once, the
          other is a full custom boss fight. They are the fastest way to learn.{' '}
          <a href="https://github.com/spider12223/SAM-Framework/tree/main/examples" target="_blank"
             rel="noreferrer" style={{ color: 'var(--color-gold)' }}>Browse the examples</a>
          {' '}or read the{' '}
          <a href="https://github.com/spider12223/SAM-Framework/blob/main/docs/scripting-reference.md"
             target="_blank" rel="noreferrer" style={{ color: 'var(--color-gold)' }}>scripting reference</a>.
        </div>
        <div style={{ marginTop: 10 }}>
          Looking for a specific call? The{' '}
          <a href="https://github.com/spider12223/SAM-Framework/blob/main/docs/function-reference.md"
             target="_blank" rel="noreferrer" style={{ color: 'var(--color-gold)' }}>
            complete function reference
          </a>{' '}
          lists every function and event with their arguments and return values. Writing
          your mod in TypeScript?{' '}
          <a href="https://github.com/spider12223/SAM-Framework/releases/latest/download/sam.d.ts"
             target="_blank" rel="noreferrer" style={{ color: 'var(--color-gold)' }}>sam.d.ts</a>{' '}
          gives your editor autocomplete and type checking for the whole API.
        </div>
      </Panel>

      {/* ------------------------------------------------------- welcome */}
      <Panel title="Welcome, Modder">
        <p className="m-0" style={{ color: 'var(--color-parchment)' }}>
          <strong style={{ color: 'var(--color-gold)' }}>S.A.M</strong> — Support All Mods —
          lets you build Barony classes and items as plain JSON, with no C++ and no compiler
          in sight.
        </p>
        <p className="mt-2 mb-0" style={{ color: 'var(--color-parchment)' }}>
          The workflow: craft your classes and items in the editors, gather them in the
          {' '}<span className="sam-label">Mod Builder</span> to set the manifest and bundle a
          zip, then drop that zip into <span className="sam-mono">Barony/mods/</span> to play.
        </p>
      </Panel>

      {/* --------------------------------------------------- forge status */}
      <Panel title="Forge Status">
        <div className="grid grid-cols-2 sm:grid-cols-4 gap-3">
          <StatTile value={classes.length} label="Saved Classes" />
          <StatTile value={items.length} label="Saved Items" />
          <StatTile value={monsters.length} label="Saved Monsters" />
          <div className="sam-well px-4 py-3 text-center flex flex-col justify-center">
            {hasMod ? (
              <>
                <div className="truncate" style={{ color: 'var(--color-parchment)', fontSize: '1.15rem' }}>
                  {meta.name.trim() || 'Untitled Mod'}
                </div>
                <div className="sam-mono mt-1 truncate" style={{ color: 'var(--color-ink-faint)' }}>
                  {meta.namespace.trim() || 'no namespace'}
                </div>
              </>
            ) : (
              <div className="text-sm" style={{ color: 'var(--color-ink-faint)' }}>
                no mod configured yet
              </div>
            )}
            <div className="sam-label mt-1">Current Mod</div>
          </div>
        </div>
        {!hasMod && (
          <div className="mt-3 text-sm" style={{ color: 'var(--color-ink-faint)' }}>
            Name your mod and set a namespace in the <span className="sam-label">Mod Builder</span> to
            stamp every class and item with a shared id.
          </div>
        )}
      </Panel>

      {/* ---------------------------------------------------- quick travel */}
      <Panel title="Quick Travel">
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
          {TRAVELS.map((t) => (
            <div key={t.to} className="space-y-2">
              <GoldButton className="w-full justify-center" onClick={() => navigate(t.to)}>
                <img className="sam-btn-icon" src={NAV_ICONS[t.to]} alt="" draggable={false} /> {t.label}
              </GoldButton>
              <div className="text-sm text-center" style={{ color: 'var(--color-ink-faint)' }}>{t.desc}</div>
            </div>
          ))}
        </div>
      </Panel>

      {/* ------------------------------------------------------- framework */}
      <Panel title="Framework">
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
          <div className="sam-well px-4 py-3">
            <div className="sam-label">Version</div>
            <div className="sam-mono mt-1" style={{ color: 'var(--color-parchment)' }}>
              S.A.M {SAM_FRAMEWORK_VERSION} · JSON Schema draft-07
            </div>
          </div>
          <div className="sam-well px-4 py-3">
            <div className="sam-label">Enums (read from schemas/ at runtime)</div>
            <div className="sam-mono mt-1" style={{ color: 'var(--color-parchment)' }}>
              {ITEM_TYPES.length} item types · {SKILLS.length} skills ·{' '}
              {CATEGORIES.length} categories · {SLOTS.length} slots
            </div>
          </div>
        </div>
        <div className="mt-3 text-sm" style={{ color: 'var(--color-ink-faint)' }}>
          Every list the GUI offers is derived from <span className="sam-mono">SAM-Framework/schemas/</span>{' '}
          — update a schema on the C++ side and the editors follow automatically.
        </div>
        <div className="mt-3 flex flex-wrap gap-3">
          <a
            className="sam-btn"
            href={`${import.meta.env.BASE_URL}docs/schema-reference.html`}
            target="_blank"
            rel="noreferrer"
          >
            Schema Reference
          </a>
          <a
            className="sam-btn"
            href="https://github.com/spider12223/SAM-Framework"
            target="_blank"
            rel="noreferrer"
          >
            GitHub
          </a>
        </div>
      </Panel>
    </div>
  );
}
