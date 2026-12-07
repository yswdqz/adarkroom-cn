# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name StoresPanel
extends VBoxContainer

## Persistent 2-column resource inventory & weapons display.
## Tapping any row displays its net income rate or weapon damage cleanly.

var _stores_box: PanelContainer
var _stores_grid: GridContainer
var _weapons_box: PanelContainer
var _weapons_grid: GridContainer
var _tip_label: Label
var _selected_tip_key: String = ""
var _store_vals: Dictionary = {} # key -> Label
var _weapon_vals: Dictionary = {} # key -> Label
var _last_store_sig: String = ""
var _last_weapon_sig: String = ""

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)

	_tip_label = Label.new()
	_tip_label.visible = false
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.add_theme_font_size_override("font_size", 14)
	add_child(_tip_label)

	# Stores box
	_stores_box = PanelContainer.new()
	_stores_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var s_col := VBoxContainer.new()
	s_col.add_theme_constant_override("separation", 6)
	var s_hdr := Label.new()
	s_hdr.text = Loc.t("stores")
	s_hdr.add_theme_font_size_override("font_size", 16)
	s_col.add_child(s_hdr)
	s_col.add_child(HSeparator.new())
	_stores_grid = GridContainer.new()
	_stores_grid.columns = 2
	_stores_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stores_grid.add_theme_constant_override("h_separation", 18)
	_stores_grid.add_theme_constant_override("v_separation", 4)
	s_col.add_child(_stores_grid)
	_stores_box.add_child(s_col)
	add_child(_stores_box)

	# Weapons box
	_weapons_box = PanelContainer.new()
	_weapons_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var w_col := VBoxContainer.new()
	w_col.add_theme_constant_override("separation", 6)
	var w_hdr := Label.new()
	w_hdr.text = Loc.t("weapons")
	w_hdr.add_theme_font_size_override("font_size", 16)
	w_col.add_child(w_hdr)
	w_col.add_child(HSeparator.new())
	_weapons_grid = GridContainer.new()
	_weapons_grid.columns = 2
	_weapons_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapons_grid.add_theme_constant_override("h_separation", 18)
	_weapons_grid.add_theme_constant_override("v_separation", 4)
	w_col.add_child(_weapons_grid)
	_weapons_box.add_child(w_col)
	add_child(_weapons_box)

	refresh()

func apply_theme(_dark: bool) -> void:
	_last_store_sig = ""
	_last_weapon_sig = ""

func refresh(show_weapons_tab: bool = true) -> void:
	var store_keys: Array[String] = []
	var weapon_keys: Array[String] = []
	for k: String in GameState.stores.keys():
		if k.contains("blueprint"):
			continue
		if GameData.is_weapon(k):
			if GameState.get_store(k) > 0:
				weapon_keys.append(k)
		elif GameData.is_upgrade(k):
			if k == "compass" or k == "fleet beacon":
				if GameState.get_store(k) > 0:
					store_keys.append(k)
		else:
			store_keys.append(k)

	store_keys.sort()
	weapon_keys.sort()

	_stores_box.visible = not store_keys.is_empty()
	_weapons_box.visible = show_weapons_tab and not weapon_keys.is_empty()

	var net_income := GameState.get_net_income_per_10s()
	var c := ThemeMgr.colors(GameState.dark_mode)

	var s_sig := "|".join(store_keys)
	if s_sig != _last_store_sig:
		_last_store_sig = s_sig
		ThemeMgr.clear_children(_stores_grid)
		_store_vals.clear()
		for k in store_keys:
			var val := GameState.get_store(k)
			var rate := float(net_income.get(k, 0.0))
			var row := _make_row(Loc.t(k), str(val), rate, k, false, c)
			_stores_grid.add_child(row)
			_store_vals[k] = row.get_meta("val_lbl")
	else:
		for k in store_keys:
			var vl: Label = _store_vals.get(k)
			if vl:
				var val := GameState.get_store(k)
				var rate := float(net_income.get(k, 0.0))
				var suffix := ""
				if absf(rate) > 0.01:
					suffix = " (%s%s)" % ["+" if rate > 0 else "", str(snappedf(rate, 0.1))]
				vl.text = str(val) + suffix
				vl.add_theme_color_override("font_color", c["muted"] if suffix.is_empty() else c["fg"])

	var w_sig := "|".join(weapon_keys)
	if w_sig != _last_weapon_sig:
		_last_weapon_sig = w_sig
		ThemeMgr.clear_children(_weapons_grid)
		_weapon_vals.clear()
		for k in weapon_keys:
			var val := GameState.get_store(k)
			var row := _make_row(Loc.t(k), str(val), 0.0, k, true, c)
			_weapons_grid.add_child(row)
			_weapon_vals[k] = row.get_meta("val_lbl")
	else:
		for k in weapon_keys:
			var vl: Label = _weapon_vals.get(k)
			if vl:
				vl.text = str(GameState.get_store(k))

	if not _selected_tip_key.is_empty():
		_update_tip_text()

func _make_row(label_text: String, val_text: String, rate: float, key: String, is_wpn: bool, c: Dictionary) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 30)
	btn.pressed.connect(func() -> void:
		if _selected_tip_key == key:
			_selected_tip_key = ""
			_tip_label.visible = false
		else:
			_selected_tip_key = key
			_update_tip_text()
	)

	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.add_child(hb)

	var kl := Label.new()
	kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kl.text = label_text
	kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kl.add_theme_font_size_override("font_size", 16)
	kl.add_theme_color_override("font_color", c["fg"])
	hb.add_child(kl)

	var vl := Label.new()
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var suffix := ""
	if not is_wpn and absf(rate) > 0.01:
		suffix = " (%s%s)" % ["+" if rate > 0 else "", str(snappedf(rate, 0.1))]
	vl.text = val_text + suffix
	vl.add_theme_font_size_override("font_size", 15)
	vl.add_theme_color_override("font_color", c["muted"] if suffix.is_empty() else c["fg"])
	hb.add_child(vl)
	btn.set_meta("val_lbl", vl)
	return btn

func _update_tip_text() -> void:
	var k := _selected_tip_key
	if k.is_empty():
		_tip_label.visible = false
		return
	var c := ThemeMgr.colors(GameState.dark_mode)
	_tip_label.add_theme_color_override("font_color", c["muted"])
	if k == "compass":
		_tip_label.text = "罗盘：" + Loc.t("the compass points " + GameState.compass_direction)
	elif k == "fleet beacon":
		_tip_label.text = Loc.t("fleet beacon") + "：" + Loc.t("emits a soft red glow")
	elif GameData.is_weapon(k):
		var dmg := GameState.get_weapon_damage(k)
		var dmg_str := Loc.t("stun") if dmg == 0 else str(dmg)
		_tip_label.text = "%s — %s: %s · %s: %s" % [Loc.t(k), Loc.t("damage"), dmg_str, Loc.t("weight"), str(GameData.get_item_weight(k))]
	else:
		var net := GameState.get_net_income_per_10s()
		var rate := float(net.get(k, 0.0))
		if absf(rate) > 0.01:
			var r_str := ("%+" % rate if false else ("+" if rate > 0 else "") + str(snappedf(rate, 0.1)))
			_tip_label.text = "%s — 净产出: %s / 10秒" % [Loc.t(k), r_str]
		else:
			_tip_label.text = "%s — 库存: %d" % [Loc.t(k), GameState.get_store(k)]
	_tip_label.visible = true
