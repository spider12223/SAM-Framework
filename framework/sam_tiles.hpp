/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	sam_tiles.hpp -- walls, floors, ceilings and skies of a mod's own.

	Barony's tile table is one list, images/tiles.txt, and a map stores positions in it. A mod
	could repaint an entry of that list but not add one: the table is allocated once, at the
	size of the game's own list, and two mods shipping their own list would each replace the
	other's. This appends to the table instead, the way SAMModels appends .vox models.

	  "tiles":      [{ "id": "mymod:canyon_wall", "file": "tiles/canyon_wall.png" }]
	  "paint_maps": { "canyon": { "GrayBrick": "mymod:canyon_wall" } }

	A position after the game's own depends on which mods are loaded, so a map file cannot
	hold one. It does not have to: the map is painted in Barony's editor with any of the
	game's tiles, and paint_maps says what each of those becomes when that map is loaded.

	Every machine loads the map itself, so the positions have to be the same on all of them:
	they are handed out in the order of the ids, never in the order the mods were loaded.

	Game build only.

-------------------------------------------------------------------------------*/

#pragma once

#include <string>
#include <vector>

struct SAMModManifest;

class SAMTiles
{
public:
	// Read every mod's "tiles" and "paint_maps". Drops any previous registration.
	static void applyAll(const std::vector<SAMModManifest>& mods);

	// Forget everything (mod unload). The table keeps its length: the map on screen may still
	// use the tiles, and they are not reachable by anything loaded afterwards.
	static void clear();

	// True while there are tiles the engine's table does not have yet.
	static bool pending();

	// Put the mods' tiles behind the game's own, `size` pixels square. Called by
	// generateTileTextures, the one place every (re)load of the tiles goes through.
	static void install(int size);

	// The position of a tile: "mymod:canyon_wall", or one of the game's own by its file name
	// ("GrayBrick" for images/tiles/GrayBrick.png). -1 when there is no such tile.
	static int indexFor(const std::string& name);

	// Repaint a map that was just read from `filename`. No-op unless a mod paints it.
	static void paint(const char* filename, int* tiles, int count, int& ceiling, unsigned int& skybox);
};
