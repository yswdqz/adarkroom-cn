# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name WorldView
extends VBoxContainer

## Barren World Exploration View:
## - Backpack & HP status panel
## - Distance readout + Follow / Overview zoom toggle + Legend toggle
## - High-performance Canvas-drawn 61x61 ASCII map with tap-to-move
## - Ergonomic tactile D-pad (▲ ▼ ◀ ▶) + keyboard support

var _bag_title: Label
var _hp_lbl: Label
var _space_lbl: Label
var _supplies_flow: HFlowContainer
var _dist_lbl: Label
var _zoom_btn: Button
var _legend_panel: PanelContainer
var _map_frame: PanelContainer
var _map_canvas: _AsciiMapCanvas
var _overview_mode: bool = false

class _AsciiMapCanvas extends Control:
	signal direction_tapped(dir: Vector2i)
	var overview_mode: bool = false

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var tap: Vector2 = event.position
			var center := _player_screen_pos()
			var d := tap - center
			if d.length() < 8.0:
				return
			if absf(d.x) > absf(d.y):
				direction_tapped.emit(Vector2i(1, 0) if d.x > 0 else Vector2i(-1, 0))
			else:
				direction_tapped.emit(Vector2i(0, 1) if d.y > 0 else Vector2i(0, -1))

	func _player_screen_pos() -> Vector2:
		if overview_mode:
			var cell := minf(size.x / float(WorldSim.SIZE), size.y / float(WorldSim.SIZE))
			var ox := (size.x - cell * WorldSim.SIZE) * 0.5
			var oy := (size.y - cell * WorldSim.SIZE) * 0.5
			return Vector2(ox + (GameState.exp_pos.x + 0.5) * cell, oy + (GameState.exp_pos.y + 0.5) * cell)
		return size * 0.5

	func _draw() -> void:
		if GameState.exp_map.is_empty() or GameState.exp_mask.is_empty():
			return
		var c := ThemeMgr.colors(GameState.dark_mode)
		draw_rect(Rect2(Vector2.ZERO, size), c["bg"], true)

		var mono := ThemeMgr.get_mono_font()
		var p_pos := GameState.exp_pos
		var fg: Color = c["fg"]
		var muted: Color = c["muted"]
		var visited_col: Color = Color(muted.r, muted.g, muted.b, 0.55)
		var player_col := Color("#e06c1f") if not GameState.dark_mode else Color("#fbbf24")

		if overview_mode:
			var cell := floorf(minf(size.x / float(WorldSim.SIZE), size.y / float(WorldSim.SIZE)))
			cell = maxf(cell, 4.0)
			var font_sz := maxi(6, int(cell * 0.95))
			var ox := (size.x - cell * WorldSim.SIZE) * 0.5
			var oy := (size.y - cell * WorldSim.SIZE) * 0.5
			for x in range(WorldSim.SIZE):
				for y in range(WorldSim.SIZE):
					if not bool(GameState.exp_mask[x][y]):
						continue
					var px := ox + x * cell
					var py := oy + (y + 0.85) * cell
					if x == p_pos.x and y == p_pos.y:
						draw_string(mono, Vector2(px, py), "@", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz + 1, player_col)
					else:
						var tile := str(GameState.exp_map[x][y])
						var ch := tile.substr(0, 1)
						var col := fg if (tile == WorldSim.T_VILLAGE or WorldSim.is_landmark_active(tile)) else (visited_col if tile.ends_with("!") else muted)
						draw_string(mono, Vector2(px, py), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)
		else:
			var cell := 22.0
			var font_sz := 17
			var half_cols := int(ceil(size.x / (cell * 2.0))) + 1
			var half_rows := int(ceil(size.y / (cell * 2.0))) + 1
			var cx := size.x * 0.5
			var cy := size.y * 0.5
			for dx in range(-half_cols, half_cols + 1):
				for dy in range(-half_rows, half_rows + 1):
					var tx := p_pos.x + dx
					var ty := p_pos.y + dy
					if tx < 0 or tx >= WorldSim.SIZE or ty < 0 or ty >= WorldSim.SIZE:
						continue
					if not bool(GameState.exp_mask[tx][ty]):
						continue
					var px := cx + dx * cell - cell * 0.35
					var py := cy + dy * cell + cell * 0.32
					if dx == 0 and dy == 0:
						draw_string(mono, Vector2(px, py), "@", HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz + 2, player_col)
					else:
						var tile := str(GameState.exp_map[tx][ty])
						var ch := tile.substr(0, 1)
						var col := fg if (tile == WorldSim.T_VILLAGE or WorldSim.is_landmark_active(tile)) else (visited_col if tile.ends_with("!") else muted)
						draw_string(mono, Vector2(px, py), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, col)

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 8)

	# Backpack HUD panel
	var bag_panel := PanelContainer.new()
	bag_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 6)

	var top_bar := HBoxContainer.new()
	_bag_title = Label.new()
	_bag_title.add_theme_font_size_override("font_size", 15)
	top_bar.add_child(_bag_title)

	_hp_lbl = Label.new()
	_hp_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_lbl.add_theme_font_size_override("font_size", 15)
	top_bar.add_child(_hp_lbl)

	_space_lbl = Label.new()
	_space_lbl.add_theme_font_size_override("font_size", 14)
	top_bar.add_child(_space_lbl)
	bcol.add_child(top_bar)

	_supplies_flow = HFlowContainer.new()
	_supplies_flow.add_theme_constant_override("h_separation", 6)
	_supplies_flow.add_theme_constant_override("v_separation", 4)
	bcol.add_child(_supplies_flow)
	bag_panel.add_child(bcol)
	add_child(bag_panel)

	# World info bar
	var wbar := HBoxContainer.new()
	wbar.add_theme_constant_override("separation", 8)
	_dist_lbl = Label.new()
	_dist_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_lbl.add_theme_font_size_override("font_size", 15)
	wbar.add_child(_dist_lbl)

	var legend_btn := Button.new()
	legend_btn.text = "图例"
	legend_btn.add_theme_font_size_override("font_size", 14)
	legend_btn.custom_minimum_size = Vector2(62, 34)
	legend_btn.pressed.connect(func() -> void: _legend_panel.visible = not _legend_panel.visible)
	wbar.add_child(legend_btn)

	_zoom_btn = Button.new()
	_zoom_btn.text = "视野：跟随"
	_zoom_btn.add_theme_font_size_override("font_size", 14)
	_zoom_btn.custom_minimum_size = Vector2(106, 34)
	_zoom_btn.pressed.connect(func() -> void:
		_overview_mode = not _overview_mode
		_map_canvas.overview_mode = _overview_mode
		_zoom_btn.text = "视野：全景" if _overview_mode else "视野：跟随"
		_map_canvas.queue_redraw()
	)
	wbar.add_child(_zoom_btn)
	add_child(wbar)

	# Collapsible Legend
	_legend_panel = PanelContainer.new()
	_legend_panel.visible = false
	var leg_lbl := Label.new()
	leg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	leg_lbl.add_theme_font_size_override("font_size", 13)
	leg_lbl.text = "@ 漫游者 · A 村庄 · P 前哨(补水) · # 道路 · ; 森林 · , 平原 · . 荒地\nI 铁矿 · C 煤矿 · S 硫磺矿 · H 旧屋 · V 洞穴 · O 小镇 · Y 废墟 · W 星舰 · X 战舰 · M 沼泽 · F 战场 · B 巨坑"
	_legend_panel.add_child(leg_lbl)
	add_child(_legend_panel)

	# Map Frame
	_map_frame = PanelContainer.new()
	_map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_frame.custom_minimum_size = Vector2(0, 260)
	_map_canvas = _AsciiMapCanvas.new()
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.direction_tapped.connect(func(d: Vector2i) -> void: GameState.move_world(d))
	_map_frame.add_child(_map_canvas)
	add_child(_map_frame)

	# Ergonomic D-Pad
	var dpad := VBoxContainer.new()
	dpad.alignment = BoxContainer.ALIGNMENT_CENTER
	dpad.add_theme_constant_override("separation", 6)

	var r_top := HBoxContainer.new()
	r_top.alignment = BoxContainer.ALIGNMENT_CENTER
	r_top.add_child(_mk_dpad_btn("▲", Vector2i(0, -1)))
	dpad.add_child(r_top)

	var r_mid := HBoxContainer.new()
	r_mid.alignment = BoxContainer.ALIGNMENT_CENTER
	r_mid.add_theme_constant_override("separation", 10)
	r_mid.add_child(_mk_dpad_btn("◀", Vector2i(-1, 0)))
	var center_lbl := Label.new()
	center_lbl.text = "@"
	center_lbl.custom_minimum_size = Vector2(56, 50)
	center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_lbl.add_theme_font_override("font", ThemeMgr.get_mono_font())
	center_lbl.add_theme_font_size_override("font_size", 20)
	r_mid.add_child(center_lbl)
	r_mid.add_child(_mk_dpad_btn("▶", Vector2i(1, 0)))
	dpad.add_child(r_mid)

	var r_bot := HBoxContainer.new()
	r_bot.alignment = BoxContainer.ALIGNMENT_CENTER
	r_bot.add_child(_mk_dpad_btn("▼", Vector2i(0, 1)))
	dpad.add_child(r_bot)
	add_child(dpad)

func _mk_dpad_btn(sym: String, dir: Vector2i) -> Button:
	var b := Button.new()
	b.text = sym
	b.custom_minimum_size = Vector2(74, 54)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(func() -> void: GameState.move_world(dir))
	return b

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not GameState.expedition_active or GameState.in_combat or GameState.event_modal_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_UP, KEY_W: GameState.move_world(Vector2i(0, -1))
			KEY_DOWN, KEY_S: GameState.move_world(Vector2i(0, 1))
			KEY_LEFT, KEY_A: GameState.move_world(Vector2i(-1, 0))
			KEY_RIGHT, KEY_D: GameState.move_world(Vector2i(1, 0))

func refresh() -> void:
	if not GameState.expedition_active:
		return
	var bag_name := Loc.t("rucksack") if GameState.get_store("rucksack") > 0 else Loc.t("pockets")
	_bag_title.text = bag_name
	_hp_lbl.text = Loc.t("hp: {0}/{1}", [GameState.exp_hp, GameState.get_max_hp()])
	_space_lbl.text = Loc.t("free {0}/{1}", [int(floor(GameState.get_outfit_free_space())), int(GameState.get_bag_capacity())])

	var dist := WorldSim.distance(GameState.exp_pos)
	_dist_lbl.text = "位于村庄" if dist == 0 else "距村庄 %d 步" % dist

	ThemeMgr.clear_children(_supplies_flow)
	var c := ThemeMgr.colors(GameState.dark_mode)
	_add_chip("%s:%d" % [Loc.t("water"), GameState.exp_water], c)
	var keys: Array[String] = []
	for k: String in GameState.outfit.keys():
		if int(GameState.outfit[k]) > 0:
			keys.append(k)
	keys.sort()
	# Put cured meat first after water
	if keys.has("cured meat"):
		keys.erase("cured meat")
		keys.push_front("cured meat")
	for k in keys:
		_add_chip("%s:%d" % [Loc.t(k), int(GameState.outfit[k])], c)

	_map_canvas.queue_redraw()

func _add_chip(txt: String, c: Dictionary) -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["panel_bg"], c["border_subtle"], 1, 2, 6, 2))
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 13)
	pc.add_child(lbl)
	_supplies_flow.add_child(pc)
	_supplies_flow.queue_sort()
