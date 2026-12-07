# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends Control

## Root UI Shell for A Dark Room (小黑屋 Godot 4.7 Edition)
## Coordinates safe area insets, top story feed, location tabs, location views,
## WorldView, SpaceView, EventModal, Multi-Gear Time Accelerator, Dark Mode,
## and Android Back-key double-tap exit protection.

var _bg_rect: ColorRect
var _safe_margin: MarginContainer
var _main_vbox: VBoxContainer

# Top narrative log
var _notif_panel: PanelContainer
var _notif_scroll: TouchScrollContainer
var _notif_box: VBoxContainer
var _notif_expanded: bool = false

# Header tabs
var _tab_scroll: TouchScrollContainer
var _tab_row: HBoxContainer
var _tab_buttons: Dictionary = {}

# Content stack
var _content_scroll: TouchScrollContainer
var _content_vbox: VBoxContainer
var _room_view: RoomView
var _outside_view: OutsideView
var _path_view: PathView
var _fabricator_view: FabricatorView
var _ship_view: ShipView
var _stores_panel: StoresPanel

# Full-stage World & Space views
var _world_view: WorldView
var _space_view: SpaceView

# Bottom toolbar & floating Speed Accelerator panel
var _bottom_bar: PanelContainer
var _speed_menu_btn: Button
var _dark_menu_btn: Button
var _sound_menu_btn: Button
var _speed_popup: PanelContainer
var _speed_gear_btns: Dictionary = {}
var _combat_safe_cb: CheckBox

# Event modal & Toast
var _event_modal: EventModal
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_tween: Tween
var _last_back_ms: int = 0
var _refresh_queued: bool = false
var _last_tab_sig: String = ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().set_auto_accept_quit(false)

	_build_ui()
	_connect_signals()
	_apply_safe_area()
	_apply_dark_mode(GameState.dark_mode)
	_rebuild_notifications()
	_refresh_all()

	# First-launch Privacy Policy (for TapTap compliance) & Audio prompt
	call_deferred("_check_startup_modals")

func _build_ui() -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg_rect)

	_safe_margin = MarginContainer.new()
	_safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_safe_margin)

	_main_vbox = VBoxContainer.new()
	_main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_vbox.add_theme_constant_override("separation", 0)
	_safe_margin.add_child(_main_vbox)

	# 1. Top Story Notification Feed (tap to expand/collapse, swipe to scroll)
	_notif_panel = PanelContainer.new()
	_notif_panel.custom_minimum_size = Vector2(0, 126)
	_notif_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notif_scroll = TouchScrollContainer.new()
	_notif_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notif_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_notif_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_notif_scroll.tapped.connect(_toggle_notifications_expanded)
	_notif_box = VBoxContainer.new()
	_notif_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notif_box.add_theme_constant_override("separation", 5)
	_notif_box.mouse_filter = Control.MOUSE_FILTER_PASS
	_notif_scroll.add_child(_notif_box)
	_notif_panel.add_child(_notif_scroll)
	_main_vbox.add_child(_notif_panel)

	# 2. Location Header Tabs
	_tab_scroll = TouchScrollContainer.new()
	_tab_scroll.custom_minimum_size = Vector2(0, 50)
	_tab_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var tab_margin := MarginContainer.new()
	tab_margin.add_theme_constant_override("margin_left", 10)
	tab_margin.add_theme_constant_override("margin_right", 10)
	tab_margin.add_theme_constant_override("margin_top", 4)
	tab_margin.add_theme_constant_override("margin_bottom", 4)
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 6)
	tab_margin.add_child(_tab_row)
	_tab_scroll.add_child(tab_margin)
	_main_vbox.add_child(_tab_scroll)

	var tab_sep := HSeparator.new()
	_main_vbox.add_child(tab_sep)

	# 3. Main Scrollable Stage (Room / Outside / Path / Fabricator / Ship + Stores)
	_content_scroll = TouchScrollContainer.new()
	_content_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var cm := MarginContainer.new()
	cm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cm.add_theme_constant_override("margin_left", 14)
	cm.add_theme_constant_override("margin_right", 14)
	cm.add_theme_constant_override("margin_top", 12)
	cm.add_theme_constant_override("margin_bottom", 20)
	_content_vbox = VBoxContainer.new()
	_content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_vbox.add_theme_constant_override("separation", 16)
	cm.add_child(_content_vbox)
	_content_scroll.add_child(cm)
	_main_vbox.add_child(_content_scroll)

	_room_view = RoomView.new()
	_outside_view = OutsideView.new()
	_path_view = PathView.new()
	_fabricator_view = FabricatorView.new()
	_ship_view = ShipView.new()
	_stores_panel = StoresPanel.new()

	_content_vbox.add_child(_room_view)
	_content_vbox.add_child(_outside_view)
	_content_vbox.add_child(_path_view)
	_content_vbox.add_child(_fabricator_view)
	_content_vbox.add_child(_ship_view)
	_content_vbox.add_child(_stores_panel)

	# 4. World Exploration View (replaces _content_scroll while on expedition)
	var world_margin := MarginContainer.new()
	world_margin.name = "WorldContainer"
	world_margin.visible = false
	world_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_margin.add_theme_constant_override("margin_left", 12)
	world_margin.add_theme_constant_override("margin_right", 12)
	world_margin.add_theme_constant_override("margin_top", 8)
	world_margin.add_theme_constant_override("margin_bottom", 8)
	_world_view = WorldView.new()
	world_margin.add_child(_world_view)
	_main_vbox.add_child(world_margin)

	# 5. Fixed Bottom Toolbar
	_bottom_bar = PanelContainer.new()
	_bottom_bar.custom_minimum_size = Vector2(0, 54)
	_bottom_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar_row := HBoxContainer.new()
	bar_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_row.add_theme_constant_override("separation", 2)
	_bottom_bar.add_child(bar_row)

	bar_row.add_child(_mk_bar_btn("关于", func() -> void: _event_modal.show_about_modal()))
	bar_row.add_child(_mk_bar_btn(Loc.t("restart."), _confirm_restart))
	bar_row.add_child(_mk_bar_btn(Loc.t("save."), func() -> void: _event_modal.show_save_modal()))
	_speed_menu_btn = _mk_bar_btn(Loc.t("hyper."), _toggle_speed_popup)
	bar_row.add_child(_speed_menu_btn)
	_dark_menu_btn = _mk_bar_btn(Loc.t("lights off."), func() -> void: GameState.set_dark_mode(not GameState.dark_mode))
	bar_row.add_child(_dark_menu_btn)
	_sound_menu_btn = _mk_bar_btn(Loc.t("sound on."), func() -> void: GameState.set_sound_on(not GameState.sound_on))
	bar_row.add_child(_sound_menu_btn)
	_main_vbox.add_child(_bottom_bar)

	# 6. Floating Multi-Gear Speed Accelerator Panel
	_build_speed_popup()

	# 7. Fullscreen Space Ascent Overlay
	_space_view = SpaceView.new()
	_space_view.restart_requested.connect(func() -> void: GameState.restart_game())
	add_child(_space_view)

	# 8. Modal Dialog Layer (Events, Combat, Save/Import, Privacy, About)
	_event_modal = EventModal.new()
	add_child(_event_modal)

	# Block underlying scroll containers whenever overlays/modals cover them
	var overlays: Array[Control] = [_event_modal, _speed_popup, _space_view]
	_notif_scroll.blocked_by = overlays
	_tab_scroll.blocked_by = overlays
	_content_scroll.blocked_by = overlays

	# 9. Floating Toast Banner
	_build_toast()

func _mk_bar_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.text = txt
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	return b

func _build_speed_popup() -> void:
	_speed_popup = PanelContainer.new()
	_speed_popup.visible = false
	_speed_popup.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_speed_popup.offset_left = 14
	_speed_popup.offset_right = -14
	_speed_popup.offset_bottom = -64
	_speed_popup.offset_top = -182

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)

	var hdr := HBoxContainer.new()
	var title := Label.new()
	title.text = "时间加速器"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 17)
	hdr.add_child(title)

	_combat_safe_cb = CheckBox.new()
	_combat_safe_cb.text = "战斗自动原速"
	_combat_safe_cb.button_pressed = GameState.combat_normal_speed
	_combat_safe_cb.add_theme_font_size_override("font_size", 14)
	_combat_safe_cb.toggled.connect(func(v: bool) -> void: GameState.set_combat_normal_speed(v))
	hdr.add_child(_combat_safe_cb)
	col.add_child(hdr)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for mult in GameState.SPEED_STEPS:
		var gb := Button.new()
		gb.text = "1x 原速" if mult == 1 else ("%dx" % mult)
		gb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gb.custom_minimum_size = Vector2(0, 46)
		gb.add_theme_font_size_override("font_size", 15)
		gb.pressed.connect(func() -> void:
			GameState.set_time_scale(float(mult))
			_show_toast("游戏速度已切换为 %dx" % mult)
		)
		row.add_child(gb)
		_speed_gear_btns[mult] = gb
	col.add_child(row)

	_speed_popup.add_child(col)
	add_child(_speed_popup)

func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast_panel.offset_left = -160
	_toast_panel.offset_right = 160
	_toast_panel.offset_bottom = -78
	_toast_panel.offset_top = -124
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 15)
	_toast_panel.add_child(_toast_lbl)
	add_child(_toast_panel)

func _connect_signals() -> void:
	GameState.state_changed.connect(_request_refresh)
	GameState.notification_added.connect(_on_notification_added)
	GameState.event_requested.connect(_on_event_requested)
	GameState.dark_mode_changed.connect(_apply_dark_mode)
	GameState.time_scale_changed.connect(func(_s: float) -> void: _update_speed_ui())
	GameState.entered_world.connect(_refresh_all)
	GameState.exited_world.connect(func(_died: bool) -> void: _refresh_all())
	GameState.entered_space.connect(func() -> void:
		_speed_popup.visible = false
		_space_view.start_ascent()
	)
	GameState.exited_space.connect(func(won: bool) -> void:
		if not won:
			_refresh_all()
	)
	GameState.game_restarted.connect(func() -> void:
		_last_tab_sig = ""
		_rebuild_notifications()
		_refresh_all()
	)
	_ship_view.liftoff_confirm_requested.connect(_confirm_liftoff)
	get_viewport().size_changed.connect(_apply_safe_area)

func _request_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	call_deferred("_flush_refresh")

func _flush_refresh() -> void:
	_refresh_queued = false
	_refresh_all()

func _apply_safe_area() -> void:
	if not OS.has_feature("android") and not OS.has_feature("ios"):
		return
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var win_sz: Vector2i = DisplayServer.window_get_size()
	if win_sz.x <= 0 or win_sz.y <= 0:
		return
	var vp_sz := get_viewport_rect().size
	var scale_y := vp_sz.y / float(win_sz.y)
	var top_pad := int(round(safe.position.y * scale_y))
	var bot_pad := int(round(maxf(0.0, float(win_sz.y - (safe.position.y + safe.size.y))) * scale_y))
	_safe_margin.add_theme_constant_override("margin_top", top_pad)
	_safe_margin.add_theme_constant_override("margin_bottom", bot_pad)
	_speed_popup.offset_bottom = -(64 + bot_pad)
	_speed_popup.offset_top = -(182 + bot_pad)

func _check_startup_modals() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not GameState.privacy_accepted:
		_event_modal.show_privacy_modal(func() -> void: _maybe_show_audio_prompt())
	else:
		_maybe_show_audio_prompt()

func _maybe_show_audio_prompt() -> void:
	if GameState.audio_alert_shown:
		return
	GameState.audio_alert_shown = true
	GameState.save_game()
	_event_modal.show_confirm(
		Loc.t("Sound Available!"),
		[Loc.sentence("ears flooded with new sensations."), Loc.t("perhaps silence is safer?")],
		Loc.t("enable audio"),
		Loc.t("disable audio"),
		func() -> void: GameState.set_sound_on(true),
		func() -> void: GameState.set_sound_on(false)
	)

func _on_event_requested(ev: Dictionary) -> void:
	if _event_modal.is_open():
		return
	_speed_popup.visible = false
	_event_modal.start_event(ev)

func _confirm_restart() -> void:
	_speed_popup.visible = false
	_event_modal.show_confirm(
		Loc.t("Restart?"),
		[Loc.t("restart the game?")],
		Loc.t("yes"),
		Loc.t("no"),
		func() -> void: GameState.restart_game()
	)

func _confirm_liftoff() -> void:
	_event_modal.show_confirm(
		Loc.t("Ready to Leave?"),
		[Loc.sentence("time to get out of this place. won't be coming back.")],
		Loc.t("lift off"),
		Loc.t("linger"),
		func() -> void:
			GameState.seen_liftoff_warning = true
			GameState.lift_off()
	)

func _toggle_notifications_expanded() -> void:
	_notif_expanded = not _notif_expanded
	_notif_panel.custom_minimum_size = Vector2(0, 340 if _notif_expanded else 126)

func _toggle_speed_popup() -> void:
	_speed_popup.visible = not _speed_popup.visible
	_update_speed_ui()

func _on_notification_added(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.modulate.a = 0.35
	_notif_box.add_child(lbl)
	_notif_box.move_child(lbl, 0)
	var tw := lbl.create_tween()
	tw.tween_property(lbl, "modulate:a", 1.0, 0.2)
	while _notif_box.get_child_count() > 45:
		var old_node := _notif_box.get_child(_notif_box.get_child_count() - 1)
		_notif_box.remove_child(old_node)
		old_node.queue_free()
	_style_notification_fade()
	_notif_scroll.reset_scroll()

func _rebuild_notifications() -> void:
	ThemeMgr.clear_children(_notif_box)
	for msg in GameState.notifications:
		var lbl := Label.new()
		lbl.text = msg
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 16)
		_notif_box.add_child(lbl)
	_style_notification_fade()

func _style_notification_fade() -> void:
	var c := ThemeMgr.colors(GameState.dark_mode)
	var fg: Color = c["fg"]
	for i in range(_notif_box.get_child_count()):
		var lbl := _notif_box.get_child(i) as Label
		if lbl:
			var alpha := 1.0 if i == 0 else (0.78 if i == 1 else (0.56 if i == 2 else 0.40))
			lbl.add_theme_color_override("font_color", Color(fg.r, fg.g, fg.b, alpha))

func _apply_dark_mode(dark: bool) -> void:
	theme = ThemeMgr.build_theme(dark)
	var c := ThemeMgr.colors(dark)
	_bg_rect.color = c["bg"]
	_notif_panel.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["bg"], c["border_subtle"], 1, 0, 14, 10))
	_bottom_bar.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["bar_bg"], c["border_subtle"], 1, 0, 6, 4))
	_speed_popup.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["panel_bg"], c["border"], 2, 3, 14, 12))
	_toast_panel.add_theme_stylebox_override("panel", ThemeMgr.make_box(c["active_bg"], c["border"], 1, 4, 14, 8))
	_toast_lbl.add_theme_color_override("font_color", c["active_fg"])

	_room_view.apply_theme(dark)
	_outside_view.apply_theme(dark)
	_path_view.apply_theme(dark)
	_fabricator_view.apply_theme(dark)
	_ship_view.apply_theme(dark)
	_stores_panel.apply_theme(dark)
	_event_modal.apply_theme(dark)
	_last_tab_sig = ""
	_style_notification_fade()
	_refresh_all()

func _refresh_all() -> void:
	var in_world := GameState.expedition_active
	var world_cont := _main_vbox.get_node("WorldContainer")
	_tab_scroll.visible = not in_world
	_content_scroll.visible = not in_world
	world_cont.visible = in_world

	_rebuild_tabs()

	if in_world:
		_world_view.refresh()
	else:
		var loc := GameState.active_location
		_room_view.visible = (loc == "room")
		_outside_view.visible = (loc == "outside")
		_path_view.visible = (loc == "path")
		_fabricator_view.visible = (loc == "fabricator")
		_ship_view.visible = (loc == "ship")

		if _room_view.visible: _room_view.refresh()
		if _outside_view.visible: _outside_view.refresh()
		if _path_view.visible: _path_view.refresh()
		if _fabricator_view.visible: _fabricator_view.refresh()
		if _ship_view.visible: _ship_view.refresh()
		_stores_panel.refresh(loc in ["room", "path", "fabricator"])

	_dark_menu_btn.text = Loc.t("lights on.") if GameState.dark_mode else Loc.t("lights off.")
	_sound_menu_btn.text = Loc.t("sound off.") if GameState.sound_on else Loc.t("sound on.")
	_update_speed_ui()

func _rebuild_tabs() -> void:
	# Upstream room.js:641: fire_level < 2 is "A Dark Room", >= 2 is "A Firelit Room"
	var room_title := Loc.t("A Dark Room") if GameState.fire_level < 2 else Loc.t("A Firelit Room")
	var defs: Array[Array] = [
		["room", room_title, true],
		["outside", GameState.get_outside_title(), bool(GameState.features.get("outside", false))],
		["path", Loc.t("A Dusty Path"), bool(GameState.features.get("path", false))],
		["fabricator", Loc.t("A Whirring Fabricator"), bool(GameState.features.get("fabricator", false))],
		["ship", Loc.t("An Old Starship"), bool(GameState.features.get("ship", false))],
	]

	var sig_parts: Array[String] = [str(GameState.dark_mode), GameState.active_location]
	for entry in defs:
		if bool(entry[2]):
			sig_parts.append(str(entry[0]) + ":" + str(entry[1]))
	var tab_sig := "|".join(sig_parts)
	if tab_sig == _last_tab_sig:
		return
	_last_tab_sig = tab_sig

	ThemeMgr.clear_children(_tab_row)
	_tab_buttons.clear()

	var c := ThemeMgr.colors(GameState.dark_mode)
	for entry in defs:
		if not bool(entry[2]):
			continue
		var loc_id: String = str(entry[0])
		var title: String = str(entry[1])
		var is_sel := GameState.active_location == loc_id
		var b := Button.new()
		b.text = title
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override("font_size", 18)
		if is_sel:
			b.add_theme_stylebox_override("normal", ThemeMgr.make_box(c["active_bg"], c["border"], 1, 3, 12, 6))
			b.add_theme_color_override("font_color", c["active_fg"])
			b.add_theme_color_override("font_hover_color", c["active_fg"])
		else:
			b.add_theme_stylebox_override("normal", ThemeMgr.make_box(c["panel_bg"], c["border_subtle"], 1, 3, 12, 6))
			b.add_theme_color_override("font_color", c["fg"])
		b.pressed.connect(func() -> void:
			_content_scroll.reset_scroll()
			GameState.set_active_location(loc_id)
		)
		_tab_row.add_child(b)
		_tab_buttons[loc_id] = b

func _update_speed_ui() -> void:
	var s := int(round(GameState.time_scale))
	_speed_menu_btn.text = Loc.t("hyper.") if s <= 1 else ("%dx" % s)
	var c := ThemeMgr.colors(GameState.dark_mode)
	for mult: int in _speed_gear_btns.keys():
		var b: Button = _speed_gear_btns[mult]
		var is_active := (mult == s)
		if is_active:
			b.add_theme_stylebox_override("normal", ThemeMgr.make_box(c["active_bg"], c["border"], 1, 2, 4, 6))
			b.add_theme_color_override("font_color", c["active_fg"])
			b.add_theme_color_override("font_hover_color", c["active_fg"])
		else:
			b.add_theme_stylebox_override("normal", ThemeMgr.make_box(c["panel_bg"], c["border"], 1, 2, 4, 6))
			b.add_theme_color_override("font_color", c["fg"])
			b.add_theme_color_override("font_hover_color", c["fg"])
	if _combat_safe_cb:
		_combat_safe_cb.set_pressed_no_signal(GameState.combat_normal_speed)

func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_panel.visible = true
	_toast_panel.modulate.a = 1.0
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast_panel, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(func() -> void: _toast_panel.visible = false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if what == NOTIFICATION_WM_CLOSE_REQUEST:
			GameState.save_game()
			get_tree().quit()
			return
		# Android Back button handling
		if _speed_popup.visible:
			_speed_popup.visible = false
			return
		if _notif_expanded:
			_toggle_notifications_expanded()
			return
		if _event_modal.try_back_close():
			return
		if _event_modal.is_open() or _space_view.visible:
			return
		var now := Time.get_ticks_msec()
		if now - _last_back_ms < 2000:
			GameState.save_game()
			get_tree().quit()
		else:
			_last_back_ms = now
			_show_toast("再按一次返回键退出小黑屋")
