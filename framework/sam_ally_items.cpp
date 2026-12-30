/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_ally_items.cpp
	Desc: gear on allies. See sam_ally_items.hpp.

-------------------------------------------------------------------------------*/

// Must precede every include.
#ifndef NOMINMAX
#define NOMINMAX
#endif

#include "sam_ally_items.hpp"
#include "sam_party.hpp"
#include "sam_mp_inventory.hpp"
#include "sam_event.hpp"
#include "sam_items.hpp"
#include "sam_net.hpp"
#include "sam_logger.hpp"

#include "main.hpp"
#include "game.hpp"
#include "stat.hpp"
#include "entity.hpp"
#include "monster.hpp"
#include "items.hpp"
#include "mod_tools.hpp"   // ItemTooltips: the vanilla item names
#include "player.hpp"
#include "engine/audio/sound.hpp"
#include "interface/interface.hpp"   // GenericGUIMenu: what each scroll works on

#include <algorithm>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <vector>

static const char* MOD = "ALLYITEMS";

namespace
{
	// The worn slots, in the order they are listed.
	const char* const SLOT_NAMES[] = { "helmet", "breastplate", "gloves", "shoes", "shield", "weapon", "cloak", "amulet", "ring", "mask" };

	// The Stat pointer for a slot name, or nullptr for a name that is not a slot.
	Item** slotPointer(Stat* s, const std::string& slot)
	{
		if ( !s ) { return nullptr; }
		if ( slot == "helmet" ) { return &s->helmet; }
		if ( slot == "breastplate" ) { return &s->breastplate; }
		if ( slot == "gloves" ) { return &s->gloves; }
		if ( slot == "shoes" ) { return &s->shoes; }
		if ( slot == "shield" ) { return &s->shield; }
		if ( slot == "weapon" ) { return &s->weapon; }
		if ( slot == "cloak" ) { return &s->cloak; }
		if ( slot == "amulet" ) { return &s->amulet; }
		if ( slot == "ring" ) { return &s->ring; }
		if ( slot == "mask" ) { return &s->mask; }
		return nullptr;
	}

	// A slot's lock is a bit in the ally's attributes["samlk"] (lower-case hex), which Barony saves for
	// followers and carries across floors. Bit order is SLOT_NAMES. No key: nothing locked.
	int slotBit(const std::string& slot)
	{
		for ( int i = 0; i < 10; ++i ) { if ( slot == SLOT_NAMES[i] ) { return i; } }
		return -1;
	}

	unsigned lockMask(const Stat* s)
	{
		auto it = s->attributes.find("samlk");
		return it == s->attributes.end() ? 0u : (unsigned)strtoul(it->second.c_str(), nullptr, 16) & 0x3FFu;
	}

	void setLockMask(Stat* s, unsigned mask)
	{
		if ( mask == 0 ) { s->attributes.erase("samlk"); return; }
		std::string hex;   // lower-case hex, no leading zeros (the mask is at most 10 bits)
		for ( ; mask; mask >>= 4 ) { hex.insert(hex.begin(), "0123456789abcdef"[mask & 0xFu]); }
		s->attributes["samlk"] = hex;
	}

	bool slotLocked(const Stat* s, const std::string& slot)
	{
		const int bit = slotBit(slot);
		return bit >= 0 && (lockMask(s) >> bit & 1u);
	}

	void setSlotLock(Stat* s, const std::string& slot, bool locked)
	{
		const unsigned bit = 1u << slotBit(slot);
		setLockMask(s, locked ? (lockMask(s) | bit) : (lockMask(s) & ~bit));
	}

	// Whether a slot of this monster points at the item.
	bool isWorn(Stat* s, const Item* item)
	{
		if ( !s || !item ) { return false; }
		for ( const char* name : SLOT_NAMES )
		{
			if ( *slotPointer(s, name) == item ) { return true; }
		}
		return false;
	}

	// A worn item by uid. Equipping takes the item out of the pocket list, so a search there misses it.
	Item* findWorn(Stat* s, std::uint32_t uid)
	{
		for ( const char* name : SLOT_NAMES )
		{
			Item* it = *slotPointer(s, name);
			if ( it && it->uid == uid ) { return it; }
		}
		return nullptr;
	}

	// The monster behind a uid with the stats to go with it, or nullptr.
	Entity* monsterOf(std::uint32_t uid, Stat** statsOut)
	{
		if ( uid == 0 ) { return nullptr; }
		Entity* e = uidToEntity(uid);
		if ( !e || e->behavior != &actMonster ) { return nullptr; }
		Stat* s = e->getStats();
		if ( !s ) { return nullptr; }
		if ( statsOut ) { *statsOut = s; }
		return e;
	}

	const char* wornSlotOf(int type);

	// `lockedSlot`: for a worn item, whether its slot is locked.
	SamValue itemRow(const Item* it, bool worn, bool lockedSlot = false)
	{
		SamValue row = SamValue::object();
		row.set("uid", SamValue::integer((long long)it->uid));
		row.set("type", SamValue::integer((long long)it->type));
		row.set("name", SamValue::string(SAMMpInventory::inventoryName((int)it->type)));
		row.set("count", SamValue::integer((long long)it->count));
		row.set("beatitude", SamValue::integer((long long)it->beatitude));
		row.set("status", SamValue::integer((long long)it->status));
		row.set("identified", SamValue::boolean(it->identified));
		row.set("equipped", SamValue::boolean(worn));
		row.set("appearance", SamValue::integer((long long)it->appearance));
		const std::string slot = wornSlotOf((int)it->type);
		if ( slot == "weapon" ) { row.set("attack", SamValue::integer((long long)it->weaponGetAttack())); }
		else if ( !slot.empty() ) { row.set("ac", SamValue::integer((long long)it->armorGetAC())); }
		if ( worn ) { row.set("locked", SamValue::boolean(lockedSlot)); }
		else { row.set("keep", SamValue::boolean(samItemKept(it))); }
		return row;
	}

	// What an ally of this species wears. These are the rules Barony applies when it decides what a
	// player's ally picks up (Entity::monsterAllyEquipmentInClass, actmonster.cpp), copied here
	// because that function answers "does it want this", mixed in with class preferences, and not
	// "can it wear this". The engine file is left alone.
	bool bodyAllows(const Stat* s, const Item& item)
	{
		bool hats = true, helm = true, gloves = false, breastplate = true;
		if ( s->type == HUMAN || s->type == VAMPIRE ) { gloves = true; }
		if ( s->type == GOATMAN || s->type == GNOME || s->type == INCUBUS || s->type == SUCCUBUS
			|| s->type == INSECTOID || s->type == VAMPIRE || s->type == KOBOLD )
		{
			hats = false;
			helm = false;
		}
		if ( s->type == VAMPIRE ) { breastplate = false; }
		if ( s->type == AUTOMATON ) { hats = false; }
		switch ( checkEquipType(&item) )
		{
			case TYPE_HAT:
				// a kobold's one exception: hoods
				if ( s->type == KOBOLD && (item.type == HAT_HOOD || item.type == HAT_HOOD_SILVER || item.type == HAT_HOOD_RED
					|| item.type == HAT_HOOD_APPRENTICE || item.type == HAT_HOOD_WHISPERS || item.type == HAT_HOOD_ASSASSIN) )
				{
					return true;
				}
				return hats;
			case TYPE_HELM: return helm;
			case TYPE_BREASTPIECE: return breastplate;
			case TYPE_GLOVES: return gloves;
			default: return true;   // weapons, shields, boots, rings and the rest: a mod vetoes through the event
		}
	}

	// The slot name an item type is worn in (the mapping sam_get_item_slot reports), or "".
	const char* wornSlotOf(int type)
	{
		if ( type < 0 || type >= NUM_ITEM_SLOTS ) { return ""; }
		switch ( (int)items[type].item_slot )
		{
			case EQUIPPABLE_IN_SLOT_WEAPON: return "weapon";
			case EQUIPPABLE_IN_SLOT_SHIELD: return "shield";
			case EQUIPPABLE_IN_SLOT_MASK: return "mask";
			case EQUIPPABLE_IN_SLOT_HELM: return "helmet";
			case EQUIPPABLE_IN_SLOT_GLOVES: return "gloves";
			case EQUIPPABLE_IN_SLOT_BOOTS: return "shoes";
			case EQUIPPABLE_IN_SLOT_BREASTPLATE: return "breastplate";
			case EQUIPPABLE_IN_SLOT_CLOAK: return "cloak";
			case EQUIPPABLE_IN_SLOT_AMULET: return "amulet";
			case EQUIPPABLE_IN_SLOT_RING: return "ring";
			default: return "";
		}
	}

	// An item type from a vanilla name ("iron_helm") or a mod item's "ns:item"; -1 when unknown.
	int itemTypeFromName(const std::string& name)
	{
		std::string lower = name;
		for ( char& c : lower ) { c = (char)std::tolower((unsigned char)c); }
		auto it = ItemTooltips.itemNameStringToItemID.find(lower);
		if ( it != ItemTooltips.itemNameStringToItemID.end() ) { return it->second; }
		return SAMItems::itemIdForIdString(name);
	}

	// What a script named: an item that is really there (the pockets of this ally, or a player's
	// backpack as the host sees it), or a type.
	struct Named
	{
		const Item* item = nullptr;   // set when it named an item
		int type = -1;
	};

	bool resolveNamed(const Stat* ally, const SamValue& v, Named& out)
	{
		if ( v.isNumber() )
		{
			const long long n = v.type == SamValue::Type::Int ? v.i : (long long)v.n;
			if ( n > 0 && n <= 0xFFFFFFFFLL )
			{
				const std::uint32_t u = (std::uint32_t)n;
				const Item* it = nullptr;
				for ( node_t* node = ally ? ally->inventory.first : nullptr; node && !it; node = node->next )
				{
					const Item* cand = (const Item*)node->element;
					if ( cand && cand->uid == u ) { it = cand; }
				}
				if ( !it ) { it = uidToItem(u); }   // a player's backpack on this machine
				if ( !it ) { int owner = -1; it = SAMMpInventory::findMirrorItem(u, &owner); }   // a remote player's, as the host sees it
				if ( it ) { out.item = it; out.type = (int)it->type; return true; }
			}
			if ( n >= 0 && n < NUM_ITEM_SLOTS ) { out.type = (int)n; return true; }
			return false;
		}
		if ( v.type == SamValue::Type::Str )
		{
			const int t = itemTypeFromName(v.s);
			if ( t < 0 || t >= NUM_ITEM_SLOTS ) { return false; }
			out.type = t;
			return true;
		}
		return false;
	}

	int pocketCapacity(const Stat* s)
	{
		return s->type == AUTOMATON ? 5 : 9;   // Barony's own numbers for what an ally will pick up (entity.cpp, monsterAddNearbyItemToInventory)
	}

	// Barony's test (entity.cpp:25545): no more room once the list holds capacity + 1.
	bool pocketsFull(Stat* s)
	{
		return list_Size(&s->inventory) >= pocketCapacity(s) + 1;
	}

	// An item in the monster's pocket list (worn or not), or nullptr.
	Item* findInPockets(Stat* s, std::uint32_t uid)
	{
		for ( node_t* node = s->inventory.first; node; node = node->next )
		{
			Item* it = (Item*)node->element;
			if ( it && it->uid == uid ) { return it; }
		}
		return nullptr;
	}

	// The item leaves the list but is not freed: the node goes, the item stays and owns itself,
	// which is how Barony keeps what a monster wears.
	void removeFromPockets(Item* item)
	{
		node_t* node = item->node;
		if ( !node ) { return; }
		node->element = nullptr;
		list_RemoveNode(node);
		item->node = nullptr;
	}

	void addToPockets(Stat* s, Item* item)
	{
		node_t* node = list_AddNodeLast(&s->inventory);
		node->element = item;
		node->deconstructor = &defaultDeconstructor;
		node->size = sizeof(Item);
		item->node = node;
	}

	SAMAllyItems::Result refuse(const char* reason, const char* text);

	// ---- transfers

	struct Ticket
	{
		std::uint32_t id = 0;
		bool give = false;
		int player = 0;
		std::uint32_t allyUid = 0;
		std::uint32_t itemUid = 0;
		int count = 0;   // how many units; already the whole stack when the script said 0
		bool remote = false;      // the player plays on another machine
		bool awaiting = false;    // a give whose request is out: only the player's machine can answer it
		std::uint32_t ownerUid = 0;   // a remote give: the uid the player's own machine knows the item by
		int type = -1;                // a remote give: the item type the host's copy of their backpack showed
		Uint32 sentTick = 0;          // a remote give: when the request went out
	};
	// A remote give whose player's game has not answered by then fails with no_answer (an older
	// S.A.M has no handler for the request and drops it). A late answer still gives the item back.
	constexpr Uint32 ANSWER_TICKS = TICKS_PER_SECOND * 5;
	std::map<std::uint32_t, Ticket> g_tickets;   // in the order they were made
	// Gives whose request was out when they were failed (link_reset, player_gone, a new run): the
	// player's game may still answer ok, and by then the item has left them. id -> the ticket.
	std::map<std::uint32_t, Ticket> g_lost;

	// The answer to a remote give names the item it took off the player. It must be the one asked
	// for: the same type and exactly the count the request said (the player's game never sends another).
	bool replyMatches(const Ticket& t, int type, int count)
	{
		return type == t.type && count == t.count && count > 0;
	}
	std::uint32_t g_nextTicket = 1;

	// The ops (offsets inside SAMNet::Op::PartyFirst; see sam_net.hpp). Host -> client and
	// client -> host are separate op spaces, so offset 0 is free on the way to the host.
	std::uint8_t requestOp() { return (std::uint8_t)(SAMNet::Op::PartyFirst + 2); }   // host -> client
	std::uint8_t replyOp() { return (std::uint8_t)(SAMNet::Op::PartyFirst + 0); }     // client -> host

	bool remotePlayer(int p)
	{
		return p > 0 && p < MAXPLAYERS && players[p] && !players[p]->isLocalPlayer() && !client_disconnected[p];
	}

	void noFree(void*) {}   // a node deconstructor that leaves its element alone

	bool localPlayer(int p)
	{
		return p >= 0 && p < MAXPLAYERS && players[p] && stats[p] && players[p]->isLocalPlayer();
	}

	Item* findIn(list_t* list, std::uint32_t uid)
	{
		for ( node_t* node = list->first; node; node = node->next )
		{
			Item* it = (Item*)node->element;
			if ( it && it->uid == uid ) { return it; }
		}
		return nullptr;
	}

	bool ticketHolds(std::uint32_t itemUid)
	{
		for ( const auto& kv : g_tickets ) { if ( kv.second.itemUid == itemUid ) { return true; } }
		return false;
	}

	// Barony's own test for room in a player's backpack. It does not look for a stack the item
	// could join, so a backpack with no free slot refuses even an item that would stack.
	bool backpackHasRoom(int p)
	{
		return players[p]->inventoryUI.bItemInventoryHasFreeSlot();
	}

	// Everything that can be told at the call, in the order the reasons are listed in the header.
	// `item` and `ally` are set on success.
	SAMAllyItems::Result checkTransfer(bool give, int player, std::uint32_t allyUid, std::uint32_t itemUid, int count, int* resolvedCount, int* resolvedType)
	{
		Stat* as = nullptr;
		if ( !monsterOf(allyUid, &as) || SAMAllyItems::leaderOf(allyUid) < 0 ) { return refuse("no_ally", "That is not an ally."); }
		if ( SAMAllyItems::leaderOf(allyUid) != player ) { return refuse("not_owner", "That ally follows someone else."); }
		const bool local = localPlayer(player);
		const bool remote = !local && remotePlayer(player);
		if ( !local && !remote ) { return refuse("not_owner", "That player is not here."); }
		// A mod item sent to a stock game would arrive as a rock, and a stock game cannot answer.
		if ( remote && !SAMNet::peerHasSam(player) ) { return refuse("stock_peer", "That player's game does not run S.A.M."); }
		Item* item = nullptr;
		if ( remote && give )
		{
			int owner = -1;
			item = SAMMpInventory::findMirrorItem(itemUid, &owner);
			if ( owner != player ) { item = nullptr; }
		}
		else
		{
			item = findIn(give ? &stats[player]->inventory : &as->inventory, itemUid);
		}
		if ( !item && !give && findWorn(as, itemUid) ) { return refuse("equipped", "It is wearing that."); }
		if ( !item ) { return refuse("unknown_item", give ? "You do not have that." : "It is not carrying that."); }
		if ( give && (remote ? SAMMpInventory::isEquipped(player, item) : itemIsEquipped(item, player)) )
		{
			return SAMAllyItems::canUnequipQuiet(item, stats[player]) ? refuse("equipped", "Take that off first.") : refuse("cursed", "That is cursed and will not come off.");
		}
		if ( !give && isWorn(as, item) ) { return refuse("equipped", "It is wearing that."); }
		if ( ticketHolds(itemUid) ) { return refuse("busy", "That item is already being moved."); }
		if ( count < 0 || count > item->count ) { return refuse("bad_count", "There is not that many."); }
		if ( give && pocketsFull(as) ) { return refuse("pockets_full", "Its pockets are full."); }
		if ( !give && local && !backpackHasRoom(player) ) { return refuse("backpack_full", "Your backpack is full."); }
		if ( resolvedCount ) { *resolvedCount = count == 0 ? (int)item->count : count; }
		if ( resolvedType ) { *resolvedType = (int)item->type; }
		SAMAllyItems::Result ok;
		ok.ok = true;
		return ok;
	}

	SAMAllyItems::Result queueTransfer(bool give, int player, std::uint32_t allyUid, std::uint32_t itemUid, int count)
	{
		int n = 0, type = -1;
		SAMAllyItems::Result r = checkTransfer(give, player, allyUid, itemUid, count, &n, &type);
		if ( !r.ok ) { return r; }
		Ticket t;
		t.id = g_nextTicket++;
		t.give = give;
		t.player = player;
		t.allyUid = allyUid;
		t.itemUid = itemUid;
		t.count = n;
		t.type = type;
		t.remote = !localPlayer(player);
		if ( t.remote && give )
		{
			// The item is the player's own, on their machine: ask it. Nothing is created here until it says yes.
			int holder = -1;
			std::uint32_t theirUid = 0;
			if ( !SAMNet::routeItem(itemUid, holder, theirUid) || holder != player ) { return refuse("unknown_item", "You do not have that."); }
			t.ownerUid = theirUid;
			SAMNet::Writer w;
			w.u32(t.id);
			w.u32(theirUid);
			w.u16((std::uint16_t)n);
			if ( !SAMNet::sendToClient(player, requestOp(), w.buf) ) { return refuse("stock_peer", "That player's game cannot take the request."); }
			t.awaiting = true;
			t.sentTick = ticks;
		}
		g_tickets[t.id] = t;
		r.ticket = t.id;
		return r;
	}

	SAMAllyItems::Result refuse(const char* reason, const char* text)
	{
		SAMAllyItems::Result r;
		r.reason = reason;
		r.text = text;
		return r;
	}

	void fireDone(const Ticket& t, std::uint32_t newItemUid)
	{
		SamEvent e("item.on_ally_transfer_done");
		e.i("player", t.player).i("uid", (long long)t.allyUid).i("ticket", (long long)t.id)
			.i("item_uid", (long long)t.itemUid).i("new_item_uid", (long long)newItemUid).i("count", t.count);
		e.fire();
	}

	void fireFailed(const Ticket& t, const std::string& reason)
	{
		SamEvent e("item.on_ally_transfer_failed");
		e.i("player", t.player).i("uid", (long long)t.allyUid).i("ticket", (long long)t.id)
			.i("item_uid", (long long)t.itemUid).s("reason", reason);
		e.fire();
	}

	// Put an item back in a remote player's hands (a give whose ally could not take it after all).
	void sendBack(int player, int type, int status, int beatitude, int count, std::uint32_t appearance, bool identified)
	{
		Item* back = newItem((ItemType)type, (Status)status, (Sint16)beatitude, (Sint16)count, appearance, identified, nullptr);
		SAMMpInventory::deliverItem(player, back, "sam_give_item_to_ally");
	}
}

namespace SAMAllyItems
{
	SamValue toValue(const Result& r)
	{
		SamValue v = SamValue::object();
		v.set("ok", SamValue::boolean(r.ok));
		v.set("reason", SamValue::string(r.reason));
		v.set("text", SamValue::string(r.text));
		if ( r.ticket ) { v.set("ticket", SamValue::integer((long long)r.ticket)); }
		if ( r.itemUid ) { v.set("item_uid", SamValue::integer((long long)r.itemUid)); }
		return v;
	}

	Item* carriedItem(Stat* s, std::uint32_t uid)
	{
		if ( !s ) { return nullptr; }
		Item* it = findInPockets(s, uid);
		return it ? it : findWorn(s, uid);
	}

	int leaderOf(std::uint32_t uid)
	{
		if ( uid == 0 ) { return -1; }
		return SAMParty::followerLeader(uidToEntity(uid));
	}

	SamValue getInventory(std::uint32_t uid)
	{
		Stat* s = nullptr;
		if ( !monsterOf(uid, &s) ) { return SamValue::nil(); }
		SamValue out = SamValue::object();
		SamValue pockets = SamValue::array();
		for ( node_t* node = s->inventory.first; node; node = node->next )
		{
			const Item* it = (const Item*)node->element;
			if ( !it || isWorn(s, it) ) { continue; }
			pockets.push(itemRow(it, false));
		}
		SamValue worn = SamValue::object();
		for ( const char* name : SLOT_NAMES )
		{
			const Item* it = *slotPointer(s, name);
			if ( it ) { worn.set(name, itemRow(it, true, slotLocked(s, name))); }
		}
		out.set("pockets", pockets);
		out.set("worn", worn);
		return out;
	}

	// Item::canUnequip's decision WITHOUT its side effect: the engine's own identifies the item, which a
	// question must not do. sam_can_unequip asks this too.
	bool canUnequipQuiet(const Item* it, const Stat* wielder)
	{
		if ( !it ) { return true; }
		// NOTE: the engine has a "spellbooks always unequippable" branch at items.cpp:6259,
		// and it is INSIDE a /* */ block: "Spellbooks are no longer equipable." It never
		// runs, and its literals are stale anyway (100-103 are rings, not books). It was
		// copied here by mistake and is deliberately absent now.
		if ( it->type == TOOL_DUCK ) { return true; }
		if ( samItemHasTrait(it->type, SAMItemTrait::CANNOT_UNEQUIP) ) { return false; }
		if ( wielder )
		{
			// An automaton is never stuck with anything (items.cpp:6279).
			if ( wielder->type == AUTOMATON ) { return true; }
			// Succubus and friends: a BLESSING is what sticks, not a curse.
			if ( shouldInvertEquipmentBeatitude(wielder) ) { return it->beatitude <= 0; }
		}
		return it->beatitude >= 0;
	}

	// The checks every equip goes through, after the monster, its leader, the slot and the item
	// have been found: the slot fits, the body allows it, what is worn there can come off, and
	// last the mods. Moves nothing. The item may go (a handler can use it up): look again after.
	static Result evaluate(std::uint32_t uid, Stat* s, int leader, const std::string& slot, Item** slotPtr, const Named& named)
	{
		if ( slot != wornSlotOf(named.type) ) { return refuse("wrong_slot", "That does not go in that slot."); }

		// The body gate needs an Item to look at; a type alone gets a throwaway one (never listed).
		Item* temp = nullptr;
		const Item* subject = named.item;
		if ( !subject )
		{
			temp = static_cast<Item*>(calloc(1, sizeof(Item)));
			temp->type = (ItemType)named.type;
			subject = temp;
		}
		const bool bodyOk = bodyAllows(s, *subject);
		free(temp);
		if ( !bodyOk ) { return refuse("race", "It cannot wear that."); }

		if ( *slotPtr && *slotPtr != named.item && !canUnequipQuiet(*slotPtr, s) )
		{
			return refuse("cursed_in_slot", "What it wears there is cursed and will not come off.");
		}

		SamEvent e("item.on_before_monster_equip");
		e.i("uid", (long long)uid).i("leader", leader).s("slot", slot)
			.i("item_uid", named.item ? (long long)named.item->uid : 0LL).i("item_type", named.type)
			.s("item_name", SAMMpInventory::inventoryName(named.type)).s("message", "");
		if ( !e.fire() )
		{
			const std::string said = e.getStr("message", "");
			return refuse("mod_veto", said.empty() ? "A mod does not allow that." : said.c_str());
		}
		Result ok;
		ok.ok = true;
		return ok;
	}

	Result canEquip(std::uint32_t uid, const SamValue& item, const std::string& slot)
	{
		Stat* s = nullptr;
		if ( !monsterOf(uid, &s) ) { return refuse("no_monster", "That is not a monster."); }
		const int leader = leaderOf(uid);
		if ( leader < 0 ) { return refuse("no_ally", "That monster is not following anyone."); }
		Item** slotPtr = slotPointer(s, slot);
		if ( !slotPtr ) { return refuse("bad_slot", "There is no such slot."); }
		Named named;
		if ( !resolveNamed(s, item, named) ) { return refuse("unknown_item", "There is no such item."); }
		return evaluate(uid, s, leader, slot, slotPtr, named);
	}

	Result equipItem(std::uint32_t uid, const std::string& slot, std::uint32_t itemUid)
	{
		Stat* s = nullptr;
		if ( !monsterOf(uid, &s) ) { return refuse("no_monster", "That is not a monster."); }
		const int leader = leaderOf(uid);
		if ( leader < 0 ) { return refuse("no_ally", "That monster is not following anyone."); }
		Item** slotPtr = slotPointer(s, slot);
		if ( !slotPtr ) { return refuse("bad_slot", "There is no such slot."); }
		Item* item = findInPockets(s, itemUid);
		if ( !item ) { return refuse("not_in_pockets", "That item is not in its pockets."); }
		Named named;
		named.item = item;
		named.type = (int)item->type;
		Result r = evaluate(uid, s, leader, slot, slotPtr, named);
		if ( !r.ok ) { return r; }
		// A handler could have used the item up or changed what is worn: look again.
		if ( findInPockets(s, itemUid) != item || isWorn(s, item) ) { return refuse("not_in_pockets", "That item is not in its pockets."); }
		if ( *slotPtr && *slotPtr != item && !canUnequipQuiet(*slotPtr, s) )
		{
			return refuse("cursed_in_slot", "What it wears there is cursed and will not come off.");
		}

		// Relink, never copy: the item leaves the list (its node goes, the item stays) and becomes
		// what the slot points to; what was worn comes back to the list.
		Item* occupant = *slotPtr;
		removeFromPockets(item);
		item->forcedPickupByPlayer = slotLocked(s, slot);   // a locked slot keeps what is put in it
		item->x = item->y = 0;   // worn is not only carried any more
		*slotPtr = item;
		if ( occupant && occupant != item )
		{
			occupant->forcedPickupByPlayer = false;   // the lock is the slot's, not the item's
			if ( !occupant->node ) { addToPockets(s, occupant); }
		}
		return r;
	}

	Result unequipToInventory(std::uint32_t uid, const std::string& slot)
	{
		Stat* s = nullptr;
		if ( !monsterOf(uid, &s) ) { return refuse("no_monster", "That is not a monster."); }
		if ( leaderOf(uid) < 0 ) { return refuse("no_ally", "That monster is not following anyone."); }
		Item** slotPtr = slotPointer(s, slot);
		if ( !slotPtr ) { return refuse("bad_slot", "There is no such slot."); }
		Item* item = *slotPtr;
		if ( !item ) { return refuse("empty_slot", "Nothing is worn there."); }
		if ( !canUnequipQuiet(item, s) ) { return refuse("cursed", "It is cursed and will not come off."); }
		if ( !item->node && pocketsFull(s) ) { return refuse("pockets_full", "Its pockets are full."); }
		*slotPtr = nullptr;
		item->forcedPickupByPlayer = false;
		setSlotLock(s, slot, false);   // an emptied slot drops its lock
		if ( !item->node ) { addToPockets(s, item); }
		Result ok;
		ok.ok = true;
		return ok;
	}

	// Barony's ally AI never swaps out a worn item marked as handed over by a player (the same rule
	// it applies to cursed gear). The lock is kept per slot in attributes["samlk"], which the game
	// saves; the flag on the worn item follows it, and reapplyLocks sets it again every tick.
	Result lockSlot(std::uint32_t uid, const std::string& slot, bool locked)
	{
		Stat* s = nullptr;
		if ( !monsterOf(uid, &s) ) { return refuse("no_monster", "That is not a monster."); }
		if ( leaderOf(uid) < 0 ) { return refuse("no_ally", "That monster is not following anyone."); }
		Item** slotPtr = slotPointer(s, slot);
		if ( !slotPtr ) { return refuse("bad_slot", "There is no such slot."); }
		if ( !*slotPtr ) { return refuse("empty_slot", "Nothing is worn there."); }
		setSlotLock(s, slot, locked);
		(*slotPtr)->forcedPickupByPlayer = locked;
		Result ok;
		ok.ok = true;
		return ok;
	}

	Result keepItem(std::uint32_t uid, std::uint32_t itemUid, bool keep)
	{
		Stat* s = nullptr;
		if ( !monsterOf(uid, &s) ) { return refuse("no_monster", "That is not a monster."); }
		if ( leaderOf(uid) < 0 ) { return refuse("no_ally", "That monster is not following anyone."); }
		Item* item = findInPockets(s, itemUid);
		if ( !item || isWorn(s, item) ) { return refuse("not_in_pockets", "That item is not in its pockets."); }
		item->x = item->y = keep ? SAM_KEEP_COORD : 0;
		Result ok;
		ok.ok = true;
		return ok;
	}

	// The engine's scroll functions need a player and open a menu, so the result is applied here: the
	// same numbers as GenericGUIMenu::repairItem, uncurseItem and enchantItem.
	static Result readScroll(Stat* s, Item* scroll, const std::string& slot)
	{
		Item** slotPtr = slotPointer(s, slot);
		if ( !slotPtr ) { return refuse("bad_slot", "There is no such slot."); }
		Item* target = *slotPtr;
		if ( !target ) { return refuse("empty_slot", "Nothing is worn there."); }
		if ( scroll->beatitude < 0 ) { return refuse("cursed_scroll", "That scroll is cursed."); }

		// The menu's own rules, asked about a copy: they want an identified item, and a creature never identifies any.
		Item probe = *target;
		probe.identified = true;
		GenericGUIMenu& rules = GenericGUI[0];
		bool fits = false;
		switch ( scroll->type )
		{
			case SCROLL_REPAIR:        fits = rules.isItemRepairable(&probe, SCROLL_REPAIR); break;
			case SCROLL_REMOVECURSE:   fits = target->beatitude < 0; break;
			case SCROLL_ENCHANTARMOR:  fits = rules.isItemEnchantArmorable(&probe); break;
			case SCROLL_ENCHANTWEAPON: fits = rules.isItemEnchantWeaponable(&probe); break;
			default: break;
		}
		if ( !fits ) { return refuse("wrong_target", "That would do nothing."); }

		if ( scroll->type == SCROLL_REPAIR )
		{
			int better = target->status + 2 + scroll->beatitude;
			if ( target->status == BROKEN ) { better = DECREPIT; }
			else if ( (target->type >= ARTIFACT_SWORD && target->type <= ARTIFACT_GLOVES) || target->type == BOOMERANG ) { better = target->status + 1; }
			target->status = static_cast<Status>(std::min(better, static_cast<int>(EXCELLENT)));
		}
		else if ( scroll->type == SCROLL_REMOVECURSE ) { target->beatitude = 0; }
		else { target->beatitude += 1 + scroll->beatitude; }
		consumeItem(scroll, -1);
		Result ok;
		ok.ok = true;
		return ok;
	}

	Result useItem(std::uint32_t uid, std::uint32_t itemUid, const std::string& slot)
	{
		Stat* s = nullptr;
		Entity* monster = monsterOf(uid, &s);
		if ( !monster ) { return refuse("no_monster", "That is not a monster."); }
		Item* item = findInPockets(s, itemUid);
		if ( !item || isWorn(s, item) ) { return refuse("not_in_pockets", "That item is not in its pockets."); }
		if ( item->type == SCROLL_REPAIR || item->type == SCROLL_REMOVECURSE || item->type == SCROLL_ENCHANTARMOR || item->type == SCROLL_ENCHANTWEAPON )
		{
			return readScroll(s, item, slot);
		}
		if ( itemCategory(item) != POTION ) { return refuse("unsupported", "It cannot use that."); }
		// The potion function may use the item up and free it: it gets its own pointer, and
		// nothing here reads the item afterwards.
		Item* drink = item;
		bool drank = false;
		switch ( item->type )
		{
			case POTION_WATER:        drank = item_PotionWater(drink, monster, monster); break;
			case POTION_BOOZE:        drank = item_PotionBooze(drink, monster, monster, true); break;
			case POTION_JUICE:        drank = item_PotionJuice(drink, monster, monster); break;
			case POTION_SICKNESS:     drank = item_PotionSickness(drink, monster, monster); break;
			case POTION_CONFUSION:    drank = item_PotionConfusion(drink, monster, monster); break;
			case POTION_EXTRAHEALING: drank = item_PotionExtraHealing(drink, monster, monster, true); break;
			case POTION_HEALING:      drank = item_PotionHealing(drink, monster, monster, true); break;
			case POTION_CUREAILMENT:  drank = item_PotionCureAilment(drink, monster, monster); break;
			case POTION_BLINDNESS:    drank = item_PotionBlindness(drink, monster, monster); break;
			case POTION_RESTOREMAGIC: drank = item_PotionRestoreMagic(drink, monster, monster); break;
			case POTION_INVISIBILITY: drank = item_PotionInvisibility(drink, monster, monster); break;
			case POTION_LEVITATION:   drank = item_PotionLevitation(drink, monster, monster); break;
			case POTION_SPEED:        drank = item_PotionSpeed(drink, monster, monster); break;
			case POTION_STRENGTH:     drank = item_PotionStrength(drink, monster, monster); break;
			case POTION_ACID:         drank = item_PotionAcid(drink, monster, monster); break;
			case POTION_PARALYSIS:    drank = item_PotionParalysis(drink, monster, monster); break;
			default: return refuse("unsupported", "It cannot use that.");
		}
		if ( !drank ) { return refuse("refused", "It could not drink that."); }
		Result ok;
		ok.ok = true;
		return ok;
	}

	// Where a throw goes. False, with the reason in `bad`, when the table names no place.
	static bool throwTarget(Entity* monster, const SamValue& at, double& x, double& y, bool& aimed, Result& bad)
	{
		aimed = false;
		if ( at.isNil() ) { return true; }
		if ( !at.isMap() ) { bad = refuse("bad_target", "The target must be a table { uid } or { x, y }."); return false; }
		for ( const auto& kv : at.map )
		{
			if ( kv.first != "uid" && kv.first != "x" && kv.first != "y" ) { bad = refuse("bad_target", "The target knows only uid, x and y."); return false; }
			if ( !kv.second.isNil() && !kv.second.isNumber() ) { bad = refuse("bad_target", "uid, x and y must be numbers."); return false; }
		}
		const auto has = [&at](const char* key) { const SamValue* v = at.get(key); return v && !v->isNil(); };
		if ( has("x") != has("y") || (has("uid") && has("x")) ) { bad = refuse("bad_target", "Give either uid, or both x and y."); return false; }
		if ( has("uid") )
		{
			const long long uid = at.whole("uid", 0);
			Entity* target = (uid > 0 && uid <= 0x7FFFFFFFLL) ? uidToEntity((Sint32)uid) : nullptr;
			if ( !target || target == monster ) { bad = refuse("bad_target", "There is nothing to throw it at."); return false; }
			x = target->x;
			y = target->y;
			aimed = true;
		}
		else if ( has("x") )
		{
			x = at.whole("x", 0) * 16 + 8;
			y = at.whole("y", 0) * 16 + 8;
			if ( x < 0 || y < 0 || x >= map.width * 16 || y >= map.height * 16 ) { bad = refuse("bad_target", "That tile is off the map."); return false; }
			aimed = true;
		}
		return true;
	}

	// How far a gadget flies for each unit of speed, counted the way actThrown moves it: each tick it
	// falls it goes on by its speed, which then drops by a hundredth.
	static double throwReach(double z, int type, int sprite)
	{
		const double ground = (type == TOOL_SENTRYBOT || type == TOOL_SPELLBOT) ? 3.0 : 7.5 - models[sprite]->sizey * .25;
		double reach = 0.0, speed = 1.0, fall = -.3;
		for ( int tick = 0; z < ground && tick < 500; ++tick )
		{
			fall += 0.04;
			z += fall;
			reach += speed;
			speed *= .99;
		}
		return reach;
	}

	// The throw itself is Entity::attack's for a tinkering gadget, which gives a creature's no speed.
	Result throwItem(std::uint32_t uid, std::uint32_t itemUid, const SamValue& at)
	{
		Stat* s = nullptr;
		Entity* monster = monsterOf(uid, &s);
		if ( !monster || s->HP <= 0 ) { return refuse("no_monster", "That is not a living monster."); }
		Item* item = findInPockets(s, itemUid);
		if ( !item || isWorn(s, item) ) { return refuse("not_in_pockets", "That item is not in its pockets."); }
		if ( !itemIsThrowableTinkerTool(item) ) { return refuse("unsupported", "It cannot throw that."); }
		if ( item->status == BROKEN ) { return refuse("broken", "It is broken: a player could not take it in hand either."); }

		double tx = 0.0, ty = 0.0;
		bool aimed = false;
		Result bad;
		if ( !throwTarget(monster, at, tx, ty, aimed, bad) ) { return bad; }
		const int sprite = itemModel(item);
		double yaw = monster->yaw, speed = 1.0;   // a player's speed is 1 to 1.5
		if ( aimed )
		{
			const double dx = tx - monster->x, dy = ty - monster->y, dist = sqrt(dx * dx + dy * dy);
			const double reach = throwReach(monster->z, item->type, sprite);
			if ( dist > reach * 1.5 + 8.0 ) { return refuse("too_far", "It cannot throw that far."); }   // half a tile short is still that tile
			if ( dist > 0.0 ) { yaw = atan2(dy, dx); }
			speed = reach > 0.0 ? std::min(1.5, dist / reach) : 0.0;
		}

		const int leader = leaderOf(uid);
		Entity* owner = leader >= 0 ? players[leader]->entity : nullptr;
		const bool bomb = item->type >= TOOL_BOMB && item->type <= TOOL_TELEPORT_BOMB;
		if ( item->isTinkeringItemWithThrownLimit() )
		{
			if ( !owner ) { return refuse("no_leader", "It follows no player the bot could belong to."); }
			if ( !playerCanSpawnMoreTinkeringBots(stats[leader]) ) { return refuse("bot_limit", "Its leader has as many bots as they can control."); }
		}

		Entity* entity = newEntity(sprite, 1, map.entities, nullptr);
		entity->parent = bomb || !owner ? monster->getUID() : owner->getUID();
		entity->collisionIgnoreTargets.insert(monster->getUID());   // it starts inside the thrower
		entity->x = monster->x;
		entity->y = monster->y;
		entity->z = monster->z;
		entity->yaw = yaw;
		entity->sizex = entity->sizey = bomb ? 2 : 4;
		entity->behavior = &actThrown;
		entity->flags[UPDATENEEDED] = true;
		entity->flags[PASSABLE] = true;
		entity->skill[10] = item->type;
		entity->skill[11] = item->status;
		entity->skill[12] = item->beatitude;
		entity->skill[13] = 1;
		entity->skill[14] = item->appearance;
		entity->skill[15] = item->identified;
		entity->vel_x = speed * cos(yaw);
		entity->vel_y = speed * sin(yaw);
		entity->vel_z = -.3;
		entity->roll -= (PI / 2 - 0.1 + (local_rng.rand() % 10) * 0.02);
		playSoundEntity(monster, 75, 64);
		consumeItem(item, -1);
		Result ok;
		ok.ok = true;
		return ok;
	}

	Result moveItem(std::uint32_t uid, std::uint32_t toUid, std::uint32_t itemUid, int count)
	{
		Stat* from = nullptr;
		Stat* to = nullptr;
		if ( !monsterOf(uid, &from) || !monsterOf(toUid, &to) || leaderOf(uid) < 0 || leaderOf(toUid) < 0 ) { return refuse("no_ally", "That is not an ally."); }
		if ( uid == toUid ) { return refuse("same_ally", "It has that already."); }
		if ( leaderOf(uid) != leaderOf(toUid) ) { return refuse("not_owner", "That ally follows someone else."); }
		Item* item = findInPockets(from, itemUid);
		if ( item ? isWorn(from, item) : findWorn(from, itemUid) != nullptr ) { return refuse("equipped", "It is wearing that."); }
		if ( !item ) { return refuse("not_in_pockets", "That item is not in its pockets."); }
		if ( ticketHolds(itemUid) ) { return refuse("busy", "That item is already being moved."); }
		if ( count < 0 || count > item->count ) { return refuse("bad_count", "There is not that many."); }
		if ( pocketsFull(to) ) { return refuse("pockets_full", "Its pockets are full."); }

		// Every check is behind us: nothing below can fail half way.
		Result ok;
		ok.ok = true;
		if ( count == 0 || count == item->count )
		{
			removeFromPockets(item);
			addToPockets(to, item);
			ok.itemUid = item->uid;
		}
		else
		{
			Item* part = newItem(item->type, item->status, item->beatitude, (Sint16)count, item->appearance, item->identified, &to->inventory);
			part->ownerUid = item->ownerUid;
			item->count -= (Sint16)count;
			ok.itemUid = part->uid;
		}
		return ok;
	}

	Result giveItem(int player, std::uint32_t allyUid, std::uint32_t itemUid, int count)
	{
		return queueTransfer(true, player, allyUid, itemUid, count);
	}

	Result takeItem(int player, std::uint32_t allyUid, std::uint32_t itemUid, int count)
	{
		return queueTransfer(false, player, allyUid, itemUid, count);
	}

	namespace
	{
		struct Outcome
		{
			Ticket t;
			bool done = false;
			std::string reason;
			std::uint32_t newItemUid = 0;
			bool skipPerform = false;
		};

		void fail(Outcome& o, const char* reason) { o.done = false; o.reason = reason; }

		// The move itself, on a ticket that was accepted a tick ago: everything is looked at again,
		// because the game went on in between.
		void perform(Outcome& o)
		{
			const Ticket& t = o.t;
			Stat* as = nullptr;
			if ( !monsterOf(t.allyUid, &as) || leaderOf(t.allyUid) != t.player ) { fail(o, "ally_gone"); return; }
			if ( t.remote ? !remotePlayer(t.player) : !localPlayer(t.player) ) { fail(o, "player_gone"); return; }
			if ( t.remote && !SAMNet::peerHasSam(t.player) ) { fail(o, "stock_peer"); return; }
			Item* item = findIn(t.give ? &stats[t.player]->inventory : &as->inventory, t.itemUid);
			if ( !item ) { fail(o, !t.give && findWorn(as, t.itemUid) ? "equipped" : "item_gone"); return; }
			if ( t.give ? itemIsEquipped(item, t.player) : isWorn(as, item) ) { fail(o, "equipped"); return; }
			if ( !t.give ) { item->forcedPickupByPlayer = false; }   // a lock never travels to a backpack
			if ( t.count > item->count || t.count <= 0 ) { fail(o, "bad_count"); return; }
			const bool whole = t.count == item->count;

			if ( t.give )
			{
				if ( pocketsFull(as) ) { fail(o, "pockets_full"); return; }
				if ( whole )
				{
					// The same Item changes hands: its node goes (the list's own clean-up of
					// selection, hotbar and doll runs, the item is not freed) and the ally's list takes it.
					SAMItems::forgetItemPointer(item);   // an open book is not cleared by the list
					node_t* node = item->node;
					node->deconstructor = &noFree;
					list_RemoveNode(node);
					item->node = nullptr;
					addToPockets(as, item);
					o.newItemUid = item->uid;
				}
				else
				{
					Item* part = newItem(item->type, item->status, item->beatitude, (Sint16)t.count, item->appearance, item->identified, &as->inventory);
					part->ownerUid = item->ownerUid;
					item->count -= (Sint16)t.count;
					o.newItemUid = part->uid;
				}
			}
			else if ( t.remote )
			{
				// To a player on another machine: the vanilla pick-up path, with every field.
				Item* copy = newItem(item->type, item->status, item->beatitude, (Sint16)t.count, item->appearance, item->identified, nullptr);
				copy->ownerUid = item->ownerUid;
				if ( !SAMMpInventory::deliverItem(t.player, copy, "sam_take_item_from_ally") ) { fail(o, "player_gone"); return; }
				if ( whole ) { list_RemoveNode(item->node); }
				else { item->count -= (Sint16)t.count; }
				o.newItemUid = 0;   // the player's machine gives it its own uid
			}
			else
			{
				if ( !backpackHasRoom(t.player) ) { fail(o, "backpack_full"); return; }
				// Into a backpack Barony's own pick-up does the placing (it stacks, and keeps looks
				// apart), and it makes a new Item or joins an existing stack: that item's uid is the
				// new one. The pocket item is spent.
				Item* got = nullptr;
				if ( whole )
				{
					got = itemPickup(t.player, item);
					if ( got ) { list_RemoveNode(item->node); }
				}
				else
				{
					Item* part = newItem(item->type, item->status, item->beatitude, (Sint16)t.count, item->appearance, item->identified, nullptr);
					part->ownerUid = item->ownerUid;
					got = itemPickup(t.player, part);
					free(part);
					if ( got ) { item->count -= (Sint16)t.count; }
				}
				if ( !got ) { fail(o, "backpack_full"); return; }
				o.newItemUid = got->uid;
			}
			o.done = true;
		}
	}

	// The flag is not saved and a floor change remakes the items, but attributes travel: set the flag
	// again on every locked slot's item, and drop the lock of a slot that has been emptied.
	void reapplyLocks()
	{
		for ( int p = 0; p < MAXPLAYERS; ++p )
		{
			if ( !stats[p] ) { continue; }
			for ( node_t* node = stats[p]->FOLLOWERS.first; node; node = node->next )
			{
				Stat* s = nullptr;
				if ( !node->element || !monsterOf(*(Uint32*)node->element, &s) ) { continue; }
				unsigned mask = lockMask(s);
				if ( mask == 0 ) { continue; }
				for ( int i = 0; i < 10; ++i )
				{
					if ( !(mask >> i & 1u) ) { continue; }
					Item* it = *slotPointer(s, SLOT_NAMES[i]);
					if ( it ) { it->forcedPickupByPlayer = true; }
					else { mask &= ~(1u << i); }
				}
				setLockMask(s, mask);
			}
		}
	}

	void tick()
	{
		reapplyLocks();
		if ( g_tickets.empty() ) { return; }
		// Take the ready tickets out first: a handler may start new transfers while we fire. A give
		// whose request is out stays until the reply comes, unless its player left.
		std::vector<Outcome> work;
		for ( auto it = g_tickets.begin(); it != g_tickets.end(); )
		{
			Outcome o;
			o.t = it->second;
			if ( o.t.awaiting )
			{
				const bool here = remotePlayer(o.t.player);
				if ( here && ticks - o.t.sentTick < ANSWER_TICKS ) { ++it; continue; }
				g_lost[o.t.id] = o.t;
				if ( here )
				{
					SAM_WARN(MOD, "Player " + std::to_string(o.t.player) + "'s game did not answer an item given to an ally (ticket " + std::to_string(o.t.id)
						+ "); an older S.A.M does not know the request. If the answer still comes, the item goes back to them.");
				}
				else
				{
					SAM_WARN(MOD, "Player " + std::to_string(o.t.player) + " left while an item they gave to an ally was in transit (ticket " + std::to_string(o.t.id) + "; possible loss).");
				}
				fail(o, here ? "no_answer" : "player_gone");
				o.t.awaiting = false;
				o.skipPerform = true;
			}
			work.push_back(o);
			it = g_tickets.erase(it);
		}
		for ( Outcome& o : work )
		{
			if ( !o.skipPerform ) { perform(o); }
			if ( o.done ) { fireDone(o.t, o.newItemUid); }
			else { fireFailed(o.t, o.reason); }
		}
	}

	void onGiveRequest(const std::string& body)
	{
		SAMNet::Reader rd(body);
		const std::uint32_t ticket = rd.u32(), uid = rd.u32();
		const int count = rd.u16();
		if ( !rd.ok ) { return; }
		auto no = [&](const char* why) {
			SAMNet::Writer w;
			w.u32(ticket);
			w.u8(0);
			w.str8(why);
			SAMNet::sendToHost(replyOp(), w.buf);
		};
		const int me = clientnum;
		if ( me < 0 || me >= MAXPLAYERS || !stats[me] ) { no("player_gone"); return; }
		Item* item = findIn(&stats[me]->inventory, uid);
		if ( !item ) { no("item_gone"); return; }
		if ( itemIsEquipped(item, me) ) { no(canUnequipQuiet(item, stats[me]) ? "equipped" : "cursed"); return; }
		if ( count <= 0 || count > item->count ) { no("bad_count"); return; }
		SAMNet::Writer w;
		w.u32(ticket);
		w.u8(1);
		w.u32((std::uint32_t)item->type);
		w.u16((std::uint16_t)count);
		w.u8((std::uint8_t)item->status);
		w.i64((long long)item->beatitude);
		w.u32((std::uint32_t)item->appearance);
		w.u8(item->identified ? 1 : 0);
		// Off the player NOW, before the answer goes: the host makes the ally's copy as soon as it
		// reads it, and a queued destroy left the item usable for a tick (drop it or put it on, and
		// it was in two places). This runs from SAMNet::tick, the same top-level point in the tick
		// as the destroy queue's own drain, so nothing in the engine holds the item here.
		if ( count == item->count ) { SAMItems::destroyNow(item, me); }
		else { item->count -= (Sint16)count; }
		SAMMpInventory::nudgeReport();
		SAMNet::sendToHost(replyOp(), w.buf);
	}

	void onGiveReply(int from, const std::string& body)
	{
		SAMNet::Reader rd(body);
		const std::uint32_t id = rd.u32();
		const int ok = rd.u8();
		if ( !rd.ok ) { return; }
		auto found = g_tickets.find(id);
		if ( found == g_tickets.end() )
		{
			// Failed already (a repaired connection, a new run, a player who left) but the player's game
			// went on and took the item off itself: nothing was made here, so it goes back to them.
			auto lost = g_lost.find(id);
			if ( lost != g_lost.end() && lost->second.player == from && ok )
			{
				const Ticket was = lost->second;
				g_lost.erase(lost);
				const int type = (int)rd.u32(), count = rd.u16(), status = rd.u8();
				const long long beat = rd.i64();
				const std::uint32_t appearance = rd.u32();
				const bool identified = rd.u8() != 0;
				if ( rd.ok && replyMatches(was, type, count) )
				{
					SAM_WARN(MOD, "An item player " + std::to_string(from) + " gave to an ally (ticket " + std::to_string(id) + ") arrived after the transfer had failed; it was sent back to them.");
					sendBack(from, type, status, (int)beat, count, appearance, identified);
				}
			}
			return;
		}
		const Ticket t = found->second;
		if ( !t.give || !t.remote || !t.awaiting || t.player != from ) { return; }
		g_tickets.erase(found);
		if ( !ok )
		{
			const std::string why = rd.str8();
			fireFailed(t, rd.ok && !why.empty() ? why : "item_gone");
			return;
		}
		const int type = (int)rd.u32(), count = rd.u16(), status = rd.u8();
		const long long beat = rd.i64();
		const std::uint32_t appearance = rd.u32();
		const bool identified = rd.u8() != 0;
		if ( !rd.ok )
		{
			SAM_WARN(MOD, "Player " + std::to_string(from) + " answered an item given to an ally (ticket " + std::to_string(id) + ") with a broken message; it has left them (possible loss).");
			fireFailed(t, "link_reset");
			return;
		}
		// Not the item that was asked for (another type, or another count): nothing is made from it,
		// here or back in the player's hands. A S.A.M game always answers with the item it was asked
		// about, so only a broken or altered one gets here.
		if ( !replyMatches(t, type, count) )
		{
			SAM_WARN(MOD, "Player " + std::to_string(from) + " answered an item given to an ally (ticket " + std::to_string(id)
				+ ") with another item than the one asked for (type " + std::to_string(type) + " x" + std::to_string(count)
				+ ", asked type " + std::to_string(t.type) + " x" + std::to_string(t.count) + "); nothing was made.");
			fireFailed(t, "item_gone");
			return;
		}
		Stat* as = nullptr;
		if ( !monsterOf(t.allyUid, &as) || leaderOf(t.allyUid) != t.player )
		{
			sendBack(t.player, type, status, (int)beat, count, appearance, identified);
			fireFailed(t, "ally_gone");
			return;
		}
		if ( pocketsFull(as) )
		{
			sendBack(t.player, type, status, (int)beat, count, appearance, identified);
			fireFailed(t, "pockets_full");
			return;
		}
		Item* made = newItem((ItemType)type, (Status)status, (Sint16)beat, (Sint16)count, appearance, identified, &as->inventory);
		fireDone(t, made ? made->uid : 0);
	}

	void onHello(int player)
	{
		// The player's connection was repaired: a request that was out may have been lost, or the item may
		// already be off their side. Fail it so a script is not left waiting, and say so in the log.
		for ( auto it = g_tickets.begin(); it != g_tickets.end(); )
		{
			if ( it->second.awaiting && it->second.player == player )
			{
				const Ticket t = it->second;
				g_lost[t.id] = t;
				it = g_tickets.erase(it);
				SAM_WARN(MOD, "An item given to an ally by player " + std::to_string(player) + " (ticket " + std::to_string(t.id)
					+ ") was still waiting when their connection was repaired; it may have been taken from them (possible loss).");
				fireFailed(t, "link_reset");
			}
			else { ++it; }
		}
	}

	void onClear()
	{
		for ( const auto& kv : g_tickets )
		{
			if ( kv.second.awaiting )
			{
				SAM_WARN(MOD, "A new run began while an item given to an ally was in transit (ticket " + std::to_string(kv.first) + "; possible loss).");
			}
		}
		g_tickets.clear();
		g_lost.clear();   // a new run: nothing that arrives now belongs to it
	}
}

namespace
{
	struct AllyItemsNet
	{
		AllyItemsNet()
		{
			SAMNet::onClientOp(requestOp(), &SAMAllyItems::onGiveRequest);
			SAMNet::onHostOp(replyOp(), &SAMAllyItems::onGiveReply);
			SAMNet::addHelloHook(&SAMAllyItems::onHello);
			SAMNet::addClearHook(&SAMAllyItems::onClear);
		}
	};
	AllyItemsNet g_allyItemsNet;
}
