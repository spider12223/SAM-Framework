/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_nametags.hpp
	Desc: a styled nametag over a creature (sam_set_monster_nametag, from 3.16.0).

	Barony draws a follower's name as a text sprite (actSpriteNametag) on its leader's machine
	only, in that player's colour. A mod can give one creature its own colour, font, a soft
	glow and a range, and show it to every S.A.M player. The tag is the engine's own sprite,
	restyled (one is made when the creature has none), so there is never a second name over a
	creature, and it keeps the engine's hide rules: line of sight and "show player nametags".

	The host keeps the styles by uid and sends each to the clients that should draw it. A style
	is not saved in the save file. A follower that changes floor with its leader keeps it: the
	engine summons it again with a new uid, and the host moves the style there and sends it
	again. Any other creature's style is dropped at a floor change, and every style is dropped
	when its creature dies or is removed.

	OP -- EntityFirst+4, host -> client (sam_mp_entities.cpp lists the block):
	  [u32 uid][u8 flags: bit0 set (0 = clear), bit1 glow, bit2 everyone][u32 color 0xRRGGBBAA,
	  0 = the vanilla colour][u16 range in tiles x100][u16 glow size x100][str8 font][str8 name]
	  [str8 glow_image][u16 (height + 6) x100][u32 glint 0xRRGGBBAA, 0 = none]. The name rides
	  along because a client has no Stat for a creature that is not its own follower; the host
	  sends the op again when the creature is renamed.

	Game build only (GAME_SOURCES).

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

#include "sam_value.hpp"

class Entity;
class Stat;

namespace SAMNametags
{
	struct Style
	{
		std::uint32_t color = 0;     // 0xRRGGBBAA; 0 = the vanilla colour
		std::string font;            // empty: Barony's own tag font (also when it does not load here)
		bool glow = false;
		double glowSize = 1.0;       // the sparkle motes' size, times the default (0.5..4)
		std::string glowImage;       // a picture inside the mod drawn as each mote; empty: a "+"
		std::uint32_t glint = 0;     // 0xRRGGBBAA: a band of light runs across the letters now and then; 0 = none
		bool everyone = true;
		double range = 8.0;          // tiles from the viewing camera
		double height = 0.0;         // world units above Barony's own height; negative: lower (-6..6)
		std::string name;            // a client's copy of the creature's name
		std::uint32_t vanillaColor = 0;   // the sprite's own colour (engine form), put back on clear
	};

	// Is this "path", "path#size" or "path#size#outline", and does it load on this machine?
	bool fontLoads(const std::string& f, int smallest = 8, int largest = 128);

	// The style for a creature on this machine, or nullptr. A styled creature's other tag
	// sprites (one the engine makes later, say) are not drawn: there is one name over it.
	const Style* styleFor(std::uint32_t uid);
	// The style when `tag` is the creature's styled sprite, else nullptr. The draw path asks.
	const Style* styleForTag(const Entity* tag);

	// Host. opts: { color, font, glow, glow_size, glow_image, glint, range, height, everyone }. False with `why` for a uid that
	// is not a living monster, a range outside 1..64, a glow_size outside 0.5..4, a value of the wrong type, or a font
	// or glow_image that does not load on this machine. A height past -6..6 counts as the nearer end.
	bool set(std::uint32_t uid, const SamValue& opts, std::string& why);
	// Host. Puts the vanilla tag back. False with `why` for a uid that is not a monster.
	bool clear(std::uint32_t uid, std::string& why);

	// Host. Barony's own speech bubble over a creature, seen by one player only: the one a
	// follower answers an order with. That player's message log gets the line too (in splitscreen only the first player's). False with
	// `why` for a player who is not here, a uid that is no creature, or an empty text. Nothing
	// is kept: Barony times the bubble, and a stock client draws it too (its own BUBL packet).
	bool speak(int player, std::uint32_t uid, const std::string& text, std::string& why);

	// actSpriteNametag: the creature under a tag is gone (died, removed).
	void tagRemoved(std::uint32_t parentUid);
	// sam_set_monster_name: a styled creature's new name goes to the clients that draw it.
	void nameChanged(Entity* monster);
	// Host, before a floor loads: every uid on it is about to be stale.
	void onFloorChange();
	// Host, game.cpp's floor change: a follower is copied out of the old floor (before
	// onFloorChange) and summoned again on the new one from that copy, with a new uid. Its
	// style goes with it, and is sent again.
	void followerLeaving(Entity* follower, const Stat* copy);
	void followerArrived(const Stat* copy, Entity* monster);
}
