/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_workshop.hpp
	Desc: reads S.A.M mod manifests (mod.json) from the mod folders that Barony
	      has already mounted, validates them, and returns them in a
	      dependency-safe load order.

	S.A.M does NOT scan Steam Workshop folders itself. Barony's own mod system
	(Mods::mountedFilepaths in mod_tools.hpp) already resolves and mounts every
	subscribed Workshop item and every local mod. SAMWorkshop just consumes that
	list -- one <path, displayName> pair per mounted mod folder.

	Note: nlohmann/json is intentionally kept OUT of this header so translation
	units that only need the manifest data (sam_loader.cpp, the mod_tools.cpp
	hook) don't have to pull in the ~25k-line single header.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>
#include <vector>
#include <utility>

// One sound or music entry. Comes from an object in mod.json's "sounds" / "music" array, or
// from a file dropped in one of the conventional folders, which need no JSON at all:
//   sounds/<name>.ogg          -> a sound, id "<namespace>:<name>"
//   sounds/replace/<name>.ogg  -> replaces the vanilla sound (or group) called <name>
//   music/<name>.ogg           -> a music track, id "<namespace>:<name>"
//   music/replace/<name>.ogg   -> replaces the vanilla track called <name>
// An object in mod.json wins over a folder file for the same id or target.
struct SAMAudioDecl
{
	std::string id;                    // "ns:name"; empty when this entry replaces something
	std::string replace;               // vanilla name, group or index; empty when this entry adds
	std::vector<std::string> files;    // mod-relative paths; more than one = variants, picked at random
	double volume = 1.0;               // 0..4, multiplies whatever volume the sound is played at
	bool loop = false;
	bool loopSet = false;              // whether "loop" was written (music tracks default to looping)
	std::vector<int> floors;           // music only: floors this track plays on (sam_get_floor numbering)
	std::vector<std::string> maps;     // music only: map names this track plays on ("Minetown", a mod's own)
	std::string combat;                // music only: mod-relative file for fights on those floors/maps
	std::string origin;                // where it was declared, for log lines
	bool fromFolder = false;           // found in a folder rather than written in mod.json
};

// One entry of "tiles": one picture, or one a frame.
struct SAMTileDecl
{
	std::string id;                   // "mymod:canyon_wall"
	std::vector<std::string> files;   // mod-relative .png, 1 to 8
	std::string liquid;               // "water", "lava" or "none"; empty = read it from the file name
};

// One parsed mod.json. Field names mirror mod.schema.json (except `ns`, since
// `namespace` is a C++ keyword).
struct SAMModManifest
{
	std::string ns;                   // "namespace" -- unique lowercase mod id prefix
	std::string name;                 // human-readable name
	std::string author;               // author/handle
	std::string version;              // MAJOR.MINOR.PATCH
	std::string frameworkMinVersion;  // minimum S.A.M version required
	std::string frameworkMaxVersion;  // maximum S.A.M version targeted (optional)
	std::string baronyMinVersion;     // minimum Barony version targeted (optional)
	std::string baronyMaxVersion;     // maximum Barony version targeted (optional)
	std::string incompatibleWithBaronyVersion; // exact Barony version to hard-block on (optional)
	std::string description;          // short description

	std::vector<std::string> dependencies; // other namespaces ("ns" or "ns@x.y.z")
	std::vector<std::string> classes;      // relative paths to class JSON files
	std::vector<std::string> items;        // relative paths to item JSON files
	std::vector<std::string> patches;      // relative paths to patch JSON files
	std::vector<std::string> monsters;     // relative paths to monster JSON files
	std::vector<std::string> spells;       // relative paths to spell JSON files
	std::vector<std::string> effects;      // relative paths to custom status-effect JSON files
	std::vector<std::string> races;        // relative paths to custom playable-race JSON files
	std::vector<std::string> sounds;       // relative paths to custom sound JSON defs (the older form)
	std::vector<SAMAudioDecl> soundDecls;  // inline "sounds" objects + sounds/ and sounds/replace/ files
	std::vector<SAMAudioDecl> musicDecls;  // "music" objects + music/ and music/replace/ files
	std::vector<std::string> recipes;      // relative paths to tinkering recipe JSON defs
	std::vector<std::string> plugins;      // relative paths to plugin .dll files
	// Standalone .vox models NOT tied to an item or class -- for sam_spawn_companion and
	// other decorative entities. Each is { id, file }: id = "ns:name" scripts refer to,
	// file = the mod-relative .vox path (Barony slab format). v1.4.0.
	std::vector<std::pair<std::string, std::string>> models;

	// Pictures a mod ships and draws itself (sam_show_image / sam_hud_image). Each is
	// { id, file }: id = "ns:name" scripts refer to, file = the mod-relative .png/.jpg.
	// Declared rather than referenced by raw path so a missing file is caught at LOAD.
	std::vector<std::pair<std::string, std::string>> images;

	// Prefab rooms injected into an EXISTING levelset, so a mod's content appears in the
	// ordinary dungeon rather than only in its own branch:
	//   "rooms": { "mine": ["rooms/collapsed_shaft.lmp"], "swamp": [...] }
	// levelset name -> mod-relative .lmp paths.
	std::vector<std::pair<std::string, std::vector<std::string>>> rooms;

	// Walls, floors, ceilings and skies of the mod's own, and which of the game's tiles they
	// stand in for on a map (sam_tiles.hpp).
	std::vector<SAMTileDecl> tiles;
	std::vector<std::pair<std::string, std::vector<std::pair<std::string, std::string>>>> paintMaps;

	std::string modPath;      // absolute directory this mod was loaded from
	std::string displayName;  // Workshop/local display name (from mountedFilepaths)

	// 16 hex chars: FNV-1a 64 over every file the manifest DECLARES (sorted relative
	// path + bytes, '\r' dropped so a CRLF checkout digests like an LF one). Rides in the
	// multiplayer fingerprint next to the version so two players on the same mod version
	// with different files are told so. Empty when the manifest declares no files.
	std::string contentDigest;
};

class SAMWorkshop
{
public:
	// Rebuilds the manifest registry from the given mounted mod paths (pass
	// Mods::mountedFilepaths). Reads each <path>/mod.json, skips folders without
	// one (they are plain asset-overlay mods, not S.A.M mods), validates
	// framework_min_version, and returns the manifests in dependency-safe order.
	//
	// This FULLY CLEARS and rebuilds the registry on every call -- it never
	// appends -- because Barony calls Mods::loadMods() every time the player
	// starts a modded game, not once per session.
	// `baronyVersion` is the running Barony version string (e.g. "v5.0.2", passed
	// from the game hook); used to warn on barony_min/max_version mismatches. Pass
	// "" (the default) when the game version is unknown/irrelevant (e.g. tests).
	static std::vector<SAMModManifest> scan(
		const std::vector<std::pair<std::string, std::string>>& mountedPaths,
		const std::string& baronyVersion = "");

	// Wipes the manifest registry (used by the unload hook).
	static void clear();

	// The manifests from the most recent scan().
	static const std::vector<SAMModManifest>& manifests();

private:
	static std::vector<SAMModManifest> registry;
};
