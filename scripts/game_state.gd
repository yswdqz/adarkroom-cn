# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends Node

## Authoritative game state, simulation loop, Multi-Gear Time Accelerator
## (1x / 2x / 4x / 8x / 16x + combat auto-1x safety), save/load & prestige.

signal state_changed
signal notification_added(text: String)
signal location_unlocked(loc_id: String)
signal event_requested(event_data: Dictionary)
signal dark_mode_changed(is_dark: bool)
signal time_scale_changed(scale: float)
signal cooldown_started(btn_id: String, duration: float)
signal entered_world
signal exited_world(died: bool)
signal entered_space
signal exited_space(won: bool)
signal game_restarted

const SAVE_PATH := "user://savegame.json"
const PRESTIGE_PATH := "user://prestige.json"
const SPEED_STEPS: Array[int] = [1, 2, 4, 8, 16]

# Core game timings (seconds at 1x)
const FIRE_COOL_DELAY := 300.0
const ROOM_WARM_DELAY := 30.0
const BUILDER_STATE_DELAY := 30.0
const STOKE_COOLDOWN := 10.0
const NEED_WOOD_DELAY := 15.0
const GATHER_DELAY := 60.0
const TRAPS_DELAY := 90.0
const DEATH_COOLDOWN := 120.0
const LIFTOFF_COOLDOWN := 120.0
const HUT_ROOM := 4

# Config & Accelerator
var time_scale: float = 1.0
var combat_normal_speed: bool = true
var dark_mode: bool = false
var sound_on: bool = false
var audio_alert_shown: bool = false
var privacy_accepted: bool = false
var in_combat: bool = false
var event_modal_open: bool = false
var active_location: String = "room"

# Persistent Game State
var fire_level: int = 0
var temp_level: int = 0
var builder_level: int = -1
var seen_forest: bool = false
var seen_ship: bool = false
var seen_fabricator: bool = false
var seen_liftoff_warning: bool = false

var features: Dictionary = {
	"room": true,
	"outside": false,
	"path": false,
	"world": false,
	"fabricator": false,
	"ship": false,
}

var stores: Dictionary = {}
var buildings: Dictionary = {}
var workers: Dictionary = {}
var population: int = 0
var perks: Dictionary = {}
var blueprints: Dictionary = {}
var outfit: Dictionary = {}
var seen_craftables: Dictionary = {}
var income_timers: Dictionary = {}

# Ship state
var ship_hull: int = 0
var ship_thrusters: int = 1

# Exploration persistent map & active expedition state
var world_map: Array = []
var world_mask: Array = []
var world_flags: Dictionary = {} # persistent executioner / engineering / martial / medical
var world_seen_all: bool = false
var compass_direction: String = "north"
var expedition_active: bool = false
var exp_map: Array = []
var exp_mask: Array = []
var exp_pos: Vector2i = WorldSim.VILLAGE_POS
var exp_water: int = 10
var exp_hp: int = 10
var exp_food_moves: int = 0
var exp_water_moves: int = 0
var exp_fight_moves: int = 0
var exp_starving: bool = false
var exp_thirsty: bool = false
var exp_danger: bool = false
var exp_used_outposts: Dictionary = {}
var exp_flags: Dictionary = {} # ironmine, coalmine, sulphurmine, ship, executioner, engineering, martial, medical

# Hidden perk counters & prestige
var starved_deaths: int = 0
var dehydrated_deaths: int = 0
var fist_punches: int = 0
var thieves_stage: int = 0 # 0=not started, 1=active stealing, 2=resolved
var city_cleared: bool = false
var stolen_stores: Dictionary = {}
var prestige_score: int = 0
var prestige_stores: Dictionary = {}

# Simulation timers (all advance by delta * time_scale!)
var _t_fire_cool: float = FIRE_COOL_DELAY
var _t_room_warm: float = ROOM_WARM_DELAY
var _t_builder: float = -1.0
var _t_unlock_forest: float = -1.0
var _t_income: float = 1.0
var _t_pop: float = 90.0
var _t_random_event: float = 210.0
var _t_autosave: float = 20.0
var _save_dirty: bool = false
var _save_debounce: float = 0.0
var _delayed_events: Array[Dictionary] = []

# Active button cooldowns: id -> {"rem": float, "total": float}
var cooldowns: Dictionary = {}

# Notification log buffer (newest first)
var notifications: Array[String] = []
var queued_notifications: Dictionary = {}

func _ready() -> void:
	_load_prestige()
	if not load_game():
		_init_new_game_state()
	AudioMgr.set_enabled(sound_on)
	_play_current_location_bgm()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _save_dirty:
			save_game()

func _init_new_game_state() -> void:
	fire_level = 0
	temp_level = 0
	builder_level = -1
	seen_forest = false
	seen_ship = false
	seen_fabricator = false
	seen_liftoff_warning = false
	features = {"room": true, "outside": false, "path": false, "world": false, "fabricator": false, "ship": false}
	stores = {}
	buildings = {}
	workers = {}
	population = 0
	perks = {}
	blueprints = {}
	outfit = {}
	seen_craftables = {}
	income_timers = {}
	ship_hull = 0
	ship_thrusters = 1
	world_map = []
	world_mask = []
	world_flags = {}
	world_seen_all = false
	expedition_active = false
	starved_deaths = 0
	dehydrated_deaths = 0
	fist_punches = 0
	thieves_stage = 0
	city_cleared = false
	stolen_stores = {}
	cooldowns = {}
	notifications = []
	queued_notifications = {}
	_delayed_events = []
	_t_fire_cool = FIRE_COOL_DELAY
	_t_room_warm = ROOM_WARM_DELAY
	_t_builder = -1.0
	_t_unlock_forest = -1.0
	_t_income = 1.0
	_t_pop = randf_range(30.0, 180.0)
	_t_random_event = randf_range(180.0, 360.0)
	_save_dirty = false
	_save_debounce = 0.0
	event_modal_open = false
	active_location = "room"

	notify("room", Loc.sentence("the room is {0}", [Loc.t("freezing")]))
	notify("room", Loc.sentence("the fire is {0}", [Loc.t("dead")]))

func _process(delta: float) -> void:
	var dt := delta * get_effective_scale()

	# 1. Button cooldowns (combat buttons stay 1x when combat_normal_speed is true)
	var finished_cds: Array[String] = []
	for cd_id: String in cooldowns.keys():
		var cd_data: Dictionary = cooldowns[cd_id]
		var cd_scale := 1.0 if (in_combat and combat_normal_speed and cd_id.begins_with("combat_")) else time_scale
		cd_data["rem"] = float(cd_data["rem"]) - delta * cd_scale
		if float(cd_data["rem"]) <= 0.0:
			finished_cds.append(cd_id)
	for cd_id in finished_cds:
		cooldowns.erase(cd_id)

	if active_location == "space":
		return

	# 2. Fire cooling (matches upstream room.js coolFire lines 728-741)
	if fire_level > 0:
		_t_fire_cool -= dt
		if _t_fire_cool <= 0.0:
			_t_fire_cool = FIRE_COOL_DELAY
			if fire_level <= 2 and builder_level >= 4 and get_store("wood") > 0:
				notify("room", Loc.sentence("builder stokes the fire"))
				add_store("wood", -1, true)
				fire_level += 1
			if fire_level > 0:
				fire_level = maxi(0, fire_level - 1)
				notify("room", Loc.sentence("the fire is {0}", [Loc.t(GameData.FIRE_STATES[fire_level]["text"])]))
				if active_location == "room":
					_play_current_location_bgm()
				state_changed.emit()

	# 3. Room temperature adjustment (matches upstream room.js adjustTemp lines 743-757)
	_t_room_warm -= dt
	if _t_room_warm <= 0.0:
		_t_room_warm = ROOM_WARM_DELAY
		if temp_level < fire_level:
			temp_level += 1
			notify("room", Loc.sentence("the room is {0}", [Loc.t(GameData.TEMP_STATES[temp_level]["text"])]))
			state_changed.emit()
		elif temp_level > fire_level:
			temp_level -= 1
			notify("room", Loc.sentence("the room is {0}", [Loc.t(GameData.TEMP_STATES[temp_level]["text"])]))
			state_changed.emit()

	# 4. Builder progression
	if _t_builder > 0.0:
		_t_builder -= dt
		if _t_builder <= 0.0:
			_advance_builder_state()

	# 5. Delayed forest unlock
	if _t_unlock_forest > 0.0:
		_t_unlock_forest -= dt
		if _t_unlock_forest <= 0.0:
			_t_unlock_forest = -1.0
			unlock_outside()

	# 6. Worker & builder income ticks (1 game-second per tick)
	_t_income -= dt
	if _t_income <= 0.0:
		var ticks := mini(20, int(floor(-_t_income)) + 1)
		_t_income += float(ticks)
		for _i in range(ticks):
			_tick_income()

	# 7. Villager population growth
	if get_building("hut") > 0 and population < get_max_population():
		_t_pop -= dt
		if _t_pop <= 0.0:
			_increase_population()
			_t_pop = randf_range(30.0, 180.0)

	# 8. Delayed narrative events (e.g. Mysterious Wanderer return)
	if not _delayed_events.is_empty():
		var still_waiting: Array[Dictionary] = []
		for item in _delayed_events:
			item["rem"] = float(item["rem"]) - dt
			if float(item["rem"]) <= 0.0:
				_trigger_delayed_event(item)
			else:
				still_waiting.append(item)
		_delayed_events = still_waiting

	# 9. Random event scheduler (only outside World/Space and when no modal/combat is open)
	if not expedition_active and not in_combat and not event_modal_open:
		_t_random_event -= dt
		if _t_random_event <= 0.0:
			_try_trigger_random_event()

	# 10. Debounced & periodic autosave (wall-clock seconds, avoids Android flash I/O stutter)
	if _save_dirty:
		_save_debounce -= delta
		if _save_debounce <= 0.0:
			save_game()
	_t_autosave -= delta
	if _t_autosave <= 0.0:
		_t_autosave = 20.0
		save_game()

func get_effective_scale() -> float:
	if in_combat and combat_normal_speed:
		return 1.0
	return time_scale

func get_combat_scale() -> float:
	return 1.0 if combat_normal_speed else time_scale

func set_time_scale(new_scale: float) -> void:
	time_scale = clampf(new_scale, 1.0, 16.0)
	time_scale_changed.emit(time_scale)
	request_save()

func set_combat_normal_speed(enabled: bool) -> void:
	combat_normal_speed = enabled
	request_save()

func set_dark_mode(enabled: bool) -> void:
	dark_mode = enabled
	dark_mode_changed.emit(dark_mode)
	request_save()

func set_sound_on(enabled: bool) -> void:
	sound_on = enabled
	AudioMgr.set_enabled(sound_on)
	request_save()

# --- Notifications ---
func notify(loc_id: String, text: String) -> void:
	if text.is_empty():
		return
	if not loc_id.is_empty() and loc_id != active_location:
		if not queued_notifications.has(loc_id):
			queued_notifications[loc_id] = []
		queued_notifications[loc_id].append(text)
	else:
		_push_notification(text)

func _push_notification(text: String) -> void:
	notifications.push_front(text)
	if notifications.size() > 50:
		notifications.resize(50)
	notification_added.emit(text)

func flush_notifications_for(loc_id: String) -> void:
	if queued_notifications.has(loc_id):
		var arr: Array = queued_notifications[loc_id]
		queued_notifications.erase(loc_id)
		for msg in arr:
			_push_notification(str(msg))

# --- Cooldowns ---
func start_cooldown(btn_id: String, duration: float) -> void:
	if duration <= 0.0:
		return
	cooldowns[btn_id] = {"rem": duration, "total": duration}
	cooldown_started.emit(btn_id, duration)

func is_on_cooldown(btn_id: String) -> bool:
	return cooldowns.has(btn_id) and float(cooldowns[btn_id]["rem"]) > 0.0

func get_cooldown_ratio(btn_id: String) -> float:
	if not cooldowns.has(btn_id):
		return 0.0
	var d: Dictionary = cooldowns[btn_id]
	var total := float(d["total"])
	if total <= 0.0:
		return 0.0
	return clampf(float(d["rem"]) / total, 0.0, 1.0)

func clear_cooldown(btn_id: String) -> void:
	cooldowns.erase(btn_id)

# --- Stores, Buildings, Workers, Perks ---
func get_store(key: String) -> int:
	return int(stores.get(key, 0))

func has_store_seen(key: String) -> bool:
	return stores.has(key)

func add_store(key: String, delta_val: int, silent: bool = false) -> void:
	var cur := int(stores.get(key, 0))
	var next_val := maxi(0, cur + delta_val)
	stores[key] = next_val
	if key == "compass" and next_val > 0 and not features.get("path", false):
		unlock_path()
	# Upstream room.js:875 — thieves start when any store > 5000 and world is unlocked
	if thieves_stage == 0 and next_val > 5000 and bool(features.get("world", false)):
		thieves_stage = 1
	if not silent:
		_check_newly_available_craftables()
		state_changed.emit()

func add_stores(dict: Dictionary) -> void:
	for k: String in dict.keys():
		add_store(k, int(dict[k]), true)
	_check_newly_available_craftables()
	state_changed.emit()

func can_afford(cost: Dictionary) -> bool:
	for k: String in cost.keys():
		if get_store(k) < int(cost[k]):
			return false
	return true

func pay_cost(cost: Dictionary) -> bool:
	if not can_afford(cost):
		for k: String in cost.keys():
			if get_store(k) < int(cost[k]):
				var msg_key := "not enough " + k
				var translated := Loc.t(msg_key)
				if translated == msg_key:
					translated = Loc.t(k) + Loc.t("not enough ")
				notify("", translated)
				break
		return false
	for k: String in cost.keys():
		add_store(k, -int(cost[k]), true)
	state_changed.emit()
	return true

func get_building(key: String) -> int:
	return int(buildings.get(key, 0))

func add_building(key: String, delta_val: int) -> void:
	buildings[key] = maxi(0, get_building(key) + delta_val)
	_check_newly_available_craftables()
	state_changed.emit()

func get_max_population() -> int:
	return get_building("hut") * HUT_ROOM

func get_worker(role: String) -> int:
	if role == "gatherer":
		var assigned := 0
		for r: String in workers.keys():
			if r != "gatherer":
				assigned += int(workers[r])
		return maxi(0, population - assigned)
	return int(workers.get(role, 0))

func adjust_worker(role: String, delta_val: int) -> void:
	if role == "gatherer":
		return
	var cur := get_worker(role)
	var free_gatherers := get_worker("gatherer")
	if delta_val > 0:
		var add_amt := mini(delta_val, free_gatherers)
		if add_amt > 0:
			workers[role] = cur + add_amt
			state_changed.emit()
	elif delta_val < 0:
		var rem_amt := mini(-delta_val, cur)
		if rem_amt > 0:
			workers[role] = cur - rem_amt
			state_changed.emit()

func kill_villagers(num: int) -> void:
	var killed := mini(num, population)
	population = maxi(0, population - killed)
	# Trim workers if total assigned exceeds remaining population
	var excess := 0
	for r: String in workers.keys():
		if r != "gatherer":
			excess += int(workers[r])
	excess -= population
	if excess > 0:
		for r: String in workers.keys():
			if r == "gatherer":
				continue
			var take := mini(excess, int(workers[r]))
			workers[r] = int(workers[r]) - take
			excess -= take
			if excess <= 0:
				break
	state_changed.emit()

func has_perk(p: String) -> bool:
	return bool(perks.get(p, false))

func add_perk(p: String) -> void:
	if has_perk(p):
		return
	perks[p] = true
	var info: Dictionary = GameData.PERKS.get(p, {})
	if info.has("notify"):
		notify("", Loc.sentence(str(info["notify"])))
	state_changed.emit()

func destroy_huts(num: int, allow_empty: bool = false) -> int:
	# Exact upstream outside.js destroyHuts (lines 224-252)
	var dead := 0
	for _i in range(num):
		var pop := population
		var rate := float(pop) / float(HUT_ROOM)
		var full := int(floor(rate))
		var huts := get_building("hut") if allow_empty else int(ceil(rate))
		if huts <= 0 or get_building("hut") <= 0:
			break
		var target := randi_range(1, huts)
		var inhabitants := 0
		if target <= full:
			inhabitants = HUT_ROOM
		elif target == full + 1:
			inhabitants = pop % HUT_ROOM
		add_building("hut", -1)
		if inhabitants > 0:
			kill_villagers(inhabitants)
			dead += inhabitants
	return dead

func get_net_income_per_10s() -> Dictionary:
	var net: Dictionary = {}
	if builder_level >= 4:
		net["wood"] = float(net.get("wood", 0.0)) + 2.0
	for role: String in GameData.WORKER_ORDER:
		var count := get_worker(role)
		if count <= 0:
			continue
		var info: Dictionary = GameData.WORKER_INCOME[role]
		var st: Dictionary = info["stores"]
		for k: String in st.keys():
			net[k] = float(net.get(k, 0.0)) + float(st[k]) * count
	if thieves_stage == 1:
		net["wood"] = float(net.get("wood", 0.0)) - 10.0
		net["fur"] = float(net.get("fur", 0.0)) - 5.0
		net["meat"] = float(net.get("meat", 0.0)) - 5.0
	return net

func _tick_income() -> void:
	var changed := false
	# Builder passive wood income (2 wood every 10s)
	if builder_level >= 4:
		var b_rem := int(income_timers.get("builder", 10)) - 1
		if b_rem <= 0:
			b_rem = 10
			add_store("wood", 2, true)
			changed = true
		income_timers["builder"] = b_rem

	# Workers income (every 10s)
	for role: String in GameData.WORKER_ORDER:
		var count := get_worker(role)
		if count <= 0:
			continue
		var info: Dictionary = GameData.WORKER_INCOME[role]
		var delay := int(info["delay"])
		var rem := int(income_timers.get(role, delay)) - 1
		if rem <= 0:
			rem = delay
			var st: Dictionary = info["stores"]
			# Check if inputs are affordable
			var ok := true
			for k: String in st.keys():
				var v := int(round(float(st[k]) * count))
				if v < 0 and get_store(k) + v < 0:
					ok = false
					break
			if ok:
				for k: String in st.keys():
					var v := int(round(float(st[k]) * count))
					if v != 0:
						add_store(k, v, true)
						changed = true
		income_timers[role] = rem

	# Thieves drain if active (exact upstream state_manager.js startThieves: wood -10, fur -5, meat -5 per 10s)
	if thieves_stage == 1:
		var t_rem := int(income_timers.get("thieves", 10)) - 1
		if t_rem <= 0:
			t_rem = 10
			var thief_drain := {"wood": 10, "fur": 5, "meat": 5}
			for k: String in thief_drain.keys():
				var steal := mini(get_store(k), int(thief_drain[k]))
				if steal > 0:
					add_store(k, -steal, true)
					stolen_stores[k] = int(stolen_stores.get(k, 0)) + steal
					changed = true
		income_timers["thieves"] = t_rem

	if changed:
		_check_newly_available_craftables()
		state_changed.emit()

# --- Room Actions ---
func light_or_stoke_fire() -> void:
	if is_on_cooldown("fire"):
		return
	if fire_level == 0:
		if has_store_seen("wood") and get_store("wood") < 5:
			notify("room", Loc.sentence("not enough wood to get the fire going"))
			return
		if has_store_seen("wood"):
			add_store("wood", -5, true)
		fire_level = 3
		AudioMgr.play_sfx("light-fire")
	else:
		if has_store_seen("wood") and get_store("wood") < 1:
			notify("room", Loc.sentence("the wood has run out"))
			return
		if has_store_seen("wood"):
			add_store("wood", -1, true)
		fire_level = mini(4, fire_level + 1)
		AudioMgr.play_sfx("stoke-fire")

	# Exact upstream room.js onFireChange (lines 707-726)
	notify("room", Loc.sentence("the fire is {0}", [Loc.t(GameData.FIRE_STATES[fire_level]["text"])]))
	if fire_level > 1 and builder_level < 0:
		builder_level = 0
		notify("room", Loc.sentence("the light from the fire spills from the windows, out into the dark"))
		_t_builder = BUILDER_STATE_DELAY
	start_cooldown("fire", STOKE_COOLDOWN)
	_t_fire_cool = FIRE_COOL_DELAY
	_play_current_location_bgm()
	state_changed.emit()
	request_save()

func _advance_builder_state() -> void:
	# Exact upstream room.js updateBuilderState (lines 767-793) + standing up at level 3->4
	if builder_level == 0:
		notify("room", Loc.sentence("a ragged stranger stumbles through the door and collapses in the corner"))
		builder_level = 1
		if not features.get("outside", false):
			_t_unlock_forest = NEED_WOOD_DELAY
		_t_builder = BUILDER_STATE_DELAY
	elif builder_level == 1:
		if temp_level >= 3:
			notify("room", Loc.sentence("the stranger shivers, and mumbles quietly. her words are unintelligible."))
			builder_level = 2
		_t_builder = BUILDER_STATE_DELAY
	elif builder_level == 2:
		if temp_level >= 3:
			notify("room", Loc.sentence("the stranger in the corner stops shivering. her breathing calms."))
			builder_level = 3
			_t_builder = BUILDER_STATE_DELAY
		else:
			_t_builder = BUILDER_STATE_DELAY
	elif builder_level == 3:
		_complete_builder_wakeup()
	else:
		_t_builder = -1.0
	_check_newly_available_craftables()
	state_changed.emit()
	request_save()

func _complete_builder_wakeup() -> void:
	if builder_level != 3:
		return
	builder_level = 4
	_t_builder = -1.0
	notify("room", Loc.sentence("the stranger is standing by the fire. she says she can help. says she builds things."))
	_check_newly_available_craftables()

func unlock_outside() -> void:
	if features.get("outside", false):
		return
	features["outside"] = true
	if not has_store_seen("wood"):
		stores["wood"] = 4
	notify("room", Loc.sentence("the wind howls outside"))
	notify("room", Loc.sentence("the wood is running out"))
	location_unlocked.emit("outside")
	state_changed.emit()

func unlock_path() -> void:
	if features.get("path", false):
		return
	features["path"] = true
	_ensure_world_generated()
	notify("room", Loc.sentence("the compass points " + compass_direction))
	location_unlocked.emit("path")
	state_changed.emit()

func unlock_fabricator() -> void:
	if features.get("fabricator", false):
		return
	features["fabricator"] = true
	notify("", Loc.sentence("builder knows the strange device when she sees it. takes it for herself real quick. doesn't ask where it came from."))
	location_unlocked.emit("fabricator")
	state_changed.emit()

func unlock_ship() -> void:
	if features.get("ship", false):
		return
	features["ship"] = true
	location_unlocked.emit("ship")
	state_changed.emit()

func _ensure_world_generated() -> void:
	if world_map.is_empty():
		var has_cache := not prestige_stores.is_empty()
		world_map = WorldSim.generate_map(has_cache)
		world_mask = WorldSim.new_mask(get_light_radius())
		features["world"] = true
	var ship_pos := WorldSim.find_tile(world_map, WorldSim.T_SHIP)
	compass_direction = WorldSim.compass_dir(ship_pos)

func is_craftable_unlocked(key: String) -> bool:
	# Exact upstream room.js craftUnlocked (lines 1073-1103)
	if seen_craftables.get(key, false):
		return true
	var info: Dictionary = GameData.CRAFTABLES.get(key, {})
	if info.is_empty():
		return false
	var ctype: String = str(info["type"])
	if ctype == "building" and get_building(key) > 0:
		seen_craftables[key] = true
		return true
	if builder_level < 4:
		return false
	if (ctype == "weapon" or ctype == "upgrade" or ctype == "tool") and get_building("workshop") <= 0:
		return false
	var owned := get_building(key) if ctype == "building" else get_store(key)
	var cost: Dictionary = GameData.get_building_cost(key, owned) if ctype == "building" else info.get("cost", {})
	if cost.has("wood") and float(get_store("wood")) < float(cost["wood"]) * 0.5:
		return false
	for c: String in cost.keys():
		if get_store(c) <= 0:
			return false
	return true

func is_trade_good_unlocked(key: String) -> bool:
	# Exact upstream room.js buyUnlocked (lines 1105-1115)
	if seen_craftables.get("buy_" + key, false):
		return true
	if get_building("trading post") <= 0:
		return false
	if key == "compass" or has_store_seen(key):
		return true
	return false

func _check_newly_available_craftables() -> void:
	for key in GameData.BUILDING_ORDER:
		if not seen_craftables.get(key, false) and is_craftable_unlocked(key):
			seen_craftables[key] = true
			if get_building(key) == 0:
				var info: Dictionary = GameData.CRAFTABLES[key]
				if info.has("available_msg"):
					notify("room", Loc.sentence(str(info["available_msg"])))
	for key in GameData.CRAFT_ORDER:
		if not seen_craftables.get(key, false) and is_craftable_unlocked(key):
			seen_craftables[key] = true
	for key in GameData.BUY_ORDER:
		if not seen_craftables.get("buy_" + key, false) and is_trade_good_unlocked(key):
			seen_craftables["buy_" + key] = true

func build_or_craft(key: String) -> bool:
	var info: Dictionary = GameData.CRAFTABLES.get(key, {})
	if info.is_empty():
		return false
	# Exact upstream room.js:1005 — builder refuses when room is freezing or cold
	if temp_level <= 1:
		notify("room", Loc.sentence("builder just shivers"))
		return false
	var ctype: String = str(info["type"])
	var owned := get_building(key) if ctype == "building" else get_store(key)
	var max_v := int(info.get("maximum", 999999))
	if owned >= max_v:
		if info.has("max_msg"):
			notify("room", Loc.sentence(str(info["max_msg"])))
		return false
	var cost: Dictionary = GameData.get_building_cost(key, owned) if ctype == "building" else info.get("cost", {})
	if not pay_cost(cost):
		return false
	if ctype == "building":
		add_building(key, 1)
		if key == "hut" and population == 0:
			_t_pop = randf_range(30.0, 180.0)
		if get_building(key) >= max_v and info.has("max_msg"):
			notify("room", Loc.sentence(str(info["max_msg"])))
	else:
		add_store(key, 1)
	AudioMgr.play_sfx(str(info.get("audio", "craft")))
	if info.has("build_msg"):
		notify("room", Loc.sentence(str(info["build_msg"])))
	request_save()
	return true

func buy_good(key: String) -> bool:
	var info: Dictionary = GameData.TRADE_GOODS.get(key, {})
	if info.is_empty():
		return false
	var max_v := int(info.get("maximum", 999999))
	if get_store(key) >= max_v:
		return false
	var cost: Dictionary = info.get("cost", {})
	if not pay_cost(cost):
		return false
	add_store(key, 1)
	AudioMgr.play_sfx("buy")
	request_save()
	return true

func fabricate_item(key: String) -> bool:
	var info: Dictionary = GameData.FABRICABLES.get(key, {})
	if info.is_empty():
		return false
	if bool(info.get("blueprint", false)) and not bool(blueprints.get(key, false)):
		return false
	var max_v := int(info.get("maximum", 999999))
	if get_store(key) >= max_v:
		return false
	if not pay_cost(info.get("cost", {})):
		return false
	add_store(key, int(info.get("quantity", 1)))
	AudioMgr.play_sfx("craft")
	notify("fabricator", Loc.sentence(str(info.get("build_msg", ""))))
	request_save()
	return true

# --- Outside Actions ---
func gather_wood() -> void:
	if is_on_cooldown("gather"):
		return
	var amt := 50 if get_building("cart") > 0 else 10
	add_store("wood", amt)
	AudioMgr.play_sfx("gather-wood")
	notify("outside", Loc.sentence("dry brush and dead branches litter the forest floor"))
	start_cooldown("gather", GATHER_DELAY)
	request_save()

func check_traps() -> void:
	if is_on_cooldown("traps") or get_building("trap") <= 0:
		return
	var num_traps := get_building("trap")
	var bait_used := mini(get_store("bait"), num_traps)
	if bait_used > 0:
		add_store("bait", -bait_used, true)
	var drops := num_traps + bait_used
	var found: Dictionary = {}
	var msgs: Array[String] = []
	for _i in range(drops):
		var r := randf()
		for td in GameData.TRAP_DROPS:
			if r < float(td["roll"]):
				var item_name: String = str(td["name"])
				found[item_name] = int(found.get(item_name, 0)) + 1
				var m := Loc.t(str(td["msg"]))
				if not msgs.has(m):
					msgs.append(m)
				break
	add_stores(found)
	AudioMgr.play_sfx("check-traps")
	var joined := "、".join(msgs)
	notify("outside", Loc.t("the traps contain ") + joined + "。")
	start_cooldown("traps", TRAPS_DELAY)
	request_save()

func get_outside_title() -> String:
	var huts := get_building("hut")
	if huts == 0:
		return Loc.t("A Silent Forest")
	if huts == 1:
		return Loc.t("A Lonely Hut")
	if huts <= 4:
		return Loc.t("A Tiny Village")
	if huts <= 8:
		return Loc.t("A Modest Village")
	if huts <= 14:
		return Loc.t("A Large Village")
	return Loc.t("A Raucous Village")

func _increase_population() -> void:
	var space := get_max_population() - population
	if space <= 0:
		return
	# Exact upstream outside.js:184 — random in [space/2, space), min 1
	var added := clampi(int(floor(randf() * (space / 2.0) + space / 2.0)), 1, space)
	population += added
	if added == 1:
		notify("", Loc.sentence("a stranger arrives in the night"))
	elif added < 5:
		notify("", Loc.sentence("a weathered family takes up in one of the huts."))
	elif added < 10:
		notify("", Loc.sentence("a small group arrives, all dust and bones."))
	elif added < 30:
		notify("", Loc.sentence("a convoy lurches in, equal parts worry and hope."))
	else:
		notify("", Loc.sentence("the town's booming. word does get around."))
	state_changed.emit()

# --- Path & World Stats ---
func get_bag_capacity() -> float:
	if get_store("cargo drone") > 0:
		return 110.0
	if get_store("convoy") > 0:
		return 70.0
	if get_store("wagon") > 0:
		return 40.0
	if get_store("rucksack") > 0:
		return 20.0
	return 10.0

func get_outfit_used_weight() -> float:
	var total := 0.0
	for k: String in outfit.keys():
		var cnt := int(outfit[k])
		if cnt > 0:
			total += float(cnt) * GameData.get_item_weight(k)
	return snappedf(total, 0.1)

func get_outfit_free_space() -> float:
	return snappedf(get_bag_capacity() - get_outfit_used_weight(), 0.1)

func adjust_outfit(item: String, delta_val: int) -> void:
	var cur := int(outfit.get(item, 0))
	var available := get_store(item)
	var w := GameData.get_item_weight(item)
	if delta_val > 0:
		var max_by_stock := maxi(0, available - cur)
		var max_by_space := int(floor((get_outfit_free_space() + 0.001) / w)) if w > 0.0 else 999
		var add_amt := mini(delta_val, mini(max_by_stock, max_by_space))
		if add_amt > 0:
			outfit[item] = cur + add_amt
			state_changed.emit()
	elif delta_val < 0:
		var rem_amt := mini(-delta_val, cur)
		if rem_amt > 0:
			outfit[item] = cur - rem_amt
			if int(outfit[item]) <= 0:
				outfit.erase(item)
			state_changed.emit()

func get_armour_name() -> String:
	if get_store("kinetic armour") > 0:
		return Loc.t("kinetic")
	if get_store("s armour") > 0:
		return Loc.t("steel")
	if get_store("i armour") > 0:
		return Loc.t("iron")
	if get_store("l armour") > 0:
		return Loc.t("leather")
	return Loc.t("none")

func get_max_hp() -> int:
	if get_store("kinetic armour") > 0:
		return 85
	if get_store("s armour") > 0:
		return 45
	if get_store("i armour") > 0:
		return 25
	if get_store("l armour") > 0:
		return 15
	return 10

func get_max_water() -> int:
	if get_store("fluid recycler") > 0:
		return 110
	if get_store("water tank") > 0:
		return 60
	if get_store("cask") > 0:
		return 30
	if get_store("waterskin") > 0:
		return 20
	return 10

func get_light_radius() -> int:
	# Exact upstream world.js:651-652: LIGHT_RADIUS (2) * 2 if scout
	return WorldSim.LIGHT_RADIUS * (2 if has_perk("scout") else 1)

func get_meat_heal() -> int:
	return 16 if has_perk("gastronome") else 8

func get_hit_chance() -> float:
	return 0.9 if has_perk("precise") else 0.8

func get_weapon_damage(weapon_key: String) -> int:
	# Exact upstream events.js:524-535 cumulative unarmed multipliers (1 -> 2 -> 6 -> 12) & floor(1.5) melee
	var info: Dictionary = GameData.WEAPONS.get(weapon_key, {})
	if info.is_empty() or typeof(info["damage"]) == TYPE_STRING:
		return 0
	var dmg := int(info["damage"])
	if str(info["type"]) == "unarmed":
		if has_perk("boxer"):
			dmg *= 2
		if has_perk("martial artist"):
			dmg *= 3
		if has_perk("unarmed master"):
			dmg *= 2
	elif str(info["type"]) == "melee" and has_perk("barbarian"):
		dmg = int(floor(float(dmg) * 1.5))
	return dmg

# --- Expedition / World ---
func embark() -> bool:
	if is_on_cooldown("embark"):
		return false
	if int(outfit.get("cured meat", 0)) <= 0:
		return false
	_ensure_world_generated()
	for k: String in outfit.keys():
		var cnt := int(outfit[k])
		if cnt > 0:
			add_store(k, -cnt, true)
	exp_map = world_map.duplicate(true)
	exp_mask = world_mask.duplicate(true)
	exp_pos = WorldSim.VILLAGE_POS
	exp_water = get_max_water()
	exp_hp = get_max_hp()
	exp_food_moves = 0
	exp_water_moves = 0
	exp_fight_moves = 0
	exp_starving = false
	exp_thirsty = false
	exp_danger = false
	exp_used_outposts = {}
	exp_flags = world_flags.duplicate(true)
	expedition_active = true
	active_location = "world"
	WorldSim.light_map(exp_pos.x, exp_pos.y, exp_mask, get_light_radius())
	AudioMgr.play_sfx("embark")
	AudioMgr.play_bgm("world")
	entered_world.emit()
	state_changed.emit()
	return true

func move_world(dir: Vector2i) -> void:
	if not expedition_active or in_combat or event_modal_open:
		return
	var next_pos := exp_pos + dir
	if next_pos.x < 0 or next_pos.x >= WorldSim.SIZE or next_pos.y < 0 or next_pos.y >= WorldSim.SIZE:
		return
	var old_tile := str(exp_map[exp_pos.x][exp_pos.y])
	exp_pos = next_pos
	var new_tile := str(exp_map[exp_pos.x][exp_pos.y])
	_narrate_terrain_change(old_tile, new_tile)
	WorldSim.light_map(exp_pos.x, exp_pos.y, exp_mask, get_light_radius())
	AudioMgr.play_footstep()

	# Check danger zone (matches upstream world.js:459-476, plus kinetic armour protection)
	var dist := WorldSim.distance(exp_pos)
	var has_iron := get_store("i armour") > 0 or get_store("s armour") > 0 or get_store("kinetic armour") > 0
	var has_steel := get_store("s armour") > 0 or get_store("kinetic armour") > 0
	var now_danger := (not has_iron and dist >= 8) or (not has_steel and dist >= 18)
	if now_danger and not exp_danger:
		exp_danger = true
		notify("world", Loc.sentence("dangerous to be this far from the village without proper protection"))
	elif not now_danger and exp_danger:
		exp_danger = false
		notify("world", Loc.sentence("safer here"))

	state_changed.emit()

	# Process tile effect
	if new_tile == WorldSim.T_VILLAGE:
		return_home_safely()
		return

	if WorldSim.is_landmark_active(new_tile):
		var lm_key := "%d,%d" % [exp_pos.x, exp_pos.y]
		if new_tile == WorldSim.T_OUTPOST:
			if not exp_used_outposts.get(lm_key, false):
				var out_ev := EventDb.get_setpiece("outpost")
				if not out_ev.is_empty():
					event_requested.emit(out_ev)
				else:
					use_current_outpost()
			return
		if new_tile == WorldSim.T_EXECUTIONER:
			var ex_id := "executioner-antechamber" if bool(exp_flags.get("executioner", false)) else "executioner-intro"
			var ex_ev := EventDb.get_executioner(ex_id)
			if not ex_ev.is_empty():
				event_requested.emit(ex_ev)
			return
		var lm_info: Dictionary = WorldSim.LANDMARKS[new_tile]
		var ev := EventDb.get_setpiece(str(lm_info["scene"]))
		if not ev.is_empty():
			event_requested.emit(ev)
		return

	# Consume supplies & maybe trigger fight
	if not _consume_travel_supplies():
		return
	_check_random_encounter()

func _narrate_terrain_change(old_t: String, new_t: String) -> void:
	if old_t == WorldSim.T_FOREST and new_t == WorldSim.T_FIELD:
		notify("world", Loc.sentence("the trees yield to dry grass. the yellowed brush rustles in the wind."))
	elif old_t == WorldSim.T_FOREST and new_t == WorldSim.T_BARRENS:
		notify("world", Loc.sentence("the trees are gone. parched earth and blowing dust are poor replacements."))
	elif old_t == WorldSim.T_FIELD and new_t == WorldSim.T_FOREST:
		notify("world", Loc.sentence("trees loom on the horizon. grasses gradually yield to a forest floor of dry branches and fallen leaves."))
	elif old_t == WorldSim.T_FIELD and new_t == WorldSim.T_BARRENS:
		notify("world", Loc.sentence("the grasses thin. soon, only dust remains."))
	elif old_t == WorldSim.T_BARRENS and new_t == WorldSim.T_FIELD:
		notify("world", Loc.sentence("the barrens break at a sea of dying grass, swaying in the arid breeze."))
	elif old_t == WorldSim.T_BARRENS and new_t == WorldSim.T_FOREST:
		notify("world", Loc.sentence("a wall of gnarled trees rises from the dust. their branches twist into a skeletal canopy overhead."))

func _consume_travel_supplies() -> bool:
	exp_food_moves += 1
	exp_water_moves += 1
	var moves_per_food := 4 if has_perk("slow metabolism") else 2
	if exp_food_moves >= moves_per_food:
		exp_food_moves = 0
		var meat := int(outfit.get("cured meat", 0)) - 1
		if meat == 0:
			outfit.erase("cured meat")
			notify("world", Loc.sentence("the meat has run out"))
		elif meat < 0:
			if not exp_starving:
				exp_starving = true
				notify("world", Loc.sentence("starvation sets in"))
			else:
				starved_deaths += 1
				if starved_deaths >= 10:
					add_perk("slow metabolism")
				die_in_world()
				return false
		else:
			outfit["cured meat"] = meat
			exp_starving = false
			exp_hp = mini(get_max_hp(), exp_hp + get_meat_heal())

	var moves_per_water := 2 if has_perk("desert rat") else 1
	if exp_water_moves >= moves_per_water:
		exp_water_moves = 0
		exp_water -= 1
		if exp_water == 0:
			notify("world", Loc.sentence("there is no more water"))
		elif exp_water < 0:
			exp_water = 0
			if not exp_thirsty:
				exp_thirsty = true
				notify("world", Loc.sentence("the thirst becomes unbearable"))
			else:
				dehydrated_deaths += 1
				if dehydrated_deaths >= 10:
					add_perk("desert rat")
				die_in_world()
				return false
		else:
			exp_thirsty = false
	state_changed.emit()
	return true

func use_current_outpost() -> void:
	var lm_key := "%d,%d" % [exp_pos.x, exp_pos.y]
	exp_used_outposts[lm_key] = true
	exp_water = get_max_water()
	notify("world", Loc.sentence("water replenished"))
	state_changed.emit()

func apply_map_patch() -> void:
	var mask_to_use := exp_mask if expedition_active else world_mask
	if mask_to_use.is_empty():
		_ensure_world_generated()
		mask_to_use = world_mask
	WorldSim.uncover_random_patch(mask_to_use)
	world_seen_all = WorldSim.is_seen_all(mask_to_use)
	state_changed.emit()

func draw_road_here() -> void:
	if expedition_active and not exp_map.is_empty():
		WorldSim.draw_road(exp_map, exp_pos)
		state_changed.emit()

func _check_random_encounter() -> void:
	exp_fight_moves += 1
	if exp_fight_moves <= 3:
		return
	var chance := 0.10 if has_perk("stealthy") else 0.20
	if randf() < chance:
		exp_fight_moves = 0
		var dist := WorldSim.distance(exp_pos)
		var terrain := str(exp_map[exp_pos.x][exp_pos.y]).substr(0, 1)
		var ev := EventDb.pick_encounter(dist, terrain)
		if not ev.is_empty():
			# Exact upstream events.js:1351-1362 encounter tier music
			var ev_copy := ev.duplicate()
			if not ev_copy.has("audio"):
				ev_copy["audio"] = "encounter-tier-3" if dist > 20 else ("encounter-tier-2" if dist > 10 else "encounter-tier-1")
			event_requested.emit(ev_copy)

func clear_current_dungeon(make_outpost: bool = true) -> void:
	if make_outpost:
		exp_map[exp_pos.x][exp_pos.y] = WorldSim.T_OUTPOST
		WorldSim.draw_road(exp_map, exp_pos)
	else:
		var cur := str(exp_map[exp_pos.x][exp_pos.y])
		if not cur.ends_with("!"):
			exp_map[exp_pos.x][exp_pos.y] = cur + "!"
	state_changed.emit()

func die_in_world() -> void:
	if not expedition_active:
		return
	expedition_active = false
	in_combat = false
	outfit.clear()
	AudioMgr.play_sfx("death")
	notify("", Loc.sentence("the world fades"))
	start_cooldown("embark", DEATH_COOLDOWN)
	active_location = "room"
	_play_current_location_bgm()
	exited_world.emit(true)
	state_changed.emit()
	save_game()

func return_home_safely() -> void:
	if not expedition_active:
		return
	world_map = exp_map.duplicate(true)
	world_mask = exp_mask.duplicate(true)
	world_flags = exp_flags.duplicate(true)
	world_seen_all = WorldSim.is_seen_all(world_mask)
	expedition_active = false
	in_combat = false

	# Unlock mines / ship / fabricator discovered on expedition
	if exp_flags.get("ironmine", false) and get_building("iron mine") == 0:
		add_building("iron mine", 1)
	if exp_flags.get("coalmine", false) and get_building("coal mine") == 0:
		add_building("coal mine", 1)
	if exp_flags.get("sulphurmine", false) and get_building("sulphur mine") == 0:
		add_building("sulphur mine", 1)
	if exp_flags.get("ship", false):
		unlock_ship()
	if exp_flags.get("executioner", false):
		unlock_fabricator()

	# Redeem blueprints
	var bp_map := {
		"hypo blueprint": "hypo",
		"kinetic armour blueprint": "kinetic armour",
		"disruptor blueprint": "disruptor",
		"plasma rifle blueprint": "plasma rifle",
		"stim blueprint": "stim",
		"glowstone blueprint": "glowstone",
	}
	var redeemed := false
	for bp_key: String in bp_map.keys():
		if int(outfit.get(bp_key, 0)) > 0:
			blueprints[bp_map[bp_key]] = true
			outfit.erase(bp_key)
			redeemed = true
	if redeemed:
		notify("", Loc.sentence("blueprints feed into the fabricator data port. possibilities grow."))

	# Return all carried loot to village stores; leave non-expedition goods at home (upstream world.js:1020)
	var keep_keys := ["cured meat", "bullets", "energy cell", "charm", "medicine", "stim", "hypo", "torch"]
	var to_remove: Array[String] = []
	for k: String in outfit.keys():
		var cnt := int(outfit[k])
		if cnt > 0:
			add_store(k, cnt, true)
		if not keep_keys.has(k) and not GameData.WEAPONS.has(k):
			to_remove.append(k)
	for k in to_remove:
		outfit.erase(k)

	active_location = "path"
	_play_current_location_bgm()
	exited_world.emit(false)
	state_changed.emit()
	save_game()

# --- Ship & Space ---
func reinforce_hull() -> bool:
	if not pay_cost({"alien alloy": 1}):
		return false
	ship_hull += 1
	AudioMgr.play_sfx("reinforce-hull")
	state_changed.emit()
	request_save()
	return true

func upgrade_engine() -> bool:
	if not pay_cost({"alien alloy": 1}):
		return false
	ship_thrusters += 1
	AudioMgr.play_sfx("upgrade-engine")
	state_changed.emit()
	request_save()
	return true

func lift_off() -> void:
	if ship_hull <= 0 or is_on_cooldown("liftoff"):
		return
	active_location = "space"
	AudioMgr.play_sfx("lift-off")
	AudioMgr.play_bgm("space")
	entered_space.emit()

func space_crash() -> void:
	AudioMgr.play_sfx("crash")
	start_cooldown("liftoff", LIFTOFF_COOLDOWN)
	active_location = "ship"
	_play_current_location_bgm()
	exited_space.emit(false)
	state_changed.emit()

# Exact upstream Prestige.storesMap & Score.calculateScore() formula
const PRESTIGE_STORES_MAP: Array[Array] = [
	["wood", "g", 1.0], ["fur", "g", 1.5], ["meat", "g", 1.0],
	["iron", "g", 2.0], ["coal", "g", 2.0], ["sulphur", "g", 3.0],
	["steel", "g", 3.0], ["cured meat", "g", 2.0], ["scales", "g", 2.0],
	["teeth", "g", 2.0], ["leather", "g", 2.0], ["bait", "g", 1.5],
	["torch", "g", 1.0], ["cloth", "g", 1.0], ["bone spear", "w", 10.0],
	["iron sword", "w", 30.0], ["steel sword", "w", 50.0], ["bayonet", "w", 100.0],
	["rifle", "w", 150.0], ["laser rifle", "w", 150.0], ["bullets", "a", 3.0],
	["energy cell", "a", 3.0], ["grenade", "a", 5.0], ["bolas", "a", 4.0],
]

func calculate_score() -> int:
	var full_score := 0.0
	for entry in PRESTIGE_STORES_MAP:
		var k: String = str(entry[0])
		var factor: float = float(entry[2])
		full_score += float(get_store(k)) * factor
	full_score += float(get_store("alien alloy")) * 10.0
	full_score += float(get_store("fleet beacon")) * 500.0
	full_score += float(ship_hull) * 50.0
	return int(floor(full_score))

func _prestige_rand_gen(store_type: String) -> int:
	var amt := 1
	match store_type:
		"g": amt = randi() % 10
		"w": amt = int(floor(float(randi() % 10) / 2.0))
		"a": amt = int(ceil(randf() * 10.0 * ceil(randf() * 10.0)))
	return amt if amt > 0 else 1

func collect_prestige_stores() -> void:
	if prestige_stores.is_empty():
		return
	add_stores(prestige_stores)
	prestige_stores.clear()
	_save_prestige()

func space_win() -> Dictionary:
	var this_score := calculate_score()
	prestige_score += this_score
	var next_cache: Dictionary = {}
	for entry in PRESTIGE_STORES_MAP:
		var k: String = str(entry[0])
		var stype: String = str(entry[1])
		var kept := int(floor(float(get_store(k)) / float(_prestige_rand_gen(stype))))
		if kept > 0:
			next_cache[k] = kept
	prestige_stores = next_cache
	_save_prestige()
	# Upstream space.js:445 — delete completed run save while keeping prestige + user config
	_save_dirty = false
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var has_beacon := get_store("fleet beacon") > 0
	AudioMgr.play_bgm("ending")
	exited_space.emit(true)
	return {"score": this_score, "total_score": prestige_score, "has_beacon": has_beacon}

# --- Random & Delayed Events ---
func schedule_delayed_event(delay_sec: float, tag: String, payload: Dictionary = {}) -> void:
	_delayed_events.append({"rem": delay_sec, "tag": tag, "payload": payload})

func _trigger_delayed_event(item: Dictionary) -> void:
	var tag := str(item["tag"])
	var payload: Dictionary = item.get("payload", {})
	if tag == "wanderer_wood_return":
		var amt := int(payload.get("amount", 500))
		add_store("wood", amt)
		notify("room", Loc.sentence("the mysterious wanderer returns, cart piled high with wood."))
	elif tag == "wanderer_fur_return":
		var amt := int(payload.get("amount", 500))
		add_store("fur", amt)
		notify("room", Loc.sentence("the mysterious wanderer returns, cart piled high with furs."))

func _try_trigger_random_event() -> void:
	var ev := EventDb.pick_random_event()
	if ev.is_empty():
		# Exact upstream events.js:1327 — half delay when no event is available
		_t_random_event = randf_range(90.0, 180.0)
		return
	_t_random_event = randf_range(180.0, 360.0)
	event_requested.emit(ev)

# --- Location Switching & Audio ---
func set_active_location(loc_id: String) -> void:
	if active_location == loc_id:
		return
	active_location = loc_id
	flush_notifications_for(loc_id)
	if loc_id == "room" and builder_level == 3:
		_complete_builder_wakeup()
	elif loc_id == "outside" and not seen_forest:
		seen_forest = true
		notify("outside", Loc.sentence("the sky is grey and the wind blows relentlessly"))
	elif loc_id == "ship" and not seen_ship:
		seen_ship = true
		notify("ship", Loc.sentence("somewhere above the debris cloud, the wanderer fleet hovers. been on this rock too long."))
	elif loc_id == "fabricator" and not seen_fabricator:
		seen_fabricator = true
		notify("fabricator", Loc.sentence("the familiar hum of wanderer machinery coming to life. finally, real tools."))
	_play_current_location_bgm()
	state_changed.emit()

func _play_current_location_bgm() -> void:
	match active_location:
		"room":
			AudioMgr.play_bgm(str(GameData.FIRE_STATES[clampi(fire_level, 0, 4)]["bgm"]))
		"outside":
			var huts := get_building("hut")
			if huts == 0: AudioMgr.play_bgm("silent-forest")
			elif huts == 1: AudioMgr.play_bgm("lonely-hut")
			elif huts <= 4: AudioMgr.play_bgm("tiny-village")
			elif huts <= 8: AudioMgr.play_bgm("modest-village")
			elif huts <= 14: AudioMgr.play_bgm("large-village")
			else: AudioMgr.play_bgm("raucous-village")
		"path":
			AudioMgr.play_bgm("dusty-path")
		"world":
			AudioMgr.play_bgm("world")
		"ship", "fabricator":
			AudioMgr.play_bgm("ship")
		"space":
			AudioMgr.play_bgm("space")

# --- Save / Load / Export Base64 / Restart ---
func serialize_state() -> Dictionary:
	return {
		"v": 2,
		"config": {
			"time_scale": time_scale,
			"combat_normal_speed": combat_normal_speed,
			"dark_mode": dark_mode,
			"sound_on": sound_on,
			"audio_alert_shown": audio_alert_shown,
			"privacy_accepted": privacy_accepted,
		},
		"fire_level": fire_level,
		"temp_level": temp_level,
		"builder_level": builder_level,
		"seen_forest": seen_forest,
		"seen_ship": seen_ship,
		"seen_fabricator": seen_fabricator,
		"seen_liftoff_warning": seen_liftoff_warning,
		"features": features,
		"stores": stores,
		"buildings": buildings,
		"workers": workers,
		"population": population,
		"perks": perks,
		"blueprints": blueprints,
		"outfit": outfit,
		"seen_craftables": seen_craftables,
		"ship_hull": ship_hull,
		"ship_thrusters": ship_thrusters,
		"world_map": world_map,
		"world_mask": world_mask,
		"world_flags": world_flags,
		"world_seen_all": world_seen_all,
		"compass_direction": compass_direction,
		"starved_deaths": starved_deaths,
		"dehydrated_deaths": dehydrated_deaths,
		"fist_punches": fist_punches,
		"thieves_stage": thieves_stage,
		"city_cleared": city_cleared,
		"stolen_stores": stolen_stores,
		"notifications": notifications.slice(0, 20),
	}

func apply_serialized_state(d: Dictionary) -> void:
	var cfg: Dictionary = d.get("config", {})
	time_scale = clampf(float(cfg.get("time_scale", 1.0)), 1.0, 16.0)
	combat_normal_speed = bool(cfg.get("combat_normal_speed", true))
	dark_mode = bool(cfg.get("dark_mode", false))
	sound_on = bool(cfg.get("sound_on", false))
	audio_alert_shown = bool(cfg.get("audio_alert_shown", false))
	privacy_accepted = bool(cfg.get("privacy_accepted", false))

	fire_level = int(d.get("fire_level", 0))
	temp_level = int(d.get("temp_level", 0))
	builder_level = int(d.get("builder_level", -1))
	seen_forest = bool(d.get("seen_forest", false))
	seen_ship = bool(d.get("seen_ship", false))
	seen_fabricator = bool(d.get("seen_fabricator", false))
	seen_liftoff_warning = bool(d.get("seen_liftoff_warning", false))
	features = d.get("features", {"room": true, "outside": false, "path": false, "world": false, "fabricator": false, "ship": false})
	stores = d.get("stores", {})
	buildings = d.get("buildings", {})
	workers = d.get("workers", {})
	population = int(d.get("population", 0))
	perks = d.get("perks", {})
	blueprints = d.get("blueprints", {})
	outfit = d.get("outfit", {})
	seen_craftables = d.get("seen_craftables", {})
	ship_hull = int(d.get("ship_hull", 0))
	ship_thrusters = int(d.get("ship_thrusters", 1))
	world_map = d.get("world_map", [])
	world_mask = d.get("world_mask", [])
	world_flags = d.get("world_flags", {})
	world_seen_all = bool(d.get("world_seen_all", false))
	compass_direction = str(d.get("compass_direction", "north"))
	starved_deaths = int(d.get("starved_deaths", 0))
	dehydrated_deaths = int(d.get("dehydrated_deaths", 0))
	fist_punches = int(d.get("fist_punches", 0))
	if d.has("thieves_stage"):
		thieves_stage = int(d.get("thieves_stage", 0))
	else:
		thieves_stage = 1 if bool(d.get("thieves_active", false)) else 0
	city_cleared = bool(d.get("city_cleared", false))
	stolen_stores = d.get("stolen_stores", {})
	notifications.clear()
	for n in d.get("notifications", []):
		notifications.append(str(n))

	expedition_active = false
	in_combat = false
	event_modal_open = false
	active_location = "room"
	if builder_level >= 0 and builder_level < 4:
		_t_builder = BUILDER_STATE_DELAY
	if builder_level == 1 and not bool(features.get("outside", false)):
		_t_unlock_forest = NEED_WOOD_DELAY
	AudioMgr.set_enabled(sound_on)
	dark_mode_changed.emit(dark_mode)
	time_scale_changed.emit(time_scale)
	state_changed.emit()

func request_save() -> void:
	_save_dirty = true
	_save_debounce = 0.5

func save_game() -> void:
	_save_dirty = false
	_save_debounce = 0.0
	var tmp_path := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(serialize_state()))
	f.flush()
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(SAVE_PATH))

func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		apply_serialized_state(parsed)
		return true
	return false

func export_save_base64() -> String:
	save_game()
	var json_str := JSON.stringify(serialize_state())
	return Marshalls.utf8_to_base64(json_str)

func import_save_base64(b64: String) -> bool:
	var cleaned := b64.strip_edges().replace("\n", "").replace("\r", "").replace(" ", "")
	if cleaned.is_empty():
		return false
	var decoded := Marshalls.base64_to_utf8(cleaned)
	var parsed: Variant = JSON.parse_string(decoded)
	if not (parsed is Dictionary):
		return false
	apply_serialized_state(parsed)
	save_game()
	game_restarted.emit()
	return true

func restart_game() -> void:
	var keep_dark := dark_mode
	var keep_sound := sound_on
	var keep_privacy := privacy_accepted
	var keep_scale := time_scale
	var keep_combat_safe := combat_normal_speed
	_init_new_game_state()
	dark_mode = keep_dark
	sound_on = keep_sound
	privacy_accepted = keep_privacy
	time_scale = keep_scale
	combat_normal_speed = keep_combat_safe
	audio_alert_shown = true
	save_game()
	_play_current_location_bgm()
	game_restarted.emit()
	state_changed.emit()

func _save_prestige() -> void:
	var f := FileAccess.open(PRESTIGE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"score": prestige_score, "stores": prestige_stores}))
		f.close()

func _load_prestige() -> void:
	if not FileAccess.file_exists(PRESTIGE_PATH):
		return
	var f := FileAccess.open(PRESTIGE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		prestige_score = int(parsed.get("score", 0))
		prestige_stores = parsed.get("stores", {})
