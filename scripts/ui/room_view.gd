# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name RoomView
extends VBoxContainer

## Room / Firelit Room panel: Light/Stoke fire + 2-column Buildings, Craft, Buy.

var _fire_btn: CooldownButton
var _build_section: VBoxContainer
var _build_grid: GridContainer
var _craft_section: VBoxContainer
var _craft_grid: GridContainer
var _buy_section: VBoxContainer
var _buy_grid: GridContainer
var _buttons: Dictionary = {}

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 14)

	_fire_btn = CooldownButton.new(Loc.t("light fire"), "fire")
	_fire_btn.custom_minimum_size = Vector2(220, 62)
	_fire_btn.pressed.connect(func() -> void: GameState.light_or_stoke_fire())
	add_child(_fire_btn)

	_build_section = _make_section(Loc.t("build:"))
	_build_grid = _build_section.get_meta("grid")
	add_child(_build_section)

	_craft_section = _make_section(Loc.t("craft:"))
	_craft_grid = _craft_section.get_meta("grid")
	add_child(_craft_section)

	_buy_section = _make_section(Loc.t("buy:"))
	_buy_grid = _buy_section.get_meta("grid")
	add_child(_buy_section)

	refresh()

func _make_section(heading: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = heading
	lbl.add_theme_font_size_override("font_size", 16)
	box.add_child(lbl)
	box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	box.set_meta("grid", grid)
	box.visible = false
	return box

func apply_theme(dark: bool) -> void:
	if _fire_btn:
		_fire_btn.apply_theme(dark)
	for b: CooldownButton in _buttons.values():
		if is_instance_valid(b):
			b.apply_theme(dark)

func refresh() -> void:
	# Update Fire button
	if GameState.fire_level == 0:
		var fire_cost := CooldownButton.format_cost({"wood": 5}) if GameState.has_store_seen("wood") else ""
		var can_fire := (not GameState.has_store_seen("wood")) or GameState.get_store("wood") >= 5
		_fire_btn.set_info(Loc.t("light fire"), fire_cost, not can_fire)
	else:
		var stoke_cost := CooldownButton.format_cost({"wood": 1}) if GameState.has_store_seen("wood") else ""
		var can_stoke := (not GameState.has_store_seen("wood")) or GameState.get_store("wood") >= 1
		_fire_btn.set_info(Loc.t("stoke fire"), stoke_cost, not can_stoke)

	# Build buttons
	var any_build := false
	for key in GameData.BUILDING_ORDER:
		if GameState.is_craftable_unlocked(key):
			any_build = true
			var owned := GameState.get_building(key)
			var max_v := int(GameData.CRAFTABLES[key]["maximum"])
			var cost := GameData.get_building_cost(key, owned)
			var is_max := owned >= max_v
			var cost_txt := "已达上限" if is_max else CooldownButton.format_cost(cost)
			var btn := _get_or_create_btn("build_" + key, _build_grid, func() -> void: GameState.build_or_craft(key))
			btn.set_info(Loc.t(key), cost_txt, is_max or not GameState.can_afford(cost))
			btn.visible = true
		elif _buttons.has("build_" + key):
			_buttons["build_" + key].visible = false
	_build_section.visible = any_build

	# Craft buttons
	var any_craft := false
	for key in GameData.CRAFT_ORDER:
		if GameState.is_craftable_unlocked(key):
			any_craft = true
			var owned := GameState.get_store(key)
			var max_v := int(GameData.CRAFTABLES[key]["maximum"])
			var cost: Dictionary = GameData.CRAFTABLES[key]["cost"]
			var is_max := owned >= max_v
			var cost_txt := "已拥有" if is_max else CooldownButton.format_cost(cost)
			var btn := _get_or_create_btn("craft_" + key, _craft_grid, func() -> void: GameState.build_or_craft(key))
			btn.set_info(Loc.t(key), cost_txt, is_max or not GameState.can_afford(cost))
			btn.visible = true
		elif _buttons.has("craft_" + key):
			_buttons["craft_" + key].visible = false
	_craft_section.visible = any_craft

	# Buy buttons
	var any_buy := false
	for key in GameData.BUY_ORDER:
		if GameState.is_trade_good_unlocked(key):
			any_buy = true
			var owned := GameState.get_store(key)
			var max_v := int(GameData.TRADE_GOODS[key]["maximum"])
			var cost: Dictionary = GameData.TRADE_GOODS[key]["cost"]
			var is_max := owned >= max_v
			var cost_txt := "已拥有" if is_max else CooldownButton.format_cost(cost)
			var btn := _get_or_create_btn("buy_" + key, _buy_grid, func() -> void: GameState.buy_good(key))
			btn.set_info(Loc.t(key), cost_txt, is_max or not GameState.can_afford(cost))
			btn.visible = true
		elif _buttons.has("buy_" + key):
			_buttons["buy_" + key].visible = false
	_buy_section.visible = any_buy

func _get_or_create_btn(id: String, parent: GridContainer, cb: Callable) -> CooldownButton:
	if _buttons.has(id):
		return _buttons[id]
	var btn := CooldownButton.new()
	btn.pressed.connect(cb)
	parent.add_child(btn)
	_buttons[id] = btn
	return btn
