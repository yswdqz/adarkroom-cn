# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name OutsideView
extends VBoxContainer

## Silent Forest / Village panel:
## Top: Gather Wood + Check Traps buttons
## Middle: Worker assignment with touch-friendly -- / - / + / ++ buttons
## Bottom: Compact 2-column Village buildings & Population

var _gather_btn: CooldownButton
var _traps_btn: CooldownButton
var _workers_panel: PanelContainer
var _workers_list: VBoxContainer
var _worker_tip: Label
var _village_panel: PanelContainer
var _village_hdr: Label
var _pop_lbl: Label
var _village_grid: GridContainer
var _selected_role: String = ""
var _worker_rows: Dictionary = {} # role -> {cnt, b_dn10, b_dn1, b_up1, b_up10}
var _last_worker_sig: String = ""
var _village_vals: Dictionary = {} # key -> Label
var _last_village_sig: String = ""

func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 12)

	# Top action buttons
	var top_row := HBoxContainer.new()
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override("separation", 10)
	add_child(top_row)

	_gather_btn = CooldownButton.new(Loc.t("gather wood"), "gather")
	_gather_btn.custom_minimum_size = Vector2(120, 58)
	_gather_btn.pressed.connect(func() -> void: GameState.gather_wood())
	top_row.add_child(_gather_btn)

	_traps_btn = CooldownButton.new(Loc.t("check traps"), "traps")
	_traps_btn.custom_minimum_size = Vector2(120, 58)
	_traps_btn.pressed.connect(func() -> void: GameState.check_traps())
	top_row.add_child(_traps_btn)

	# Worker tip
	_worker_tip = Label.new()
	_worker_tip.visible = false
	_worker_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_worker_tip.add_theme_font_size_override("font_size", 14)
	add_child(_worker_tip)

	# Workers panel
	_workers_panel = PanelContainer.new()
	_workers_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var w_col := VBoxContainer.new()
	w_col.add_theme_constant_override("separation", 6)
	var w_hdr := Label.new()
	w_hdr.text = "村民分工"
	w_hdr.add_theme_font_size_override("font_size", 16)
	w_col.add_child(w_hdr)
	w_col.add_child(HSeparator.new())
	_workers_list = VBoxContainer.new()
	_workers_list.add_theme_constant_override("separation", 6)
	w_col.add_child(_workers_list)
	_workers_panel.add_child(w_col)
	add_child(_workers_panel)

	# Village buildings panel
	_village_panel = PanelContainer.new()
	_village_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v_col := VBoxContainer.new()
	v_col.add_theme_constant_override("separation", 6)
	var v_top := HBoxContainer.new()
	_village_hdr = Label.new()
	_village_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_village_hdr.add_theme_font_size_override("font_size", 16)
	v_top.add_child(_village_hdr)
	_pop_lbl = Label.new()
	_pop_lbl.add_theme_font_size_override("font_size", 15)
	v_top.add_child(_pop_lbl)
	v_col.add_child(v_top)
	v_col.add_child(HSeparator.new())
	_village_grid = GridContainer.new()
	_village_grid.columns = 2
	_village_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_village_grid.add_theme_constant_override("h_separation", 18)
	_village_grid.add_theme_constant_override("v_separation", 4)
	v_col.add_child(_village_grid)
	_village_panel.add_child(v_col)
	add_child(_village_panel)

	refresh()

func apply_theme(dark: bool) -> void:
	if _gather_btn: _gather_btn.apply_theme(dark)
	if _traps_btn: _traps_btn.apply_theme(dark)
	_last_worker_sig = ""
	_last_village_sig = ""
	refresh()

func refresh() -> void:
	var gather_amt := 50 if GameState.get_building("cart") > 0 else 10
	_gather_btn.set_info(Loc.t("gather wood"), "+%d %s" % [gather_amt, Loc.t("wood")], false)

	var num_traps := GameState.get_building("trap")
	_traps_btn.visible = num_traps > 0
	if num_traps > 0:
		var bait := mini(GameState.get_store("bait"), num_traps)
		var sub := "陷阱 %d" % num_traps + (" · 诱饵 %d" % bait if bait > 0 else "")
		_traps_btn.set_info(Loc.t("check traps"), sub, false)

	# Workers (update in-place when active role list unchanged so 16x ticks never swallow touches!)
	var show_workers := GameState.population > 0
	_workers_panel.visible = show_workers
	if show_workers:
		var free_g := GameState.get_worker("gatherer")
		var active_roles: Array[String] = []
		for role in GameData.WORKER_ORDER:
			var info: Dictionary = GameData.WORKER_INCOME[role]
			if info.has("req_building") and GameState.get_building(str(info["req_building"])) <= 0:
				continue
			active_roles.append(role)
		var w_sig := "|".join(active_roles)
		if w_sig != _last_worker_sig:
			_last_worker_sig = w_sig
			ThemeMgr.clear_children(_workers_list)
			_worker_rows.clear()
			for role in active_roles:
				_workers_list.add_child(_make_worker_row(role, GameState.get_worker(role), free_g))
		else:
			for role in active_roles:
				var rec: Dictionary = _worker_rows[role]
				var cnt := GameState.get_worker(role)
				(rec["cnt"] as Label).text = str(cnt)
				if role != "gatherer":
					(rec["dn10"] as Button).disabled = cnt <= 0
					(rec["dn1"] as Button).disabled = cnt <= 0
					(rec["up1"] as Button).disabled = free_g <= 0
					(rec["up10"] as Button).disabled = free_g <= 0
	elif not _last_worker_sig.is_empty():
		_last_worker_sig = ""
		ThemeMgr.clear_children(_workers_list)
		_worker_rows.clear()

	# Village buildings (upstream outside.js:436-443 separates unbaited 'trap' and 'baited trap')
	var v_items: Array[Array] = [] # [key, display_name, count]
	var b_keys: Array[String] = []
	for k: String in GameState.buildings.keys():
		if GameState.get_building(k) > 0:
			b_keys.append(k)
	b_keys.sort()
	for k in b_keys:
		if k == "trap":
			var tr_total := GameState.get_building("trap")
			var baited := mini(GameState.get_store("bait"), tr_total)
			var unbaited := maxi(0, tr_total - baited)
			if unbaited > 0:
				v_items.append(["trap", Loc.t("trap"), unbaited])
			if baited > 0:
				v_items.append(["baited trap", Loc.t("baited trap"), baited])
		else:
			v_items.append([k, Loc.t(k), GameState.get_building(k)])

	_village_panel.visible = not v_items.is_empty()
	_village_hdr.text = Loc.t("village") if GameState.get_building("hut") > 0 else Loc.t("forest")
	_pop_lbl.visible = GameState.get_building("hut") > 0
	_pop_lbl.text = "%s%d/%d" % [Loc.t("pop "), GameState.population, GameState.get_max_population()]

	var v_keys: Array[String] = []
	for item in v_items:
		v_keys.append(str(item[0]))
	var v_sig := "|".join(v_keys)
	if v_sig != _last_village_sig:
		_last_village_sig = v_sig
		ThemeMgr.clear_children(_village_grid)
		_village_vals.clear()
		var c := ThemeMgr.colors(GameState.dark_mode)
		for item in v_items:
			var hb := HBoxContainer.new()
			hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var kl := Label.new()
			kl.text = str(item[1])
			kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			kl.add_theme_font_size_override("font_size", 16)
			hb.add_child(kl)
			var vl := Label.new()
			vl.text = str(item[2])
			vl.add_theme_font_size_override("font_size", 15)
			vl.add_theme_color_override("font_color", c["muted"])
			hb.add_child(vl)
			_village_grid.add_child(hb)
			_village_vals[str(item[0])] = vl
	else:
		for item in v_items:
			var vl: Label = _village_vals.get(str(item[0]))
			if vl:
				vl.text = str(item[2])

	_update_worker_tip()

func _make_worker_row(role: String, count: int, free_gatherers: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)

	var name_btn := Button.new()
	name_btn.flat = true
	name_btn.text = Loc.t(role)
	name_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.custom_minimum_size = Vector2(0, 40)
	name_btn.pressed.connect(func() -> void:
		_selected_role = "" if _selected_role == role else role
		_update_worker_tip()
	)
	row.add_child(name_btn)

	var cnt_lbl := Label.new()
	cnt_lbl.text = str(count)
	cnt_lbl.custom_minimum_size = Vector2(36, 0)
	cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cnt_lbl.add_theme_font_size_override("font_size", 18)
	row.add_child(cnt_lbl)

	var rec: Dictionary = {"cnt": cnt_lbl}
	if role != "gatherer":
		var b_dn10 := _mk_step_btn("--", count <= 0, func() -> void: GameState.adjust_worker(role, -10))
		var b_dn1 := _mk_step_btn("-", count <= 0, func() -> void: GameState.adjust_worker(role, -1))
		var b_up1 := _mk_step_btn("+", free_gatherers <= 0, func() -> void: GameState.adjust_worker(role, 1))
		var b_up10 := _mk_step_btn("++", free_gatherers <= 0, func() -> void: GameState.adjust_worker(role, 10))
		row.add_child(b_dn10)
		row.add_child(b_dn1)
		row.add_child(b_up1)
		row.add_child(b_up10)
		rec["dn10"] = b_dn10
		rec["dn1"] = b_dn1
		rec["up1"] = b_up1
		rec["up10"] = b_up10
	_worker_rows[role] = rec
	return row

func _mk_step_btn(lbl: String, is_dis: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = lbl
	b.disabled = is_dis
	b.custom_minimum_size = Vector2(40, 38)
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(cb)
	return b

func _update_worker_tip() -> void:
	if _selected_role.is_empty():
		_worker_tip.visible = false
		return
	var info: Dictionary = GameData.WORKER_INCOME.get(_selected_role, {})
	if info.is_empty():
		_worker_tip.visible = false
		return
	var parts: Array[String] = []
	var st: Dictionary = info["stores"]
	for k: String in st.keys():
		var v := float(st[k])
		parts.append("%s %s%s" % [Loc.t(k), "+" if v > 0 else "", str(v)])
	var c := ThemeMgr.colors(GameState.dark_mode)
	_worker_tip.add_theme_color_override("font_color", c["muted"])
	_worker_tip.text = "%s（每10秒/人）：%s" % [Loc.t(_selected_role), "，".join(parts)]
	_worker_tip.visible = true
