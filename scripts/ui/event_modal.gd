# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name EventModal
extends Control

## 100% Upstream-Faithful Modal Dialog handling:
## 1. Story Events, 13 World Setpieces & 6 Executioner Battleship Wings (273 scenes)
##    - nextScene (direct & probabilistic), nextEvent switching, available gates,
##      onLoad/onChoose callbacks, water/hp/torch(glowstone)/item costs, loot & drop menu
## 2. Real-Time Cooldown Combat with ALL Enemy Specials:
##    - shield (kinetic heal-on-hit), energised (4x strike), enraged (0.5s flurry for 4s),
##      meditation (5s damage absorption & reflection), venomous (1s DoT after HP<=40),
##      explosion (3s detonation on death), immortal_cycle boss AI
## 3. Utility Modals (Save Export/Import, Restart, LiftOff, Audio, About)

signal modal_closed

var _backdrop: ColorRect
var _card: PanelContainer
var _title_lbl: Label
var _body_scroll: TouchScrollContainer
var _body_box: VBoxContainer
var _btn_grid: GridContainer
var _utility_closable: bool = false

# Active story / combat state
var _event_data: Dictionary = {}
var _cur_scene_id: String = ""
var _in_combat_mode: bool = false
var _combat_won: bool = false
var _exploding: bool = false
var _explosion_timer: float = 0.0
var _explosion_dmg: int = 0

var _enemy_hp: int = 0
var _enemy_max_hp: int = 0
var _enemy_dmg: int = 1
var _enemy_hit: float = 0.8
var _enemy_delay: float = 2.0
var _enemy_timer: float = 2.0
var _enemy_stunned: float = 0.0
var _enemy_status: String = "none" # none, shield, energised, enraged, meditation, venomous
var _enemy_status_timer: float = 0.0
var _last_special: String = "none"
var _meditate_dmg: int = 0
var _special_timers: Array[Dictionary] = [] # [{delay, rem, action}]
var _at_health_triggers: Dictionary = {}
var _at_health_fired: Dictionary = {}
var _dot_active: bool = false
var _dot_dmg: int = 0
var _dot_timer: float = 1.0

var _player_shield: bool = false
var _player_boost: float = 0.0
var _combat_scene: Dictionary = {}
var _arena_player_hp: Label
var _arena_enemy_hp: Label
var _arena_player_glyph: Label
var _arena_enemy_glyph: Label
var _arena_float_box: Control
var _pending_loot: Dictionary = {}
var _combat_buttons: Array[CooldownButton] = []

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(460, 220)
	center.add_child(_card)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 10)
	_card.add_child(root_col)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 22)
	root_col.add_child(_title_lbl)
	root_col.add_child(HSeparator.new())

	_body_scroll = TouchScrollContainer.new()
	_body_scroll.custom_minimum_size = Vector2(430, 120)
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_col.add_child(_body_scroll)

	_body_box = VBoxContainer.new()
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 10)
	_body_scroll.add_child(_body_box)

	_btn_grid = GridContainer.new()
	_btn_grid.columns = 2
	_btn_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_grid.add_theme_constant_override("h_separation", 10)
	_btn_grid.add_theme_constant_override("v_separation", 10)
	root_col.add_child(_btn_grid)

	apply_theme(GameState.dark_mode)

func apply_theme(dark: bool) -> void:
	var c := ThemeMgr.colors(dark)
	if _backdrop:
		_backdrop.color = c["backdrop"]
	if _card:
		_card.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["panel_bg"], c["border"], 2, 3, 18, 16))
	for b in _combat_buttons:
		if is_instance_valid(b):
			b.apply_theme(dark)

func is_open() -> bool:
	return visible

func try_back_close() -> bool:
	if visible and _utility_closable and not _in_combat_mode:
		close_modal()
		return true
	return false

func _reset_combat_timers() -> void:
	_in_combat_mode = false
	_combat_won = false
	_exploding = false
	_explosion_timer = 0.0
	_explosion_dmg = 0
	_enemy_stunned = 0.0
	_enemy_status = "none"
	_enemy_status_timer = 0.0
	_meditate_dmg = 0
	_special_timers.clear()
	_at_health_triggers.clear()
	_at_health_fired.clear()
	_dot_active = false
	_dot_dmg = 0
	_player_shield = false
	_player_boost = 0.0
	GameState.in_combat = false

func close_modal() -> void:
	_reset_combat_timers()
	_combat_buttons.clear()
	_pending_loot.clear()
	_utility_closable = false
	GameState.event_modal_open = false
	AudioMgr.stop_event_music()
	visible = false
	modal_closed.emit()

func _clear_content() -> void:
	ThemeMgr.clear_children(_body_box)
	ThemeMgr.clear_children(_btn_grid)
	_combat_buttons.clear()
	_body_scroll.reset_scroll()

func _adjust_card_size() -> void:
	var vp := get_viewport_rect().size
	var w := clampf(vp.x - 36.0, 320.0, 480.0)
	var max_h := clampf(vp.y * 0.72, 260.0, 620.0)
	_card.custom_minimum_size = Vector2(w, 0)
	_body_scroll.custom_minimum_size = Vector2(w - 36.0, minf(280.0, max_h * 0.56))

# --- STORY & COMBAT EVENTS ---
func start_event(ev: Dictionary) -> void:
	_reset_combat_timers()
	_event_data = ev
	_utility_closable = false
	_adjust_card_size()
	_title_lbl.text = Loc.t(str(ev.get("title", "")))
	if ev.has("audio"):
		AudioMgr.play_event_music(str(ev["audio"]))
	else:
		AudioMgr.stop_event_music()
	GameState.event_modal_open = true
	visible = true
	_load_scene("start")

func _load_scene(scene_id: String) -> void:
	if scene_id == "end":
		close_modal()
		return
	var scenes: Dictionary = _event_data.get("scenes", {})
	if not scenes.has(scene_id):
		close_modal()
		return
	_cur_scene_id = scene_id
	var scene: Dictionary = scenes[scene_id]
	_clear_content()

	if scene.has("onLoad"):
		_run_onload(str(scene["onLoad"]))
	if scene.has("notification") and not bool(scene.get("combat", false)):
		GameState.notify("", Loc.sentence(str(scene["notification"])))
	if scene.has("reward"):
		GameState.add_stores(scene["reward"])

	if bool(scene.get("combat", false)):
		_start_combat(scene)
	else:
		_start_story(scene)

func _start_story(scene: Dictionary) -> void:
	_reset_combat_timers()

	for line in scene.get("text", []):
		var lbl := Label.new()
		lbl.text = Loc.sentence(str(line))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 18)
		_body_box.add_child(lbl)

	if scene.has("loot"):
		_roll_loot(scene["loot"])
		_build_loot_section()

	_render_scene_buttons(scene)

func _render_scene_buttons(scene: Dictionary) -> void:
	var btns: Array = scene.get("buttons", [])
	var prepared: Array[Dictionary] = []
	var enabled_count := 0
	for binfo_var in btns:
		var binfo: Dictionary = binfo_var
		var cost: Dictionary = binfo.get("cost", {}).duplicate()
		if GameState.expedition_active and int(GameState.outfit.get("glowstone", 0)) > 0:
			cost.erase("torch")
		var avail := EventDb.eval_button_available(str(binfo.get("available", "")))
		var can_pay := avail and _can_afford_event_cost(cost)
		if can_pay:
			enabled_count += 1
		prepared.append({"info": binfo, "cost": cost, "avail": avail, "can_pay": can_pay})

	# Softlock guard (e.g. executioner-engineering 1-3 when water<5 & hp<10):
	# allow hp-cost desperation option (rush through flames -> die cleanly) if 0 options are enabled.
	if enabled_count == 0 and GameState.expedition_active:
		for p in prepared:
			var cost: Dictionary = p["cost"]
			if bool(p["avail"]) and cost.size() == 1 and cost.has("hp") and GameState.exp_hp > 0:
				p["can_pay"] = true
				p["allow_fatal_hp"] = true
				enabled_count += 1

	for p in prepared:
		var binfo: Dictionary = p["info"]
		var cost: Dictionary = p["cost"]
		var can_pay: bool = bool(p["can_pay"])
		var allow_fatal_hp: bool = bool(p.get("allow_fatal_hp", false))
		var btn_txt := Loc.t(str(binfo.get("text", "leave")))
		var cost_txt := CooldownButton.format_cost(cost)
		var cd_id := ""
		var cd_val := float(binfo.get("cooldown", 0.0))
		if cd_val > 0.0:
			cd_id = "evbtn_" + str(binfo.get("id", "b"))
			GameState.start_cooldown(cd_id, cd_val)
		var cb_btn := CooldownButton.new(btn_txt, cd_id, cost_txt)
		cb_btn.set_info(btn_txt, cost_txt, not can_pay)
		cb_btn.pressed.connect(func() -> void: _on_story_button(binfo, cost, allow_fatal_hp))
		_btn_grid.add_child(cb_btn)

	# Absolute softlock failsafe: never trap the player in a modal with 0 enabled buttons
	if enabled_count == 0:
		var fallback := CooldownButton.new(Loc.t("leave"))
		fallback.pressed.connect(close_modal)
		_btn_grid.add_child(fallback)

func _can_afford_event_cost(cost: Dictionary) -> bool:
	for k: String in cost.keys():
		var need := int(cost[k])
		if k == "water":
			if GameState.exp_water < need:
				return false
		elif k == "hp":
			if GameState.exp_hp < need:
				return false
		else:
			var have := int(GameState.outfit.get(k, 0)) if GameState.expedition_active else GameState.get_store(k)
			if have < need:
				return false
	return true

func _pay_event_cost(cost: Dictionary, allow_fatal_hp: bool = false) -> bool:
	if not allow_fatal_hp and not _can_afford_event_cost(cost):
		return false
	for k: String in cost.keys():
		var need := int(cost[k])
		if k == "water":
			GameState.exp_water = maxi(0, GameState.exp_water - need)
		elif k == "hp":
			GameState.exp_hp = maxi(0, GameState.exp_hp - need)
		elif GameState.expedition_active:
			GameState.outfit[k] = int(GameState.outfit.get(k, 0)) - need
			if int(GameState.outfit[k]) <= 0:
				GameState.outfit.erase(k)
		else:
			GameState.add_store(k, -need, true)
	GameState.state_changed.emit()
	return true

func _on_story_button(binfo: Dictionary, cost: Dictionary, allow_fatal_hp: bool = false) -> void:
	if not EventDb.eval_button_available(str(binfo.get("available", ""))):
		return
	if not cost.is_empty() and not _pay_event_cost(cost, allow_fatal_hp):
		return
	if binfo.has("onChoose"):
		_run_onchoose(str(binfo["onChoose"]))
	if binfo.has("reward"):
		GameState.add_stores(binfo["reward"])
	if binfo.has("notification"):
		GameState.notify("", Loc.sentence(str(binfo["notification"])))

	# If hp cost killed the player during exploration
	if GameState.expedition_active and GameState.exp_hp <= 0:
		close_modal()
		GameState.die_in_world()
		return

	if binfo.has("nextEvent"):
		var next_ev := EventDb.get_event_by_id(str(binfo["nextEvent"]))
		if not next_ev.is_empty():
			start_event(next_ev)
		else:
			close_modal()
		return

	if binfo.has("nextScene"):
		var ns: Variant = binfo["nextScene"]
		if ns is String:
			_load_scene(ns)
		elif ns is Array:
			var r := randf()
			for pair in ns:
				if r < float(pair[0]):
					_load_scene(str(pair[1]))
					return
			# Fallback to last branch if r == 1.0
			if not ns.is_empty():
				_load_scene(str(ns[ns.size() - 1][1]))
			else:
				close_modal()
		return

	# Stay on current scene (e.g. Nomad / Scout shop): refresh button affordability without re-running onLoad
	var cur_scene: Dictionary = _event_data.get("scenes", {}).get(_cur_scene_id, {})
	ThemeMgr.clear_children(_btn_grid)
	_render_scene_buttons(cur_scene)

func _run_onload(act: String) -> void:
	match act:
		"thief_hang":
			GameState.thieves_stage = 2
			GameState.add_stores(GameState.stolen_stores)
			GameState.stolen_stores.clear()
		"thief_spare":
			GameState.thieves_stage = 2
			GameState.stolen_stores.clear()
			GameState.add_perk("stealthy")
		"noises_steal_wood_scales", "noises_steal_wood_teeth", "noises_steal_wood_cloth":
			var w := GameState.get_store("wood")
			var lost := maxi(1, int(floor(w * 0.1)))
			var gain := maxi(1, int(floor(lost / 5.0)))
			var item := "scales" if act.ends_with("scales") else ("teeth" if act.ends_with("teeth") else "cloth")
			GameState.add_stores({"wood": -lost, item: gain})
		"shady_build_hut":
			if GameState.get_building("hut") < 20:
				GameState.add_building("hut", 1)
		"wanderer_maybe_50_wood100":
			if randf() < 0.5:
				GameState.schedule_delayed_event(60.0, "wanderer_wood_return", {"amount": 300})
		"wanderer_maybe_30_wood500":
			if randf() < 0.3:
				GameState.schedule_delayed_event(60.0, "wanderer_wood_return", {"amount": 1500})
		"wanderer_maybe_50_fur100":
			if randf() < 0.5:
				GameState.schedule_delayed_event(60.0, "wanderer_fur_return", {"amount": 300})
		"wanderer_maybe_30_fur500":
			if randf() < 0.3:
				GameState.schedule_delayed_event(60.0, "wanderer_fur_return", {"amount": 1500})
		"add_alien_alloy_1":
			GameState.add_store("alien alloy", 1)
		"add_energy_cell_3":
			GameState.add_store("energy cell", 3)
		"add_scales_5":
			GameState.add_store("scales", 5)
		"wreck_traps":
			var tr := GameState.get_building("trap")
			if tr > 0:
				var wrecked := randi_range(1, tr)
				GameState.add_building("trap", -wrecked)
		"destroy_hut_1":
			GameState.destroy_huts(1)
		"kill_pop_half":
			var half := maxi(1, int(floor(GameState.population / 2.0)))
			GameState.kill_villagers(randi_range(1, half))
		"kill_pop_2_6":
			GameState.kill_villagers(randi_range(2, 6))
		"kill_pop_10_89":
			GameState.kill_villagers(randi_range(10, 89))
		"kill_pop_1_10":
			GameState.kill_villagers(randi_range(1, 10))
		"kill_pop_1_40":
			GameState.kill_villagers(randi_range(1, 40))
		"use_outpost":
			GameState.use_current_outpost()
		"swamp_gastronome":
			GameState.add_perk("gastronome")
			GameState.clear_current_dungeon(false)
		"clear_city":
			GameState.clear_current_dungeon(true)
			GameState.city_cleared = true
		"clear_dungeon":
			GameState.clear_current_dungeon(true)
		"house_well_water":
			GameState.clear_current_dungeon(false)
			GameState.exp_water = GameState.get_max_water()
			GameState.notify("world", Loc.sentence("water replenished"))
			GameState.state_changed.emit()
		"mark_visited":
			GameState.clear_current_dungeon(false)
		"discover_ship":
			GameState.clear_current_dungeon(false)
			GameState.draw_road_here()
			GameState.exp_flags["ship"] = true
		"clear_sulphurmine":
			GameState.draw_road_here()
			GameState.exp_flags["sulphurmine"] = true
			GameState.clear_current_dungeon(false)
		"clear_coalmine":
			GameState.draw_road_here()
			GameState.exp_flags["coalmine"] = true
			GameState.clear_current_dungeon(false)
		"clear_ironmine":
			GameState.draw_road_here()
			GameState.exp_flags["ironmine"] = true
			GameState.clear_current_dungeon(false)
		"collect_prestige_stores":
			GameState.clear_current_dungeon(false)
			GameState.collect_prestige_stores()
		"discover_executioner":
			GameState.draw_road_here()
			GameState.exp_flags["executioner"] = true
		"exec_done_engineering":
			GameState.exp_flags["engineering"] = true
		"exec_done_martial":
			GameState.exp_flags["martial"] = true
		"exec_done_medical":
			GameState.exp_flags["medical"] = true
		"reset_last_special":
			_last_special = "none"

func _run_onchoose(act: String) -> void:
	match act:
		"perk_scout": GameState.add_perk("scout")
		"perk_evasive": GameState.add_perk("evasive")
		"perk_precise": GameState.add_perk("precise")
		"perk_barbarian": GameState.add_perk("barbarian")
		"full_heal":
			GameState.exp_hp = GameState.get_max_hp()
			GameState.state_changed.emit()
		"apply_map_1":
			GameState.apply_map_patch()
		"apply_map_3":
			for _i in range(3):
				GameState.apply_map_patch()

# --- REAL-TIME COOLDOWN COMBAT (100% UPSTREAM SPECIALS) ---
func _start_combat(scene: Dictionary) -> void:
	_reset_combat_timers()
	_combat_scene = scene
	_in_combat_mode = true
	GameState.in_combat = true

	_enemy_max_hp = int(scene.get("health", 10))
	_enemy_hp = _enemy_max_hp
	_enemy_dmg = int(scene.get("damage", 2))
	_enemy_hit = float(scene.get("hit", 0.8))
	_enemy_delay = float(scene.get("attackDelay", 2.0))
	_enemy_timer = _enemy_delay
	_explosion_dmg = int(scene.get("explosion", 0))

	for sp in scene.get("specials", []):
		var d := float(sp["delay"])
		_special_timers.append({"delay": d, "rem": d, "action": str(sp["action"])})
	_at_health_triggers = scene.get("atHealth", {}).duplicate()
	_at_health_fired.clear()

	if scene.has("notification"):
		var intro := Label.new()
		intro.text = Loc.sentence(str(scene["notification"]))
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		intro.add_theme_font_size_override("font_size", 17)
		_body_box.add_child(intro)
		GameState.notify("world", intro.text)

	var arena := Control.new()
	arena.custom_minimum_size = Vector2(0, 106)
	arena.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_child(arena)
	_arena_float_box = arena

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 80)
	arena.add_child(hbox)

	var pcol := VBoxContainer.new()
	pcol.alignment = BoxContainer.ALIGNMENT_CENTER
	_arena_player_hp = Label.new()
	_arena_player_hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arena_player_hp.add_theme_font_size_override("font_size", 15)
	pcol.add_child(_arena_player_hp)
	_arena_player_glyph = Label.new()
	_arena_player_glyph.text = "@"
	_arena_player_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arena_player_glyph.add_theme_font_override("font", ThemeMgr.get_mono_font())
	_arena_player_glyph.add_theme_font_size_override("font_size", 32)
	pcol.add_child(_arena_player_glyph)
	hbox.add_child(pcol)

	var ecol := VBoxContainer.new()
	ecol.alignment = BoxContainer.ALIGNMENT_CENTER
	_arena_enemy_hp = Label.new()
	_arena_enemy_hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arena_enemy_hp.add_theme_font_size_override("font_size", 15)
	ecol.add_child(_arena_enemy_hp)
	_arena_enemy_glyph = Label.new()
	_arena_enemy_glyph.text = str(scene.get("chara", "E"))
	_arena_enemy_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arena_enemy_glyph.add_theme_font_override("font", ThemeMgr.get_mono_font())
	_arena_enemy_glyph.add_theme_font_size_override("font_size", 32)
	ecol.add_child(_arena_enemy_glyph)
	hbox.add_child(ecol)

	_update_arena_labels()
	_build_combat_buttons()

func _build_combat_buttons() -> void:
	ThemeMgr.clear_children(_btn_grid)
	_combat_buttons.clear()

	var usable_weapons: Array[String] = []
	for w_key in GameData.WEAPON_ORDER:
		if w_key == "fists":
			continue
		if int(GameState.outfit.get(w_key, 0)) > 0:
			usable_weapons.append(w_key)

	var has_damaging := false
	for w_key in usable_weapons:
		var winfo: Dictionary = GameData.WEAPONS[w_key]
		if typeof(winfo["damage"]) != TYPE_STRING:
			var cost: Dictionary = winfo.get("cost", {})
			if cost.is_empty() or _can_afford_event_cost(cost):
				has_damaging = true
	if not has_damaging:
		usable_weapons.push_front("fists")

	for w_key in usable_weapons:
		_create_combat_weapon_btn(w_key)

	_add_combat_heal_btn("combat_eat", Loc.t("eat meat"), {"cured meat": 1}, true, func() -> void:
		if _pay_event_cost({"cured meat": 1}):
			AudioMgr.play_sfx("eat-meat")
			var h := GameState.get_meat_heal()
			GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + h)
			_spawn_float_text("+%d" % h, true)
			GameState.start_cooldown("combat_eat", 5.0)
			_refresh_combat_button_costs()
	)
	if int(GameState.outfit.get("medicine", 0)) > 0:
		_add_combat_heal_btn("combat_meds", Loc.t("use meds"), {"medicine": 1}, true, func() -> void:
			if _pay_event_cost({"medicine": 1}):
				AudioMgr.play_sfx("use-meds")
				GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + 20)
				_spawn_float_text("+20", true)
				GameState.start_cooldown("combat_meds", 7.0)
				_refresh_combat_button_costs()
		)
	if int(GameState.outfit.get("hypo", 0)) > 0:
		_add_combat_heal_btn("combat_hypo", Loc.t("use hypo"), {"hypo": 1}, true, func() -> void:
			if _pay_event_cost({"hypo": 1}):
				AudioMgr.play_sfx("use-meds")
				GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + 30)
				_spawn_float_text("+30", true)
				GameState.start_cooldown("combat_hypo", 7.0)
				_refresh_combat_button_costs()
		)
	# Exact upstream events.js:353-358 & 461-466 + Button.js:72-74:
	# Carrying stim unlocks reusable Boost (10s CD, -10 HP self-damage, halves attack cooldowns for 3s)
	if int(GameState.outfit.get("stim", 0)) > 0:
		_add_combat_heal_btn("combat_stim", Loc.t("boost"), {}, false, func() -> void:
			_player_boost = 3.0
			GameState.start_cooldown("combat_stim", 10.0)
			GameState.exp_hp = maxi(0, GameState.exp_hp - 10)
			_spawn_float_text("-10", true)
			_update_arena_labels()
			GameState.state_changed.emit()
			if GameState.exp_hp <= 0:
				close_modal()
				GameState.die_in_world()
				return
			_refresh_combat_button_costs()
		)
	if GameState.get_store("kinetic armour") > 0:
		_add_combat_heal_btn("combat_shield", Loc.t("shield"), {}, false, func() -> void:
			_player_shield = true
			_spawn_float_text(Loc.t("shield"), true)
			GameState.start_cooldown("combat_shield", 10.0)
			_refresh_combat_button_costs()
		)
	_refresh_combat_button_costs()

func _create_combat_weapon_btn(w_key: String, insert_front: bool = false) -> CooldownButton:
	var winfo: Dictionary = GameData.WEAPONS[w_key]
	var cd_id := "combat_wpn_" + w_key
	GameState.clear_cooldown(cd_id)
	var cost: Dictionary = winfo.get("cost", {})
	var cost_txt := CooldownButton.format_cost(cost)
	var btn := CooldownButton.new(Loc.t(str(winfo["verb"])), cd_id, cost_txt)
	btn.set_info(Loc.t(str(winfo["verb"])), cost_txt, not _can_afford_event_cost(cost))
	btn.pressed.connect(func() -> void: _player_attack(w_key, cd_id))
	_btn_grid.add_child(btn)
	if insert_front:
		_btn_grid.move_child(btn, 0)
	_combat_buttons.append(btn)
	return btn

func _add_combat_heal_btn(cd_id: String, title: String, cost: Dictionary, requires_missing_hp: bool, cb: Callable) -> void:
	GameState.clear_cooldown(cd_id)
	var cost_txt := CooldownButton.format_cost(cost)
	var btn := CooldownButton.new(title, cd_id, cost_txt)
	btn.set_meta("cost_dict", cost)
	btn.set_meta("is_heal_btn", requires_missing_hp)
	btn.set_info(title, cost_txt, not _can_afford_event_cost(cost))
	btn.pressed.connect(cb)
	_btn_grid.add_child(btn)
	_combat_buttons.append(btn)

func _refresh_combat_button_costs() -> void:
	_update_arena_labels()
	var full_hp := GameState.exp_hp >= GameState.get_max_hp()
	var has_usable_damaging := false
	var has_fists_btn := false
	for b in _combat_buttons:
		if not is_instance_valid(b):
			continue
		if b.has_meta("cost_dict"):
			var c: Dictionary = b.get_meta("cost_dict")
			var is_heal := bool(b.get_meta("is_heal_btn", false))
			var dis := (is_heal and full_hp) or not _can_afford_event_cost(c)
			b.set_info(b.title_text, b.cost_text, dis)
		elif b.cooldown_id.begins_with("combat_wpn_"):
			var w_key := b.cooldown_id.trim_prefix("combat_wpn_")
			if w_key == "fists":
				has_fists_btn = true
			var winfo: Dictionary = GameData.WEAPONS.get(w_key, {})
			var c: Dictionary = winfo.get("cost", {})
			var affordable := _can_afford_event_cost(c)
			if affordable and typeof(winfo.get("damage", 0)) != TYPE_STRING:
				has_usable_damaging = true
			b.set_info(b.title_text, b.cost_text, _exploding or not affordable)
	# Upstream events.js:499-517: if player runs out of ammo mid-fight with no melee weapon, spawn fists!
	if _in_combat_mode and not _combat_won and not _exploding and not has_usable_damaging and not has_fists_btn:
		_create_combat_weapon_btn("fists", true)

func _player_attack(weapon_key: String, cd_id: String) -> void:
	if not _in_combat_mode or _combat_won or _exploding or GameState.is_on_cooldown(cd_id):
		return
	var winfo: Dictionary = GameData.WEAPONS[weapon_key]
	var cost: Dictionary = winfo.get("cost", {})
	if not cost.is_empty() and not _pay_event_cost(cost):
		return

	var cd := float(winfo["cooldown"])
	if weapon_key == "fists":
		GameState.fist_punches += 1
		if GameState.fist_punches >= 50: GameState.add_perk("boxer")
		if GameState.fist_punches >= 150: GameState.add_perk("martial artist")
		if GameState.fist_punches >= 300: GameState.add_perk("unarmed master")
		if GameState.has_perk("unarmed master"):
			cd *= 0.5
	# Upstream Button.js:72-74: boost halves weapon attack cooldown!
	if _player_boost > 0.0:
		cd *= 0.5

	GameState.start_cooldown(cd_id, cd)
	AudioMgr.play_weapon_sfx(weapon_key)

	if typeof(winfo["damage"]) == TYPE_STRING and str(winfo["damage"]) == "stun":
		_enemy_stunned = 4.0
		_spawn_float_text(Loc.t("stunned"), false)
	elif randf() <= GameState.get_hit_chance():
		var dmg := GameState.get_weapon_damage(weapon_key)
		# Apply enemy shield / meditation exactly matching upstream events.js lines 630-655
		if _enemy_status == "meditation":
			_meditate_dmg += dmg
			_spawn_float_text(str(dmg), false)
		elif _enemy_status == "shield":
			_enemy_hp = mini(_enemy_max_hp, _enemy_hp + dmg)
			_enemy_status = "none"
			_spawn_float_text("+%d" % dmg, false)
		else:
			var prev_hp := _enemy_hp
			_enemy_hp = maxi(0, _enemy_hp - dmg)
			_spawn_float_text("-%d" % dmg, false)
			# Check atHealth thresholds (e.g., HP <= 40 triggers venomous)
			for hp_k: String in _at_health_triggers.keys():
				var thresh := int(hp_k)
				if not _at_health_fired.get(hp_k, false) and _enemy_hp <= thresh and prev_hp > thresh:
					_at_health_fired[hp_k] = true
					_apply_enemy_special(str(_at_health_triggers[hp_k]))
	else:
		_spawn_float_text(Loc.t("miss"), false)

	_refresh_combat_button_costs()
	if _enemy_hp <= 0 and not _combat_won:
		_combat_won = true
		if _explosion_dmg > 0:
			_start_explosion()
		else:
			_win_combat()

func _apply_enemy_special(spec: String) -> void:
	var chosen := spec
	if spec == "immortal_cycle":
		var opts: Array[String] = []
		for cand in ["shield", "enraged", "meditation"]:
			if cand != _last_special:
				opts.append(cand)
		chosen = opts[randi() % opts.size()]
		_last_special = chosen

	_enemy_status = chosen
	if chosen == "enraged":
		_enemy_status_timer = 4.0
		_enemy_timer = minf(_enemy_timer, 0.5)
	elif chosen == "meditation":
		_enemy_status_timer = 5.0
		_meditate_dmg = 0
	else:
		_enemy_status_timer = 0.0
	_spawn_float_text(Loc.t(chosen), false)
	_update_arena_labels()

func _start_explosion() -> void:
	_exploding = true
	_explosion_timer = 3.0
	_dot_active = false
	_spawn_float_text(Loc.t("exploding"), false)
	_refresh_combat_button_costs()

func _process(delta: float) -> void:
	if not _in_combat_mode:
		return
	var dt := delta * GameState.get_combat_scale()

	if _player_boost > 0.0:
		_player_boost = maxf(0.0, _player_boost - dt)
		if _player_boost <= 0.0:
			_update_arena_labels()

	# Handle death explosion countdown (upstream EXPLOSION_DURATION = 3s)
	if _exploding:
		if _arena_enemy_glyph:
			_arena_enemy_glyph.position.x = sin(Time.get_ticks_msec() * 0.05) * 6.0
		_explosion_timer -= dt
		if _explosion_timer <= 0.0:
			_exploding = false
			if _arena_enemy_glyph:
				_arena_enemy_glyph.text = "*"
			_apply_damage_to_player(_explosion_dmg, false)
			if GameState.exp_hp > 0:
				_win_combat()
		return

	if _combat_won:
		return

	# Poison DoT tick (1.0s interval)
	if _dot_active:
		_dot_timer -= dt
		if _dot_timer <= 0.0:
			_dot_timer = 1.0
			GameState.exp_hp = maxi(0, GameState.exp_hp - _dot_dmg)
			_spawn_float_text("-%d" % _dot_dmg, true)
			_refresh_combat_button_costs()
			GameState.state_changed.emit()
			if GameState.exp_hp <= 0:
				close_modal()
				GameState.die_in_world()
				return

	# Enemy status timers (enraged 4s, meditation 5s)
	if _enemy_status_timer > 0.0:
		_enemy_status_timer -= dt
		if _enemy_status_timer <= 0.0:
			_enemy_status = "none"
			_update_arena_labels()

	# Periodic enemy special triggers
	for sp in _special_timers:
		sp["rem"] = float(sp["rem"]) - dt
		if float(sp["rem"]) <= 0.0:
			sp["rem"] = float(sp["delay"])
			_apply_enemy_special(str(sp["action"]))

	if _enemy_stunned > 0.0:
		_enemy_stunned = maxf(0.0, _enemy_stunned - dt)
		if _enemy_stunned <= 0.0:
			_update_arena_labels()
		return

	_enemy_timer -= dt
	if _enemy_timer <= 0.0:
		_enemy_timer = 0.5 if _enemy_status == "enraged" else _enemy_delay
		_enemy_attack()

func _enemy_attack() -> void:
	if not _in_combat_mode or _combat_won or _enemy_hp <= 0:
		return
	if _enemy_status == "meditation":
		return
	var hit_chance := _enemy_hit * (0.8 if GameState.has_perk("evasive") else 1.0)
	if _meditate_dmg > 0:
		var reflected := _meditate_dmg
		_meditate_dmg = 0
		_apply_damage_to_player(reflected, true)
	elif randf() <= hit_chance:
		_apply_damage_to_player(_enemy_dmg, true)
	else:
		_spawn_float_text(Loc.t("miss"), true)

func _apply_damage_to_player(base_dmg: int, check_enemy_buffs: bool) -> void:
	var dmg := base_dmg
	var was_venomous := false
	if check_enemy_buffs:
		if _enemy_status == "energised":
			dmg *= 4
			_enemy_status = "none"
		elif _enemy_status == "venomous":
			was_venomous = true
			_enemy_status = "none"

	if _player_shield:
		# Kinetic shield absorbs hit and converts damage into healing!
		_player_shield = false
		GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + dmg)
		_spawn_float_text("+%d" % dmg, true)
	else:
		GameState.exp_hp = maxi(0, GameState.exp_hp - dmg)
		_spawn_float_text("-%d" % dmg, true)
		if was_venomous and dmg > 1:
			_dot_active = true
			_dot_dmg = int(floor(dmg / 2.0))
			_dot_timer = 1.0

	_refresh_combat_button_costs()
	GameState.state_changed.emit()
	if GameState.exp_hp <= 0:
		close_modal()
		GameState.die_in_world()

func _win_combat() -> void:
	var scene := _combat_scene
	_reset_combat_timers()
	AudioMgr.stop_event_music()

	var death_msg := str(scene.get("deathMessage", "the snarling beast is dead"))
	GameState.notify("world", Loc.sentence(death_msg))

	_clear_content()
	var win_lbl := Label.new()
	win_lbl.text = Loc.sentence(death_msg)
	win_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win_lbl.add_theme_font_size_override("font_size", 18)
	_body_box.add_child(win_lbl)

	if scene.has("loot"):
		_roll_loot(scene["loot"])
		_build_loot_section()

	# Match upstream events.js lines 801-829: scene.buttons OR leave(->nextScene/end) + post-fight heal buttons
	if scene.has("buttons") and not scene["buttons"].is_empty():
		_render_scene_buttons(scene)
	else:
		var leave_btn := CooldownButton.new(Loc.t("leave"), "post_leave")
		GameState.start_cooldown("post_leave", 1.0)
		leave_btn.pressed.connect(func() -> void:
			if scene.has("nextScene") and str(scene["nextScene"]) != "end":
				_load_scene(str(scene["nextScene"]))
			else:
				close_modal()
		)
		_btn_grid.add_child(leave_btn)

		_add_post_heal_btn(Loc.t("eat meat"), {"cured meat": 1}, func() -> void:
			if _pay_event_cost({"cured meat": 1}):
				AudioMgr.play_sfx("eat-meat")
				GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + GameState.get_meat_heal())
				GameState.state_changed.emit()
		)
		if int(GameState.outfit.get("medicine", 0)) > 0:
			_add_post_heal_btn(Loc.t("use meds"), {"medicine": 1}, func() -> void:
				if _pay_event_cost({"medicine": 1}):
					AudioMgr.play_sfx("use-meds")
					GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + 20)
					GameState.state_changed.emit()
			)
		if int(GameState.outfit.get("hypo", 0)) > 0:
			_add_post_heal_btn(Loc.t("use hypo"), {"hypo": 1}, func() -> void:
				if _pay_event_cost({"hypo": 1}):
					AudioMgr.play_sfx("use-meds")
					GameState.exp_hp = mini(GameState.get_max_hp(), GameState.exp_hp + 30)
					GameState.state_changed.emit()
			)

func _add_post_heal_btn(title: String, cost: Dictionary, cb: Callable) -> void:
	var btn := CooldownButton.new(title, "", CooldownButton.format_cost(cost))
	var refresh_fn := func() -> void:
		var full := GameState.exp_hp >= GameState.get_max_hp()
		btn.set_info(title, CooldownButton.format_cost(cost), full or not _can_afford_event_cost(cost))
	refresh_fn.call()
	btn.pressed.connect(func() -> void:
		cb.call()
		refresh_fn.call()
	)
	_btn_grid.add_child(btn)

func _update_arena_labels() -> void:
	if _arena_player_hp:
		var p_tags: Array[String] = []
		if _player_shield: p_tags.append(Loc.t("shield"))
		if _player_boost > 0.0: p_tags.append(Loc.t("boost"))
		if _dot_active: p_tags.append(Loc.t("venomous"))
		var tag_str := (" [" + "/".join(p_tags) + "]") if not p_tags.is_empty() else ""
		_arena_player_hp.text = "%d/%d%s" % [GameState.exp_hp, GameState.get_max_hp(), tag_str]
	if _arena_player_glyph:
		_arena_player_glyph.text = "(@)" if _player_shield else "@"
	if _arena_enemy_hp:
		var e_tags: Array[String] = []
		if _exploding: e_tags.append(Loc.t("exploding"))
		if _enemy_stunned > 0.0: e_tags.append(Loc.t("stunned"))
		if _enemy_status != "none": e_tags.append(Loc.t(_enemy_status))
		var etag := (" [" + "/".join(e_tags) + "]") if not e_tags.is_empty() else ""
		_arena_enemy_hp.text = "%d/%d%s" % [_enemy_hp, _enemy_max_hp, etag]
	if _arena_enemy_glyph and not _exploding:
		var base_ch := str(_combat_scene.get("chara", "E"))
		_arena_enemy_glyph.text = "(%s)" % base_ch if _enemy_status == "shield" else base_ch

func _spawn_float_text(txt: String, on_player: bool) -> void:
	if _arena_float_box == null:
		return
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 18)
	var x := _arena_float_box.size.x * (0.26 if on_player else 0.66)
	lbl.position = Vector2(x, 22)
	_arena_float_box.add_child(lbl)
	var tw := lbl.create_tween().set_parallel(true)
	tw.tween_property(lbl, "position:y", -8.0, 0.75)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.75)
	tw.chain().tween_callback(lbl.queue_free)

# --- LOOT PICKUP / DROP (supports upstream {min, max, chance} schema) ---
func _roll_loot(loot_table: Dictionary) -> void:
	_pending_loot.clear()
	for k: String in loot_table.keys():
		var spec: Variant = loot_table[k]
		var mn := 1
		var mx := 1
		var chance := 1.0
		if spec is Dictionary:
			mn = int(spec.get("min", 1))
			mx = int(spec.get("max", mn))
			chance = float(spec.get("chance", 1.0))
		elif spec is Array and spec.size() >= 3:
			mn = int(spec[0])
			mx = int(spec[1])
			chance = float(spec[2])
		if randf() < chance:
			var amt := randi_range(mn, mx)
			if amt > 0:
				_pending_loot[k] = amt

func _build_loot_section() -> void:
	var existing := _body_box.get_node_or_null("LootBox")
	if existing:
		_body_box.remove_child(existing)
		existing.queue_free()
	var lbox := VBoxContainer.new()
	lbox.name = "LootBox"
	lbox.add_theme_constant_override("separation", 6)
	_body_box.add_child(lbox)

	var hdr := Label.new()
	hdr.text = "%s (%s)" % [Loc.t("take:"), Loc.t("free {0}/{1}", [int(floor(GameState.get_outfit_free_space())), int(GameState.get_bag_capacity())])]
	hdr.add_theme_font_size_override("font_size", 15)
	lbox.add_child(hdr)

	if _pending_loot.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = Loc.t("nothing to take")
		empty_lbl.add_theme_font_size_override("font_size", 15)
		lbox.add_child(empty_lbl)
		return

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	lbox.add_child(grid)

	var free_sp := GameState.get_outfit_free_space()
	var total_needed := 0.0
	var any_too_heavy := false
	for k: String in _pending_loot.keys():
		var cnt := int(_pending_loot[k])
		var w := GameData.get_item_weight(k)
		total_needed += float(cnt) * w
		var can_take := free_sp + 0.001 >= w
		if not can_take:
			any_too_heavy = true
		var b := CooldownButton.new("%s x%d" % [Loc.t(k), cnt], "", "负重 %s" % str(w))
		b.set_info("%s x%d" % [Loc.t(k), cnt], "负重 %s" % str(w), not can_take)
		b.pressed.connect(func() -> void:
			_take_loot_item(k, 1)
			_build_loot_section()
		)
		grid.add_child(b)

	var take_all := Button.new()
	take_all.text = Loc.t("take everything") if (free_sp + 0.001 >= total_needed) else Loc.t("take all you can")
	take_all.custom_minimum_size = Vector2(0, 44)
	take_all.pressed.connect(func() -> void:
		for k: String in _pending_loot.keys().duplicate():
			_take_loot_item(k, int(_pending_loot.get(k, 0)))
		_build_loot_section()
	)
	lbox.add_child(take_all)

	if (any_too_heavy or free_sp + 0.001 < total_needed) and not GameState.outfit.is_empty():
		var drop_hdr := Label.new()
		drop_hdr.text = Loc.t("drop:") + " (点击放下1件到地上腾出空间)"
		drop_hdr.add_theme_font_size_override("font_size", 14)
		lbox.add_child(drop_hdr)
		var dflow := HFlowContainer.new()
		dflow.add_theme_constant_override("h_separation", 6)
		dflow.add_theme_constant_override("v_separation", 4)
		for ok: String in GameState.outfit.keys():
			if int(GameState.outfit[ok]) <= 0:
				continue
			var db := Button.new()
			db.text = "放下 %s (%d)" % [Loc.t(ok), int(GameState.outfit[ok])]
			db.add_theme_font_size_override("font_size", 13)
			db.pressed.connect(func() -> void:
				GameState.outfit[ok] = int(GameState.outfit[ok]) - 1
				if int(GameState.outfit[ok]) <= 0:
					GameState.outfit.erase(ok)
				# Upstream events.js:1017-1026: dropped items go into loot list (recoverable!)
				_pending_loot[ok] = int(_pending_loot.get(ok, 0)) + 1
				GameState.state_changed.emit()
				_build_loot_section()
			)
			dflow.add_child(db)
		lbox.add_child(dflow)

func _take_loot_item(k: String, max_cnt: int) -> void:
	var avail := int(_pending_loot.get(k, 0))
	var w := GameData.get_item_weight(k)
	var free_sp := GameState.get_outfit_free_space()
	var can := int(floor((free_sp + 0.001) / w)) if w > 0.0 else avail
	var take := mini(avail, mini(max_cnt, can))
	if take <= 0:
		return
	GameState.outfit[k] = int(GameState.outfit.get(k, 0)) + take
	_pending_loot[k] = avail - take
	if int(_pending_loot[k]) <= 0:
		_pending_loot.erase(k)
	GameState.state_changed.emit()

# --- UTILITY MODALS ---
func show_confirm(title: String, lines: Array[String], yes_txt: String, no_txt: String, on_yes: Callable, on_no: Callable = Callable()) -> void:
	_reset_combat_timers()
	_clear_content()
	_adjust_card_size()
	_utility_closable = true
	_title_lbl.text = title
	for l in lines:
		var lbl := Label.new()
		lbl.text = l
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 17)
		_body_box.add_child(lbl)
	var ybtn := CooldownButton.new(yes_txt)
	ybtn.pressed.connect(func() -> void:
		close_modal()
		on_yes.call()
	)
	_btn_grid.add_child(ybtn)
	if not no_txt.is_empty():
		var nbtn := CooldownButton.new(no_txt)
		nbtn.pressed.connect(func() -> void:
			close_modal()
			if on_no.is_valid():
				on_no.call()
		)
		_btn_grid.add_child(nbtn)
	GameState.event_modal_open = true
	visible = true

func show_save_modal() -> void:
	_reset_combat_timers()
	_clear_content()
	_adjust_card_size()
	_utility_closable = true
	_title_lbl.text = Loc.t("Export / Import")

	var desc := Label.new()
	desc.text = "导出存档码以便备份，或粘贴存档码恢复进度（导入会覆盖当前进度）。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 15)
	_body_box.add_child(desc)

	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0, 140)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.text = GameState.export_save_base64()
	te.add_theme_font_override("font", ThemeMgr.get_mono_font())
	te.add_theme_font_size_override("font_size", 12)
	_body_box.add_child(te)

	var status := Label.new()
	status.add_theme_font_size_override("font_size", 14)
	_body_box.add_child(status)

	var copy_btn := CooldownButton.new(Loc.t("copy save"))
	copy_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(te.text)
		status.text = "存档码已复制到剪贴板！"
	)
	_btn_grid.add_child(copy_btn)

	var import_btn := CooldownButton.new(Loc.t("import"))
	import_btn.pressed.connect(func() -> void:
		if GameState.import_save_base64(te.text):
			close_modal()
			GameState.notify("", "存档导入成功。")
		else:
			status.text = "存档代码无效，请检查是否完整复制。"
	)
	_btn_grid.add_child(import_btn)

	var paste_btn := CooldownButton.new("粘贴剪贴板")
	paste_btn.pressed.connect(func() -> void:
		te.text = DisplayServer.clipboard_get()
		status.text = "已粘贴，请点击「导入」生效。"
	)
	_btn_grid.add_child(paste_btn)

	var close_btn := CooldownButton.new(Loc.t("close"))
	close_btn.pressed.connect(close_modal)
	_btn_grid.add_child(close_btn)

	GameState.event_modal_open = true
	visible = true

func show_more_menu(on_restart: Callable, on_privacy: Callable = Callable(), on_switch_account: Callable = Callable()) -> void:
	_reset_combat_timers()
	_clear_content()
	_adjust_card_size()
	_utility_closable = true
	_title_lbl.text = "更多"

	var c := ThemeMgr.colors(GameState.dark_mode)
	var note := Label.new()
	note.text = "游戏进度会实时自动保存，无需手动存档。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", c["muted"])
	_body_box.add_child(note)

	var save_btn := Button.new()
	save_btn.text = "存档备份（导出 / 导入）"
	save_btn.custom_minimum_size = Vector2(0, 48)
	save_btn.add_theme_font_size_override("font_size", 17)
	save_btn.pressed.connect(func() -> void: show_save_modal())
	_body_box.add_child(save_btn)

	if on_switch_account.is_valid():
		var switch_btn := Button.new()
		switch_btn.text = "切换 TapTap 账号"
		switch_btn.custom_minimum_size = Vector2(0, 48)
		switch_btn.add_theme_font_size_override("font_size", 17)
		switch_btn.pressed.connect(func() -> void:
			close_modal()
			on_switch_account.call()
		)
		_body_box.add_child(switch_btn)

	if on_privacy.is_valid():
		var priv_btn := Button.new()
		priv_btn.text = "隐私政策"
		priv_btn.custom_minimum_size = Vector2(0, 48)
		priv_btn.add_theme_font_size_override("font_size", 17)
		priv_btn.pressed.connect(func() -> void:
			close_modal()
			on_privacy.call()
		)
		_body_box.add_child(priv_btn)

	var about_btn := Button.new()
	about_btn.text = "关于《A DARK ROOM》"
	about_btn.custom_minimum_size = Vector2(0, 48)
	about_btn.add_theme_font_size_override("font_size", 17)
	about_btn.pressed.connect(func() -> void: show_about_modal())
	_body_box.add_child(about_btn)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	_body_box.add_child(spacer)
	_body_box.add_child(HSeparator.new())

	var danger_col := Color("#e57373") if GameState.dark_mode else Color("#b91c1c")
	var restart_btn := Button.new()
	restart_btn.text = "重启游戏（清空当前进度）"
	restart_btn.custom_minimum_size = Vector2(0, 46)
	restart_btn.add_theme_font_size_override("font_size", 16)
	restart_btn.add_theme_color_override("font_color", danger_col)
	restart_btn.add_theme_color_override("font_hover_color", danger_col)
	restart_btn.add_theme_color_override("font_pressed_color", danger_col)
	restart_btn.add_theme_stylebox_override("normal", ThemeMgr.make_box(c["panel_bg"], danger_col, 1, 3, 10, 8))
	restart_btn.pressed.connect(func() -> void: on_restart.call())
	_body_box.add_child(restart_btn)

	var close_btn := CooldownButton.new(Loc.t("close"))
	close_btn.pressed.connect(close_modal)
	_btn_grid.add_child(close_btn)

	GameState.event_modal_open = true
	visible = true

func show_about_modal() -> void:
	show_confirm(
		"关于《A DARK ROOM》",
		[
			"《A DARK ROOM》原作由 Michael Townsend 及 Doublespeak Games 社区贡献者开发。",
			"本版本基于官方开源项目（MPL-2.0 协议）制作，完整还原原作剧情与内容，补全并修复简体中文翻译，针对移动端做了触控适配，并额外添加了时间加速功能。",
			"MPL-2.0 开源源码获取：\n本版本源码：https://github.com/yswdqz/adarkroom-cn\n上游原作：https://github.com/doublespeakgames/adarkroom\n字体采用 SIL OFL 1.1 开源字体（霞鹜文楷 Lite / JetBrains Mono）。"
		],
		Loc.t("close"),
		"",
		func() -> void: pass
	)
