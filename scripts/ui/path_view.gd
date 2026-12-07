# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name PathView
extends VBoxContainer

## A Dusty Path panel: Embark button + Perks + Outfitting (Armour, Water, Weight, Supplies).

var _embark_btn: CooldownButton
var _perks_panel: PanelContainer
var _perks_flow: HFlowContainer
var _perk_tip: Label
var _outfit_panel: PanelContainer
var _bag_lbl: Label
var _outfit_list: VBoxContainer
var _selected_perk: String = ""
var _last_perks_sig: String = ""
var _last_outfit_sig: String = ""
var _armour_val_lbl: Label
var _water_val_lbl: Label
var _outfit_rows: Dictionary = {} # item -> {vl, dn10, dn1, up1, up10}

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)

	_embark_btn = CooldownButton.new(Loc.t("embark"), "embark")
	_embark_btn.custom_minimum_size = Vector2(200, 60)
	_embark_btn.pressed.connect(func() -> void: GameState.embark())
	add_child(_embark_btn)

	# Perks panel
	_perks_panel = PanelContainer.new()
	_perks_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var p_col := VBoxContainer.new()
	p_col.add_theme_constant_override("separation", 6)
	var p_hdr := Label.new()
	p_hdr.text = Loc.t("perks")
	p_hdr.add_theme_font_size_override("font_size", 16)
	p_col.add_child(p_hdr)
	p_col.add_child(HSeparator.new())
	_perks_flow = HFlowContainer.new()
	_perks_flow.add_theme_constant_override("h_separation", 8)
	_perks_flow.add_theme_constant_override("v_separation", 6)
	p_col.add_child(_perks_flow)
	_perk_tip = Label.new()
	_perk_tip.visible = false
	_perk_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_perk_tip.add_theme_font_size_override("font_size", 14)
	p_col.add_child(_perk_tip)
	_perks_panel.add_child(p_col)
	add_child(_perks_panel)

	# Outfitting panel
	_outfit_panel = PanelContainer.new()
	_outfit_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var o_col := VBoxContainer.new()
	o_col.add_theme_constant_override("separation", 6)
	var o_top := HBoxContainer.new()
	var o_hdr := Label.new()
	o_hdr.text = Loc.t("supplies:")
	o_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o_hdr.add_theme_font_size_override("font_size", 16)
	o_top.add_child(o_hdr)
	_bag_lbl = Label.new()
	_bag_lbl.add_theme_font_size_override("font_size", 15)
	o_top.add_child(_bag_lbl)
	o_col.add_child(o_top)
	o_col.add_child(HSeparator.new())
	_outfit_list = VBoxContainer.new()
	_outfit_list.add_theme_constant_override("separation", 6)
	o_col.add_child(_outfit_list)
	_outfit_panel.add_child(o_col)
	add_child(_outfit_panel)

	refresh()

func apply_theme(dark: bool) -> void:
	if _embark_btn:
		_embark_btn.apply_theme(dark)
	_last_perks_sig = ""
	_last_outfit_sig = ""
	refresh()

func refresh() -> void:
	var has_meat := int(GameState.outfit.get("cured meat", 0)) > 0
	var embark_sub := "" if has_meat else "请先携带熏肉"
	_embark_btn.set_info(Loc.t("embark"), embark_sub, not has_meat)

	# Perks (only rebuild when unlocked perks change)
	var p_keys: Array[String] = []
	for pk: String in GameState.perks.keys():
		if bool(GameState.perks[pk]):
			p_keys.append(pk)
	p_keys.sort()
	_perks_panel.visible = not p_keys.is_empty()
	var p_sig := "|".join(p_keys)
	if p_sig != _last_perks_sig:
		_last_perks_sig = p_sig
		ThemeMgr.clear_children(_perks_flow)
		for pk in p_keys:
			var chip := Button.new()
			chip.text = Loc.t(pk)
			chip.add_theme_font_size_override("font_size", 14)
			chip.pressed.connect(func() -> void:
				_selected_perk = "" if _selected_perk == pk else pk
				_update_perk_tip()
			)
			_perks_flow.add_child(chip)
	_update_perk_tip()

	# Outfitting (in-place updates when item list unchanged so 16x ticks never swallow touches!)
	var free_sp := GameState.get_outfit_free_space()
	var cap := GameState.get_bag_capacity()
	_bag_lbl.text = Loc.t("free {0}/{1}", [int(floor(free_sp)), int(cap)])

	var visible_items: Array[String] = []
	for item in GameData.OUTFIT_ITEMS:
		var stock := GameState.get_store(item)
		var carried := int(GameState.outfit.get(item, 0))
		if stock > 0 or carried > 0:
			visible_items.append(item)

	var o_sig := "|".join(visible_items)
	if o_sig != _last_outfit_sig:
		_last_outfit_sig = o_sig
		ThemeMgr.clear_children(_outfit_list)
		_outfit_rows.clear()
		var a_row := _make_static_row(Loc.t("armour"), GameState.get_armour_name())
		_armour_val_lbl = a_row.get_meta("val_lbl")
		_outfit_list.add_child(a_row)
		var w_row := _make_static_row(Loc.t("water"), str(GameState.get_max_water()))
		_water_val_lbl = w_row.get_meta("val_lbl")
		_outfit_list.add_child(w_row)
		for item in visible_items:
			var stock := GameState.get_store(item)
			var carried := int(GameState.outfit.get(item, 0))
			_outfit_list.add_child(_make_outfit_row(item, carried, stock, free_sp))
	else:
		if _armour_val_lbl:
			_armour_val_lbl.text = GameState.get_armour_name()
		if _water_val_lbl:
			_water_val_lbl.text = str(GameState.get_max_water())
		for item in visible_items:
			var rec: Dictionary = _outfit_rows[item]
			var stock := GameState.get_store(item)
			var carried := int(GameState.outfit.get(item, 0))
			var w := GameData.get_item_weight(item)
			var can_add := carried < stock and free_sp + 0.001 >= w
			(rec["vl"] as Label).text = str(carried)
			(rec["dn10"] as Button).disabled = carried <= 0
			(rec["dn1"] as Button).disabled = carried <= 0
			(rec["up1"] as Button).disabled = not can_add
			(rec["up10"] as Button).disabled = not can_add

func _make_static_row(k_txt: String, v_txt: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var kl := Label.new()
	kl.text = k_txt
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kl.add_theme_font_size_override("font_size", 17)
	row.add_child(kl)
	var vl := Label.new()
	vl.text = v_txt
	vl.add_theme_font_size_override("font_size", 17)
	row.add_child(vl)
	row.set_meta("val_lbl", vl)
	return row

func _make_outfit_row(item: String, carried: int, stock: int, free_sp: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)

	var w := GameData.get_item_weight(item)
	var kl := Label.new()
	kl.text = "%s (%s)" % [Loc.t(item), str(w)]
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kl.add_theme_font_size_override("font_size", 16)
	row.add_child(kl)

	var vl := Label.new()
	vl.text = str(carried)
	vl.custom_minimum_size = Vector2(36, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.add_theme_font_size_override("font_size", 17)
	row.add_child(vl)

	var can_add := carried < stock and free_sp + 0.001 >= w
	var b_dn10 := _mk_btn("--", carried <= 0, func() -> void: GameState.adjust_outfit(item, -10))
	var b_dn1 := _mk_btn("-", carried <= 0, func() -> void: GameState.adjust_outfit(item, -1))
	var b_up1 := _mk_btn("+", not can_add, func() -> void: GameState.adjust_outfit(item, 1))
	var b_up10 := _mk_btn("++", not can_add, func() -> void: GameState.adjust_outfit(item, 10))
	row.add_child(b_dn10)
	row.add_child(b_dn1)
	row.add_child(b_up1)
	row.add_child(b_up10)
	_outfit_rows[item] = {"vl": vl, "dn10": b_dn10, "dn1": b_dn1, "up1": b_up1, "up10": b_up10}
	return row

func _mk_btn(txt: String, is_dis: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.disabled = is_dis
	b.custom_minimum_size = Vector2(40, 38)
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b

func _update_perk_tip() -> void:
	if _selected_perk.is_empty():
		_perk_tip.visible = false
		return
	var c := ThemeMgr.colors(GameState.dark_mode)
	_perk_tip.add_theme_color_override("font_color", c["muted"])
	var desc := Loc.t(str(GameData.PERKS.get(_selected_perk, {}).get("desc", "")))
	_perk_tip.text = "%s：%s" % [Loc.t(_selected_perk), desc]
	_perk_tip.visible = true
