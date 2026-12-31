/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_carry.cpp
	Desc: more rows in the backpack, stashes with a name, extra rings. See sam_carry.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_carry.hpp"

#include "sam_event.hpp"
#include "sam_items.hpp"
#include "sam_logger.hpp"
#include "sam_mp_entities.hpp"
#include "sam_mp_inventory.hpp"
#include "sam_net.hpp"
#include "sam_value.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "items.hpp"
#include "player.hpp"
#include "net.hpp"
#include "collision.hpp"
#include "engine/audio/sound.hpp"
#include "interface/interface.hpp"   // openedChest
#include "mod_tools.hpp"             // numCurrentModsLoaded
#include "ui/Frame.hpp"

#include <algorithm>
#include <map>
#include <sstream>
#include <vector>

namespace
{
	constexpr std::uint8_t OP_ROOM = SAMNet::Op::EntityFirst + 11;

	struct Room
	{
		int rows = 0;
		int rings = 0;
		std::vector<Uint32> worn;                 // uids in this machine's own player's backpack
		std::vector<std::pair<int, int>> saved;   // backpack squares a savegame says are worn, until they are looked up
		std::vector<std::pair<Uint32, int>> told; // watch(): uid and type the events were fired for
	};
	Room s_room[MAXPLAYERS];

	struct Stash
	{
		list_t items{ nullptr, nullptr };
		std::vector<std::string> kept;   // saved lines of items whose mod is not on
	};
	std::map<std::string, Stash> s_stashes;
	std::map<Uint32, std::string> s_names;   // chest uid -> stash name, this floor

	bool isPlayer(int p) { return p >= 0 && p < MAXPLAYERS && players[p] && stats[p]; }

	std::string roomBody(int p)
	{
		SAMNet::Writer w;
		w.u8((std::uint8_t)p);
		w.u8((std::uint8_t)s_room[p].rows);
		w.u8((std::uint8_t)s_room[p].rings);
		return w.buf;
	}

	void sendRoom(int p)
	{
		if ( multiplayer != SERVER ) { return; }
		for ( int c = 1; c < MAXPLAYERS; ++c )
		{
			if ( client_disconnected[c] || !players[c] || players[c]->isLocalPlayer() || !SAMNet::peerHasSam(c) ) { continue; }
			SAMNet::sendToClient(c, OP_ROOM, roomBody(p));
		}
	}

	void onRoom(const std::string& b)
	{
		SAMNet::Reader r(b);
		const int p = r.u8(), rows = r.u8(), rings = r.u8();
		if ( !r.ok || multiplayer != CLIENT || p >= MAXPLAYERS || rows > SAMCarry::MAX_ROWS || rings > SAMCarry::MAX_RINGS ) { return; }
		s_room[p].rows = rows;
		s_room[p].rings = rings;
	}

	void hello(int player)
	{
		for ( int p = 0; p < MAXPLAYERS; ++p ) { SAMNet::sendToClient(player, OP_ROOM, roomBody(p)); }
	}

	struct Hooks { Hooks() { SAMNet::onClientOp(OP_ROOM, &onRoom); } };
	Hooks s_hooks;
	SAMNet::HelloHook s_helloHook(&hello);

	// ---------------------------------------------------------------- extra rings

	// Calls `each` for every extra ring `p` wears, in this machine's backpack or the host's copy of theirs.
	template <class F> void eachExtra(int p, F each)
	{
		Room& r = s_room[p];
		if ( !r.rings ) { return; }
		int left = r.rings;
		if ( !players[p]->isLocalPlayer() )
		{
			for ( Item* it : SAMMpInventory::extraRings(p) ) { if ( left-- > 0 ) { each(it); } }
			return;
		}
		// The ring slot took it: it is no extra ring any more.
		if ( stats[p]->ring ) { r.worn.erase(std::remove(r.worn.begin(), r.worn.end(), stats[p]->ring->uid), r.worn.end()); }
		if ( r.worn.empty() && r.saved.empty() ) { return; }
		for ( node_t* n = stats[p]->inventory.first; n; n = n->next )
		{
			Item* it = (Item*)n->element;
			if ( !it || it == stats[p]->ring || it->status == BROKEN || items[it->type].item_slot != EQUIPPABLE_IN_SLOT_RING ) { continue; }
			const auto square = std::find(r.saved.begin(), r.saved.end(), std::make_pair((int)it->x, (int)it->y));
			if ( square != r.saved.end() ) { r.saved.erase(square); r.worn.push_back(it->uid); }
			if ( left > 0 && std::find(r.worn.begin(), r.worn.end(), it->uid) != r.worn.end() ) { --left; each(it); }
		}
	}

	int playerOf(const Stat* s)
	{
		for ( int p = 0; p < MAXPLAYERS; ++p ) { if ( stats[p] == s ) { return players[p] ? p : -1; } }
		return -1;
	}

	// ---------------------------------------------------------------- stashes in a savegame

	std::vector<std::string> split(const std::string& text, char by)
	{
		std::vector<std::string> out;
		std::stringstream in(text);
		for ( std::string part; std::getline(in, part, by); ) { out.push_back(part); }
		return out;
	}

	// stash|name|item|status|beatitude|count|appearance|identified|x|y
	void loadStashed(const std::string& line, const std::vector<std::string>& f)
	{
		Stash& s = s_stashes[f[1]];
		const bool modItem = f[2].find(':') != std::string::npos;
		const int type = modItem ? SAMItems::itemIdForIdString(f[2]) : std::atoi(f[2].c_str());
		if ( type < 0 || (!modItem && type >= NUMITEMS) )
		{
			s.kept.push_back(line);
			SAM_WARN("WORLD", "The stash [" + f[1] + "] keeps an item of a mod that is not on: " + f[2] + ". It comes back when the mod is on.");
			return;
		}
		Item* it = newItem((ItemType)type, (Status)std::atoi(f[3].c_str()), (Sint16)std::atoi(f[4].c_str()), (Sint16)std::atoi(f[5].c_str()),
			(Uint32)std::strtoul(f[6].c_str(), nullptr, 10), f[7] == "1", &s.items);
		it->x = std::atoi(f[8].c_str());
		it->y = std::atoi(f[9].c_str());
	}

	void forget()
	{
		for ( auto& kv : s_stashes ) { list_FreeAll(&kv.second.items); }
		s_stashes.clear();
		s_names.clear();
		for ( Room& r : s_room ) { r = Room(); }
	}
}

int SAMCarry::rows(int player) { return player < 0 || player >= MAXPLAYERS ? 0 : s_room[player].rows; }
int SAMCarry::extraRings(int player) { return player < 0 || player >= MAXPLAYERS ? 0 : s_room[player].rings; }

namespace
{
	bool setRoom(int player, int Room::* which, int value, int most, const char* what, std::string& why)
	{
		if ( multiplayer == CLIENT ) { why = "host only."; return false; }
		if ( !isPlayer(player) || client_disconnected[player] ) { why = "there is no player " + std::to_string(player) + "."; return false; }
		if ( value < 0 || value > most ) { why = std::string(what) + " must be 0 to " + std::to_string(most) + "."; return false; }
		if ( s_room[player].*which != value )
		{
			s_room[player].*which = value;
			sendRoom(player);
		}
		return true;
	}
}
bool SAMCarry::setRows(int player, int rows, std::string& why) { return setRoom(player, &Room::rows, rows, MAX_ROWS, "the rows", why); }
bool SAMCarry::setExtraRings(int player, int count, std::string& why) { return setRoom(player, &Room::rings, count, MAX_RINGS, "the rings", why); }

int SAMCarry::rowsUnderGrid(int player, int cloak)
{
	const int own = rows(player);
	if ( !own ) { return cloak; }
	return std::min(cloak + own, players[player]->bUseCompactGUIHeight() ? SPLIT_ROWS : MAX_ROWS);
}

// The game's picture is 226 x 102 and has two rows: a top edge of 8, two times 40, a bottom edge of 14.
// Any other height is put together from its first row, its second as often as needed, and the bottom.
void SAMCarry::drawBag(Frame& bag, int rows)
{
	auto* whole = bag.findImage("inventory backpack img");
	if ( !whole ) { return; }
	const bool own = rows > 0 && rows != 2;
	whole->disabled = own;
	int y = 0;
	const auto part = [&](const std::string& name, int from, int height, bool on)
	{
		auto* img = bag.findImage(name.c_str());
		if ( img ) { img->disabled = !on; }
		if ( !on ) { return; }
		if ( !img ) { img = bag.addImage(SDL_Rect{ 0, 0, whole->pos.w, height }, whole->color, whole->path.c_str(), name.c_str()); }
		img->pos.y = y;
		img->section = SDL_Rect{ 0, from, whole->pos.w, height };
		y += height;
	};
	part("sam bag top", 0, 48, own);
	for ( int i = 1; i < MAX_ROWS; ++i ) { part("sam bag row " + std::to_string(i), 48, 40, own && i < rows); }
	part("sam bag bottom", 88, 14, own);
	SDL_Rect size = bag.getSize();
	size.h = own ? y : whole->pos.h;
	bag.setSize(size);
}

std::uint32_t SAMCarry::spawnChest(int tileX, int tileY, const SamValue& opts, std::string& why)
{
	if ( multiplayer == CLIENT ) { why = "host only."; return 0; }
	if ( !opts.onlyKeys({ "loot", "locked", "facing" }, why) ) { return 0; }
	const std::string tile = "tile (" + std::to_string(tileX) + "," + std::to_string(tileY) + ") ";
	if ( !map.tiles || tileX < 0 || tileY < 0 || tileX >= (int)map.width || tileY >= (int)map.height ) { why = tile + "is outside the map."; return 0; }
	const int at = tileY * MAPLAYERS + tileX * MAPLAYERS * map.height;
	if ( map.tiles[OBSTACLELAYER + at] || !map.tiles[at] ) { why = tile + "is a wall or has no floor."; return 0; }

	Entity* chest = summonChest(tileX * 16, tileY * 16, !opts.flag("loot", false));
	Entity* lid = chest ? uidToEntity(chest->parent) : nullptr;
	if ( !lid || entityInsideSomething(chest) )
	{
		why = tile + "is taken.";
		if ( lid ) { list_RemoveNode(lid->mynode); }
		if ( chest ) { list_RemoveNode(chest->mynode); }
		return 0;
	}
	chest->chestLocked = opts.flag("locked", false) ? 100 : 0;   // actChest rolls it as a chance
	chest->yaw = lid->yaw = opts.real("facing", 0.0);
	lid->x = chest->x - 3 * cos(chest->yaw);
	lid->y = chest->y - 3 * sin(chest->yaw);
	TileEntityList.addEntity(*chest);   // what asks "is this tile free?" later in this tick sees it
	TileEntityList.addEntity(*lid);
	SAMMpEntities::adopt(chest, SAMMpEntities::Kind::Chest, 0);
	SAMMpEntities::adopt(lid, SAMMpEntities::Kind::Chest, 1);
	return chest->getUID();
}

list_t* SAMCarry::stash(const Entity* chest)
{
	const auto named = chest && !s_names.empty() ? s_names.find(chest->getUID()) : s_names.end();
	return named == s_names.end() ? &stats[0]->void_chest_inventory : &s_stashes[named->second].items;
}

list_t* SAMCarry::stashOpenBy(int player)
{
	const Entity* chest = player >= 0 && player < MAXPLAYERS ? openedChest[player] : nullptr;
	return stash(chest && chest->chestVoidState != 0 ? chest : nullptr);
}

unsigned char SAMCarry::newPage()
{
	static unsigned char page = 0;
	if ( Mods::numCurrentModsLoaded <= 0 ) { return 0; }
	page = page == 255 ? 1 : page + 1;
	return page;
}

bool SAMCarry::nameStash(Entity& chest, const std::string& name, std::string& why)
{
	if ( name.size() > 64 || name.find_first_of("|\r\n") != std::string::npos ) { why = "a stash name has at most 64 characters, and no | or line break."; return false; }
	const auto was = s_names.find(chest.getUID());
	const std::string before = was == s_names.end() ? std::string() : was->second;
	if ( name == before ) { return true; }

	if ( name.empty() ) { s_names.erase(chest.getUID()); } else { s_names[chest.getUID()] = name; }
	int looking = -1;
	for ( int p = 0; p < MAXPLAYERS; ++p ) { if ( openedChest[p] == &chest ) { looking = p; } }
	if ( looking < 0 || chest.chestVoidState == 0 ) { return true; }

	list_t* items = stash(&chest);
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( p == looking || !openedChest[p] || openedChest[p]->chestVoidState == 0 || stash(openedChest[p]) != items ) { continue; }
		if ( before.empty() ) { s_names.erase(chest.getUID()); } else { s_names[chest.getUID()] = before; }
		why = "player " + std::to_string(p) + " has that stash open.";
		return false;
	}
	if ( players[looking]->isLocalPlayer() )
	{
		players[looking]->inventoryUI.chestGUI.openChest(true);
		return true;
	}
	// As actChest opens it for a joiner.
	const auto send = [looking](int length)
	{
		net_packet->address.host = net_clients[looking - 1].host;
		net_packet->address.port = net_clients[looking - 1].port;
		net_packet->len = length;
		sendPacketSafe(net_sock, -1, net_packet, looking - 1);
	};
	strcpy((char*)net_packet->data, "CHST");
	SDLNet_Write32((Uint32)chest.getUID(), &net_packet->data[4]);
	net_packet->data[8] = 1;
	const unsigned char page = newPage();
	net_packet->data[9] = page;
	send(10);
	for ( node_t* n = items->first; n; n = n->next )
	{
		const Item* it = (const Item*)n->element;
		strcpy((char*)net_packet->data, "CITM");
		SDLNet_Write32((Uint32)it->type, &net_packet->data[4]);
		SDLNet_Write32((Uint32)it->status, &net_packet->data[8]);
		SDLNet_Write32((Uint32)it->beatitude, &net_packet->data[12]);
		SDLNet_Write32((Uint32)it->count, &net_packet->data[16]);
		SDLNet_Write32((Uint32)it->appearance, &net_packet->data[20]);
		net_packet->data[24] = it->identified;
		net_packet->data[25] = 1;
		net_packet->data[26] = (Sint8)it->x;
		net_packet->data[27] = (Sint8)it->y;
		net_packet->data[28] = page;
		send(29);
	}
	return true;
}

SAMCarry::Rings SAMCarry::rings(const Stat* s)
{
	Rings out;
	if ( !s ) { return out; }
	if ( s->ring ) { out.ring[out.count++] = s->ring; }
	const int p = playerOf(s);
	if ( p >= 0 ) { eachExtra(p, [&out](Item* it) { out.ring[out.count++] = it; }); }
	return out;
}

Item* SAMCarry::ring(const Stat* s, int type)
{
	for ( Item* it : rings(s) ) { if ( it->type == type ) { return it; } }
	return nullptr;
}

bool SAMCarry::isExtraRing(const Item* item, int player)
{
	bool found = false;
	if ( item && isPlayer(player) ) { eachExtra(player, [&](Item* it) { found = found || it == item; }); }
	return found;
}

bool SAMCarry::useRing(Item& item, int player)
{
	if ( !isPlayer(player) || !players[player]->isLocalPlayer() || !s_room[player].rings
		|| items[item.type].item_slot != EQUIPPABLE_IN_SLOT_RING || !item.node || item.node->list != &stats[player]->inventory ) { return false; }
	Stat* s = stats[player];
	std::vector<Uint32>& worn = s_room[player].worn;

	std::vector<Uint32> now;
	eachExtra(player, [&now](Item* it) { now.push_back(it->uid); });
	const auto mine = std::find(now.begin(), now.end(), item.uid);
	const bool takeOff = mine != now.end();
	if ( takeOff )
	{
		if ( !item.canUnequip(s) )
		{
			messagePlayer(player, MESSAGE_EQUIPMENT, Language::get(shouldInvertEquipmentBeatitude(s) && item.beatitude > 0 ? 3217 : 1089), item.getName());
			playSoundPlayer(player, 90, 64);
			return true;
		}
		now.erase(mine);
	}
	else
	{
		if ( !s->ring || s->ring == &item || (int)now.size() >= s_room[player].rings ) { return false; }   // the ring slot's own
		now.push_back(item.uid);
		if ( players[player]->entity ) { playSoundEntityLocal(players[player]->entity, 33 + local_rng.rand() % 2, 64); }
	}
	worn = now;
	messagePlayer(player, MESSAGE_EQUIPMENT, Language::get(takeOff ? 1091 : 1090), item.description());
	return true;
}

void SAMCarry::onFloorChange()
{
	s_names.clear();
	// The game takes a player's ducks out of its own void chests at every floor (actPlayer).
	for ( auto& kv : s_stashes )
	{
		for ( node_t* n = kv.second.items.first, *next = nullptr; n; n = next )
		{
			next = n->next;
			if ( ((const Item*)n->element)->type == TOOL_DUCK ) { list_RemoveNode(n); }
		}
	}
}

void SAMCarry::watch(int player)
{
	if ( !isPlayer(player) ) { return; }
	auto& told = s_room[player].told;
	if ( !s_room[player].rings && told.empty() ) { return; }
	std::vector<std::pair<Uint32, int>> now;
	eachExtra(player, [&now](Item* it) { now.push_back(std::make_pair(it->uid, (int)it->type)); });
	if ( now == told ) { return; }
	const auto before = told;
	told = now;
	const auto fire = [player](const char* name, int type)
	{
		SamEvent ev(name);
		ev.i("player", player).i("item_type", type).s("slot", "ring");
		ev.fire();
	};
	for ( const auto& r : before ) { if ( std::find(now.begin(), now.end(), r) == now.end() ) { fire("player.on_unequip", r.second); } }
	for ( const auto& r : now ) { if ( std::find(before.begin(), before.end(), r) == before.end() ) { fire("player.on_equip", r.second); } }
}

std::string SAMCarry::save()
{
	std::ostringstream out;
	for ( int p = 0; p < MAXPLAYERS; ++p )
	{
		if ( s_room[p].rows || s_room[p].rings ) { out << "room|" << p << '|' << s_room[p].rows << '|' << s_room[p].rings << '\n'; }
		if ( isPlayer(p) && players[p]->isLocalPlayer() )
		{
			eachExtra(p, [&out, p](Item* it) { out << "worn|" << p << '|' << it->x << '|' << it->y << '\n'; });
		}
	}
	for ( const auto& kv : s_stashes )
	{
		for ( const node_t* n = kv.second.items.first; n; n = n->next )
		{
			const Item* it = (const Item*)n->element;
			const SAMItemDef* def = SAMItems::getItem(it->type);
			out << "stash|" << kv.first << '|' << (def ? def->id : std::to_string((int)it->type)) << '|' << (int)it->status << '|' << it->beatitude
				<< '|' << it->count << '|' << it->appearance << '|' << (int)it->identified << '|' << it->x << '|' << it->y << '\n';
		}
		for ( const std::string& line : kv.second.kept ) { out << line << '\n'; }
	}
	return out.str();
}

void SAMCarry::load(const std::string& text)
{
	forget();
	for ( const std::string& line : split(text, '\n') )
	{
		const auto f = split(line, '|');
		if ( f.empty() ) { continue; }
		if ( f[0] == "stash" && f.size() == 10 ) { loadStashed(line, f); continue; }
		const int p = f.size() == 4 ? std::atoi(f[1].c_str()) : -1;
		if ( p < 0 || p >= MAXPLAYERS ) { continue; }
		const int a = std::atoi(f[2].c_str()), b = std::atoi(f[3].c_str());
		if ( f[0] == "room" ) { s_room[p].rows = std::max(0, std::min(a, MAX_ROWS)); s_room[p].rings = std::max(0, std::min(b, MAX_RINGS)); }
		if ( f[0] == "worn" ) { s_room[p].saved.push_back(std::make_pair(a, b)); }
	}
}

void SAMCarry::itemNumbers(std::set<std::uint32_t>& used)
{
	for ( const auto& kv : s_stashes )
	{
		for ( const node_t* n = kv.second.items.first; n; n = n->next ) { used.insert(((const Item*)n->element)->appearance); }
		for ( const std::string& line : kv.second.kept ) { used.insert((std::uint32_t)std::strtoul(split(line, '|')[6].c_str(), nullptr, 10)); }
	}
}
