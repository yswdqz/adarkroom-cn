# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name ShipView
extends VBoxContainer

## An Old Starship panel: Hull & Engine stats + Reinforce, Upgrade, Lift Off.

signal liftoff_confirm_requested

var _hull_val: Label
var _engine_val: Label
var _reinforce_btn: CooldownButton
var _upgrade_btn: CooldownButton
var _liftoff_btn: CooldownButton

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)

	var stats := PanelContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 8)

	var hrow := HBoxContainer.new()
	var hk := Label.new()
	hk.text = Loc.t("hull:")
	hk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hk)
	_hull_val = Label.new()
	hrow.add_child(_hull_val)
	scol.add_child(hrow)

	var erow := HBoxContainer.new()
	var ek := Label.new()
	ek.text = Loc.t("engine:")
	ek.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	erow.add_child(ek)
	_engine_val = Label.new()
	erow.add_child(_engine_val)
	scol.add_child(erow)

	stats.add_child(scol)
	add_child(stats)

	var btn_grid := GridContainer.new()
	btn_grid.columns = 2
	btn_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_grid.add_theme_constant_override("h_separation", 10)
	btn_grid.add_theme_constant_override("v_separation", 10)
	add_child(btn_grid)

	_reinforce_btn = CooldownButton.new(Loc.t("reinforce hull"), "")
	_reinforce_btn.pressed.connect(func() -> void: GameState.reinforce_hull())
	btn_grid.add_child(_reinforce_btn)

	_upgrade_btn = CooldownButton.new(Loc.t("upgrade engine"), "")
	_upgrade_btn.pressed.connect(func() -> void: GameState.upgrade_engine())
	btn_grid.add_child(_upgrade_btn)

	_liftoff_btn = CooldownButton.new(Loc.t("lift off"), "liftoff")
	_liftoff_btn.custom_minimum_size = Vector2(200, 62)
	_liftoff_btn.pressed.connect(func() -> void:
		if not GameState.seen_liftoff_warning:
			liftoff_confirm_requested.emit()
		else:
			GameState.lift_off()
	)
	add_child(_liftoff_btn)

	refresh()

func apply_theme(dark: bool) -> void:
	if _reinforce_btn: _reinforce_btn.apply_theme(dark)
	if _upgrade_btn: _upgrade_btn.apply_theme(dark)
	if _liftoff_btn: _liftoff_btn.apply_theme(dark)

func refresh() -> void:
	_hull_val.text = str(GameState.ship_hull)
	_engine_val.text = str(GameState.ship_thrusters)
	var alloy_cost := CooldownButton.format_cost({"alien alloy": 1})
	var has_alloy := GameState.get_store("alien alloy") >= 1
	_reinforce_btn.set_info(Loc.t("reinforce hull"), alloy_cost, not has_alloy)
	_upgrade_btn.set_info(Loc.t("upgrade engine"), alloy_cost, not has_alloy)
	var hull_sub := "" if GameState.ship_hull > 0 else "需先加固船身"
	_liftoff_btn.set_info(Loc.t("lift off"), hull_sub, GameState.ship_hull <= 0)
