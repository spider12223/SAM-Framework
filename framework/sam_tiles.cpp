/*-------------------------------------------------------------------------------
	S.A.M Framework -- a mod's own tiles. See sam_tiles.hpp.
-------------------------------------------------------------------------------*/

#include "sam_tiles.hpp"
#include "sam_workshop.hpp"
#include "sam_logger.hpp"

#include "main.hpp"
#include "files.hpp"
#include "init.hpp"

#include <algorithm>
#include <cctype>
#include <cstdlib>
#include <map>

namespace
{
	const char* MOD = "TILES";
	constexpr int ATLAS_MAX = 32 * 32;   // generateTileTextures: the atlas has room for no more
	constexpr int FRAMES = (int)(sizeof(AnimatedTile::indices) / sizeof(AnimatedTile::indices[0]));

	struct Tile
	{
		std::vector<std::string> files;   // absolute, one a frame
		bool water = false, lava = false;
		int index = -1;
	};

	std::map<std::string, Tile> s_tiles;                               // by id, which is also the order of the positions
	std::map<std::string, std::map<std::string, std::string>> s_paint; // map -> the tile it was made with -> what it becomes
	std::map<std::string, std::map<int, int>> s_paintIndex;            // the same as positions, once they are known
	std::map<std::string, int> s_vanilla;                              // file name without folder and .png -> position
	std::map<int, int> s_texture;                                      // position -> its slot in texid[], kept over reloads
	int s_base = 0;                                                    // how many tiles the game has itself
	bool s_pending = false;

	std::string lower(std::string s)
	{
		for ( char& c : s ) { c = (char)std::tolower((unsigned char)c); }
		return s;
	}

	std::string baseName(const std::string& path)
	{
		const size_t slash = path.find_last_of("/\\");
		std::string s = lower(slash == std::string::npos ? path : path.substr(slash + 1));
		const size_t dot = s.find_last_of('.');
		return dot == std::string::npos ? s : s.substr(0, dot);
	}

	void readVanillaNames()
	{
		s_vanilla.clear();
		const char* dir = PHYSFS_getRealDir("images/tiles.txt");
		File* fp = dir ? openDataFile((std::string(dir) + PHYSFS_getDirSeparator() + "images/tiles.txt").c_str(), "rb") : nullptr;
		if ( !fp ) { return; }
		for ( int c = 0; !fp->eof() && c < s_base; ++c )
		{
			char name[PATH_MAX];
			fp->gets2(name, PATH_MAX);
			s_vanilla.emplace(baseName(name), c);
		}
		FileIO::close(fp);
	}

	// A map file holds the first frame of an animated tile, whichever frame was painted.
	int firstFrame(int index)
	{
		for ( const auto& pair : tileAnimations )
		{
			for ( int frame : pair.second.indices ) { if ( frame == index ) { return pair.first; } }
		}
		return index;
	}

	// The picture, in the size and the format the atlas takes. One that is another size is
	// scaled with hard pixels: the engine leaves such a tile out without a word.
	SDL_Surface* load(const std::string& file, int size)
	{
		SDL_Surface* raw = IMG_Load(file.c_str());
		if ( !raw ) { return nullptr; }
		SDL_Surface* src = SDL_ConvertSurfaceFormat(raw, SDL_PIXELFORMAT_ABGR8888, 0);
		SDL_FreeSurface(raw);
		if ( !src ) { return nullptr; }
		SDL_Surface* out = SDL_CreateRGBSurface(0, size, size, 32, 0x000000ff, 0x0000ff00, 0x00ff0000, 0xff000000);
		if ( out )
		{
			for ( int y = 0; y < size; ++y )
			{
				const Uint32* from = (const Uint32*)((const Uint8*)src->pixels + (size_t)(y * src->h / size) * src->pitch);
				Uint32* to = (Uint32*)((Uint8*)out->pixels + (size_t)y * out->pitch);
				for ( int x = 0; x < size; ++x ) { to[x] = from[x * src->w / size]; }
			}
		}
		SDL_FreeSurface(src);
		return out;
	}

	void place(int index, const std::string& file, int size)
	{
		SDL_Surface* picture = load(file, size);
		if ( !picture )
		{
			SAM_ERROR(MOD, "Cannot read the picture " + file + " - that tile is pink until it can.");
			picture = SDL_CreateRGBSurface(0, size, size, 32, 0x000000ff, 0x0000ff00, 0x00ff0000, 0xff000000);
			if ( !picture ) { return; }
			SDL_FillRect(picture, nullptr, SDL_MapRGBA(picture->format, 255, 0, 255, 255));
		}
		// A sky is drawn from a texture of its own, not from the atlas.
		auto slot = s_texture.find(index);
		if ( slot == s_texture.end() && imgref < MAXTEXTURES ) { slot = s_texture.emplace(index, (int)imgref++).first; }
		const int texture = slot == s_texture.end() ? 0 : slot->second;
		picture->userdata = (void*)(long int)texture;
		if ( texture )
		{
			allsurfaces[texture] = picture;
			glLoadTexture(picture, texture);
		}
		if ( tiles[index] ) { SDL_FreeSurface(tiles[index]); }
		tiles[index] = picture;
	}

	template <typename T> bool grow(T*& table, int from, int to)
	{
		T* bigger = (T*)realloc(table, sizeof(T) * to);
		if ( !bigger ) { return false; }
		for ( int c = from; c < to; ++c ) { bigger[c] = T(); }
		table = bigger;
		return true;
	}
}

void SAMTiles::applyAll(const std::vector<SAMModManifest>& mods)
{
	clear();
	for ( const SAMModManifest& m : mods )
	{
		for ( const SAMTileDecl& d : m.tiles )
		{
			Tile t;
			for ( const std::string& file : d.files )
			{
				t.files.push_back(m.modPath + "/" + file);
				const std::string name = lower(file);
				if ( name.find("lava") != std::string::npos ) { t.lava = true; }
				if ( name.find("water") != std::string::npos || name.find("swimtile") != std::string::npos ) { t.water = true; }
			}
			// Said outright beats read from the file name.
			if ( !d.liquid.empty() ) { t.water = d.liquid == "water"; t.lava = d.liquid == "lava"; }
			if ( !s_tiles.emplace(d.id, t).second ) { SAM_WARN(MOD, "Mod [" + m.ns + "] declares the tile '" + d.id + "' twice - the first one counts."); }
		}
		// Mods come in the order of their namespaces, the same on every machine: where two paint
		// the same tile of the same map, the later namespace wins.
		for ( const auto& painted : m.paintMaps )
		{
			for ( const auto& kv : painted.second ) { s_paint[lower(painted.first)][lower(kv.first)] = kv.second; }
		}
	}
	s_pending = !s_tiles.empty() || !s_paint.empty();
}

void SAMTiles::clear()
{
	s_tiles.clear();
	s_paint.clear();
	s_paintIndex.clear();
	s_pending = false;
}

bool SAMTiles::pending() { return s_pending; }

void SAMTiles::install(int size)
{
	if ( s_tiles.empty() && s_paint.empty() ) { return; }
	s_pending = false;
	if ( !s_base ) { s_base = (int)numtiles; }
	readVanillaNames();

	for ( auto it = tileAnimations.begin(); it != tileAnimations.end(); )
	{
		it = it->first >= s_base ? tileAnimations.erase(it) : std::next(it);
	}

	int next = s_base;
	for ( auto& kv : s_tiles )
	{
		Tile& t = kv.second;
		const int frames = (int)t.files.size();
		if ( next + frames > ATLAS_MAX )
		{
			SAM_ERROR(MOD, "No room for the tile '" + kv.first + "' and those after it: the game holds " + std::to_string(ATLAS_MAX)
				+ " tiles and has " + std::to_string(s_base) + " itself. Every frame counts as one.");
			break;
		}
		if ( next + frames > (int)numtiles )
		{
			const int from = (int)numtiles, to = next + frames;
			if ( !grow(tiles, from, to) || !grow(animatedtiles, from, to) || !grow(lavatiles, from, to) || !grow(swimmingtiles, from, to) ) { break; }
			numtiles = to;
		}
		t.index = next;
		// The engine makes liquids bubble and glow only where the tile is an animated one.
		const bool animated = frames > 1 || t.water || t.lava;
		for ( int f = 0; f < frames; ++f )
		{
			place(next + f, t.files[f], size);
			animatedtiles[next + f] = animated;
			lavatiles[next + f] = t.lava;
			swimmingtiles[next + f] = t.water;
		}
		if ( animated )
		{
			AnimatedTile animation;
			for ( int f = 0; f < FRAMES; ++f ) { animation.indices[f] = next + f % frames; }
			tileAnimations[next] = animation;
		}
		next += frames;
	}

	s_paintIndex.clear();
	for ( const auto& painted : s_paint )
	{
		for ( const auto& kv : painted.second )
		{
			const int from = indexFor(kv.first), to = indexFor(kv.second);
			if ( from < 0 || to < 0 )
			{
				SAM_ERROR(MOD, "paint_maps '" + painted.first + "': there is no tile called '" + (from < 0 ? kv.first : kv.second) + "'.");
				continue;
			}
			s_paintIndex[painted.first][firstFrame(from)] = firstFrame(to);
		}
	}
	if ( next > s_base )
	{
		SAM_INFO(MOD, std::to_string(s_tiles.size()) + " tile(s) from mods, at " + std::to_string(s_base) + " to " + std::to_string(next - 1) + ".");
	}
}

int SAMTiles::indexFor(const std::string& name)
{
	if ( name.find(':') != std::string::npos )
	{
		auto it = s_tiles.find(name);
		return it == s_tiles.end() ? -1 : it->second.index;
	}
	if ( s_vanilla.empty() )
	{
		if ( !s_base ) { s_base = (int)numtiles; }
		readVanillaNames();
	}
	auto it = s_vanilla.find(baseName(name));
	return it == s_vanilla.end() ? -1 : it->second;
}

void SAMTiles::paint(const char* filename, int* mapTiles, int count, int& ceiling, unsigned int& skybox)
{
	if ( s_paintIndex.empty() || !filename ) { return; }
	const std::string name = baseName(filename);
	// The map itself first, then the set it is a room of: "canyon" paints canyon, canyon00,
	// canyon01b, canyon_lock02 and canyonsecret, and never a map that only starts the same.
	const std::map<int, int>* colours = nullptr;
	size_t best = 0;
	for ( const auto& painted : s_paintIndex )
	{
		const std::string& key = painted.first;
		if ( key.size() < best || name.compare(0, key.size(), key) != 0 ) { continue; }
		const std::string rest = name.substr(key.size());
		if ( rest.empty() || std::isdigit((unsigned char)rest[0]) || rest.compare(0, 5, "_lock") == 0 || rest == "secret" )
		{
			colours = &painted.second;
			best = key.size();
		}
	}
	if ( !colours ) { return; }
	auto change = [colours](int& tile)
	{
		auto it = colours->find(tile);
		if ( it != colours->end() ) { tile = it->second; }
	};
	for ( int c = 0; c < count; ++c ) { if ( mapTiles[c] ) { change(mapTiles[c]); } }
	if ( ceiling > 0 ) { change(ceiling); }
	int sky = (int)skybox;
	if ( sky > 0 ) { change(sky); }
	skybox = (unsigned int)sky;
}
