/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_nametags.cpp
	Desc: a styled nametag over a creature. See sam_nametags.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_nametags.hpp"
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "monster.hpp"
#include "player.hpp"
#include "net.hpp"
#include "ui/Font.hpp"
#include "ui/Image.hpp"

#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdlib>
#include <map>

// colors.hpp's, word for word (see sam_monsters.cpp for why it is declared, not included).
const Uint32 playerColor(int index, bool colorblind, bool ally);

namespace
{
	constexpr std::uint8_t OP_NAMETAG = SAMNet::Op::EntityFirst + 4;
	constexpr std::uint8_t F_SET = 1u << 0, F_GLOW = 1u << 1, F_EVERYONE = 1u << 2;

	// Which of a creature's tag sprites is the styled one is written on the sprite itself
	// (actSpriteNametag never reads skill[4]), not kept as a pointer: a floor change frees the
	// sprites without running their behaviour, and a kept pointer would then dangle.
	constexpr int TAG_MARK_SKILL = 4;
	constexpr Sint32 MARK_RESTYLED = 0x53414D31;   // the engine's own tag, restyled
	constexpr Sint32 MARK_MADE = 0x53414D32;       // a tag S.A.M made (the creature had none)

	struct Entry
	{
		SAMNametags::Style style;
		bool attached = false;   // the sprite is marked (a client may get the op before the creature)
		std::uint64_t floor = 0; // the floor it was attached on (a client's own floor change)
	};
	std::map<std::uint32_t, Entry> s_styles;

	// A follower's style on its way to the next floor, keyed by the Stat copy the engine carries
	// it in (game.cpp, tempFollowers). Those copies are freed after the floor loads, so a key is
	// good only for the floor change it was made in: `gen` says which one.
	struct Carried
	{
		SAMNametags::Style style;
		unsigned gen = 0;
	};
	std::map<const Stat*, Carried> s_carried;
	unsigned s_floorGen = 0;

	std::uint64_t floorKey()
	{
		return ((std::uint64_t)(std::uint32_t)mapseed << 32) | ((std::uint64_t)(currentlevel & 0xFFFF) << 1) | (secretlevel ? 1u : 0u);
	}

	Entity* livingMonster(std::uint32_t uid)
	{
		if ( uid == 0 || uid > 0x7FFFFFFFu ) { return nullptr; }
		Entity* e = uidToEntity((Sint32)uid);
		if ( !e || e->behavior != &actMonster ) { return nullptr; }
		Stat* s = e->getStats();
		return (s && s->HP > 0) ? e : nullptr;
	}

	int leaderOf(Entity* monster)
	{
		Stat* s = monster ? monster->getStats() : nullptr;
		return (s && s->leader_uid) ? playerEntityMatchesUid(s->leader_uid) : -1;
	}

	// "path", "path#size" or "path#size#outline", as sam_ui_font takes it. Checked before
	// Font::get, whose std::stoi throws on anything else after a '#'. The size is kept to what
	// fits over a creature (Barony's own tag is 32), the outline to a few pixels.
	constexpr int FONT_OUTLINE_MAX = 16;
	bool fontNameValid(const std::string& f, int smallest = 8, int largest = 128)
	{
		const std::size_t h = f.find('#');
		if ( f.empty() || h == 0 ) { return false; }
		if ( h == std::string::npos ) { return true; }
		int parts = 0;
		std::size_t i = h;
		while ( i < f.size() )
		{
			if ( f[i] != '#' || ++parts > 2 ) { return false; }
			std::size_t j = i + 1;
			while ( j < f.size() && std::isdigit((unsigned char)f[j]) ) { ++j; }
			if ( j == i + 1 || j - i > 4 ) { return false; }
			const int v = std::atoi(f.c_str() + i + 1);
			if ( parts == 1 ? (v < smallest || v > largest) : v > FONT_OUTLINE_MAX ) { return false; }
			i = j;
		}
		return true;
	}


	// A glow_image: a picture inside the mod, small enough to be a mote (64 x 64 at most).
	constexpr std::size_t GLOW_IMAGE_PATH_MAX = 128;
	constexpr unsigned GLOW_IMAGE_SIDE_MAX = 64;
	bool glowImageLoads(const std::string& path)
	{
		if ( path.empty() || path.size() > GLOW_IMAGE_PATH_MAX || path[0] == '#' || path[0] == '*' ) { return false; }
		if ( path.find("..") != std::string::npos ) { return false; }
		Image* img = Image::get(("*" + path).c_str());
		return img && img->getWidth() > 0 && img->getHeight() > 0
			&& img->getWidth() <= GLOW_IMAGE_SIDE_MAX && img->getHeight() <= GLOW_IMAGE_SIDE_MAX;
	}

	constexpr double HEIGHT_MAX = 6.0;   // world units, up or down
	double clampHeight(double h) { return std::max(-HEIGHT_MAX, std::min(HEIGHT_MAX, h)); }

	Uint32 engineColor(std::uint32_t rgba)
	{
		return makeColor((Uint8)(rgba >> 24), (Uint8)(rgba >> 16), (Uint8)(rgba >> 8), (Uint8)rgba);
	}

	Entity* findTag(std::uint32_t uid, bool markedOnly)
	{
		if ( !map.entities ) { return nullptr; }
		Entity* first = nullptr;
		for ( node_t* node = map.entities->first; node != nullptr; node = node->next )
		{
			Entity* tag = (Entity*)node->element;
			if ( !tag || tag->behavior != &actSpriteNametag || (std::uint32_t)tag->parent != uid ) { continue; }
			const Sint32 m = tag->skill[TAG_MARK_SKILL];
			if ( m == MARK_RESTYLED || m == MARK_MADE ) { return tag; }
			if ( !first ) { first = tag; }
		}
		return markedOnly ? nullptr : first;
	}

	// The same sprite the engine makes for a follower (actmonster.cpp, forceFollower).
	Entity* makeTag(Entity* monster, int leader)
	{
		Entity* tag = newEntity(-1, 1, map.entities, nullptr);
		tag->x = monster->x;
		tag->y = monster->y;
		tag->z = monster->z - 6;
		tag->sizex = 1;
		tag->sizey = 1;
		tag->flags[NOUPDATE] = true;
		tag->flags[PASSABLE] = true;
		tag->flags[SPRITE] = true;
		tag->flags[UNCLICKABLE] = true;
		tag->flags[BRIGHT] = true;
		tag->behavior = &actSpriteNametag;
		tag->parent = monster->getUID();
		tag->scalex = 0.2;
		tag->scaley = 0.2;
		tag->scalez = 0.2;
		tag->skill[0] = leader;
		return tag;
	}

	// Mark and colour the creature's one tag on this machine, making one if it has none.
	// False while the creature is not here yet (a client).
	bool attach(std::uint32_t uid, Entry& en)
	{
		Entity* monster = uidToEntity((Sint32)uid);
		if ( !monster || monster->behavior != &actMonster ) { return false; }
		Entity* tag = findTag(uid, false);
		if ( !tag )
		{
			const int leader = leaderOf(monster);
			tag = makeTag(monster, leader);
			tag->skill[TAG_MARK_SKILL] = MARK_MADE;
			tag->skill[1] = leader >= 0 ? playerColor(leader, colorblind_lobby, true) : makeColor(255, 255, 255, 255);
		}
		if ( tag->skill[TAG_MARK_SKILL] == 0 ) { tag->skill[TAG_MARK_SKILL] = MARK_RESTYLED; }
		if ( !en.attached ) { en.style.vanillaColor = (std::uint32_t)tag->skill[1]; }
		tag->skill[1] = en.style.color ? engineColor(en.style.color) : en.style.vanillaColor;
		en.attached = true;
		en.floor = floorKey();
		return true;
	}

	void detach(std::uint32_t uid, const Entry& en)
	{
		if ( Entity* tag = findTag(uid, true) )
		{
			if ( tag->skill[TAG_MARK_SKILL] == MARK_MADE )
			{
				// actSpriteNametag removes a tag whose creature is gone; uid 0 names none. Not
				// removed here: a script call can run inside the entity loop.
				tag->parent = 0;
			}
			else
			{
				tag->skill[TAG_MARK_SKILL] = 0;
				tag->skill[1] = en.style.vanillaColor;
			}
		}
	}

	void applyLocal(std::uint32_t uid, const SAMNametags::Style& st)
	{
		Entry& en = s_styles[uid];
		const std::uint32_t vanilla = en.style.vanillaColor;
		en.style = st;
		en.style.vanillaColor = vanilla;
		attach(uid, en);
	}

	void clearLocal(std::uint32_t uid)
	{
		auto it = s_styles.find(uid);
		if ( it == s_styles.end() ) { return; }
		detach(uid, it->second);
		s_styles.erase(it);
	}

	std::string body(std::uint32_t uid, const SAMNametags::Style* st, const std::string& name)
	{
		SAMNet::Writer w;
		w.u32(uid);
		w.u8(st ? (std::uint8_t)(F_SET | (st->glow ? F_GLOW : 0) | (st->everyone ? F_EVERYONE : 0)) : 0);
		w.u32(st ? st->color : 0);
		w.u16(st ? (std::uint16_t)std::lround(st->range * 100.0) : 0);
		w.u16(st ? (std::uint16_t)std::lround(st->glowSize * 100.0) : 0);
		w.str8(st ? st->font : "");
		w.str8(st ? name : "");
		w.str8(st ? st->glowImage : "");   // appended: an older client stops reading before it
		w.u16((std::uint16_t)std::lround(((st ? st->height : 0.0) + HEIGHT_MAX) * 100.0));   // appended too
		w.u32(st ? st->glint : 0);   // and so is this
		return w.buf;
	}

	// Host: a style to the clients that draw it (everyone, or only its leader's machine).
	void sendSet(std::uint32_t uid, const Entry& en)
	{
		if ( multiplayer != SERVER ) { return; }
		Entity* monster = uidToEntity((Sint32)uid);
		Stat* s = monster ? monster->getStats() : nullptr;
		if ( !s ) { return; }
		const std::string b = body(uid, &en.style, s->name);
		const int leader = leaderOf(monster);
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			if ( !en.style.everyone && c != leader ) { continue; }
			SAMNet::sendToClient(c, OP_NAMETAG, b);
		}
	}

	void sendClear(std::uint32_t uid)
	{
		if ( multiplayer != SERVER ) { return; }
		const std::string b = body(uid, nullptr, "");
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			SAMNet::sendToClient(c, OP_NAMETAG, b);
		}
	}

	void onNametagOp(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const std::uint8_t flags = r.u8();
		SAMNametags::Style st;
		st.color = r.u32();
		st.range = r.u16() / 100.0;
		st.glowSize = r.u16() / 100.0;
		st.font = r.str8();
		st.name = r.str8();
		if ( r.ok && !r.atEnd() ) { st.glowImage = r.str8(); }   // an older host sends none
		if ( r.ok && !r.atEnd() ) { st.height = clampHeight(r.u16() / 100.0 - HEIGHT_MAX); }
		if ( r.ok && !r.atEnd() ) { st.glint = r.u32(); }
		if ( !r.ok || multiplayer != CLIENT || uid == 0 || uid > 0x7FFFFFFFu ) { return; }
		if ( !(flags & F_SET) ) { clearLocal(uid); return; }
		st.glow = (flags & F_GLOW) != 0;
		st.everyone = (flags & F_EVERYONE) != 0;
		if ( st.range < 1.0 || st.range > 64.0 ) { st.range = 8.0; }
		if ( st.glowSize < 0.5 || st.glowSize > 4.0 ) { st.glowSize = 1.0; }
		// A machine without the mod's font draws Barony's own, with no message.
		if ( !st.font.empty() && !SAMNametags::fontLoads(st.font) ) { st.font.clear(); }
		// and one without the mod's picture, the "+" mote
		if ( !st.glowImage.empty() && !glowImageLoads(st.glowImage) ) { st.glowImage.clear(); }
		applyLocal(uid, st);
	}

	void tick()
	{
		if ( multiplayer == SERVER )
		{
			// A creature that died or was removed: its clients drop the style too.
			for ( auto it = s_styles.begin(); it != s_styles.end(); )
			{
				if ( livingMonster(it->first) ) { ++it; continue; }
				sendClear(it->first);
				detach(it->first, it->second);
				it = s_styles.erase(it);
			}
		}
		else if ( multiplayer == CLIENT )
		{
			// This machine changed floor: a style attached on the last one names a uid that may
			// now be another creature. One that never attached may be for the floor being loaded.
			const std::uint64_t here = floorKey();
			for ( auto it = s_styles.begin(); it != s_styles.end(); )
			{
				if ( it->second.attached && it->second.floor != here ) { it = s_styles.erase(it); continue; }
				if ( !it->second.attached ) { attach(it->first, it->second); }
				++it;
			}
		}
	}

	void hello(int player)
	{
		for ( auto& kv : s_styles )
		{
			Entity* monster = uidToEntity((Sint32)kv.first);
			if ( !kv.second.style.everyone && leaderOf(monster) != player ) { continue; }
			Stat* s = monster ? monster->getStats() : nullptr;
			if ( s ) { SAMNet::sendToClient(player, OP_NAMETAG, body(kv.first, &kv.second.style, s->name)); }
		}
	}

	void clearAll() { s_styles.clear(); s_carried.clear(); }   // a game ended: its sprites went with it

	struct Hooks
	{
		Hooks() { SAMNet::onClientOp(OP_NAMETAG, &onNametagOp); }
	};
	Hooks s_hooks;
	SAMNet::TickHook s_tickHook(&tick);
	SAMNet::ClearHook s_clearHook(&clearAll);
	SAMNet::HelloHook s_helloHook(&hello);
	SAMNet::ForgetHook s_forgetHook([]() { while ( !s_styles.empty() ) { clearLocal(s_styles.begin()->first); } });
}

bool SAMNametags::fontLoads(const std::string& f, int smallest, int largest)
{
	if ( !fontNameValid(f, smallest, largest) ) { return false; }
	Font* font = Font::get(f.c_str());
	int w = 0, h = 0;
	return font && font->sizeText("A", &w, &h) == 0;
}

const SAMNametags::Style* SAMNametags::styleFor(std::uint32_t uid)
{
	if ( s_styles.empty() ) { return nullptr; }
	auto it = s_styles.find(uid);
	return it == s_styles.end() ? nullptr : &it->second.style;
}

const SAMNametags::Style* SAMNametags::styleForTag(const Entity* tag)
{
	if ( s_styles.empty() || !tag ) { return nullptr; }
	const Sint32 m = tag->skill[TAG_MARK_SKILL];
	return (m == MARK_RESTYLED || m == MARK_MADE) ? styleFor((std::uint32_t)tag->parent) : nullptr;
}

bool SAMNametags::set(std::uint32_t uid, const SamValue& opts, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	Entity* monster = livingMonster(uid);
	if ( !monster ) { why = "uid " + std::to_string(uid) + " is not a living monster."; return false; }
	if ( !opts.isNil() && !opts.isMap() ) { why = "the options must be a table { color, font, glow, glow_size, glow_image, glint, range, height, everyone }."; return false; }
	if ( opts.wrongType("color", SamValue::Type::Int) && opts.wrongType("color", SamValue::Type::Num) ) { why = "color must be a number (0xRRGGBBAA)."; return false; }
	if ( opts.wrongType("glint", SamValue::Type::Int) && opts.wrongType("glint", SamValue::Type::Num) ) { why = "glint must be a number (0xRRGGBBAA)."; return false; }
	if ( opts.wrongType("font", SamValue::Type::Str) ) { why = "font must be a string."; return false; }
	if ( opts.wrongType("glow", SamValue::Type::Bool) ) { why = "glow must be true or false."; return false; }
	if ( opts.wrongType("glow_size", SamValue::Type::Int) && opts.wrongType("glow_size", SamValue::Type::Num) ) { why = "glow_size must be a number."; return false; }
	if ( opts.wrongType("glow_image", SamValue::Type::Str) ) { why = "glow_image must be a string."; return false; }
	if ( opts.wrongType("everyone", SamValue::Type::Bool) ) { why = "everyone must be true or false."; return false; }
	if ( opts.wrongType("range", SamValue::Type::Int) && opts.wrongType("range", SamValue::Type::Num) ) { why = "range must be a number of tiles."; return false; }
	if ( opts.wrongType("height", SamValue::Type::Int) && opts.wrongType("height", SamValue::Type::Num) ) { why = "height must be a number."; return false; }
	Style st;
	st.color = (std::uint32_t)(opts.whole("color", 0) & 0xFFFFFFFFLL);
	st.glint = (std::uint32_t)(opts.whole("glint", 0) & 0xFFFFFFFFLL);
	st.font = opts.str("font", "");
	st.glow = opts.flag("glow", false);
	st.everyone = opts.flag("everyone", true);
	st.range = opts.real("range", 8.0);
	st.glowSize = opts.real("glow_size", 1.0);
	st.glowImage = opts.str("glow_image", "");
	st.height = clampHeight(opts.real("height", 0.0));
	if ( !std::isfinite(st.glowSize) || st.glowSize < 0.5 || st.glowSize > 4.0 ) { why = "glow_size must be 0.5 to 4."; return false; }
	if ( !std::isfinite(st.range) || st.range < 1.0 || st.range > 64.0 ) { why = "range must be 1 to 64 tiles."; return false; }
	if ( !st.font.empty() && !fontNameValid(st.font) ) { why = "the font '" + st.font + "' is not \"path\", \"path#size\" or \"path#size#outline\" with a size of 8 to 128 and an outline of 0 to 16."; return false; }
	if ( !st.font.empty() && !fontLoads(st.font) ) { why = "the font '" + st.font + "' does not load (a path inside your mod, e.g. \"fonts/myfont.ttf#32#2\")."; return false; }
	if ( !st.glowImage.empty() && !glowImageLoads(st.glowImage) ) { why = "the glow_image '" + st.glowImage + "' does not load (a picture inside your mod, up to 64 x 64, e.g. \"images/spark.png\")."; return false; }
	applyLocal(uid, st);
	sendSet(uid, s_styles[uid]);
	return true;
}

bool SAMNametags::clear(std::uint32_t uid, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	Entity* e = (uid && uid <= 0x7FFFFFFFu) ? uidToEntity((Sint32)uid) : nullptr;
	if ( !e || e->behavior != &actMonster ) { why = "uid " + std::to_string(uid) + " is not a monster."; return false; }
	if ( s_styles.count(uid) )
	{
		clearLocal(uid);
		sendClear(uid);
	}
	return true;
}

bool SAMNametags::speak(int player, std::uint32_t uid, const std::string& text, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return false; }
	if ( player < 0 || player >= MAXPLAYERS || !players[player] || client_disconnected[player] ) { why = "there is no player " + std::to_string(player) + "."; return false; }
	Entity* e = (uid && uid <= 0x7FFFFFFFu) ? uidToEntity((Sint32)uid) : nullptr;
	if ( !e || e->behavior != &actMonster ) { why = "uid " + std::to_string(uid) + " is not a monster."; return false; }
	if ( text.empty() ) { why = "the text is empty."; return false; }
	std::string line = text;
	if ( line.size() > 255 )
	{
		std::size_t end = 255;
		while ( end > 0 && ((unsigned char)line[end] & 0xC0) == 0x80 ) { --end; }   // not inside a UTF-8 letter
		line.resize(end);
	}
	auto& bubbles = players[player]->worldUI.worldTooltipDialogue;
	// "%s": the engine's call is a printf, and the text is a mod's.
	bubbles.createDialogueTooltip(uid, Player::WorldUI_t::WorldTooltipDialogue_t::DIALOGUE_FOLLOWER_CMD, "%s", line.c_str());
	if ( multiplayer == SERVER && player != clientnum ) { return true; }   // sent; that machine draws it
	auto it = bubbles.sharedDialogues.find(uid);
	if ( it == bubbles.sharedDialogues.end() || !it->second.active ) { why = "the bubble did not open."; return false; }
	return true;
}

void SAMNametags::tagRemoved(std::uint32_t parentUid)
{
	// The host's tick sweep would miss it once it is gone from the table, so tell the clients here.
	if ( !s_styles.empty() && s_styles.erase(parentUid) ) { sendClear(parentUid); }
}

void SAMNametags::nameChanged(Entity* monster)
{
	if ( multiplayer != SERVER || !monster || s_styles.empty() ) { return; }
	auto it = s_styles.find((std::uint32_t)monster->getUID());
	if ( it != s_styles.end() ) { sendSet(it->first, it->second); }
}

void SAMNametags::onFloorChange()
{
	// Followers' styles were taken out (followerLeaving) just before this; anything older is stale.
	++s_floorGen;
	for ( auto it = s_carried.begin(); it != s_carried.end(); )
	{
		if ( it->second.gen != s_floorGen ) { it = s_carried.erase(it); } else { ++it; }
	}
	// uids are not kept across floors; a client still holding one must not style whatever takes it.
	for ( auto& kv : s_styles ) { sendClear(kv.first); }
	s_styles.clear();
}

void SAMNametags::followerLeaving(Entity* follower, const Stat* copy)
{
	if ( s_styles.empty() || !follower || !copy || multiplayer == CLIENT ) { return; }
	auto it = s_styles.find((std::uint32_t)follower->getUID());
	if ( it == s_styles.end() ) { return; }
	Carried& c = s_carried[copy];
	c.style = it->second.style;
	c.gen = s_floorGen + 1;   // the floor change onFloorChange is about to count
}

void SAMNametags::followerArrived(const Stat* copy, Entity* monster)
{
	if ( s_carried.empty() || !monster || multiplayer == CLIENT ) { return; }
	auto it = s_carried.find(copy);
	if ( it == s_carried.end() ) { return; }
	const bool current = it->second.gen == s_floorGen;
	const SAMNametags::Style st = it->second.style;
	s_carried.erase(it);
	if ( !current ) { return; }
	const std::uint32_t uid = (std::uint32_t)monster->getUID();
	applyLocal(uid, st);
	sendSet(uid, s_styles[uid]);
}
