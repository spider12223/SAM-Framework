/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_item_data.cpp
	Desc: what a mod wrote on one item. See sam_item_data.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_item_data.hpp"
#include "nlohmann/json.hpp"   // before Barony's headers: they redefine snprintf
#include "sam_catalog.hpp"
#include "sam_images.hpp"
#include "sam_logger.hpp"
#include "sam_mp_inventory.hpp"
#include "sam_net.hpp"

#include "main.hpp"
#include "game.hpp"
#include "entity.hpp"
#include "stat.hpp"
#include "items.hpp"
#include "net.hpp"
#include "player.hpp"
#include "ui/Image.hpp"

#include <map>
#include <random>
#include <unordered_map>
#include <utility>

namespace
{
	constexpr std::uint8_t OP_LOOK = SAMNet::Op::InventoryFirst + 1;
	constexpr std::uint8_t OP_DATA = SAMNet::Op::InventoryFirst + 2;
	constexpr std::uint8_t OP_KIND = SAMNet::Op::InventoryFirst + 4;
	constexpr std::size_t MAX_NAME = 64;
	constexpr std::size_t MAX_ITEM_BYTES = 2048;   // it all travels online and into the save
	constexpr std::size_t MAX_ROWS = 8, MAX_ROW = 120, MAX_LABEL = 32;

	const char* const CUSTOM_KEY = "sam:custom";   // sam_customize_item keeps its own here, as data like any other

	using Data = std::map<std::string, std::string>;   // "ns:key" -> JSON
	// shortcut: a pile written on over and over leaves its old numbers here until the save is loaded
	// again; prune at the floor change if a mod ever writes on arrows by the thousand.
	std::unordered_map<std::uint32_t, Data> s_data;
	std::unordered_map<std::uint32_t, SAMItemData::Custom> s_custom;   // CUSTOM_KEY of the above, read once

	std::vector<std::pair<std::string, std::string>> s_kindJson;   // sam_customize_item with a name, in the order said
	std::unordered_map<int, SAMItemData::Custom> s_kinds;          // the above by item type
	std::uint32_t s_revision = 0;

	// Host: a number on its way to a joiner's item, until their backpack report shows it.
	struct Pending { std::uint32_t number; Uint32 tick; };
	std::map<std::pair<int, std::uint32_t>, Pending> s_pending;

	std::string dump(const nlohmann::json& j) { return j.dump(-1, ' ', false, nlohmann::json::error_handler_t::replace); }

	nlohmann::json toObject(const Data& d)
	{
		nlohmann::json j = nlohmann::json::object();
		for ( const auto& kv : d ) { j[kv.first] = nlohmann::json::parse(kv.second, nullptr, false); }
		return j;
	}

	// Written by customJson() below, but it may come from another machine or a save file: every type is checked again.
	SAMItemData::Custom readCustom(const nlohmann::json& j)
	{
		SAMItemData::Custom c;
		auto text = [](const nlohmann::json& o, const char* key, std::size_t max) {
			return o.contains(key) && o[key].is_string() ? o[key].get<std::string>().substr(0, max) : std::string();
		};
		auto number = [](const nlohmann::json& o, const char* key) {
			return o.contains(key) && o[key].is_number_unsigned() ? (std::uint32_t)o[key].get<std::uint64_t>() : 0u;
		};
		auto color = [&number](const nlohmann::json& o, const char* key) {
			const std::uint32_t n = number(o, key);
			return n ? (std::uint32_t)makeColor((Uint8)(n >> 24), (Uint8)(n >> 16), (Uint8)(n >> 8), (Uint8)n) : 0u;
		};
		const std::string mod = text(j, "mod", 64);
		auto picture = [&](const nlohmann::json& o, const char* key) {
			const std::string p = text(o, key, 256);
			return p.empty() ? p : SAMImages::resolve(mod, p);   // "" with a warning when this machine has none
		};
		c.name = text(j, "name", MAX_NAME);
		c.nameColor = color(j, "name_color");
		c.label = text(j, "label", MAX_LABEL);
		c.labelColor = color(j, "label_color");
		c.icon = picture(j, "icon");
		c.badge = picture(j, "badge");
		c.framePaint = number(j, "frame");
		c.framePicture = picture(j, "frame");
		if ( j.contains("rows") && j["rows"].is_array() )
		{
			for ( const auto& r : j["rows"] )
			{
				if ( r.is_object() && c.rows.size() < MAX_ROWS ) { c.rows.push_back({ picture(r, "icon"), text(r, "text", MAX_ROW), color(r, "color") }); }
			}
		}
		if ( j.contains("actions") && j["actions"].is_array() )
		{
			for ( const auto& a : j["actions"] ) { if ( a.is_string() ) { c.actions.push_back(a.get<std::string>().substr(0, 31)); } }
		}
		if ( j.contains("tooltip") && j["tooltip"].is_array() )
		{
			for ( const auto& line : j["tooltip"] )
			{
				if ( line.is_string() ) { c.tooltip += ( c.tooltip.empty() ? "" : "\n" ) + line.get<std::string>(); }
			}
		}
		if ( j.contains("weight") && j["weight"].is_number() ) { c.weight = std::min(100.0, std::max(0.0, j["weight"].get<double>())); }
		if ( j.contains("unbreakable") && j["unbreakable"].is_boolean() ) { c.unbreakable = j["unbreakable"].get<bool>(); }
		return c;
	}

	void put(std::uint32_t number, const Data& d)
	{
		++s_revision;
		s_custom.erase(number);
		if ( d.empty() ) { s_data.erase(number); return; }
		s_data[number] = d;
		const auto it = d.find(CUSTOM_KEY);
		if ( it == d.end() ) { return; }
		const nlohmann::json j = nlohmann::json::parse(it->second, nullptr, false);
		if ( !j.is_object() ) { return; }
		s_custom[number] = readCustom(j);
	}

	// "null" takes the kind away. The last one said about an item type counts.
	void setKind(const std::string& kind, const std::string& json)
	{
		++s_revision;
		s_kindJson.erase(std::remove_if(s_kindJson.begin(), s_kindJson.end(),
			[&kind](const std::pair<std::string, std::string>& k) { return k.first == kind; }), s_kindJson.end());
		if ( json != "null" ) { s_kindJson.emplace_back(kind, json); }
		s_kinds.clear();
		for ( const auto& k : s_kindJson )
		{
			const nlohmann::json j = nlohmann::json::parse(k.second, nullptr, false);
			std::set<int> types;
			if ( !j.is_object() || !SAMCatalog::itemTypes(k.first, types) ) { continue; }
			const SAMItemData::Custom c = readCustom(j);
			for ( const int type : types )
			{
				if ( items[type].category != SPELL_CAT ) { s_kinds[type] = c; }   // every spell a player knows is one item type
			}
		}
	}

	void clearKinds()
	{
		if ( s_kindJson.empty() ) { return; }
		++s_revision;
		s_kindJson.clear();
		s_kinds.clear();
	}

	std::string kindBody(const std::string& kind, const std::string& json)
	{
		SAMNet::Writer w;
		w.str8(kind);
		w.str16(json);
		return w.buf;
	}

	void toEveryone(std::uint8_t op, const std::string& body)
	{
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( !client_disconnected[c] && players[c] && !players[c]->isLocalPlayer() && SAMNet::peerHasSam(c) )
			{
				SAMNet::sendToClient(c, op, body);
			}
		}
	}

	// {"<number>": {"ns:key": value}}, in the save and online alike; an empty object takes a number away.
	bool absorb(const std::string& text)
	{
		const nlohmann::json all = nlohmann::json::parse(text, nullptr, false);
		if ( !all.is_object() ) { return false; }
		for ( auto it = all.begin(); it != all.end(); ++it )
		{
			if ( !it.value().is_object() ) { continue; }
			Data d;
			for ( auto kv = it.value().begin(); kv != it.value().end(); ++kv ) { d[kv.key()] = dump(kv.value()); }
			const std::uint32_t number = (std::uint32_t)std::strtoul(it.key().c_str(), nullptr, 10);
			put(number, d);
		}
		return true;
	}

	// Host: numbers that lost their last value this run, for hello(). A joiner does not simply drop
	// its table there (SAMNet::ForgetHook): it goes into their save.
	std::set<std::uint32_t> s_gone;

	void store(std::uint32_t number, const Data& d)
	{
		put(number, d);
		if ( multiplayer != SERVER ) { return; }
		if ( d.empty() ) { s_gone.insert(number); } else { s_gone.erase(number); }
		toEveryone(OP_DATA, dump({ { std::to_string(number), toObject(d) } }));
	}

	void onData(const std::string& b) { if ( multiplayer == CLIENT ) { absorb(b); } }

	void onKind(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::string kind = r.str8();
		const std::string json = r.str16();
		if ( r.ok && multiplayer == CLIENT ) { setKind(kind, json); }
	}

	void onLook(const std::string& b)
	{
		SAMNet::Reader r(b);
		const std::uint32_t uid = r.u32();
		const std::uint32_t number = r.u32();
		Item* item = r.ok && multiplayer == CLIENT ? uidToItem(uid) : nullptr;
		if ( !item ) { return; }   // used up or dropped meanwhile
		item->appearance = number;
		SAMMpInventory::afterOwnerWrite(item);
	}

	bool sendLook(int player, std::uint32_t ownerUid, std::uint32_t number)
	{
		SAMNet::Writer w;
		w.u32(ownerUid);
		w.u32(number);
		return SAMNet::sendToClient(player, OP_LOOK, w.buf);
	}

	// A player who joins, or whose channel was started over: what was on its way may be lost, so again.
	void hello(int player)
	{
		// Packed: a packet per item would swamp the bad connection that made the channel start over.
		nlohmann::json some = nlohmann::json::object();
		for ( const std::uint32_t number : s_gone ) { some[std::to_string(number)] = nlohmann::json::object(); }
		if ( !some.empty() ) { SAMNet::sendToClient(player, OP_DATA, dump(some)); some = nlohmann::json::object(); }
		std::size_t n = 0;
		for ( const auto& kv : s_data )
		{
			some[std::to_string(kv.first)] = toObject(kv.second);
			if ( ++n % 100 && n < s_data.size() ) { continue; }   // 100 items: 200 KB at most, and a message may be 256
			SAMNet::sendToClient(player, OP_DATA, dump(some));
			some = nlohmann::json::object();
		}
		for ( const auto& k : s_kindJson ) { SAMNet::sendToClient(player, OP_KIND, kindBody(k.first, k.second)); }
		for ( auto& kv : s_pending )
		{
			if ( kv.first.first == player && sendLook(player, kv.first.second, kv.second.number) ) { kv.second.tick = ticks; }
		}
	}

	// The host's table belongs to its character (SAMItemData::load); a joiner's is a copy.
	void onClear()
	{
		s_pending.clear();
		s_gone.clear();
		clearKinds();
		if ( multiplayer == CLIENT ) { s_data.clear(); s_custom.clear(); }
	}

	struct Hooks
	{
		Hooks()
		{
			SAMNet::onClientOp(OP_LOOK, &onLook);
			SAMNet::onClientOp(OP_DATA, &onData);
			SAMNet::onClientOp(OP_KIND, &onKind);
		}
	};
	Hooks s_hooks;
	SAMNet::ClearHook s_clearHook(&onClear);
	SAMNet::HelloHook s_helloHook(&hello);
	SAMNet::ForgetHook s_forgetHook(&clearKinds);   // hello() says them all again

	Item* itemFor(long long uid, const char* fn, int* holder = nullptr)
	{
		return SAMMpInventory::resolveItem(uid, SAMMpInventory::Use::Read, fn, holder);
	}

	std::uint32_t numberOf(long long uid, const Item* item)
	{
		int player = -1;
		std::uint32_t ownerUid = 0;
		if ( s_pending.empty() || !SAMNet::routeItem((std::uint32_t)uid, player, ownerUid) ) { return item->appearance; }
		const auto it = s_pending.find({ player, ownerUid });
		if ( it == s_pending.end() ) { return item->appearance; }
		if ( it->second.number == item->appearance || ticks - it->second.tick > 30 * TICKS_PER_SECOND )   // a channel starts over after 5 s; the item may be gone
		{
			s_pending.erase(it);
			return item->appearance;
		}
		return it->second.number;
	}
}

// Compile-time proof that every case in the switch below is an ItemType.
//
// This is not decoration. The previous version listed TOME_SPELL among the cases, and
// TOME_SPELL is a CATEGORY whose value is 14, so the guard protected item type 14 (a
// steel sword) and left every tome wide open: the exact opposite of its purpose. A
// switch over `int` takes either enum silently. This does not, so it cannot happen again.
template<typename T> constexpr bool samIsItemType(T) { return std::is_same<T, ItemType>::value; }
static_assert(samIsItemType(READABLE_BOOK) && samIsItemType(SCROLL_MAIL)
	&& samIsItemType(ENCHANTED_FEATHER) && samIsItemType(MAGICSTAFF_SCEPTER)
	&& samIsItemType(TOOL_PLAYER_LOOT_BAG) && samIsItemType(TOOL_SENTRYBOT)
	&& samIsItemType(TOOL_SPELLBOT) && samIsItemType(TOOL_GYROBOT)
	&& samIsItemType(TOOL_DUMMYBOT),
	"every case in appearanceIsGameplay must be an ItemType, not a Category");

// Types whose `appearance` carries gameplay state rather than a look. Writing it on any
// of these changes what the item IS, and appearance is persisted (scores.hpp:606), so
// the damage is permanent.
//
// DERIVED, not remembered: this list is every decode of `appearance` in the engine that
// is not the ordinary `% items[type].variations` cosmetic use. The previous version of
// this function listed TOME_SPELL as a case in a switch over ItemType; TOME_SPELL is a
// CATEGORY (items.hpp:584, value 14) and ItemType 14 is a sword, so it guarded swords
// and left every tome open. Tomes are matched by category here, which is what they are.
bool SAMItemData::appearanceIsGameplay(int type)
{
	if ( type < 0 || type >= NUM_ITEM_SLOTS ) { return false; }
	// A tome's appearance picks the spell it teaches (items.cpp:7449 % TOME_APPEARANCE_MAX).
	if ( items[type].category == TOME_SPELL ) { return true; }
	// A spell item's appearance IS the spell the player knows (spell.cpp:1961).
	if ( items[type].category == SPELL_CAT ) { return true; }
	switch ( type )
	{
		case READABLE_BOOK:            // % numbooks picks which book this is
		case SCROLL_MAIL:              // % 25 picks which letter
		case ENCHANTED_FEATHER:        // % ENCHANTED_FEATHER_MAX_DURABILITY: charges left
		case MAGICSTAFF_SCEPTER:       // % MAGICSTAFF_SCEPTER_CHARGE_MAX: charges left
		case TOOL_PLAYER_LOOT_BAG:     // owner in the low bits, contents keyed on the rest
		case TOOL_SENTRYBOT:           // the four bots encode HP (entity.cpp:31653)
		case TOOL_SPELLBOT:
		case TOOL_GYROBOT:
		case TOOL_DUMMYBOT:
			return true;
		default:
			return false;
	}
}

std::uint32_t SAMItemData::newNumber(const Item* item)
{
	static std::mt19937 rng{ std::random_device{}() };   // never the game's own dice
	std::uint32_t step = items[item->type].variations > 0 ? (std::uint32_t)items[item->type].variations : 1u;
	if ( items[item->type].category == SCROLL ) { step *= 840; }   // the label: % the number of labels it has (1 to 8)
	if ( item->type == FOOD_TIN ) { step *= 4096; }                // foodTinGetDescriptionIndices
	for ( ;; )
	{
		const std::uint32_t n = item->appearance % step + step * (1 + rng() % (0x3FFFFFFFu / step));
		if ( n != item->appearance && !s_data.count(n) && n != (std::uint32_t)MONSTER_ITEM_UNDROPPABLE_APPEARANCE
			&& n != (std::uint32_t)ITEM_TINKERING_APPEARANCE && n != (std::uint32_t)ITEM_GENERATED_QUIVER_APPEARANCE )
		{
			return n;
		}
	}
}

std::string SAMItemData::fullKey(const std::string& ns, const std::string& key)
{
	return key.find(':') == std::string::npos ? ns + ":" + key : key;
}

bool SAMItemData::set(long long uid, const std::string& key, const std::string& json, std::string& why)
{
	int holder = -1;
	Item* item = itemFor(uid, "sam_set_item_data", &holder);
	if ( !item ) { why = "no item with uid " + std::to_string(uid) + "."; return false; }
	if ( appearanceIsGameplay(item->type) || item->appearance == (Uint32)MONSTER_ITEM_UNDROPPABLE_APPEARANCE )
	{
		why = "the game keeps something of its own where the data would go (a tome, a book, a letter, a robot,"
			" a scepter, a feather, a loot bag, a spell, or gear a monster never drops).";
		return false;
	}
	int player = -1;
	std::uint32_t ownerUid = 0;
	const bool remote = SAMNet::routeItem((std::uint32_t)uid, player, ownerUid);
	if ( remote && !SAMNet::peerHasSam(player) ) { why = "player " + std::to_string(player) + "'s game does not run S.A.M."; return false; }

	const std::uint32_t number = numberOf(uid, item);
	const auto known = s_data.find(number);
	Data data = known == s_data.end() ? Data() : known->second;
	if ( json == "null" ) { data.erase(key); }
	else { data[key] = json; }
	if ( dump(toObject(data)).size() > MAX_ITEM_BYTES ) { why = "an item holds at most " + std::to_string(MAX_ITEM_BYTES) + " bytes of data."; return false; }
	if ( known == s_data.end() ? data.empty() : data == known->second ) { return true; }

	if ( known != s_data.end() && !item->shouldItemStack(holder >= 0 ? holder : 0, true) )
	{
		store(number, data);
		return true;
	}
	const std::uint32_t next = newNumber(item);
	if ( !data.empty() ) { store(next, data); }
	if ( remote )
	{
		if ( !sendLook(player, ownerUid, next) ) { why = "player " + std::to_string(player) + " could not be reached."; return false; }
		s_pending[{ player, ownerUid }] = Pending{ next, ticks };
	}
	item->appearance = next;
	return true;
}

std::string SAMItemData::get(long long uid, const std::string& key)
{
	const Item* item = itemFor(uid, "sam_get_item_data");
	if ( !item ) { return ""; }
	const auto it = s_data.find(numberOf(uid, item));
	if ( it == s_data.end() ) { return ""; }
	const auto v = it->second.find(key);
	return v == it->second.end() ? "" : v->second;
}

bool SAMItemData::holds(const Item* item, const std::string& key)
{
	const auto it = item && !appearanceIsGameplay(item->type) ? s_data.find(item->appearance) : s_data.end();
	return it != s_data.end() && it->second.count(key) > 0;
}

const SAMItemData::Custom* SAMItemData::custom(const Item* item)
{
	if ( !item ) { return nullptr; }
	if ( !s_custom.empty() )
	{
		const auto it = s_custom.find(item->appearance);
		if ( it != s_custom.end() && !appearanceIsGameplay(item->type) ) { return &it->second; }
	}
	if ( s_kinds.empty() ) { return nullptr; }
	const auto kind = s_kinds.find((int)item->type);
	return kind == s_kinds.end() ? nullptr : &kind->second;
}

std::uint32_t SAMItemData::revision() { return s_revision; }

// The options as they are kept: only what changes something. "null" when that is nothing at all.
static bool customJson(const std::string& ns, const SamValue& opts, std::string& out, std::string& why)
{
	out = "null";
	if ( opts.isNil() ) { return true; }
	static const std::set<std::string> known = { "name", "name_color", "rows", "tooltip", "label", "label_color",
		"frame", "icon", "badge", "actions", "weight", "unbreakable" };
	if ( !opts.isMap() ) { why = "the options must be a table."; return false; }
	for ( const auto& kv : opts.map )
	{
		std::string k = kv.first;
		for ( char& c : k ) { c = (char)std::tolower((unsigned char)c); }
		if ( known.count(k) ) { continue; }
		why = "there is no option \"" + kv.first + "\"; it takes";
		for ( const std::string& o : known ) { why += ( o == *known.begin() ? " " : ", " ) + o; }
		why += ".";
		return false;
	}
	nlohmann::json j = nlohmann::json::object();
	bool pictures = false;
	auto line = [&](const SamValue& from, const char* key, std::size_t max, nlohmann::json& to) {
		if ( from.wrongType(key, SamValue::Type::Str) ) { why = std::string(key) + " must be a string."; return false; }
		const std::string s = from.str(key, "");
		if ( s.size() > max || s.find('\n') != std::string::npos ) { why = std::string(key) + " must be one line of at most " + std::to_string(max) + " bytes."; return false; }
		if ( !s.empty() ) { to[key] = s; }
		return true;
	};
	auto color = [&](const SamValue& from, const char* key, nlohmann::json& to) {
		if ( from.wrongType(key, SamValue::Type::Num) || from.whole(key, 0) < 0 || from.whole(key, 0) > 0xFFFFFFFFLL )
		{
			why = std::string(key) + " must be a colour (0xRRGGBBAA).";
			return false;
		}
		if ( const long long c = from.whole(key, 0) ) { to[key] = (std::uint64_t)c; }
		return true;
	};
	auto picture = [&](const SamValue& from, const char* key, nlohmann::json& to) {
		if ( !line(from, key, 256, to) ) { return false; }
		if ( !to.contains(key) ) { return true; }
		pictures = true;
		if ( !SAMImages::resolve(ns, to[key].get<std::string>()).empty() ) { return true; }
		why = std::string(key) + ": the picture '" + to[key].get<std::string>() + "' was not found.";
		return false;
	};
	if ( !line(opts, "name", MAX_NAME, j) || !color(opts, "name_color", j) || !line(opts, "label", MAX_LABEL, j)
		|| !color(opts, "label_color", j) || !picture(opts, "icon", j) || !picture(opts, "badge", j) ) { return false; }
	if ( const SamValue* f = opts.get("frame") )
	{
		if ( !( f->isNumber() ? color(opts, "frame", j) : picture(opts, "frame", j) ) ) { return false; }
		if ( f->type == SamValue::Type::Str && j.contains("frame") )
		{
			const Image* img = Image::get(SAMImages::resolve(ns, f->s).c_str());
			if ( !img || img->getWidth() < 40 || img->getHeight() < 60 ) { why = "the frame picture must be at least 40 by 60 pixels."; return false; }
		}
	}
	if ( const SamValue* rows = opts.get("rows") )
	{
		if ( rows->type != SamValue::Type::Arr && !rows->isNil() ) { why = "rows must be a list."; return false; }
		if ( rows->arr.size() > MAX_ROWS ) { why = "an item has at most " + std::to_string(MAX_ROWS) + " rows."; return false; }
		for ( const SamValue& row : rows->arr )
		{
			SamValue r = row;
			if ( row.type == SamValue::Type::Str ) { r = SamValue::object(); r.set("text", row); }
			nlohmann::json o = nlohmann::json::object();
			if ( !r.isMap() ) { why = "a row must be a string or a table { icon, text, color }."; return false; }
			for ( const auto& kv : r.map ) { if ( kv.first != "icon" && kv.first != "text" && kv.first != "color" ) { why = "a row has no \"" + kv.first + "\"; it takes icon, text and color."; return false; } }
			if ( !picture(r, "icon", o) || !line(r, "text", MAX_ROW, o) || !color(r, "color", o) ) { why = "a row's " + why; return false; }
			j["rows"].push_back(o);
		}
	}
	if ( const SamValue* actions = opts.get("actions") )
	{
		if ( actions->type != SamValue::Type::Arr && !actions->isNil() ) { why = "actions must be a list of strings."; return false; }
		for ( const SamValue& a : actions->arr )
		{
			if ( a.type != SamValue::Type::Str || a.s.empty() || a.s.size() > 31 ) { why = "actions must be a list of strings of at most 31 bytes."; return false; }
			j["actions"].push_back(a.s);
		}
	}
	if ( const SamValue* t = opts.get("tooltip") )
	{
		nlohmann::json lines = nlohmann::json::array();
		if ( t->type == SamValue::Type::Str ) { lines.push_back(t->s); }
		else if ( t->type == SamValue::Type::Arr )
		{
			for ( const SamValue& line : t->arr )
			{
				if ( line.type != SamValue::Type::Str ) { why = "tooltip must be a string or a list of strings."; return false; }
				lines.push_back(line.s);
			}
		}
		else if ( !t->isNil() ) { why = "tooltip must be a string or a list of strings."; return false; }
		if ( !lines.empty() ) { j["tooltip"] = lines; }
	}
	if ( opts.wrongType("weight", SamValue::Type::Num) ) { why = "weight must be a number (1 is the item's own)."; return false; }
	const double weight = opts.real("weight", 1.0);
	if ( !(weight >= 0.0 && weight <= 100.0) ) { why = "weight must be 0 to 100 times the item's own."; return false; }
	if ( weight != 1.0 ) { j["weight"] = weight; }
	if ( opts.wrongType("unbreakable", SamValue::Type::Bool) ) { why = "unbreakable must be true or false."; return false; }
	if ( opts.flag("unbreakable", false) ) { j["unbreakable"] = true; }
	if ( pictures ) { j["mod"] = ns; }   // every machine finds them in its own copy of that mod
	if ( !j.empty() ) { out = dump(j); }
	return true;
}

bool SAMItemData::customize(const std::string& ns, long long uid, const SamValue& opts, std::string& why)
{
	std::string json;
	return customJson(ns, opts, json, why) && set(uid, CUSTOM_KEY, json, why);
}

bool SAMItemData::customizeKind(const std::string& ns, const std::string& kind, const SamValue& opts, std::string& why)
{
	std::string json, name = kind;
	for ( char& c : name ) { c = (char)std::tolower((unsigned char)c); }
	std::set<int> types;
	if ( name.size() > 255 || !SAMCatalog::itemTypes(name, types) ) { why = "there is no item or category '" + kind + "'."; return false; }
	if ( !customJson(ns, opts, json, why) ) { return false; }
	if ( json.size() > MAX_ITEM_BYTES ) { why = "the options are over " + std::to_string(MAX_ITEM_BYTES) + " bytes."; return false; }
	setKind(name, json);
	if ( multiplayer == SERVER ) { toEveryone(OP_KIND, kindBody(name, json)); }
	return true;
}

bool SAMItemData::any() { return !s_data.empty(); }

bool SAMItemData::has(std::uint32_t appearance) { return !s_data.empty() && s_data.count(appearance) > 0; }

bool SAMItemData::same(std::uint32_t a, std::uint32_t b)
{
	if ( a == b || s_data.empty() ) { return true; }
	const auto ia = s_data.find(a), ib = s_data.find(b);
	if ( ia == s_data.end() || ib == s_data.end() ) { return ia == ib; }
	return ia->second == ib->second;
}

std::string SAMItemData::save(const std::set<std::uint32_t>& used)
{
	nlohmann::json all = nlohmann::json::object();
	for ( const std::uint32_t number : used )
	{
		const auto it = s_data.find(number);
		if ( it != s_data.end() ) { all[std::to_string(number)] = toObject(it->second); }
	}
	return all.empty() ? "" : dump(all);
}

void SAMItemData::load(const std::string& json)
{
	s_data.clear();
	s_custom.clear();
	s_pending.clear();
	++s_revision;
	if ( !json.empty() && !absorb(json) ) { SAM_WARN("ITEMS", "What mods wrote on this save's items cannot be read, so it is lost."); }
}
