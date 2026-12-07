# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name CooldownButton
extends Button

## Minimalist bordered action button with animated cooldown fill bar and
## inline resource cost subtitle (touchscreen friendly, no hover needed).

var cooldown_id: String = ""
var title_text: String = ""
var cost_text: String = ""
var manual_disabled: bool = false

var _cd_rect: ColorRect
var _vbox: VBoxContainer
var _title_lbl: Label
var _cost_lbl: Label
var _dark: bool = false
var _last_disabled: bool = false
var _last_ratio: float = -1.0
var _state_initialized: bool = false

func _init(p_title: String = "", p_cd_id: String = "", p_cost: String = "") -> void:
	title_text = p_title
	cooldown_id = p_cd_id
	cost_text = p_cost

func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(120, 58)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text = ""

	_cd_rect = ColorRect.new()
	_cd_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cd_rect.anchor_left = 0.0
	_cd_rect.anchor_top = 0.0
	_cd_rect.anchor_right = 0.0
	_cd_rect.anchor_bottom = 1.0
	_cd_rect.offset_left = 0.0
	_cd_rect.offset_top = 0.0
	_cd_rect.offset_right = 0.0
	_cd_rect.offset_bottom = 0.0
	_cd_rect.show_behind_parent = false
	add_child(_cd_rect)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	add_child(margin)

	_vbox = VBoxContainer.new()
	_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_theme_constant_override("separation", 2)
	margin.add_child(_vbox)

	_title_lbl = Label.new()
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_vbox.add_child(_title_lbl)

	_cost_lbl = Label.new()
	_cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cost_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cost_lbl.add_theme_font_size_override("font_size", 13)
	_vbox.add_child(_cost_lbl)

	apply_theme(GameState.dark_mode)
	_refresh_labels()

func set_info(p_title: String, p_cost: String = "", p_disabled: bool = false) -> void:
	title_text = p_title
	cost_text = p_cost
	manual_disabled = p_disabled
	_refresh_labels()
	_sync_state()

func apply_theme(dark: bool) -> void:
	_dark = dark
	_state_initialized = false
	var c := ThemeMgr.colors(dark)
	if _cd_rect:
		_cd_rect.color = c["cooldown_fill"]
	_sync_state()

func _refresh_labels() -> void:
	if _title_lbl:
		_title_lbl.text = title_text
	if _cost_lbl:
		_cost_lbl.text = cost_text
		_cost_lbl.visible = not cost_text.is_empty()

func _sync_state() -> void:
	var on_cd := not cooldown_id.is_empty() and GameState.is_on_cooldown(cooldown_id)
	var next_disabled := manual_disabled or on_cd
	if _state_initialized and next_disabled == _last_disabled:
		return
	_state_initialized = true
	_last_disabled = next_disabled
	disabled = next_disabled
	var c := ThemeMgr.colors(_dark)
	if _title_lbl:
		_title_lbl.add_theme_color_override("font_color", c["disabled_fg"] if disabled else c["fg"])
	if _cost_lbl:
		_cost_lbl.add_theme_color_override("font_color", c["disabled_fg"] if disabled else c["muted"])

func _process(_delta: float) -> void:
	var ratio := 0.0
	if not cooldown_id.is_empty():
		ratio = GameState.get_cooldown_ratio(cooldown_id)
	if _cd_rect and absf(ratio - _last_ratio) > 0.0005:
		_last_ratio = ratio
		_cd_rect.visible = ratio > 0.001
		_cd_rect.anchor_right = ratio
	_sync_state()

static func format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k: String in cost.keys():
		parts.append("%s %d" % [Loc.t(k), int(cost[k])])
	return " · ".join(parts)
