# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends SceneTree

## Comprehensive Godot 4.7 Headless Parity, Anti-Freeze & Anti-Softlock Test Suite
## Walks ALL 47 upstream events / 273 scenes, tests all combat specials, scoring/prestige,
## room/outside/world/space upstream parity, softlock guards, and 16x stress scenarios.

var passed := 0
var failed := 0

func _initialize() -> void:
	var finished: Variant = await _run_all()
	if finished != true:
		failed += 1
		push_error("FAIL: _run_all did not complete cleanly")
	ThemeMgr.release_fonts()
	print("TEST SUMMARY: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _assert_true(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: %s" % label)

func _assert_eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])

func _run_all() -> bool:
	await process_frame
	var loc: Node = root.get_node("Loc")
	var gd: Node = root.get_node("GameData")
	var gs: Node = root.get_node("GameState")
	var edb: Node = root.get_node("EventDb")

	# =========================================================================
	# 1. EXHAUSTIVE 47-EVENT / 273-SCENE UPSTREAM DATABASE AUDIT
	# =========================================================================
	var all_events: Array[Dictionary] = edb.get_all_events_for_audit()
	_assert_eq(all_events.size(), 47, "upstream_47_events_loaded")

	var valid_onloads := {
		"thief_hang": true, "thief_spare": true,
		"noises_steal_wood_scales": true, "noises_steal_wood_teeth": true, "noises_steal_wood_cloth": true,
		"shady_build_hut": true,
		"wanderer_maybe_50_wood100": true, "wanderer_maybe_30_wood500": true,
		"wanderer_maybe_50_fur100": true, "wanderer_maybe_30_fur500": true,
		"add_alien_alloy_1": true, "add_energy_cell_3": true, "add_scales_5": true,
		"wreck_traps": true, "destroy_hut_1": true,
		"kill_pop_half": true, "kill_pop_2_6": true, "kill_pop_10_89": true,
		"kill_pop_1_10": true, "kill_pop_1_40": true,
		"use_outpost": true, "swamp_gastronome": true, "clear_city": true,
		"clear_dungeon": true, "house_well_water": true, "mark_visited": true,
		"discover_ship": true, "clear_sulphurmine": true, "clear_coalmine": true,
		"clear_ironmine": true, "collect_prestige_stores": true,
		"discover_executioner": true, "exec_done_engineering": true,
		"exec_done_martial": true, "exec_done_medical": true, "reset_last_special": true,
	}
	var valid_onchooses := {
		"perk_scout": true, "perk_evasive": true, "perk_precise": true, "perk_barbarian": true,
		"full_heal": true, "apply_map_1": true, "apply_map_3": true,
	}
	var valid_avail := {
		"": true, "no_compass": true, "world_not_seen_all": true,
		"no_perk_scout": true, "no_perk_evasive": true, "no_perk_precise": true, "no_perk_barbarian": true,
		"exec_no_engineering": true, "exec_no_medical": true, "exec_no_martial": true, "exec_all_wings_done": true,
	}
	var valid_specials := {
		"shield": true, "energised": true, "enraged": true, "meditation": true,
		"venomous": true, "immortal_cycle": true,
	}

	var total_scenes := 0
	var bad_audio := 0
	var bad_zh := 0
	var bad_links := 0
	var bad_callbacks := 0

	for ev in all_events:
		if ev.has("audio"):
			var ap := "res://assets/audio/" + str(ev["audio"]) + ".ogg"
			if not ResourceLoader.exists(ap):
				bad_audio += 1
				push_error("Missing audio: " + ap)
		var t_key := str(ev.get("title", ""))
		if not t_key.is_empty() and not loc._dict.has(t_key):
			bad_zh += 1
		var scenes: Dictionary = ev.get("scenes", {})
		for sid: String in scenes.keys():
			total_scenes += 1
			var sc: Dictionary = scenes[sid]
			if sc.has("onLoad") and not valid_onloads.has(str(sc["onLoad"])):
				bad_callbacks += 1
				push_error("Unknown onLoad: " + str(sc["onLoad"]))
			for sp in sc.get("specials", []):
				if not valid_specials.has(str(sp.get("action", ""))):
					bad_callbacks += 1
			for ah_v in sc.get("atHealth", {}).values():
				if not valid_specials.has(str(ah_v)):
					bad_callbacks += 1
			for line in sc.get("text", []):
				var lk := str(line)
				if not lk.is_empty() and not loc._dict.has(lk):
					bad_zh += 1
			for field in ["notification", "deathMessage"]:
				if sc.has(field):
					var fk := str(sc[field])
					if not fk.is_empty() and not loc._dict.has(fk):
						bad_zh += 1
			for b in sc.get("buttons", []):
				var bk := str(b.get("text", ""))
				if not bk.is_empty() and not loc._dict.has(bk):
					bad_zh += 1
				if b.has("onChoose") and not valid_onchooses.has(str(b["onChoose"])):
					bad_callbacks += 1
				if b.has("available") and not valid_avail.has(str(b["available"])):
					bad_callbacks += 1
				if b.has("nextEvent") and edb.get_event_by_id(str(b["nextEvent"])).is_empty():
					bad_links += 1
				if b.has("nextScene"):
					var ns: Variant = b["nextScene"]
					if ns is String:
						if ns != "end" and not scenes.has(ns):
							bad_links += 1
					elif ns is Array:
						for pair in ns:
							var tgt := str(pair[1])
							if tgt != "end" and not scenes.has(tgt):
								bad_links += 1

	_assert_eq(total_scenes, 273, "upstream_273_scenes_audited")
	_assert_eq(bad_audio, 0, "all_event_audio_exist")
	_assert_eq(bad_zh, 0, "all_273_scenes_translated_zh_cn")
	_assert_eq(bad_links, 0, "all_scene_and_event_links_valid")
	_assert_eq(bad_callbacks, 0, "all_event_callbacks_handled")

	# =========================================================================
	# 2. UPSTREAM ROOM / BUILDER / CRAFTABLES / TRADE / THIEVES PARITY
	# =========================================================================
	gs.restart_game()
	_assert_eq(gs.fire_level, 0, "fresh_fire_dead")
	gs.light_or_stoke_fire()
	_assert_eq(gs.fire_level, 3, "fire_lit_burning")
	_assert_eq(gs.builder_level, 0, "fire_triggers_builder_0")
	_assert_true(gs.is_on_cooldown("fire"), "fire_cooldown_started")

	# Multi-Gear Time Accelerator (1x -> 16x)
	gs.set_time_scale(16.0)
	_assert_eq(gs.time_scale, 16.0, "time_scale_16x")
	var rem_before: float = float(gs.cooldowns["fire"]["rem"])
	gs._process(0.5)
	var rem_after: float = float(gs.cooldowns.get("fire", {}).get("rem", 0.0))
	_assert_true(rem_before - rem_after >= 7.5, "cooldown_accelerated_16x")

	# Combat-safe auto 1x speed verification
	gs.combat_normal_speed = true
	gs.in_combat = true
	_assert_eq(gs.get_effective_scale(), 1.0, "combat_auto_1x_safe")
	gs.start_cooldown("combat_wpn_fists", 2.0)
	gs._process(0.5)
	_assert_true(gs.is_on_cooldown("combat_wpn_fists"), "combat_cd_stays_1x")
	gs.in_combat = false
	gs.clear_cooldown("combat_wpn_fists")

	# Builder refuses to build when room is cold (temp_level <= 1)
	gs.unlock_outside()
	gs.builder_level = 4
	gs.temp_level = 1
	gs.add_store("wood", 500)
	_assert_true(not gs.build_or_craft("trap"), "cold_room_builder_shivers")
	gs.temp_level = 3

	# Upstream exact craftUnlocked rule: wood >= 0.5 * cost & all components > 0
	gs.add_stores({"wood": 5000, "fur": 2000, "meat": 500, "leather": 500, "iron": 500, "steel": 500, "coal": 500, "sulphur": 500, "scales": 500, "teeth": 500, "cloth": 100})
	_assert_true(gs.build_or_craft("trap"), "build_trap")
	_assert_true(gs.build_or_craft("cart"), "build_cart")
	_assert_true(gs.build_or_craft("hut"), "build_hut")
	_assert_true(gs.build_or_craft("lodge"), "build_lodge")
	_assert_true(gs.build_or_craft("trading post"), "build_trading_post")
	# Upstream trade goods include iron/coal/steel, NOT bait
	_assert_true(gs.is_trade_good_unlocked("iron"), "trade_good_iron_unlocked")
	_assert_true(gs.is_trade_good_unlocked("coal"), "trade_good_coal_unlocked")
	_assert_true(gs.is_trade_good_unlocked("steel"), "trade_good_steel_unlocked")
	_assert_true(not gd.TRADE_GOODS.has("bait"), "trade_goods_no_bait")
	_assert_true(gs.buy_good("compass"), "buy_compass_unlocks_path")
	_assert_true(bool(gs.features["path"]), "path_unlocked")
	_assert_true(bool(gs.features["world"]), "world_unlocked")

	# Verify ALL critical landmarks exist on generated 61x61 map
	for ch in [WorldSim.T_IRON_MINE, WorldSim.T_COAL_MINE, WorldSim.T_SULPHUR_MINE, WorldSim.T_SHIP, WorldSim.T_EXECUTIONER, WorldSim.T_SWAMP]:
		var pos := WorldSim.find_tile(gs.world_map, ch)
		_assert_true(pos != WorldSim.VILLAGE_POS, "landmark_placed_" + ch)

	# Thieves trigger on world unlocked + store > 5000, steal wood -10 / fur -5 / meat -5
	_assert_eq(gs.thieves_stage, 0, "thieves_not_started_under_5000")
	gs.add_store("wood", 6000)
	_assert_eq(gs.thieves_stage, 1, "thieves_triggered_over_5000")
	var net_thief: Dictionary = gs.get_net_income_per_10s()
	_assert_eq(float(net_thief.get("fur", 0.0)), -5.0, "thieves_fur_rate_minus_5")
	_assert_eq(float(net_thief.get("meat", 0.0)), -5.0, "thieves_meat_rate_minus_5")

	# =========================================================================
	# 3. COMBAT MULTIPLIERS, LIGHT RADIUS, ITEM WEIGHTS & PRESTIGE SCORE
	# =========================================================================
	_assert_eq(gs.get_light_radius(), 2, "light_radius_base_2")
	gs.add_perk("scout")
	_assert_eq(gs.get_light_radius(), 4, "light_radius_scout_4")
	_assert_eq(gd.get_item_weight("energy blade"), 1.0, "weight_energy_blade_1")
	_assert_eq(gd.get_item_weight("disruptor"), 1.0, "weight_disruptor_1")

	_assert_eq(gs.get_weapon_damage("fists"), 1, "fists_dmg_1")
	gs.add_perk("boxer")
	_assert_eq(gs.get_weapon_damage("fists"), 2, "fists_dmg_boxer_2")
	gs.add_perk("martial artist")
	_assert_eq(gs.get_weapon_damage("fists"), 6, "fists_dmg_martial_6")
	gs.add_perk("unarmed master")
	_assert_eq(gs.get_weapon_damage("fists"), 12, "fists_dmg_unarmed_master_12")
	gs.add_perk("barbarian")
	_assert_eq(gs.get_weapon_damage("iron sword"), 6, "melee_barbarian_floor_6")
	_assert_eq(gs.get_weapon_damage("bone spear"), 3, "melee_barbarian_spear_3")

	# Score calculation check
	var sc_before: int = gs.calculate_score()
	gs.add_store("fleet beacon", 1)
	gs.ship_hull = 4
	_assert_eq(gs.calculate_score(), sc_before + 500 + 200, "exact_upstream_score_formula")

	# =========================================================================
	# 4. LIVE UI + EVENTMODAL COMBAT SPECIALS + SOFTLOCK GUARDS + STRESS TEST
	# =========================================================================
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	_assert_true(main_scene != null, "main_tscn_loads")
	var inst: Control = main_scene.instantiate()
	root.add_child(inst)
	await process_frame
	await process_frame
	_assert_true(inst.get_child_count() > 0, "main_ui_built")

	var modal: Control = inst._event_modal

	# Test embarking & modal-open movement lock (total weight = 3 + 5 + 0.1 + 1 = 9.1 <= 10.0!)
	gs.add_stores({"cured meat": 30, "rifle": 1, "bullets": 1, "stim": 1, "kinetic armour": 1, "medicine": 2, "hypo": 2})
	gs.adjust_outfit("cured meat", 3)
	gs.adjust_outfit("rifle", 1)
	gs.adjust_outfit("bullets", 1)
	gs.adjust_outfit("stim", 1)
	_assert_eq(int(gs.outfit.get("stim", 0)), 1, "outfit_has_stim")
	_assert_eq(int(gs.outfit.get("rifle", 0)), 1, "outfit_has_rifle")
	_assert_true(gs.embark(), "embark_world")
	var start_pos: Vector2i = gs.exp_pos
	gs.move_world(Vector2i(0, -1))
	_assert_eq(gs.exp_pos, start_pos + Vector2i(0, -1), "world_moved_north")

	# 4a. Test Executioner-Engineering 1-3 softlock guard (water < 5 AND hp < 10)
	gs.exp_water = 1
	gs.exp_hp = 5
	var eng_ev: Dictionary = edb.get_executioner("executioner-engineering")
	modal.start_event(eng_ev)
	_assert_true(gs.event_modal_open, "modal_open_flag_true")
	var pos_before_lock: Vector2i = gs.exp_pos
	gs.move_world(Vector2i(1, 0))
	_assert_eq(gs.exp_pos, pos_before_lock, "move_blocked_while_story_modal_open")

	modal._load_scene("1-3")
	var enabled_btns := 0
	for b in modal._btn_grid.get_children():
		if b.has_method("set_info") and not bool(b.get("manual_disabled")):
			enabled_btns += 1
	_assert_true(enabled_btns >= 1, "exec_1_3_softlock_guard_has_enabled_btn")
	modal.close_modal()
	_assert_true(not gs.event_modal_open, "modal_open_flag_cleared")

	# 4b. Test out-of-ammo combat softlock guard (rifle with 1 bullet, no melee -> fists spawned!)
	gs.exp_hp = gs.get_max_hp()
	gs.outfit["bullets"] = 1
	var cmd_ev: Dictionary = edb.get_executioner("executioner-command")
	modal.start_event(cmd_ev)
	modal._load_scene("6") # Immortal Wanderer boss (@, immortal_cycle every 7s!)
	_assert_true(modal._in_combat_mode, "command_boss_combat_started")
	modal._player_attack("rifle", "combat_wpn_rifle")
	var has_fists := false
	for b in modal._combat_buttons:
		if is_instance_valid(b) and b.cooldown_id == "combat_wpn_fists":
			has_fists = true
	_assert_true(has_fists, "out_of_ammo_spawns_fists_no_softlock")

	# 4b2. Test Stim (boost): -10 HP self-damage + halves weapon cooldown (not +10 dmg)
	var hp_pre_boost: int = gs.exp_hp
	for b in modal._combat_buttons:
		if is_instance_valid(b) and b.cooldown_id == "combat_stim":
			b.pressed.emit()
			break
	_assert_eq(gs.exp_hp, hp_pre_boost - 10, "stim_boost_deals_10_self_damage")
	_assert_true(modal._player_boost > 2.5, "stim_boost_active_3s")
	gs.clear_cooldown("combat_wpn_fists")
	modal._player_attack("fists", "combat_wpn_fists")
	# unarmed master = 1.0s CD, boosted = 0.5s CD!
	_assert_true(float(gs.cooldowns.get("combat_wpn_fists", {}).get("total", 9.0)) <= 0.51, "stim_boost_halves_weapon_cd")

	# 4c. Test ALL enemy combat specials + player kinetic shield + stim boost
	# Shield: heals enemy on hit
	modal._enemy_hp = 50
	modal._enemy_max_hp = 100
	modal._apply_enemy_special("shield")
	_assert_eq(modal._enemy_status, "shield", "enemy_special_shield")
	# Enraged: sets 4s duration & 0.5s attack timer
	modal._apply_enemy_special("enraged")
	_assert_eq(modal._enemy_status, "enraged", "enemy_special_enraged")
	_assert_true(modal._enemy_timer <= 0.51, "enraged_fast_attack_timer")
	# Meditation: absorbs damage & reflects
	modal._apply_enemy_special("meditation")
	_assert_eq(modal._enemy_status, "meditation", "enemy_special_meditation")
	# Immortal cycle never repeats same special twice in a row
	var prev_spec := ""
	var repeat_found := false
	for _i in range(20):
		modal._apply_enemy_special("immortal_cycle")
		if modal._last_special == prev_spec:
			repeat_found = true
		prev_spec = modal._last_special
	_assert_true(not repeat_found, "immortal_cycle_never_repeats")
	# Energised: 4x damage vs player kinetic shield heals player!
	gs.exp_hp = 30
	modal._player_shield = true
	modal._enemy_status = "energised"
	modal._apply_damage_to_player(5, true)
	_assert_eq(gs.exp_hp, 50, "energised_4x_healed_by_kinetic_shield")
	# Venomous: activates poison DoT
	gs.exp_hp = 60
	modal._player_shield = false
	modal._enemy_status = "venomous"
	modal._apply_damage_to_player(10, true)
	_assert_true(modal._dot_active and modal._dot_dmg == 5, "venomous_triggers_dot_5")
	# Explosion countdown -> survives if HP > explosion dmg -> wins combat
	modal._enemy_hp = 0
	modal._explosion_dmg = 20
	modal._combat_won = true
	modal._start_explosion()
	_assert_true(modal._exploding, "explosion_started")
	modal._process(3.1)
	_assert_true(not modal._exploding and not modal._in_combat_mode, "explosion_detonated_and_won")
	modal.close_modal()

	# Return home & verify blueprint redemption
	gs.outfit["plasma rifle blueprint"] = 1
	gs.exp_flags["ship"] = true
	gs.exp_flags["executioner"] = true
	gs.return_home_safely()
	_assert_true(bool(gs.features["ship"]), "ship_unlocked")
	_assert_true(bool(gs.features["fabricator"]), "fabricator_unlocked")
	_assert_true(bool(gs.blueprints.get("plasma rifle", false)), "blueprint_redeemed")

	# 4d. Anti-freeze stress test: 500 rapid notifications + 200 16x ticks + rapid gather/traps/tabs
	gs.set_active_location("outside")
	gs.population = 12
	gs.adjust_worker("hunter", 4)
	gs.set_time_scale(16.0)
	for i in range(500):
		gs.notify("", "压力测试日志 #%d" % i)
	_assert_true(inst._notif_box.get_child_count() <= 45, "notif_box_capped_after_500_no_hang")
	for _t in range(200):
		gs._process(0.1)
	gs.clear_cooldown("gather")
	gs.gather_wood()
	_assert_true(gs.is_on_cooldown("gather"), "gather_wood_after_stress")
	if gs.get_building("trap") <= 0:
		gs.add_building("trap", 2) # in case Ruined Trap random event fired during 320s 16x stress!
	gs.clear_cooldown("traps")
	gs.check_traps()
	_assert_true(gs.is_on_cooldown("traps"), "check_traps_after_stress")

	# Verify UI transitions across every tab + dark mode
	for loc_id in ["room", "outside", "path", "fabricator", "ship"]:
		gs.set_active_location(loc_id)
		await process_frame
	gs.set_dark_mode(true)
	await process_frame
	gs.set_dark_mode(false)
	await process_frame

	# 4d2. TouchScrollContainer test: dragging on top of a Button scrolls WITHOUT clicking it!
	if modal.is_open():
		modal.close_modal()
	gs.set_active_location("room")
	gs.clear_cooldown("fire")
	gs.fire_level = 2
	await process_frame
	await process_frame
	var ft: Transform2D = root.get_final_transform()
	var fire_btn: Button = inst._room_view._fire_btn
	var fire_rect: Rect2 = fire_btn.get_global_rect()
	var start_p: Vector2 = fire_rect.get_center()
	var fire_before: int = gs.fire_level
	var sc_cont: ScrollContainer = inst._content_scroll
	sc_cont.reset_scroll()
	await process_frame
	# Drag upward starting right on top of the Fire button (push_input takes window coordinates = ft * canvas_pos)
	var ev_d := InputEventMouseButton.new()
	ev_d.button_index = MOUSE_BUTTON_LEFT; ev_d.pressed = true; ev_d.position = ft * start_p
	root.push_input(ev_d)
	await process_frame
	for s in range(1, 7):
		var ev_m := InputEventMouseMotion.new()
		ev_m.position = ft * (start_p + Vector2(0, -s * 12))
		ev_m.relative = (ft.basis_xform(Vector2(0, -12)))
		ev_m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(ev_m)
		await process_frame
	var ev_u := InputEventMouseButton.new()
	ev_u.button_index = MOUSE_BUTTON_LEFT; ev_u.pressed = false; ev_u.position = ft * (start_p + Vector2(0, -72))
	root.push_input(ev_u)
	await process_frame
	_assert_true(sc_cont.scroll_vertical > 20, "touch_drag_on_button_scrolls_content")
	_assert_eq(gs.fire_level, fire_before, "touch_drag_on_button_does_not_click")
	# Now reset scroll and clean-tap the Fire button -> must click!
	sc_cont.reset_scroll()
	await process_frame
	var tap_p: Vector2 = fire_btn.get_global_rect().get_center()
	var ev_td := InputEventMouseButton.new()
	ev_td.button_index = MOUSE_BUTTON_LEFT; ev_td.pressed = true; ev_td.position = ft * tap_p
	root.push_input(ev_td)
	await process_frame
	var ev_tu := InputEventMouseButton.new()
	ev_tu.button_index = MOUSE_BUTTON_LEFT; ev_tu.pressed = false; ev_tu.position = ft * (tap_p + Vector2(0, 2))
	root.push_input(ev_tu)
	await process_frame
	_assert_eq(gs.fire_level, fire_before + 1, "clean_tap_on_button_still_clicks")
	# Also verify dragging inside top _notif_scroll scrolls logs WITHOUT toggling expand!
	var notif_sc: ScrollContainer = inst._notif_scroll
	notif_sc.reset_scroll()
	var exp_before: bool = inst._notif_expanded
	var np: Vector2 = notif_sc.get_global_rect().get_center()
	var ev_nd := InputEventMouseButton.new()
	ev_nd.button_index = MOUSE_BUTTON_LEFT; ev_nd.pressed = true; ev_nd.position = ft * np
	root.push_input(ev_nd)
	await process_frame
	for s in range(1, 5):
		var ev_nm := InputEventMouseMotion.new()
		ev_nm.position = ft * (np + Vector2(0, -s * 12))
		ev_nm.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(ev_nm)
		await process_frame
	var ev_nu := InputEventMouseButton.new()
	ev_nu.button_index = MOUSE_BUTTON_LEFT; ev_nu.pressed = false; ev_nu.position = ft * (np + Vector2(0, -48))
	root.push_input(ev_nu)
	await process_frame
	_assert_true(notif_sc.scroll_vertical > 10, "notif_drag_scrolls_logs")
	_assert_eq(inst._notif_expanded, exp_before, "notif_drag_does_not_toggle_expand")

	# 4d3. More menu modal check (Save / About / Restart tucked safely inside More)
	modal.show_more_menu(inst._confirm_restart)
	_assert_true(modal.is_open() and gs.event_modal_open, "more_menu_opens")
	_assert_true(modal.try_back_close(), "more_menu_back_closes")
	_assert_true(not modal.is_open(), "more_menu_closed")

	# 4e. Space Ascent & Victory + Prestige persistence
	gs.add_store("fleet beacon", 1)
	gs.ship_hull = 5
	gs.lift_off()
	_assert_true(inst._space_view.visible, "space_view_active")
	inst._space_view._trigger_win()
	await process_frame
	_assert_true(gs.prestige_score > 0, "prestige_score_saved")
	_assert_true(not gs.prestige_stores.is_empty(), "prestige_stores_saved")
	_assert_true(not FileAccess.file_exists(gs.SAVE_PATH), "run_save_deleted_after_win")

	# Base64 save/load roundtrip
	gs.restart_game()
	gs.add_store("wood", 777)
	var b64: String = gs.export_save_base64()
	gs.restart_game()
	_assert_eq(gs.get_store("wood"), 0, "restarted_clean")
	_assert_true(gs.import_save_base64(b64), "import_base64_ok")
	_assert_eq(gs.get_store("wood"), 777, "wood_restored_after_import")

	# Clean up UI & test save files so packaged APK starts fresh
	root.remove_child(inst)
	inst.queue_free()
	await process_frame
	await process_frame
	gs.restart_game()
	if FileAccess.file_exists(gs.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.SAVE_PATH))
	if FileAccess.file_exists(gs.PRESTIGE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(gs.PRESTIGE_PATH))
	return true
