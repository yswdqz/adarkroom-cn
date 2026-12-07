# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name TouchScrollContainer
extends ScrollContainer

## Mobile-first ScrollContainer that allows smooth drag & momentum scrolling
## even when the gesture starts directly on top of Buttons, CooldownButtons,
## or PanelContainers — while cleanly cancelling button clicks once drag
## passes the deadzone so scrolling never causes accidental presses.

signal tapped

const DRAG_DEADZONE := 12.0
const FRICTION := 7.5
const MIN_VELOCITY := 18.0

var blocked_by: Array[Control] = []

var _tracking: bool = false
var _dragging: bool = false
var _cancelling: bool = false
var _start_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _last_move_ms: int = 0
var _velocity: Vector2 = Vector2.ZERO
var _scroll_f: Vector2 = Vector2.ZERO

func _ready() -> void:
	scroll_deadzone = int(DRAG_DEADZONE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree():
			_reset_drag()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_reset_drag()

func _reset_drag() -> void:
	_tracking = false
	_dragging = false
	_velocity = Vector2.ZERO

func _get_max_v() -> float:
	if vertical_scroll_mode == SCROLL_MODE_DISABLED:
		return 0.0
	var bar := get_v_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page) if bar else 0.0

func _get_max_h() -> float:
	if horizontal_scroll_mode == SCROLL_MODE_DISABLED:
		return 0.0
	var bar := get_h_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page) if bar else 0.0

func _is_point_inside(event: InputEvent) -> bool:
	var local_ev: InputEvent = make_input_local(event)
	if local_ev is InputEventMouse:
		return Rect2(Vector2.ZERO, size).has_point(local_ev.position)
	return false

func reset_scroll() -> void:
	_reset_drag()
	_scroll_f = Vector2.ZERO
	scroll_horizontal = 0
	scroll_vertical = 0

func _is_blocked(event: InputEvent) -> bool:
	for blocker in blocked_by:
		if is_instance_valid(blocker) and blocker.is_visible_in_tree():
			var lev: InputEvent = blocker.make_input_local(event)
			if lev is InputEventMouse and Rect2(Vector2.ZERO, blocker.size).has_point(lev.position):
				return true
	return false

func _is_over_text_input(node: Node, event: InputEvent) -> bool:
	for ch in node.get_children():
		if ch is Control and ch.is_visible_in_tree():
			var ctrl: Control = ch
			if ctrl is TextEdit or ctrl is LineEdit:
				var lev: InputEvent = ctrl.make_input_local(event)
				if lev is InputEventMouse and Rect2(Vector2.ZERO, ctrl.size).has_point(lev.position):
					return true
			if _is_over_text_input(ctrl, event):
				return true
	return false

func _input(event: InputEvent) -> void:
	if _cancelling:
		return
	if not is_visible_in_tree():
		if _tracking or _dragging:
			_reset_drag()
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = event.position
		if event.pressed:
			if _is_point_inside(event) and not _is_blocked(event) and not _is_over_text_input(self, event):
				_tracking = true
				_dragging = false
				_start_pos = pos
				_last_pos = pos
				_last_move_ms = Time.get_ticks_msec()
				_velocity = Vector2.ZERO
				_scroll_f = Vector2(float(scroll_horizontal), float(scroll_vertical))
		else:
			if _tracking:
				var was_dragging := _dragging
				var was_inside := _is_point_inside(event) and not _is_blocked(event)
				_tracking = false
				_dragging = false
				if was_dragging:
					if Time.get_ticks_msec() - _last_move_ms > 120:
						_velocity = Vector2.ZERO
					get_viewport().set_input_as_handled()
					return
				elif was_inside:
					tapped.emit()
	elif event is InputEventMouseMotion and _tracking:
		var pos: Vector2 = event.position
		if _is_blocked(event):
			_reset_drag()
			return
		if not _dragging:
			var d := pos - _start_pos
			var can_v := _get_max_v() > 1.0
			var can_h := _get_max_h() > 1.0
			var trig_v := can_v and absf(d.y) >= DRAG_DEADZONE and (not can_h or absf(d.y) >= absf(d.x) * 0.75)
			var trig_h := can_h and absf(d.x) >= DRAG_DEADZONE and (not can_v or absf(d.x) >= absf(d.y) * 0.75)
			if trig_v or trig_h:
				_dragging = true
				_last_pos = pos
				_last_move_ms = Time.get_ticks_msec()
				_scroll_f = Vector2(float(scroll_horizontal), float(scroll_vertical))
				_cancel_child_press()
				get_viewport().set_input_as_handled()
				return
		else:
			var delta_move := _last_pos - pos
			var now_ms := Time.get_ticks_msec()
			var dt_sec := maxf(0.004, float(now_ms - _last_move_ms) / 1000.0)
			_last_pos = pos
			_last_move_ms = now_ms
			_apply_scroll_delta(delta_move)
			var inst_vel := delta_move / dt_sec
			_velocity = _velocity.lerp(inst_vel, 0.45)
			get_viewport().set_input_as_handled()
	elif _tracking and event is InputEventScreenDrag:
		# Swallow native ScreenDrag while TouchScrollContainer owns the gesture
		# so Android touch-emulated mouse + native ScreenDrag never double-scroll.
		get_viewport().set_input_as_handled()
	elif _dragging and event is InputEventScreenTouch and not event.pressed and event.index == 0:
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _tracking:
		return
	if _velocity.length_squared() > MIN_VELOCITY * MIN_VELOCITY:
		_apply_scroll_delta(_velocity * delta)
		_velocity *= exp(-FRICTION * delta)
	elif _velocity != Vector2.ZERO:
		_velocity = Vector2.ZERO

func _apply_scroll_delta(d: Vector2) -> void:
	var max_v := _get_max_v()
	if max_v > 0.0:
		if absf(_scroll_f.y - float(scroll_vertical)) > 2.5:
			_scroll_f.y = float(scroll_vertical)
		var next_y := clampf(_scroll_f.y + d.y, 0.0, max_v)
		if next_y <= 0.0 or next_y >= max_v:
			_velocity.y = 0.0
		_scroll_f.y = next_y
		scroll_vertical = int(round(next_y))
	else:
		_velocity.y = 0.0

	var max_h := _get_max_h()
	if max_h > 0.0:
		if absf(_scroll_f.x - float(scroll_horizontal)) > 2.5:
			_scroll_f.x = float(scroll_horizontal)
		var next_x := clampf(_scroll_f.x + d.x, 0.0, max_h)
		if next_x <= 0.0 or next_x >= max_h:
			_velocity.x = 0.0
		_scroll_f.x = next_x
		scroll_horizontal = int(round(next_x))
	else:
		_velocity.x = 0.0

func _cancel_child_press() -> void:
	_cancelling = true
	var vp := get_viewport()
	if vp:
		var offscreen := Vector2(-10000.0, -10000.0)
		var move_out := InputEventMouseMotion.new()
		move_out.position = offscreen
		move_out.global_position = offscreen
		vp.push_input(move_out)
		var cancel_ev := InputEventMouseButton.new()
		cancel_ev.button_index = MOUSE_BUTTON_LEFT
		cancel_ev.pressed = false
		cancel_ev.position = offscreen
		cancel_ev.global_position = offscreen
		vp.push_input(cancel_ev)
	_cancelling = false
