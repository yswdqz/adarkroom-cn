# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name ThemeMgr
extends RefCounted

## Builds crisp Light and Dark Godot 4.7 Themes faithfully matching A Dark Room's
## iconic minimalist high-contrast aesthetic.

static var _font_main: Font
static var _font_mono: Font

static func get_main_font() -> Font:
	if _font_main == null:
		_font_main = load("res://assets/fonts/LXGWWenKaiLite-Regular.ttf")
	return _font_main

static func get_mono_font() -> Font:
	if _font_mono == null:
		_font_mono = load("res://assets/fonts/JetBrainsMono-Regular.ttf")
	return _font_mono

static func release_fonts() -> void:
	_font_main = null
	_font_mono = null

static func clear_children(node: Node) -> void:
	if node == null:
		return
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()

static func colors(dark: bool) -> Dictionary:
	if dark:
		return {
			"bg": Color("#272823"),
			"bar_bg": Color("#1f201c"),
			"panel_bg": Color("#272823"),
			"fg": Color("#eeeeee"),
			"muted": Color("#9a9c92"),
			"border": Color("#eeeeee"),
			"border_subtle": Color(0.93, 0.93, 0.93, 0.25),
			"disabled_fg": Color("#8b8d84"),
			"disabled_border": Color("#5d5f56"),
			"cooldown_fill": Color("#3c3e36"),
			"active_bg": Color("#eeeeee"),
			"active_fg": Color("#272823"),
			"backdrop": Color(0.08, 0.08, 0.07, 0.78),
		}
	return {
		"bg": Color("#ffffff"),
		"bar_bg": Color("#f6f6f6"),
		"panel_bg": Color("#ffffff"),
		"fg": Color("#111111"),
		"muted": Color("#666666"),
		"border": Color("#111111"),
		"border_subtle": Color(0.1, 0.1, 0.1, 0.22),
		"disabled_fg": Color("#9e9e9e"),
		"disabled_border": Color("#bdbdbd"),
		"cooldown_fill": Color("#dddddd"),
		"active_bg": Color("#111111"),
		"active_fg": Color("#ffffff"),
		"backdrop": Color(1.0, 1.0, 1.0, 0.74),
	}

static func make_box(bg: Color, border: Color, bw: int = 1, radius: int = 2, pad_h: int = 10, pad_v: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

static func style_inverted_button(b: Button, dark: bool, pad_h: int = 12, pad_v: int = 8, radius: int = 3) -> void:
	var c := colors(dark)
	var bg: Color = c["active_bg"]
	var pressed_bg := Color("#d4d4d4") if dark else Color("#2d2d2d")
	var fg: Color = c["active_fg"]
	b.add_theme_stylebox_override("normal", make_box(bg, c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("hover", make_box(bg, c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("pressed", make_box(pressed_bg, c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("hover_pressed", make_box(pressed_bg, c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_hover_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)

static func style_normal_button(b: Button, dark: bool, border_color: Color, pad_h: int = 12, pad_v: int = 8, radius: int = 3) -> void:
	var c := colors(dark)
	var fg: Color = c["fg"]
	b.add_theme_stylebox_override("normal", make_box(c["panel_bg"], border_color, 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("hover", make_box(c["panel_bg"], c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("pressed", make_box(c["cooldown_fill"], c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("hover_pressed", make_box(c["cooldown_fill"], c["border"], 1, radius, pad_h, pad_v))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_hover_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)

static func build_theme(dark: bool) -> Theme:
	var c := colors(dark)
	var th := Theme.new()
	th.default_font = get_main_font()
	th.default_font_size = 18

	# Label
	th.set_color("font_color", "Label", c["fg"])
	th.set_color("font_color", "RichTextLabel", c["fg"])
	th.set_color("default_color", "RichTextLabel", c["fg"])

	# Button
	var btn_normal := make_box(c["panel_bg"], c["border"], 1, 3, 10, 8)
	var btn_hover := make_box(c["panel_bg"], c["border"], 2, 3, 9, 7)
	var btn_pressed := make_box(c["cooldown_fill"], c["border"], 1, 3, 10, 8)
	var btn_disabled := make_box(c["panel_bg"], c["disabled_border"], 1, 3, 10, 8)
	th.set_stylebox("normal", "Button", btn_normal)
	th.set_stylebox("hover", "Button", btn_hover)
	th.set_stylebox("pressed", "Button", btn_pressed)
	th.set_stylebox("disabled", "Button", btn_disabled)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", c["fg"])
	th.set_color("font_hover_color", "Button", c["fg"])
	th.set_color("font_pressed_color", "Button", c["fg"])
	th.set_color("font_disabled_color", "Button", c["disabled_fg"])

	# CheckBox
	th.set_color("font_color", "CheckBox", c["fg"])
	th.set_color("font_hover_color", "CheckBox", c["fg"])
	th.set_color("font_pressed_color", "CheckBox", c["fg"])
	th.set_color("font_hover_pressed_color", "CheckBox", c["fg"])

	# TextEdit / LineEdit
	var te_box := make_box(c["panel_bg"], c["border"], 1, 3, 8, 8)
	th.set_stylebox("normal", "TextEdit", te_box)
	th.set_stylebox("focus", "TextEdit", te_box)
	th.set_color("font_color", "TextEdit", c["fg"])
	th.set_color("caret_color", "TextEdit", c["fg"])

	# PanelContainer
	var panel_box := make_box(c["panel_bg"], c["border"], 1, 2, 12, 10)
	th.set_stylebox("panel", "PanelContainer", panel_box)

	# HSeparator
	var sep := StyleBoxLine.new()
	sep.color = c["border_subtle"]
	sep.thickness = 1
	th.set_stylebox("separator", "HSeparator", sep)

	return th
