# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends Node

## Loads Simplified Chinese translations (1054+ entries from MPL-2.0 zh_cn)
## and formats positional placeholders ({0}, {1}, ...).

var _dict: Dictionary = {}

func _ready() -> void:
	_load_translations()

func _load_translations() -> void:
	if not FileAccess.file_exists("res://data/zh_cn.json"):
		return
	var f := FileAccess.open("res://data/zh_cn.json", FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_dict = parsed

func t(key: String, args: Array = []) -> String:
	var text: String = str(_dict.get(key, key))
	text = text.replace("&nbsp;", " ")
	for i in range(args.size()):
		text = text.replace("{%d}" % i, str(args[i]))
	return text

func sentence(key: String, args: Array = []) -> String:
	var s := t(key, args).strip_edges()
	if s.is_empty():
		return s
	var last := s.right(1)
	if last != "。" and last != "." and last != "？" and last != "！" and last != "?" and last != "!":
		s += "。"
	return s
