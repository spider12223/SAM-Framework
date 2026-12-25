/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_colors.hpp
	Desc: a mod's colour on one entity -- sam_set_entity_color / sam_clear_entity_color /
	      sam_get_entity_color.

	WHAT IT COLOURS. The entity's voxel model and, for a creature, the limbs and gear drawn
	with it (its bodyparts; for a prop, every model that names it as parent, like a chest's
	lid); and the flames it gives off while it burns. What a creature drops, shoots, bleeds or
	summons keeps its own colours. The engine reads the colour while
	it draws (opengl.cpp, uploadLightUniforms for models and glDrawSprite for sprites); nothing
	about the entity itself changes, so clearing it puts the old look back exactly.

	TWO MODES. "tint" multiplies: the model keeps its own shading and detail, and its light
	parts take the colour most. "fill" repaints every voxel in the colour, keeping only how
	bright the voxel was, so a brown model becomes a clean blue one. A sprite (a flame) is
	washed toward the colour in either mode. The colour's last byte (AA) is its strength: FF is the
	full colour, 80 half-way between the old look and the colour.

	LIFETIME. Dropped at a floor change (uids do not survive one): the host clears before the new
	floor loads, so a colour a script sets as the floor begins stays, and a client clears its own
	copy. Dropped when the entity is removed; singleplayer runs no tick hook, so there the unused
	entry waits for the floor change. Not in the save file: a mod sets it again after a load.

	OP -- EntityFirst+5, host -> client (sam_mp_entities.cpp lists the block):
	  [u32 uid][u8 flags: bit0 set (0 = clear), bit1 model, bit2 fire, bit3 fill][u32 rgba].
	Sent to every S.A.M client, and to one that joins later. A stock game keeps the old look.

	Game build only (GAME_SOURCES).

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

#include "sam_value.hpp"

class Entity;

namespace SAMColors
{
	struct Color
	{
		std::uint32_t rgba = 0xFFFFFFFFu;  // 0xRRGGBBAA; the last byte is the strength
		bool model = true;                 // the model and the models drawn with it
		bool fire = true;                  // the flames it gives off
		bool fill = false;                 // false: tint (multiply); true: repaint the hue
	};

	// Host. opts: { model, fire, mode = "tint" | "fill" }. False with `why` for a uid that names
	// nothing, an unknown mode, or model and fire both turned off.
	bool set(std::uint32_t uid, std::uint32_t rgba, const SamValue& opts, std::string& why);
	// Host. True for an entity that had no colour. False with `why` for a uid that names nothing.
	bool clear(std::uint32_t uid, std::string& why);
	// Any machine. The colour set on it, or false when it has none (or the uid names nothing).
	bool get(std::uint32_t uid, std::uint32_t& rgba);

	// Host and singleplayer (SAMMpEntities::onFloorChange): every colour belonged to the old floor.
	void onFloorChange();

	// Is this drawn as part of its parent? A creature's limbs and gear are its bodyparts; what it drops,
	// shoots, bleeds or summons names it as parent too, and keeps its own look. A prop has no such
	// list, so everything that names it (a chest's lid) counts.
	bool partOfParent(const Entity* e);

	// The draw path. `remap` is the model's 4x4 colour matrix (column i = what input channel i
	// becomes), changed in place when the entity, or the one it is part of, has a model colour.
	void remapModel(const Entity* e, float* remap);
	// A flame whose parent has a fire colour: the light factor and colour add it is drawn
	// with instead. False (and nothing written) for any other sprite.
	bool spriteLook(const Entity* e, float lightFactor[4], float colorAdd[4]);
}
