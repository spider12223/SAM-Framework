/*-------------------------------------------------------------------------------

	S.A.M Framework (Support All Mods)
	File: sam_tuning.hpp
	Desc: a few numbers a mod puts on one player or one creature, that the engine reads as it works:
	      sam_set_attack_speed, sam_set_worn_weight, sam_set_hunger_rate, sam_set_shop_prices (a player)
	      and sam_set_body_scale (a creature).

	ATTACK SPEED. A swing is stepped on the attacker's own machine, once a tick (actHudWeapon). A faster
	player gets extra steps while a swing or its charge is under way, a slower one misses some, so the
	whole swing changes speed and still lands where it always did. Bows and crossbows are not stepped
	that way: their draw time is a number (rangedAttackGetSpeedModifier), and it is divided instead.

	WORN WEIGHT. What a player wears counts this much towards how slow they are. The bag and the gold
	count as always.

	HUNGER, PRICES. How fast a player gets hungry (the host counts it) and what they pay and get in a
	shop. The player's own machine shows the price and pays it, the host counts it again: same numbers.

	BODY SCALE. Only how a creature is drawn, limbs and gear with it, grown from the floor under it.
	Its reach, its hitbox and where it shoots from do not change.

	LIFETIME. The player numbers stay until changed or until the run ends; they are not in the save. A
	body scale is dropped at a floor change, when the creature goes, or by setting 1.

	OPS -- host -> client: EntityFirst+7 SCALE  [u32 uid][f64 scale, 1 = gone],
	                       EntityFirst+8 PLAYER [u8 player][u8 which][f64].

	No-op without a mod: every number is 1, and every hook asks that first. Game build only.

-------------------------------------------------------------------------------*/

#pragma once

#include <cstdint>
#include <string>

class Entity;
class Stat;

namespace SAMTuning
{
	enum Which : int { ATTACK_SPEED, WORN_WEIGHT, HUNGER_RATE, BUY_PRICE, SELL_PRICE, WHICH_COUNT };

	// Any machine. 1 for a player nobody changed, and for an index that is no player.
	double get(int player, Which which);
	// Host. False with `why` for a bad player or a number outside 0.25..4 (speed) or 0..10 (the rest).
	bool allows(int player, Which which, double value, std::string& why);   // would set() take it?
	bool set(int player, Which which, double value, std::string& why);

	// The swing (acthudweapon.cpp): how many steps `player`'s swing gets this tick. 1 without a mod.
	int swingSteps(int player);
	// rangedAttackGetSpeedModifier: whose stats these are, and what to divide their draw time by.
	double attackSpeedOf(const Stat* stats);
	// Entity::getHungerTickRate: ticks between two points of hunger, longer or shorter. A rate of 0 = never.
	int hungerTicks(const Stat* stats, int ticks);
	// Item::buyValue / sellValue.
	int price(int player, Which which, int gold);

	// Host. 0.2..5; 1 takes it back. False with `why` for a uid that names nothing or a bad number.
	bool setBodyScale(std::uint32_t uid, double scale, std::string& why);
	double bodyScale(std::uint32_t uid);   // any machine; 1 = as made
	// glDrawVoxel: moves the model's place away from the ground under its creature, and gives how
	// much larger to draw it. False (and nothing written) for a model nobody scaled.
	bool scaleModel(const Entity* e, double& x, double& y, double& z, double& scale);

	// Host and singleplayer (SAMMpEntities::onFloorChange).
	void onFloorChange();
}
