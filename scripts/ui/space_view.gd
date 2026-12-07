# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name SpaceView
extends Control

## 60-second Space Ascent Ending Minigame:
## - Smooth atmospheric color transition (Troposphere -> Space)
## - Twin parallax starfields + spinning ASCII asteroids (# $ % & H)
## - Direct thumb-drag ship steering + keyboard arrows/WASD
## - Crash recovery OR Escape victory + Fleet Beacon epilogue + Score & Prestige

signal restart_requested

var _active: bool = false
var _altitude: float = 0.0
var _hull: int = 0
var _max_hull: int = 0
var _ship_pos: Vector2 = Vector2(270, 480)
var _asteroids: Array[Dictionary] = []
var _stars: Array[Dictionary] = []
var _spawn_timer: float = 0.5
var _dragging: bool = false
var _last_drag: Vector2 = Vector2.ZERO
var _ended: bool = false
var _end_overlay: VBoxContainer
var _win_tween: Tween

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	_end_overlay = VBoxContainer.new()
	_end_overlay.visible = false
	_end_overlay.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_end_overlay.custom_minimum_size = Vector2(420, 320)
	_end_overlay.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_overlay.add_theme_constant_override("separation", 16)
	add_child(_end_overlay)

func start_ascent() -> void:
	visible = true
	_active = true
	_ended = false
	if _win_tween and _win_tween.is_valid():
		_win_tween.kill()
	_end_overlay.visible = false
	ThemeMgr.clear_children(_end_overlay)
	_altitude = 0.0
	_max_hull = maxi(1, GameState.ship_hull)
	_hull = _max_hull
	_ship_pos = Vector2(size.x * 0.5, size.y * 0.65)
	if _ship_pos.x < 10.0:
		_ship_pos = Vector2(270.0, 560.0)
	_asteroids.clear()
	_spawn_timer = 0.6
	_init_stars()
	queue_redraw()

func _init_stars() -> void:
	_stars.clear()
	var w := maxf(size.x, 540.0)
	var h := maxf(size.y, 960.0)
	for i in range(140):
		_stars.append({
			"pos": Vector2(randf() * w, randf() * h),
			"speed": randf_range(35.0, 120.0),
			"alpha": randf_range(0.3, 0.9),
		})

func _gui_input(event: InputEvent) -> void:
	if not _active or _ended:
		return
	if event is InputEventScreenTouch:
		_dragging = event.pressed
		_last_drag = event.position
	elif event is InputEventScreenDrag:
		var delta_v: Vector2 = event.position - _last_drag
		_last_drag = event.position
		_move_ship(delta_v * 1.15)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_last_drag = event.position
	elif event is InputEventMouseMotion and _dragging:
		var delta_v: Vector2 = event.position - _last_drag
		_last_drag = event.position
		_move_ship(delta_v * 1.15)

func _move_ship(delta_v: Vector2) -> void:
	var w := maxf(size.x, 540.0)
	var h := maxf(size.y, 960.0)
	_ship_pos.x = clampf(_ship_pos.x + delta_v.x, 24.0, w - 24.0)
	_ship_pos.y = clampf(_ship_pos.y + delta_v.y, 60.0, h - 60.0)

func _process(delta: float) -> void:
	if not _active or _ended:
		return

	# Keyboard steering support
	var speed := (150.0 + float(GameState.ship_thrusters) * 35.0) * delta
	var kv := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A): kv.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D): kv.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W): kv.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S): kv.y += 1.0
	if kv != Vector2.ZERO:
		_move_ship(kv.normalized() * speed)

	_altitude += delta
	AudioMgr.set_bgm_volume_linear(maxf(0.05, 1.0 - _altitude / 62.0))

	var w := maxf(size.x, 540.0)
	var h := maxf(size.y, 960.0)

	# Scroll stars
	for s in _stars:
		var p: Vector2 = s["pos"]
		p.y += float(s["speed"]) * delta
		if p.y > h:
			p.y = -4.0
			p.x = randf() * w
		s["pos"] = p

	# Spawn asteroids (exact upstream space.js:169-186 interval & burst scaling)
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		var base_delay := maxf(0.35, 1.0 - _altitude * 0.01)
		_spawn_timer = base_delay
		var burst := 1
		if _altitude > 10.0: burst += 1
		if _altitude > 20.0: burst += 2
		if _altitude > 40.0: burst += 2
		var glyphs := ["#", "$", "%", "&", "H"]
		for _i in range(burst):
			var fall_time := randf_range(0.525, 1.50)
			_asteroids.append({
				"pos": Vector2(randf_range(24.0, w - 24.0), -24.0),
				"speed": (h + 60.0) / fall_time,
				"ch": glyphs[randi() % glyphs.size()],
				"rot": randf() * TAU,
			})

	# Update asteroids & collision
	var alive: Array[Dictionary] = []
	for a in _asteroids:
		var p: Vector2 = a["pos"]
		p.y += float(a["speed"]) * delta
		a["pos"] = p
		a["rot"] = float(a["rot"]) + delta * 5.0
		if p.distance_to(_ship_pos) < 22.0:
			_hull -= 1
			var hit_idx := randi_range(6, 7) if _altitude > 40.0 else (randi_range(4, 5) if _altitude > 20.0 else randi_range(1, 2))
			AudioMgr.play_sfx("asteroid-hit-%d" % hit_idx)
			if _hull <= 0:
				_active = false
				visible = false
				GameState.space_crash()
				return
			continue
		if p.y < h + 40.0:
			alive.append(a)
	_asteroids = alive

	if _altitude >= 60.0:
		_trigger_win()
		return

	queue_redraw()

func _layer_name() -> String:
	if _altitude < 10.0: return Loc.t("Troposphere")
	if _altitude < 20.0: return Loc.t("Stratosphere")
	if _altitude < 30.0: return Loc.t("Mesosphere")
	if _altitude < 45.0: return Loc.t("Thermosphere")
	if _altitude < 60.0: return Loc.t("Exosphere")
	return Loc.t("Space")

func _draw() -> void:
	var t := clampf(_altitude / 60.0, 0.0, 1.0)
	var start_bg := Color("#272823") if GameState.dark_mode else Color("#ffffff")
	var end_bg := Color("#eeeeee") if GameState.dark_mode else Color("#08090a")
	var bg := start_bg.lerp(end_bg, t)
	var fg := Color("#111111") if (bg.get_luminance() > 0.5) else Color("#ffffff")

	draw_rect(Rect2(Vector2.ZERO, size), bg, true)

	var mono := ThemeMgr.get_mono_font()
	var main_f := ThemeMgr.get_main_font()

	for s in _stars:
		var sc := Color(fg.r, fg.g, fg.b, float(s["alpha"]) * t)
		draw_string(mono, s["pos"], ".", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, sc)

	if not _ended:
		# Asteroids
		for a in _asteroids:
			draw_string(mono, a["pos"] - Vector2(10, -10), str(a["ch"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 30, fg)

		# Ship '@'
		draw_string(mono, _ship_pos - Vector2(10, -10), "@", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, fg)

		# HUD
		var hud_txt := "%s %d/%d   ·   %s (%d%%)" % [Loc.t("hull: "), _hull, _max_hull, _layer_name(), int(t * 100.0)]
		draw_string(main_f, Vector2(20, 48), hud_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, fg)
		var hint := "拖动屏幕任意位置躲避小行星"
		draw_string(main_f, Vector2(20, size.y - 34), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(fg.r, fg.g, fg.b, 0.72))

func _trigger_win() -> void:
	_ended = true
	_active = false
	queue_redraw()
	var res := GameState.space_win()
	var bg_is_light := GameState.dark_mode
	var txt_col := Color("#111111") if bg_is_light else Color("#ffffff")

	_end_overlay.visible = true
	_end_overlay.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

	if bool(res["has_beacon"]):
		# Upstream space.js:455-512 Fleet Beacon epilogue -> 'wait' button -> score screen
		var lines := [
			"the beacon pulses gently as the ship glides through space.<br>coordinates are locked. nothing to do but wait.",
			"the beacon glows a solid blue, and then goes dim. the ship slows.<br>gradually, the vast wanderer homefleet comes into view.<br>massive worldships drift unnaturally through clouds of debris, scarred and dead.",
			"the air is running out.",
			"the capsule is cold."
		]
		if _win_tween and _win_tween.is_valid():
			_win_tween.kill()
		_win_tween = create_tween()
		for i in range(lines.size()):
			var l := Label.new()
			l.text = Loc.t(lines[i]).replace("<br>", "\n")
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 17)
			l.add_theme_color_override("font_color", txt_col)
			l.modulate.a = 0.0
			_end_overlay.add_child(l)
			_win_tween.tween_interval(1.2 if i > 0 else 0.5)
			_win_tween.tween_property(l, "modulate:a", 1.0, 0.5)

		var wait_btn := Button.new()
		wait_btn.text = Loc.t("wait")
		wait_btn.custom_minimum_size = Vector2(160, 50)
		wait_btn.modulate.a = 0.0
		wait_btn.pressed.connect(func() -> void:
			wait_btn.disabled = true
			if _win_tween and _win_tween.is_valid():
				_win_tween.kill()
			_show_score_screen(res, txt_col)
		)
		_end_overlay.add_child(wait_btn)
		_win_tween.tween_interval(0.8)
		_win_tween.tween_property(wait_btn, "modulate:a", 1.0, 0.5)
	else:
		_show_score_screen(res, txt_col)

func _show_score_screen(res: Dictionary, txt_col: Color) -> void:
	ThemeMgr.clear_children(_end_overlay)
	var score_lbl := Label.new()
	score_lbl.text = Loc.t("score for this game: {0}", [res["score"]]) + "\n" + Loc.t("total score: {0}", [res["total_score"]])
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.add_theme_font_size_override("font_size", 24)
	score_lbl.add_theme_color_override("font_color", txt_col)
	_end_overlay.add_child(score_lbl)

	var rbtn := Button.new()
	rbtn.text = Loc.t("restart.")
	rbtn.custom_minimum_size = Vector2(180, 54)
	rbtn.pressed.connect(func() -> void:
		visible = false
		restart_requested.emit()
	)
	_end_overlay.add_child(rbtn)
