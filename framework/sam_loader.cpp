/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_loader.cpp
	Desc: implementation of the S.A.M core loader. Drives the workshop scan, then
	      the class / item / monster loaders and the data patcher, and prints a
	      per-mod + final summary.

-------------------------------------------------------------------------------*/

#include "sam_loader.hpp"
#include "sam_workshop.hpp"
#include "sam_classes.hpp"
#include "sam_items.hpp"
#include "sam_effects.hpp"
#include "sam_races.hpp"
#include "sam_sounds.hpp"
#include "sam_music.hpp"   // mod music: tracks, vanilla replacements, floor rules
#include "sam_problems.hpp"
#include "sam_recipes.hpp"
#include "sam_workbench.hpp"
#include "sam_rooms.hpp"
#include "sam_tiles.hpp"
#include "sam_combat.hpp"
#include "sam_view.hpp"
#include "sam_world_images.hpp"
#include "sam_camera.hpp"
#include "sam_rules.hpp"     // prefab rooms injected into vanilla levelsets
#ifndef EDITOR
#include "sam_hud.hpp"   // script HUD, cleared on unload
#include "sam_images.hpp" // mod-supplied pictures (overlay + HUD art)
#include "sam_ui_theme.hpp" // sam_set_ui_image, sam_set_ui_color
#include "sam_ui.hpp"     // interactive mod panels, closed on (un)load
#include "sam_settings.hpp" // mod actions and mod settings, cleared on (un)load
#include "sam_lobby.hpp"    // mod slot actions and lobby cards, cleared on (un)load
#include "sam_mp_input.hpp" // claimed uses (sam_claim_use), cleared on (un)load
#endif   // the framework's built-in Hunter's Workbench
#include "sam_monster_patches.hpp" // v0.7.0 F5 monster stat overrides -- both builds
#ifndef EDITOR
#include "sam_sync.hpp"    // multiplayer sync -- game build only (not in EDITOR_SOURCES)
#include "sam_patcher.hpp" // layered data patches -- game build only (needs PhysFS + outputdir)
#include "sam_monsters.hpp"// custom monster overlay -- game build only (needs PhysFS + outputdir)
#include "sam_spells.hpp"
#include "sam_models.hpp"  // custom .vox registry -- dropped on unload (stale-index fix)
#include "sam_bodies.hpp"  // custom creature body tags -- game build only (GAME_SOURCES)
#include "sam_backup.hpp"  // daily save backup -- game build only (needs outputdir + fs)
#include "sam_lua_runtime.hpp" // Lua behavior scripting -- game build only
#include "sam_js_runtime.hpp"  // JavaScript + TypeScript scripting -- game build only
#include "files.hpp"           // outputdir -- TS cache / compiler location
#endif
#include "sam_logger.hpp"

#include <string>
#include <fstream>
#include <set>
#ifndef EDITOR
#include <filesystem>
#include <system_error>
#endif

// How many scripts failed in the most recent load(): a parse error, or an error while running
// the top level, either of which leaves the mod with no handlers. Mods::loadMods() is void and
// the runtimes only log, so nothing above this file could tell a mod that did not load from one
// that loaded and is quiet. An unattended test run (sam_test.cpp) reads it to answer with exit
// code 3, "the mods could not be loaded", instead of waiting for the watchdog and calling the run
// HUNG with advice about --floor 1. A plain function declared beside its one caller, so the
// loader's header stays as it is.
static int s_scriptLoadFailures = 0;
int samScriptLoadFailures() { return s_scriptLoadFailures; }

void SAMLoader::load(const std::vector<std::pair<std::string, std::string>>& mountedPaths,
	const std::string& baronyVersion)
{
	SAMLogger::beginModLoad(); // opens the MOD LOAD section + starts the load-time clock
	s_scriptLoadFailures = 0;
#ifndef EDITOR
	SAMProblems::onFloorChange(); // a mended script starts with a clean count
#endif
	SAM_INFO("CORE", "S.A.M initializing..." + (baronyVersion.empty() ? std::string() : (" (Barony " + baronyVersion + ")")));
	SAM_INFO("CORE", "Scanning " + std::to_string(mountedPaths.size()) + " mounted mod path(s) for mod.json...");

	const std::vector<SAMModManifest> mods = SAMWorkshop::scan(mountedPaths, baronyVersion);

	// Fully rebuild the class + item registries every load (loadMods fires on
	// every Play, so appending would double-register).
	SAMClasses::clear();
	SAMItems::clear();
#ifndef EDITOR   // these subsystems are GAME_SOURCES only; the editor links neither
	SAMEffects::clear(); // drop custom status effects -> vanilla
	SAMRaces::clear(); // drop custom playable races -> vanilla
	// SAMBodies caches RESOLVED engine model indices per entity uid. The model range is freed
	// and rebuilt later in this same load, so anything cached from the previous one points at
	// a slot that may now hold a different model. It was cleared only on unload, which never
	// runs on a mods-on -> mods-on reload.
	SAMBodies::clear();
	SAMSounds::clear(); // drop staged custom sounds (engine table reset on next append)
	SAMMusic::clear();  // release mod music streams; the game picks its own tracks again
	SAMRecipes::clear(); // drop tinkering recipes -> vanilla craftable grid
	SAMWorkbench::clear(); // and the built-in bench, so it re-installs this cycle
	SAMRooms::clear(); // drop injected rooms -> vanilla room pools
	SAMCombat::clear(); // drop species damage-resistance overrides -> vanilla damagetables
	SAMCamera::clear(); // hand every camera back to the engine
	SAMView::clear(); // and the flat view, big pixels, pointer and hidden HUD parts
	SAMWorldImages::clear();
	SAMRules::clear();  // drop stat modifiers, effect immunities and the XP curve
	SAMSettings::clear(); // drop mod actions and mod settings; the player's keys stay in config.json and the values stay in each mod's file
	SAMLobby::clear();    // give every lobby slot back and forget the slot actions; the mods re-register theirs
	SAMMpInput::clearClaims(); // the mods claim their uses again at top level
	SAMHud::clearAll(); // a mod's HUD must never outlive the mod that drew it
	SAMImages::clear(); // drop the image registry + every live overlay
	SAMUiTheme::clear(); // the game's own interface pictures come back
	SAMUi::closeAll();  // a panel must never outlive the mod that opened it
#endif
	SAMMonsterPatch::clear(); // v0.7.0 F5: drop any prior monster stat overrides
#ifndef EDITOR
	SAMSpells::clear(); // custom-spell registry -- rebuild fresh each load
	SAMSync::clear(); // drop any stale fingerprint state from a previous lobby

	// Fresh sandboxed Lua VM for this load cycle -- drops any behavior scripts
	// registered on a previous Play, mirroring the class/item registry rebuild.
	SAMLua::shutdown();
	SAMLua::init();

	// Fresh sandboxed JavaScript/TypeScript runtime for this load cycle too.
	SAMJs::shutdown();
	SAMJs::init();

	// TypeScript transpile cache + the vendored compiler live next to the game
	// output dir (where sam_log.txt / sam_patch_overlay already are), NEVER in the
	// read-only mod folders. Cache = <outputdir>/sam_ts_cache, compiler =
	// <outputdir>/typescript.js (shipped alongside barony.exe).
	auto samJoinOut = [](const std::string& sub) -> std::string {
		std::string d = outputdir;
		if ( d.empty() ) { return sub; }
		const char b = d.back();
		return (b == '/' || b == '\\') ? (d + sub) : (d + "/" + sub);
	};
	const std::string tsCacheDir = samJoinOut("sam_ts_cache");
	const std::string tsCompilerPath = samJoinOut("typescript.js");
	std::error_code samTsEc;
	std::filesystem::create_directories(tsCacheDir, samTsEc);

	// Apply layered data patches now -- after scanning manifests, before we
	// register classes/items, and (crucially) before Barony's initGameDatafiles
	// re-reads the data files. The patcher writes merged copies to a private
	// prepend-mounted overlay, so that re-read transparently picks them up.
	SAMPatcher::applyAll(mods);

	// Write custom-monster variant files + a merged monstercurve.json into a
	// private prepend-mounted overlay. Barony reads these lazily at map
	// generation (long after this hook), so the mount alone suffices.
	SAMMonsters::applyAll(mods);
	SAMRooms::applyAll(mods);   // prefab rooms added to existing levelsets (sorted for MP determinism)
	SAMTiles::applyAll(mods);   // walls, floors and skies of the mods' own; they join the table with the next tile textures
#endif

	// S.A.M: re-install the framework's own built-in content BEFORE the per-mod loop, so a
	// mod may name the Hunter's Workbench as a recipe's kit or drop it into a class loadout
	// and have it already exist. Unconditional: the clear() above wiped the registration
	// that initGameDatafiles made at startup, and the bench must come back whether or not
	// this load cycle has any mods in it.
#ifndef EDITOR   // these subsystems are GAME_SOURCES only; the editor links neither
	SAMWorkbench::install();
#endif

	int totalClasses = 0;
	int totalItems = 0;
	int totalMonsters = 0;
	int totalPlugins = 0;
	// Log the order content ids are handed out in. This is now derived only from WHICH mods
	// are loaded (dependencies first, then namespace order), never from how the player
	// arranged their list -- so the same set produces the same ids on every machine and after
	// any reshuffle. Printing it makes that checkable instead of a claim.
	{
		std::string order;
		for ( const auto& m : mods ) { if ( !order.empty() ) { order += " -> "; } order += m.ns; }
		if ( !order.empty() ) { SAM_INFO("WORKSHOP", "Content id order: " + order); }
	}

	for ( const auto& m : mods )
	{
		totalClasses += static_cast<int>(m.classes.size());
		totalItems += static_cast<int>(m.items.size());
		totalMonsters += static_cast<int>(m.monsters.size());
		totalPlugins += static_cast<int>(m.plugins.size());

		SAM_INFO("WORKSHOP", "Found mod: " + m.name + " [" + m.ns + "] v" + m.version
			+ " (" + std::to_string(m.classes.size()) + " classes, "
			+ std::to_string(m.items.size()) + " items, "
			+ std::to_string(m.monsters.size()) + " monsters, "
			+ std::to_string(m.plugins.size()) + " plugins)");
		if ( !m.author.empty() )
		{
			SAM_DEBUG("WORKSHOP", "  author: " + m.author + " | path: " + m.modPath);
		}
		if ( !m.description.empty() )
		{
			SAM_DEBUG("WORKSHOP", "  " + m.description);
		}

		// Register the mod's classes and items into the runtime registries.
		SAMClasses::loadFromManifest(m);
		SAMItems::loadFromManifest(m);
#ifndef EDITOR   // these subsystems are GAME_SOURCES only; the editor links neither
		SAMEffects::loadFromManifest(m); // custom status effects into slots 135..159
		SAMRaces::loadFromManifest(m); // custom playable races into ids 200..255
		SAMSounds::loadFromManifest(m); // stage custom sounds (appended after vanilla reload)
		SAMMusic::loadFromManifest(m);  // stage music (opened after the vanilla music reload)
		SAMRecipes::loadFromManifest(m); // tinkering recipes (item ids resolved lazily at kit-open)
#endif

#ifndef EDITOR
		// Custom spells (Session 1: metadata registry only -- no in-engine spell yet).
		SAMSpells::loadFromManifest(m);
		SAMImages::loadFromManifest(m); // pictures the mod ships (validated here, not at draw time)

		// S.A.M scripting: auto-load behavior scripts. A script (.ts/.js/.lua) defines
		// on_event(event) and/or on_tick(event); once loaded it receives EVERY dispatched
		// event (dispatch is global, not scoped to the content it shipped next to). We
		// look in three places so item-only mods can carry logic too, not just classes:
		//   1. next to each class JSON  -- classes/<name>.{ts,js,lua}
		//   2. next to each item  JSON  -- items/<name>.{ts,js,lua}
		//   3. a mod-level entry point  -- <modroot>/main.{ts,js,lua}   (no JSON required)
		// Detection order per base is ts -> js -> lua; all that exist load. A .ts is
		// transpiled to JS once (cached), then run through the same sandboxed QuickJS.
		auto samExists = [](const std::string& p) { std::ifstream f(p.c_str()); return f.good(); };
		auto samFileName = [](const std::string& p) -> std::string {
			const std::string::size_type s = p.find_last_of("/\\");
			return (s != std::string::npos) ? p.substr(s + 1) : p;
		};

		// Guard against loading the same physical script twice (a duplicated manifest
		// entry would otherwise double-register on_event and fire it twice per event).
		std::set<std::string> loadedScriptPaths;

		// Load the .ts/.js/.lua siblings for one base path (relative, no extension).
		// `readableId` and `kind` only feed the log lines.
		auto loadCompanionScripts = [&](const std::string& base, const std::string& readableId, const char* kind)
		{
			// TypeScript (transpiled to JS, cached under <outputdir>/sam_ts_cache).
			// A script that exists and will not load is counted (the runtime has already said why);
			// a test run turns the count into its exit code, see s_scriptLoadFailures.
			const std::string tsPath = m.modPath + "/" + base + ".ts";
			if ( samExists(tsPath) && loadedScriptPaths.insert(tsPath).second )
			{
				SAMProblems::checkNames(tsPath);
				if ( SAMJs::loadScriptTS(tsPath, tsCacheDir, tsCompilerPath, m.ns) )
				{
					SAM_INFO("JS", std::string("Loaded script: ") + samFileName(tsPath) + " (TypeScript) for " + kind + " [" + readableId + "]");
				}
				else { ++s_scriptLoadFailures; }
			}
			// JavaScript.
			const std::string jsPath = m.modPath + "/" + base + ".js";
			if ( samExists(jsPath) && loadedScriptPaths.insert(jsPath).second )
			{
				SAMProblems::checkNames(jsPath);
				if ( SAMJs::loadScriptJS(jsPath, m.ns) )
				{
					SAM_INFO("JS", std::string("Loaded script: ") + samFileName(jsPath) + " (JavaScript) for " + kind + " [" + readableId + "]");
				}
				else { ++s_scriptLoadFailures; }
			}
			// Lua.
			const std::string luaPath = m.modPath + "/" + base + ".lua";
			if ( samExists(luaPath) && loadedScriptPaths.insert(luaPath).second )
			{
				SAMProblems::checkNames(luaPath);
				if ( SAMLua::loadScript(luaPath, m.ns) )
				{
					SAM_INFO("LUA", std::string("Loaded script: ") + samFileName(luaPath) + " (Lua) for " + kind + " [" + readableId + "]");
				}
				else { ++s_scriptLoadFailures; }
			}
		};

		// Relative JSON path -> base (without a real ".json" suffix) + readable ns:name id.
		// rfind matches ".json" anywhere, so strip ONLY a true trailing suffix, else a
		// name like "knight.jsonc" would wrongly become "knight".
		auto samScriptBaseId = [&](const std::string& rel, std::string& base, std::string& readableId)
		{
			base = rel;
			if ( base.size() >= 5 && base.compare(base.size() - 5, 5, ".json") == 0 )
			{
				base = base.substr(0, base.size() - 5);
			}
			std::string idBase = base;
			const std::string::size_type idSlash = idBase.find_last_of("/\\");
			if ( idSlash != std::string::npos ) { idBase = idBase.substr(idSlash + 1); }
			readableId = m.ns + ":" + idBase;
		};

		std::string scriptBase, scriptId;
		for ( const std::string& classRel : m.classes )
		{
			samScriptBaseId(classRel, scriptBase, scriptId);
			loadCompanionScripts(scriptBase, scriptId, "class");
		}
		for ( const std::string& itemRel : m.items )
		{
			samScriptBaseId(itemRel, scriptBase, scriptId);
			loadCompanionScripts(scriptBase, scriptId, "item");
		}
		for ( const std::string& raceRel : m.races )
		{
			samScriptBaseId(raceRel, scriptBase, scriptId);
			loadCompanionScripts(scriptBase, scriptId, "race");
		}
		// Mod-level entry point: <modroot>/main.{ts,js,lua} -- for mods that want one
		// behavior file regardless of how many classes/items they ship (or none).
		loadCompanionScripts("main", m.ns + ":main", "mod");
#endif
	}

#ifndef EDITOR
	// Every mod's items AND spells are now registered, so a spellbook/tome/focus/staff that
	// named its spell by string ("SPELL_FIREBALL" or "ns:spell") can finally be turned into
	// a numeric id. Must run here, after the loop: custom spells load per-mod inside it, so
	// this is the first point at which a cross-mod "ns:spell" reference is guaranteed present.
	SAMItems::resolveSpellAttributes();
	// Same moment, same reason: an item's on_hit_effect may name an effect a later mod declares.
	SAMItems::resolveEffects();
	SAMMonsters::checkItems();

	// All scripts loaded -- free the ~9MB TypeScript compiler + its runtime so it
	// is not resident during gameplay (lazily recreated if a later load needs it).
	SAMJs::releaseTranspiler();
#endif

	if ( mods.empty() )
	{
		SAM_INFO("CORE", "S.A.M load complete. No S.A.M mods found (no mod.json in any mounted path).");
	}
	else
	{
		SAMLoadStats st;
		st.mods = (int)mods.size();
		st.classesRegistered = (int)SAMClasses::count();
		st.classesDeclared = (int)totalClasses;
		st.itemsRegistered = (int)SAMItems::count();
		st.itemsDeclared = (int)totalItems;
		st.plugins = (int)totalPlugins;
#ifndef EDITOR
		st.monstersRegistered = (int)SAMMonsters::count();
		st.monstersDeclared = (int)totalMonsters;
		st.spawnLevels = (int)SAMMonsters::curveLevels();
		st.patchOps = (int)SAMPatcher::operationsApplied();
		st.patchFiles = (int)SAMPatcher::filesPatched();
		st.scriptsLua = (int)SAMLua::scriptCount();
		st.scriptsJs = (int)SAMJs::scriptCount();
#endif
		SAMLogger::logLoadSummary(st);

#ifndef EDITOR
		// Mods are active -- take a once-per-day snapshot of the player's saves
		// before the session, so a broken mod can't cost them progress. The mod
		// fingerprint tags the backup; failure is logged, never blocks loading.
		SAMBackup::backupIfNeeded(SAMSync::generateFingerprint());
#endif
	}
	// Classes and items are registered above. Plugin (.dll) loading is not
	// implemented yet -- the plugin count is the declared count from each mod.json.
}

void SAMLoader::unload()
{
	SAM_INFO("CORE", "S.A.M unloading -- clearing mod + class + item + sync registries and patch/monster overlays.");
	SAMWorkshop::clear();
	SAMClasses::clear();       // also reverts sam_patch_class + class passives (F5)
	SAMItems::clear();         // also reverts sam_patch_item overrides (F5)
#ifndef EDITOR   // these subsystems are GAME_SOURCES only; the editor links neither
	SAMEffects::clear();       // drop custom status effects
	SAMRaces::clear();         // drop custom playable races
	SAMSounds::clear();        // drop staged custom sounds
	SAMMusic::clear();         // release mod music streams
	SAMRecipes::clear();       // drop tinkering recipes
	SAMWorkbench::clear();     // drop the built-in bench registration
	SAMCombat::clear();        // drop species damage-resistance overrides
	SAMCamera::clear();        // hand every camera back to the engine
	SAMView::clear();          // and the flat view, big pixels, pointer and hidden HUD parts
	SAMWorldImages::clear();   // the mods' pictures in the world
	SAMRules::clear();         // drop stat modifiers, effect immunities and the XP curve
	SAMSettings::clear();      // drop mod actions and mod settings (files and config.json untouched)
	SAMLobby::clear();         // give every lobby slot back and forget the slot actions
	SAMMpInput::clearClaims(); // no claimed use outlives its mod
#endif
	SAMMonsterPatch::clear();  // reverts sam_patch_monster overrides (F5)
	// Rooms are NOT optional to clear. The registry holds ABSOLUTE paths, so unmounting the
	// mod's PhysFS folder does not stop generateDungeon from loading the .lmp files: with a
	// stale registry `SAMRooms::any()` stays true, the room pool stays inflated, and
	// `map_rng.rand() % numlevels` draws from a different range -- the same seed generates a
	// DIFFERENT dungeon after the player pressed Unload Mods. In multiplayer that desyncs a
	// host who unloaded against a client who never had the mod, silently. It also re-fails
	// verifyMapHash, which sets disableSteamAchievements back on four lines after
	// Mods::unloadMods just cleared it.
#ifndef EDITOR   // GAME_SOURCES-only subsystems
	SAMRooms::clear();         // drop injected rooms -> vanilla room pools
	SAMTiles::clear();         // no map is repainted any more
	SAMSpells::clear();   // drop the custom-spell registry
	SAMImages::clear();   // drop mod pictures + any overlay still on screen
	SAMUiTheme::clear();  // the game's own interface pictures come back
	SAMUi::closeAll();    // close every mod panel
	// Same promise sam_hud.hpp makes: a HUD must never outlive the mod that drew it. Nothing
	// else takes it down on this path -- Mods::unloadMods shows a loading screen WITH a
	// background, which skips the Frame::guiDestroy branch -- so without this the mod's
	// widgets keep drawing over a main menu that now claims to be vanilla.
	SAMHud::clearAll();   // drop the script HUD container and every widget under it
	// NOTE: calling SAMModels::clear() here is unnecessary, not dangerous -- appendModels
	// clears the map itself and rebuilds its whole range from a pinned base on every load.
	// It used to be dangerous: the map was the only thing stopping a re-append, so dropping
	// it grew the model table and its VBOs without bound across mods-off/mods-on cycles.
	// That is no longer how it works, and the table now returns to base + N every load.
	// Leaving it out anyway, because the unload path has no reason to touch it.
	SAMBodies::clear();   // drop custom creature body tags (they cache model indices)
	SAMSync::clear();
	SAMPatcher::clear();  // unmount + wipe the generated patch overlay
	SAMMonsters::clear(); // unmount + wipe the generated monster overlay
	SAMLua::shutdown();   // drop the Lua behavior VM
	SAMJs::shutdown();    // drop the JS/TS behavior VM (+ any transpile runtime)
#endif
	SAMLogger::clearLoadProblems();
	SAMLogger::logSessionSummary(); // SESSION SUMMARY block + closing box
}


const SAMModManifest* SAMLoader::getManifest(const std::string& namespaceId)
{
	for ( const SAMModManifest& m : SAMWorkshop::manifests() )
	{
		if ( m.ns == namespaceId ) { return &m; }
	}
	return nullptr;
}
