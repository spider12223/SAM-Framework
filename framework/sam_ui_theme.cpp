/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_ui_theme.cpp
	Desc: the game's own interface pictures, swapped or repainted. See sam_ui_theme.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_ui_theme.hpp"

#include "main.hpp"
#include "files.hpp"
#include "ui/Image.hpp"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <unordered_map>

namespace
{
	struct Rule { std::string picture; bool painted = false; std::uint32_t rgba = 0; };
	std::map<std::string, Rule> s_rules;                          // target -> rule
	std::unordered_map<std::size_t, SAMUiTheme::Swap> s_known;    // every path asked for since the last change

	// The engine puts drawing flags in front of a path ("*#images/..."): kept, never matched.
	std::size_t flagsOf(const char* name) { return std::strspn(name, "*#"); }

	std::string cleanTarget(std::string t)
	{
		std::replace(t.begin(), t.end(), '\\', '/');
		return t.substr(flagsOf(t.c_str()));
	}

	bool gameHas(const std::string& target)
	{
		if ( target.empty() ) { return false; }   // "*" alone would be every picture there is
		if ( target.back() != '*' ) { return PHYSFS_getRealDir(target.c_str()) != nullptr; }
		const std::string start = target.substr(0, target.size() - 1);
		const std::size_t slash = start.rfind('/');
		if ( slash == std::string::npos ) { return false; }
		const std::string file = start.substr(slash + 1);
		bool any = false;
		if ( char** list = PHYSFS_enumerateFiles(start.substr(0, slash).c_str()) )
		{
			for ( char** f = list; *f && !any; ++f ) { any = file.compare(0, file.size(), *f, std::min(file.size(), std::strlen(*f))) == 0; }
			PHYSFS_freeList(list);
		}
		return any;
	}

	// The rule for one path. `want` picks which half of a rule counts, so a mod can swap one
	// picture and colour the whole folder it is in.
	template <typename Want> const Rule* ruleFor(const std::string& path, Want want)
	{
		auto exact = s_rules.find(path);
		if ( exact != s_rules.end() && want(exact->second) ) { return &exact->second; }
		const Rule* best = nullptr;
		std::size_t bestLen = 0;
		for ( const auto& kv : s_rules )
		{
			const std::size_t len = kv.first.size() - 1;
			if ( kv.first.back() == '*' && len >= bestLen && want(kv.second) && path.compare(0, len, kv.first, 0, len) == 0 )
			{
				best = &kv.second;
				bestLen = len;
			}
		}
		return best;
	}

	bool begin(std::string& target, std::string& why)
	{
		target = cleanTarget(target);
		if ( gameHas(target) ) { return true; }
		why = "the game has no picture \"" + target + "\" (a path like images/ui/HUD/hotbar/HUD_Quickbar_Slot_Box_02.png,"
			" or the start of one with * at the end).";
		return false;
	}

	void changed(const std::string& target)
	{
		auto it = s_rules.find(target);
		if ( it != s_rules.end() && it->second.picture.empty() && !it->second.painted ) { s_rules.erase(it); }
		s_known.clear();
	}
}

bool SAMUiTheme::setImage(const std::string& targetIn, const std::string& picture, std::string& why)
{
	std::string target = targetIn;
	if ( !begin(target, why) ) { return false; }
	s_rules[target].picture = picture;
	changed(target);
	return true;
}

bool SAMUiTheme::setColor(const std::string& targetIn, bool on, std::uint32_t rgba, std::string& why)
{
	std::string target = targetIn;
	if ( !begin(target, why) ) { return false; }
	Rule& r = s_rules[target];
	r.painted = on && (rgba & 0xFF) != 0;
	r.rgba = rgba;
	changed(target);
	return true;
}

void SAMUiTheme::clear()
{
	s_rules.clear();
	s_known.clear();
}

bool SAMUiTheme::active() { return !s_rules.empty(); }

const SAMUiTheme::Swap* SAMUiTheme::find(std::size_t hash, const char* name)
{
	Swap& s = s_known[hash];
	if ( s.from != name )
	{
		s.from = name;
		const std::size_t flags = flagsOf(name);
		const std::string path = name + flags;
		std::string to = path;
		if ( const Rule* r = ruleFor(path, [](const Rule& q) { return !q.picture.empty(); }) ) { to = r->picture; }
		if ( const Rule* r = ruleFor(path, [](const Rule& q) { return q.painted; }) )
		{
			char suffix[12];
			snprintf(suffix, sizeof(suffix), "|%08X", (unsigned)r->rgba);
			to += suffix;
		}
		s.to = to == path ? std::string() : std::string(name, flags) + to.substr(flagsOf(to.c_str()));
		s.hash = Image::hash(s.to.c_str());
	}
	return s.to.empty() ? nullptr : &s;
}

bool SAMUiTheme::splitPaint(std::string& path, std::uint32_t& rgba)
{
	if ( path.size() < 10 || path[path.size() - 9] != '|' ) { return false; }
	rgba = (std::uint32_t)std::strtoul(path.c_str() + path.size() - 8, nullptr, 16);
	path.erase(path.size() - 9);
	return true;
}

void SAMUiTheme::paint(SDL_Surface* surf, std::uint32_t rgba)
{
	if ( !surf || surf->format->BytesPerPixel != 4 ) { return; }
	const int color[3] = { (int)(rgba >> 24) & 0xFF, (int)(rgba >> 16) & 0xFF, (int)(rgba >> 8) & 0xFF };
	const int strength = (int)(rgba & 0xFF);
	SDL_LockSurface(surf);
	for ( int y = 0; y < surf->h; ++y )
	{
		Uint8* p = (Uint8*)surf->pixels + y * surf->pitch;
		for ( int x = 0; x < surf->w; ++x, p += 4 )
		{
			const int bright = std::max({ p[0], p[1], p[2] });
			for ( int c = 0; c < 3; ++c ) { p[c] = (Uint8)((p[c] * (255 - strength) + color[c] * bright / 255 * strength) / 255); }
		}
	}
	SDL_UnlockSurface(surf);
}
