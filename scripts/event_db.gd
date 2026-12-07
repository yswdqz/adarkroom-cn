# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends Node

## Loads the complete 100% upstream MPL-2.0 event database (273 scenes across
## global, room, outside, encounters, 13 setpieces, and 6 executioner wings)
## compiled directly from doublespeakgames/adarkroom without web promo links.

var _data: Dictionary = {}

func _ready() -> void:
	_load_db()

func _load_db() -> void:
	var path := "res://data/events_upstream.json"
	if not FileAccess.file_exists(path):
		push_error("Missing events_upstream.json")
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_data = parsed

func get_setpiece(scene_id: String) -> Dictionary:
	var sp: Dictionary = _data.get("setpieces", {})
	return sp.get(scene_id, {})

func get_executioner(event_id: String) -> Dictionary:
	var ex: Dictionary = _data.get("executioner", {})
	return ex.get(event_id, {})

func get_event_by_id(event_id: String) -> Dictionary:
	var sp := get_setpiece(event_id)
	if not sp.is_empty():
		return sp
	return get_executioner(event_id)

func get_all_events_for_audit() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for bucket in ["global", "room", "outside", "encounters"]:
		for ev in _data.get(bucket, []):
			out.append(ev)
	for ev in _data.get("setpieces", {}).values():
		out.append(ev)
	for ev in _data.get("executioner", {}).values():
		out.append(ev)
	return out

func pick_random_event() -> Dictionary:
	var pool: Array[Dictionary] = []
	for bucket in ["global", "room", "outside"]:
		for ev in _data.get(bucket, []):
			var pred: String = str(ev.get("isAvailable", ""))
			if eval_is_available(pred):
				pool.append(ev)
	if pool.is_empty():
		return {}
	return pool[randi() % pool.size()]

func pick_encounter(dist: int, terrain: String = ";") -> Dictionary:
	var pool: Array[Dictionary] = []
	for ev in _data.get("encounters", []):
		var pred: String = str(ev.get("isAvailable", ""))
		if eval_encounter_available(pred, dist, terrain):
			pool.append(ev)
	if pool.is_empty():
		# Fallback if standing on a road tile
		for ev in _data.get("encounters", []):
			var pred: String = str(ev.get("isAvailable", ""))
			if eval_encounter_available(pred, dist, WorldSim.T_BARRENS):
				pool.append(ev)
	if pool.is_empty():
		return {}
	return pool[randi() % pool.size()]

func eval_is_available(pred: String) -> bool:
	var loc := GameState.active_location
	match pred:
		"thief_caught":
			return (loc == "room" or loc == "outside") and GameState.thieves_stage == 1
		"room_has_fur":
			return loc == "room" and GameState.get_store("fur") > 0
		"room_has_wood":
			return loc == "room" and GameState.get_store("wood") > 0
		"room_huts_5_to_19":
			return loc == "room" and GameState.get_building("hut") >= 5 and GameState.get_building("hut") < 20
		"room_world_unlocked":
			return loc == "room" and bool(GameState.features.get("world", false))
		"room_has_medicine":
			return loc == "room" and GameState.get_store("medicine") > 0
		"outside_has_traps":
			return loc == "outside" and GameState.get_building("trap") > 0
		"outside_hut_pop_gt_50":
			return loc == "outside" and GameState.get_building("hut") > 0 and GameState.population > 50
		"outside_sickness":
			return loc == "outside" and GameState.population > 10 and GameState.population < 50 and GameState.get_store("medicine") > 0
		"outside_plague":
			return loc == "outside" and GameState.population > 50 and GameState.get_store("medicine") > 0
		"outside_has_pop":
			return loc == "outside" and GameState.population > 0
		"outside_pop_city_cleared":
			return loc == "outside" and GameState.population > 0 and GameState.city_cleared
	return false

func eval_encounter_available(pred: String, dist: int, terrain: String) -> bool:
	match pred:
		"enc_t1_forest": return dist <= 10 and terrain == WorldSim.T_FOREST
		"enc_t1_barrens": return dist <= 10 and terrain == WorldSim.T_BARRENS
		"enc_t1_field": return dist <= 10 and terrain == WorldSim.T_FIELD
		"enc_t2_forest": return dist > 10 and dist <= 20 and terrain == WorldSim.T_FOREST
		"enc_t2_barrens": return dist > 10 and dist <= 20 and terrain == WorldSim.T_BARRENS
		"enc_t2_field": return dist > 10 and dist <= 20 and terrain == WorldSim.T_FIELD
		"enc_t3_forest": return dist > 20 and terrain == WorldSim.T_FOREST
		"enc_t3_barrens": return dist > 20 and terrain == WorldSim.T_BARRENS
		"enc_t3_field": return dist > 20 and terrain == WorldSim.T_FIELD
	return false

func eval_button_available(pred: String) -> bool:
	match pred:
		"": return true
		"no_compass": return GameState.get_store("compass") < 1
		"world_not_seen_all": return not GameState.world_seen_all
		"no_perk_scout": return not GameState.has_perk("scout")
		"no_perk_evasive": return not GameState.has_perk("evasive")
		"no_perk_precise": return not GameState.has_perk("precise")
		"no_perk_barbarian": return not GameState.has_perk("barbarian")
		"exec_no_engineering": return not bool(GameState.exp_flags.get("engineering", false))
		"exec_no_medical": return not bool(GameState.exp_flags.get("medical", false))
		"exec_no_martial": return not bool(GameState.exp_flags.get("martial", false))
		"exec_all_wings_done":
			return bool(GameState.exp_flags.get("engineering", false)) \
				and bool(GameState.exp_flags.get("medical", false)) \
				and bool(GameState.exp_flags.get("martial", false))
	return true
