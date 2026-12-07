# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends Node

## Authoritative static tables faithfully ported from A Dark Room (MPL-2.0):
## Buildings, Craftables, TradeGoods, Fabricator recipes, Workers, Perks,
## Weapons, Item Weights, Trap Drops, and Landmark definitions.

const FIRE_STATES: Array[Dictionary] = [
	{"value": 0, "text": "dead", "bgm": "fire-dead"},
	{"value": 1, "text": "smoldering", "bgm": "fire-smoldering"},
	{"value": 2, "text": "flickering", "bgm": "fire-flickering"},
	{"value": 3, "text": "burning", "bgm": "fire-burning"},
	{"value": 4, "text": "roaring", "bgm": "fire-roaring"},
]

const TEMP_STATES: Array[Dictionary] = [
	{"value": 0, "text": "freezing"},
	{"value": 1, "text": "cold"},
	{"value": 2, "text": "mild"},
	{"value": 3, "text": "warm"},
	{"value": 4, "text": "hot"},
]

const BUILDING_ORDER: Array[String] = [
	"trap", "cart", "hut", "lodge", "trading post",
	"tannery", "smokehouse", "workshop", "steelworks", "armoury"
]

const CRAFT_ORDER: Array[String] = [
	"torch", "waterskin", "cask", "water tank", "bone spear",
	"rucksack", "wagon", "convoy", "l armour", "i armour",
	"s armour", "iron sword", "steel sword", "rifle"
]

const BUY_ORDER: Array[String] = [
	"scales", "teeth", "iron", "coal", "steel",
	"medicine", "bullets", "energy cell", "bolas",
	"grenade", "bayonet", "alien alloy", "compass"
]

const FABRICATE_ORDER: Array[String] = [
	"energy blade", "fluid recycler", "cargo drone",
	"kinetic armour", "disruptor", "hypo", "stim",
	"plasma rifle", "glowstone"
]

const CRAFTABLES: Dictionary = {
	"trap": {
		"type": "building", "maximum": 10,
		"available_msg": "builder says she can make traps to catch any creatures might still be alive out there",
		"build_msg": "more traps to catch more creatures",
		"max_msg": "more traps won't help now",
		"audio": "build",
	},
	"cart": {
		"type": "building", "maximum": 1,
		"available_msg": "builder says she can make a cart for carrying wood",
		"build_msg": "the rickety cart will carry more wood from the forest",
		"audio": "build",
	},
	"hut": {
		"type": "building", "maximum": 20,
		"available_msg": "builder says there are more wanderers. says they'll work, too.",
		"build_msg": "builder puts up a hut, out in the forest. says word will get around.",
		"max_msg": "no more room for huts.",
		"audio": "build",
	},
	"lodge": {
		"type": "building", "maximum": 1,
		"available_msg": "villagers could help hunt, given the means",
		"build_msg": "the hunting lodge stands in the forest, a ways out of town",
		"audio": "build",
	},
	"trading post": {
		"type": "building", "maximum": 1,
		"available_msg": "a trading post would make commerce easier",
		"build_msg": "now the nomads have a place to set up shop, they might stick around a while",
		"audio": "build",
	},
	"tannery": {
		"type": "building", "maximum": 1,
		"available_msg": "builder says leather could be useful. says the villagers could make it.",
		"build_msg": "tannery goes up quick, on the edge of the village",
		"audio": "build",
	},
	"smokehouse": {
		"type": "building", "maximum": 1,
		"available_msg": "should cure the meat, or it'll spoil. builder says she can fix something up.",
		"build_msg": "builder finishes the smokehouse. she looks hungry.",
		"audio": "build",
	},
	"workshop": {
		"type": "building", "maximum": 1,
		"available_msg": "builder says she could make finer things, if she had the tools",
		"build_msg": "workshop's finally ready. builder's excited to get to it",
		"audio": "build",
	},
	"steelworks": {
		"type": "building", "maximum": 1,
		"available_msg": "builder says the villagers could make steel, given the tools",
		"build_msg": "a haze falls over the village as the steelworks fires up",
		"audio": "build",
	},
	"armoury": {
		"type": "building", "maximum": 1,
		"available_msg": "builder says it'd be useful to have a steady source of bullets",
		"build_msg": "armoury's done, welcoming back the weapons of the past.",
		"audio": "build",
	},
	"torch": {
		"type": "tool", "maximum": 999999,
		"build_msg": "a torch to keep the dark away",
		"cost": {"wood": 1, "cloth": 1},
		"audio": "craft",
	},
	"waterskin": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "this waterskin'll hold a bit of water, at least",
		"cost": {"leather": 50},
		"audio": "craft",
	},
	"cask": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "the cask holds enough water for longer expeditions",
		"cost": {"leather": 100, "iron": 20},
		"audio": "craft",
	},
	"water tank": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "never go thirsty again",
		"cost": {"iron": 100, "steel": 50},
		"audio": "craft",
	},
	"bone spear": {
		"type": "weapon", "maximum": 999999,
		"build_msg": "this spear's not elegant, but it's pretty good at stabbing",
		"cost": {"wood": 100, "teeth": 5},
		"audio": "craft",
	},
	"rucksack": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "carrying more means longer expeditions to the wilds",
		"cost": {"leather": 200},
		"audio": "craft",
	},
	"wagon": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "the wagon can carry a lot of supplies",
		"cost": {"wood": 500, "iron": 100},
		"audio": "craft",
	},
	"convoy": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "the convoy can haul mostly everything",
		"cost": {"wood": 1000, "iron": 200, "steel": 100},
		"audio": "craft",
	},
	"l armour": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "leather's not strong. better than rags, though.",
		"cost": {"leather": 200, "scales": 20},
		"audio": "craft",
	},
	"i armour": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "iron's stronger than leather",
		"cost": {"leather": 200, "iron": 100},
		"audio": "craft",
	},
	"s armour": {
		"type": "upgrade", "maximum": 1,
		"build_msg": "steel's stronger than iron",
		"cost": {"leather": 200, "steel": 100},
		"audio": "craft",
	},
	"iron sword": {
		"type": "weapon", "maximum": 999999,
		"build_msg": "sword is sharp. good protection out in the wilds.",
		"cost": {"wood": 200, "leather": 50, "iron": 20},
		"audio": "craft",
	},
	"steel sword": {
		"type": "weapon", "maximum": 999999,
		"build_msg": "the steel is strong, and the blade true.",
		"cost": {"wood": 500, "leather": 100, "steel": 20},
		"audio": "craft",
	},
	"rifle": {
		"type": "weapon", "maximum": 999999,
		"build_msg": "black powder and bullets, like the old days.",
		"cost": {"wood": 200, "steel": 50, "sulphur": 50},
		"audio": "craft",
	},
}

const TRADE_GOODS: Dictionary = {
	"scales": {"type": "good", "maximum": 999999, "cost": {"fur": 150}},
	"teeth": {"type": "good", "maximum": 999999, "cost": {"fur": 300}},
	"iron": {"type": "good", "maximum": 999999, "cost": {"fur": 150, "scales": 50}},
	"coal": {"type": "good", "maximum": 999999, "cost": {"fur": 200, "teeth": 50}},
	"steel": {"type": "good", "maximum": 999999, "cost": {"fur": 300, "scales": 50, "teeth": 50}},
	"medicine": {"type": "good", "maximum": 999999, "cost": {"scales": 50, "teeth": 30}},
	"bullets": {"type": "good", "maximum": 999999, "cost": {"scales": 10}},
	"energy cell": {"type": "good", "maximum": 999999, "cost": {"scales": 10, "teeth": 10}},
	"bolas": {"type": "weapon", "maximum": 999999, "cost": {"teeth": 10}},
	"grenade": {"type": "weapon", "maximum": 999999, "cost": {"scales": 100, "teeth": 50}},
	"bayonet": {"type": "weapon", "maximum": 999999, "cost": {"scales": 500, "teeth": 250}},
	"alien alloy": {"type": "good", "maximum": 999999, "cost": {"fur": 1500, "scales": 750, "teeth": 300}},
	"compass": {"type": "special", "maximum": 1, "cost": {"fur": 400, "scales": 20, "teeth": 10}},
}

const FABRICABLES: Dictionary = {
	"energy blade": {
		"label": "energy blade", "type": "weapon", "maximum": 999999, "quantity": 1,
		"blueprint": false, "cost": {"alien alloy": 1},
		"build_msg": "the blade hums, charged particles sparking and fizzing.",
	},
	"fluid recycler": {
		"label": "fluid recycler", "type": "upgrade", "maximum": 1, "quantity": 1,
		"blueprint": false, "cost": {"alien alloy": 2},
		"build_msg": "water out, water in. waste not, want not.",
	},
	"cargo drone": {
		"label": "cargo drone", "type": "upgrade", "maximum": 1, "quantity": 1,
		"blueprint": false, "cost": {"alien alloy": 2},
		"build_msg": "the workhorse of the wanderer fleet.",
	},
	"kinetic armour": {
		"label": "kinetic armour", "type": "upgrade", "maximum": 1, "quantity": 1,
		"blueprint": true, "cost": {"alien alloy": 2},
		"build_msg": "wanderer soldiers succeed by subverting the enemy's rage.",
	},
	"disruptor": {
		"label": "disruptor", "type": "weapon", "maximum": 999999, "quantity": 1,
		"blueprint": true, "cost": {"alien alloy": 1},
		"build_msg": "somtimes it is best not to fight.",
	},
	"hypo": {
		"label": "hypo", "type": "tool", "maximum": 999999, "quantity": 5,
		"blueprint": true, "cost": {"alien alloy": 1},
		"build_msg": "a handful of hypos. life in a vial.",
	},
	"stim": {
		"label": "stim", "type": "tool", "maximum": 999999, "quantity": 1,
		"blueprint": true, "cost": {"alien alloy": 1},
		"build_msg": "sometimes it is best to fight without restraint.",
	},
	"plasma rifle": {
		"label": "plasma rifle", "type": "weapon", "maximum": 999999, "quantity": 1,
		"blueprint": true, "cost": {"alien alloy": 1},
		"build_msg": "the peak of wanderer weapons technology, sleek and deadly.",
	},
	"glowstone": {
		"label": "glow stone", "type": "tool", "maximum": 1, "quantity": 1,
		"blueprint": true, "cost": {"alien alloy": 1},
		"build_msg": "a smooth, perfect sphere. its light is inextinguishable.",
	},
}

const WORKER_ORDER: Array[String] = [
	"gatherer", "hunter", "trapper", "tanner", "charcutier",
	"iron miner", "coal miner", "sulphur miner", "steelworker", "armourer"
]

const WORKER_INCOME: Dictionary = {
	"gatherer": {"delay": 10, "stores": {"wood": 1.0}},
	"hunter": {"delay": 10, "stores": {"fur": 0.5, "meat": 0.5}, "req_building": "lodge"},
	"trapper": {"delay": 10, "stores": {"meat": -1.0, "bait": 1.0}, "req_building": "lodge"},
	"tanner": {"delay": 10, "stores": {"fur": -5.0, "leather": 1.0}, "req_building": "tannery"},
	"charcutier": {"delay": 10, "stores": {"meat": -5.0, "wood": -5.0, "cured meat": 1.0}, "req_building": "smokehouse"},
	"iron miner": {"delay": 10, "stores": {"cured meat": -1.0, "iron": 1.0}, "req_building": "iron mine"},
	"coal miner": {"delay": 10, "stores": {"cured meat": -1.0, "coal": 1.0}, "req_building": "coal mine"},
	"sulphur miner": {"delay": 10, "stores": {"cured meat": -1.0, "sulphur": 1.0}, "req_building": "sulphur mine"},
	"steelworker": {"delay": 10, "stores": {"iron": -1.0, "coal": -1.0, "steel": 1.0}, "req_building": "steelworks"},
	"armourer": {"delay": 10, "stores": {"steel": -1.0, "sulphur": -1.0, "bullets": 1.0}, "req_building": "armoury"},
}

const TRAP_DROPS: Array[Dictionary] = [
	{"roll": 0.50, "name": "fur", "msg": "scraps of fur"},
	{"roll": 0.75, "name": "meat", "msg": "bits of meat"},
	{"roll": 0.85, "name": "scales", "msg": "strange scales"},
	{"roll": 0.93, "name": "teeth", "msg": "scattered teeth"},
	{"roll": 0.995, "name": "cloth", "msg": "tattered cloth"},
	{"roll": 1.01, "name": "charm", "msg": "a crudely made charm"},
]

const PERKS: Dictionary = {
	"boxer": {"desc": "punches do more damage", "notify": "learned to throw punches with purpose"},
	"martial artist": {"desc": "punches do even more damage.", "notify": "learned to fight quite effectively without weapons"},
	"unarmed master": {"desc": "punch twice as fast, and with even more force", "notify": "learned to strike faster without weapons"},
	"barbarian": {"desc": "melee weapons deal more damage", "notify": "learned to swing weapons with force"},
	"slow metabolism": {"desc": "go twice as far without eating", "notify": "learned how to ignore the hunger"},
	"desert rat": {"desc": "go twice as far without drinking", "notify": "learned to love the dry air"},
	"evasive": {"desc": "dodge attacks more effectively", "notify": "learned to be where they're not"},
	"precise": {"desc": "land blows more often", "notify": "learned to predict their movement"},
	"scout": {"desc": "see farther", "notify": "learned to look ahead"},
	"stealthy": {"desc": "better avoid conflict in the wild", "notify": "learned how not to be seen"},
	"gastronome": {"desc": "restore more health when eating", "notify": "learned to make the most of food"},
}

const WEAPON_ORDER: Array[String] = [
	"fists", "bone spear", "iron sword", "steel sword", "bayonet",
	"energy blade", "rifle", "laser rifle", "plasma rifle",
	"grenade", "bolas", "disruptor"
]

const WEAPONS: Dictionary = {
	"fists": {"verb": "punch", "type": "unarmed", "damage": 1, "cooldown": 2.0},
	"bone spear": {"verb": "stab", "type": "melee", "damage": 2, "cooldown": 2.0},
	"iron sword": {"verb": "swing", "type": "melee", "damage": 4, "cooldown": 2.0},
	"steel sword": {"verb": "slash", "type": "melee", "damage": 6, "cooldown": 2.0},
	"bayonet": {"verb": "thrust", "type": "melee", "damage": 8, "cooldown": 2.0},
	"energy blade": {"verb": "slice", "type": "melee", "damage": 10, "cooldown": 2.0},
	"rifle": {"verb": "shoot", "type": "ranged", "damage": 5, "cooldown": 1.0, "cost": {"bullets": 1}},
	"laser rifle": {"verb": "blast", "type": "ranged", "damage": 8, "cooldown": 1.0, "cost": {"energy cell": 1}},
	"plasma rifle": {"verb": "disintegrate", "type": "ranged", "damage": 12, "cooldown": 1.0, "cost": {"energy cell": 1}},
	"grenade": {"verb": "lob", "type": "ranged", "damage": 15, "cooldown": 5.0, "cost": {"grenade": 1}},
	"bolas": {"verb": "tangle", "type": "ranged", "damage": "stun", "cooldown": 15.0, "cost": {"bolas": 1}},
	"disruptor": {"verb": "stun", "type": "ranged", "damage": "stun", "cooldown": 15.0},
}

const ITEM_WEIGHTS: Dictionary = {
	"bone spear": 2.0,
	"iron sword": 3.0,
	"steel sword": 5.0,
	"rifle": 5.0,
	"bullets": 0.1,
	"energy cell": 0.2,
	"laser rifle": 5.0,
	"plasma rifle": 5.0,
	"bolas": 0.5,
}

const OUTFIT_ITEMS: Array[String] = [
	"cured meat", "medicine", "hypo", "stim", "torch", "glowstone",
	"bone spear", "iron sword", "steel sword", "bayonet", "energy blade",
	"rifle", "bullets", "laser rifle", "plasma rifle", "energy cell",
	"grenade", "bolas", "disruptor", "charm", "alien alloy"
]

const UPGRADE_ITEMS: Array[String] = [
	"waterskin", "cask", "water tank", "fluid recycler",
	"rucksack", "wagon", "convoy", "cargo drone",
	"l armour", "i armour", "s armour", "kinetic armour",
	"compass", "fleet beacon"
]

func get_building_cost(key: String, owned: int) -> Dictionary:
	match key:
		"trap":
			return {"wood": 10 + owned * 10}
		"cart":
			return {"wood": 30}
		"hut":
			return {"wood": 100 + owned * 50}
		"lodge":
			return {"wood": 200, "fur": 10, "meat": 5}
		"trading post":
			return {"wood": 400, "fur": 100}
		"tannery":
			return {"wood": 500, "fur": 50}
		"smokehouse":
			return {"wood": 600, "meat": 50}
		"workshop":
			return {"wood": 800, "leather": 100, "scales": 10}
		"steelworks":
			return {"wood": 1500, "iron": 100, "coal": 100}
		"armoury":
			return {"wood": 3000, "steel": 100, "sulphur": 50}
	return CRAFTABLES.get(key, {}).get("cost", {})

func get_item_weight(item_key: String) -> float:
	return float(ITEM_WEIGHTS.get(item_key, 1.0))

func is_weapon(item_key: String) -> bool:
	return WEAPONS.has(item_key) and item_key != "fists"

func is_upgrade(item_key: String) -> bool:
	return UPGRADE_ITEMS.has(item_key)
