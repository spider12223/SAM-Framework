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

#include <map>
#include <random>
#include <unordered_map>
#include <utility>

namespace
{
	constexpr std::uint8_t OP_LOOK = SAMNet::Op::InventoryFirst + 1;
	constexpr std::uint8_t OP_DATA = SAMNet::Op::InventoryFirst + 2;
	constexpr std::size_t MAX_NAME = 64;
	constexpr std::size_t MAX_ITEM_BYTES = 1024;   // it all travels online and into the save

	const char* const CUSTOM_KEY = "sam:custom";   // sam_customize_item keeps its own here, as data like any other

	using Data = std::map<std::string, std::string>;   // "ns:key" -> JSON
	// shortcut: a pile written on over and over leaves its old numbers here until the save is loaded
	// again; prune at the floor change if a mod ever writes on arrows by the thousand.
	std::unordered_map<std::uint32_t, Data> s_data;
	std::unordered_map<std::uint32_t, SAMItemData::Custom> s_custom;   // CUSTOM_KEY of the above, read once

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

	void put(std::uint32_t number, const Data& d)
	{
		s_custom.erase(number);
		if ( d.empty() ) { s_data.erase(number); return; }
		s_data[number] = d;
		const auto it = d.find(CUSTOM_KEY);
		if ( it == d.end() ) { return; }
		const nlohmann::json j = nlohmann::json::parse(it->second, nullptr, false);
		if ( !j.is_object() ) { return; }
		// From another machine or a save file: every type is checked again.
		SAMItemData::Custom c;
		if ( j.contains("name") && j["name"].is_string() ) { c.name = j["name"].get<std::string>().substr(0, MAX_NAME); }
		if ( j.contains("tooltip") && j["tooltip"].is_array() )
		{
			for ( const auto& line : j["tooltip"] )
			{
				if ( line.is_string() ) { c.tooltip += ( c.tooltip.empty() ? "" : "\n" ) + line.get<std::string>(); }
			}
		}
		if ( j.contains("weight") && j["weight"].is_number() ) { c.weight = std::min(100.0, std::max(0.0, j["weight"].get<double>())); }
		if ( j.contains("unbreakable") && j["unbreakable"].is_boolean() ) { c.unbreakable = j["unbreakable"].get<bool>(); }
		s_custom[number] = c;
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
		const std::string body = dump({ { std::to_string(number), toObject(d) } });
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( !client_disconnected[c] && players[c] && !players[c]->isLocalPlayer() && SAMNet::peerHasSam(c) )
			{
				SAMNet::sendToClient(c, OP_DATA, body);
			}
		}
	}

	void onData(const std::string& b) { if ( multiplayer == CLIENT ) { absorb(b); } }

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
			if ( ++n % 100 && n < s_data.size() ) { continue; }   // 100 items: 100 KB at most, and a message may be 256
			SAMNet::sendToClient(player, OP_DATA, dump(some));
			some = nlohmann::json::object();
		}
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
		if ( multiplayer == CLIENT ) { s_data.clear(); s_custom.clear(); }
	}

	struct Hooks
	{
		Hooks()
		{
			SAMNet::onClientOp(OP_LOOK, &onLook);
			SAMNet::onClientOp(OP_DATA, &onData);
		}
	};
	Hooks s_hooks;
	SAMNet::ClearHook s_clearHook(&onClear);
	SAMNet::HelloHook s_helloHook(&hello);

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

const SAMItemData::Custom* SAMItemData::custom(const Item* item)
{
	if ( s_custom.empty() || !item ) { return nullptr; }
	const auto it = s_custom.find(item->appearance);
	return it == s_custom.end() || appearanceIsGameplay(item->type) ? nullptr : &it->second;
}

bool SAMItemData::customize(long long uid, const SamValue& opts, std::string& why)
{
	if ( opts.isNil() ) { return set(uid, CUSTOM_KEY, "null", why); }
	if ( !opts.isMap() ) { why = "the options must be a table { name, tooltip, weight, unbreakable }."; return false; }
	for ( const auto& kv : opts.map )
	{
		std::string k = kv.first;
		for ( char& c : k ) { c = (char)std::tolower((unsigned char)c); }
		if ( k != "name" && k != "tooltip" && k != "weight" && k != "unbreakable" ) { why = "there is no option \"" + kv.first + "\"; it takes name, tooltip, weight and unbreakable."; return false; }
	}
	nlohmann::json j = nlohmann::json::object();
	if ( opts.wrongType("name", SamValue::Type::Str) ) { why = "name must be a string."; return false; }
	const std::string name = opts.str("name", "");
	if ( name.size() > MAX_NAME || name.find('\n') != std::string::npos ) { why = "name must be one line of at most " + std::to_string(MAX_NAME) + " bytes."; return false; }
	if ( !name.empty() ) { j["name"] = name; }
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
	return set(uid, CUSTOM_KEY, j.empty() ? "null" : dump(j), why);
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
	if ( !json.empty() && !absorb(json) ) { SAM_WARN("ITEMS", "What mods wrote on this save's items cannot be read, so it is lost."); }
}
