/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_item_box.cpp
	Desc: a customised item's box. See sam_item_box.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_item_box.hpp"
#include "sam_item_data.hpp"

#include "main.hpp"
#include "items.hpp"
#include "ui/Field.hpp"
#include "ui/Font.hpp"
#include "ui/Frame.hpp"
#include "ui/Image.hpp"

#include <algorithm>
#include <cstdio>

namespace
{
	// The game's own numbers for a row (updateFrameTooltip): a 24 pixel icon, 8 from the left.
	constexpr int ICON = 24, LEFT = 8, PAD = 4, MAX_TEXT = 260;
	const char* const FONT = "fonts/pixel_maz_multiline.ttf#16#2";   // createInventoryTooltipFrame's bodyFont

	int textLeft(const SAMItemData::Custom::Row& r) { return r.icon.empty() ? LEFT : LEFT + ICON + 2 * PAD; }
}

int SAMItemBox::width(const Item* item)
{
	const auto* c = SAMItemData::custom(item);
	int widest = 0;
	Font* font = c && !c->rows.empty() ? Font::get(FONT) : nullptr;
	if ( !font ) { return 0; }
	for ( const auto& r : c->rows )
	{
		int w = 0;
		font->sizeText(r.text.c_str(), &w, nullptr);
		widest = std::max(widest, textLeft(r) + std::min(w, MAX_TEXT));
	}
	return widest;
}

int SAMItemBox::rows(Frame* attributes, const Item* item, int y, int w, ItemTooltips_t::ItemTooltip_t& style)
{
	const auto* c = SAMItemData::custom(item);
	const std::size_t count = c ? c->rows.size() : 0;
	Frame* mine = attributes->findFrame("sam rows");
	if ( !mine )
	{
		if ( !count ) { return 0; }
		mine = attributes->addFrame("sam rows");
		mine->setColor(0);
		mine->setBorder(0);
		mine->setHollow(true);
	}
	mine->setDisabled(!count);
	if ( count ) { attributes->setDisabled(false); }
	int h = 0;
	for ( std::size_t i = 0; ; ++i )
	{
		const std::string name = "row " + std::to_string(i);
		Frame::image_t* icon = mine->findImage(name.c_str());
		Field* text = mine->findField(name.c_str());
		if ( i >= count )
		{
			if ( !text ) { break; }   // no more left over from an item with more rows
			text->setDisabled(true);
			icon->disabled = true;
			continue;
		}
		const auto& r = c->rows[i];
		if ( !text )
		{
			icon = mine->addImage(SDL_Rect{ 0, 0, ICON, ICON }, 0xFFFFFFFF, "images/system/white.png", name.c_str());
			text = mine->addField(name.c_str(), 256);
			text->setFont(FONT);
			text->setHJustify(Field::justify_t::LEFT);
			text->setVJustify(Field::justify_t::CENTER);
		}
		const int x = textLeft(r);
		text->setDisabled(false);
		text->setSize(SDL_Rect{ x, 0, std::max(16, w - x), ICON });
		text->setText(r.text.c_str());
		text->reflowTextToFit(0);
		std::string words = text->getText(), marked, plus, minus;
		ItemTooltips.stripOutHighlightBracketText(words, marked);
		ItemTooltips.stripOutPositiveNegativeItemDetails(words, plus, minus);
		std::map<int, Uint32> a, b, d;
		ItemTooltips.getWordIndexesItemDetails(text, words, marked, plus, minus, a, b, d, style);
		text->setText(words.c_str());
		text->setTextColor(r.color ? r.color : makeColor(188, 154, 114, 255));

		Font* font = Font::get(FONT);
		const int tall = std::max(ICON, font ? text->getNumTextLines() * font->height(true) + PAD : 0);
		icon->disabled = r.icon.empty();
		if ( !icon->disabled ) { icon->path = r.icon; }
		icon->pos = SDL_Rect{ LEFT, h + ( tall - ICON ) / 2, ICON, ICON };
		text->setSize(SDL_Rect{ x, h - 1, std::max(16, w - x), tall });   // -1: the game's rows sit a little high too
		h += tall + PAD;
	}
	mine->setSize(SDL_Rect{ 0, y + PAD, w, h });
	return count ? h + PAD : 0;
}

void SAMItemBox::dress(Frame* box, Frame* values, const Item* item)
{
	static const char* const names[3][3] = {
		{ "tooltip top left", "tooltip top background", "tooltip top right" },
		{ "tooltip middle left", "tooltip middle background", "tooltip middle right" },
		{ "tooltip bottom left", "tooltip bottom background", "tooltip bottom right" } };
	// The game sets the top and bottom pictures every time and the middle ones once.
	static const char* const middle[3] = { "*#images/ui/Inventory/tooltips/Hover_L00.png",
		"*#images/ui/Inventory/tooltips/Hover_C00.png", "*#images/ui/Inventory/tooltips/Hover_R00.png" };

	const auto* c = SAMItemData::custom(item);
	const Image* own = c && !c->framePicture.empty() ? Image::get(c->framePicture.c_str()) : nullptr;
	char paint[12] = "";
	if ( c && c->framePaint ) { snprintf(paint, sizeof(paint), "|%08X", (unsigned)c->framePaint); }
	// One picture cut in nine, like the game's own: 16 pixels at the sides, 28 on top, 26 below.
	const int w = own ? (int)own->getWidth() : 0, h = own ? (int)own->getHeight() : 0;
	const int cutX[3] = { 0, 16, w - 16 }, cutW[3] = { 16, w - 32, 16 };
	const int cutY[3] = { 0, 28, h - 26 }, cutH[3] = { 28, h - 54, 26 };
	for ( int row = 0; row < 3; ++row )
	{
		for ( int col = 0; col < 3; ++col )
		{
			Frame::image_t* img = box->findImage(names[row][col]);
			if ( !img ) { continue; }
			if ( row == 1 ) { img->path = middle[col]; }
			img->section = SDL_Rect{ 0, 0, 0, 0 };
			if ( own )
			{
				img->path = c->framePicture;
				img->section = SDL_Rect{ cutX[col], cutY[row], cutW[col], cutH[row] };
			}
			else { img->path += paint; }
		}
	}
	// The other colours here are the ones createInventoryTooltipFrame gives these two fields.
	if ( Field* title = box->findField("inventory mouse tooltip header") )
	{
		title->setColor(c && c->nameColor ? c->nameColor : makeColor(67, 195, 157, 255));
	}
	if ( Field* label = values->findField("inventory mouse tooltip identified value") )
	{
		if ( c && !c->label.empty() ) { label->setText(c->label.c_str()); }
		label->setColor(c && c->labelColor ? c->labelColor : makeColor(188, 154, 114, 255));
	}
}
