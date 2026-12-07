# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name FabricatorView
extends VBoxContainer

## A Whirring Fabricator panel: Blueprints + Alien Alloy fabrication recipes.

var _bp_panel: PanelContainer
var _bp_flow: HFlowContainer
var _grid: GridContainer
var _buttons: Dictionary = {}

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)

	_bp_panel = PanelContainer.new()
	_bp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bcol := VBoxContainer.new()
	bcol.add_theme_constant_override("separation", 6)
	var bhdr := Label.new()
	bhdr.text = Loc.t("blueprints")
	bhdr.add_theme_font_size_override("font_size", 16)
	bcol.add_child(bhdr)
	bcol.add_child(HSeparator.new())
	_bp_flow = HFlowContainer.new()
	_bp_flow.add_theme_constant_override("h_separation", 12)
	_bp_flow.add_theme_constant_override("v_separation", 4)
	bcol.add_child(_bp_flow)
	_bp_panel.add_child(bcol)
	add_child(_bp_panel)

	var fhdr := Label.new()
	fhdr.text = Loc.t("fabricate:")
	fhdr.add_theme_font_size_override("font_size", 16)
	add_child(fhdr)
	add_child(HSeparator.new())

	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	add_child(_grid)

	refresh()

func apply_theme(dark: bool) -> void:
	for b: CooldownButton in _buttons.values():
		if is_instance_valid(b):
			b.apply_theme(dark)

func refresh() -> void:
	ThemeMgr.clear_children(_bp_flow)
	var any_bp := false
	for bp: String in GameState.blueprints.keys():
		if bool(GameState.blueprints[bp]):
			any_bp = true
			var lbl := Label.new()
			lbl.text = "• " + Loc.t(bp)
			lbl.add_theme_font_size_override("font_size", 15)
			_bp_flow.add_child(lbl)
	_bp_panel.visible = any_bp

	for key in GameData.FABRICATE_ORDER:
		var info: Dictionary = GameData.FABRICABLES[key]
		var unlocked := (not bool(info["blueprint"])) or bool(GameState.blueprints.get(key, false))
		if unlocked:
			var owned := GameState.get_store(key)
			var max_v := int(info["maximum"])
			var is_max := owned >= max_v
			var qty := int(info["quantity"])
			var title := Loc.t(str(info["label"])) + (" (x%d)" % qty if qty > 1 else "")
			var cost: Dictionary = info["cost"]
			var cost_txt := "已拥有" if is_max else CooldownButton.format_cost(cost)
			var btn: CooldownButton
			if _buttons.has(key):
				btn = _buttons[key]
			else:
				btn = CooldownButton.new()
				btn.pressed.connect(func() -> void: GameState.fabricate_item(key))
				_grid.add_child(btn)
				_buttons[key] = btn
			btn.set_info(title, cost_txt, is_max or not GameState.can_afford(cost))
			btn.visible = true
		elif _buttons.has(key):
			_buttons[key].visible = false
