/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_item_box.hpp
	Desc: what sam_customize_item changes in the box that describes an item: rows
	      with icons, the border, the title's colour and the label at the bottom.
	      Called by Player::HUD_t::updateFrameTooltip while it fills the box; an
	      item nobody customised is left exactly as the game drew it.

-------------------------------------------------------------------------------*/

#pragma once

#include "mod_tools.hpp"

class Frame;
class Item;

namespace SAMItemBox
{
	// How wide its rows want the text part of the box, 0 for none. Longer rows wrap.
	int width(const Item* item);
	// The rows, from `y` down in the part under the title. How tall they are; 0 for none.
	int rows(Frame* attributes, const Item* item, int y, int w, ItemTooltips_t::ItemTooltip_t& style);
	// The border, the title and the label, last: over what the game set.
	void dress(Frame* box, Frame* values, const Item* item);
}
