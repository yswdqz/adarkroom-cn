# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

extends Node

## Manages ambient background music (crossfaded), event music ducking,
## and overlapping SFX playback from converted OGG audio assets.

const AUDIO_DIR := "res://assets/audio/"

var enabled: bool = false
var _cache: Dictionary = {}
var _bgm_a: AudioStreamPlayer
var _bgm_b: AudioStreamPlayer
var _active_bgm: AudioStreamPlayer
var _current_bgm_key: String = ""
var _event_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_idx: int = 0
var _bgm_tween: Tween
var _event_tween: Tween
var _paused_by_os: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_a = AudioStreamPlayer.new()
	_bgm_b = AudioStreamPlayer.new()
	_event_player = AudioStreamPlayer.new()
	add_child(_bgm_a)
	add_child(_bgm_b)
	add_child(_event_player)
	_active_bgm = _bgm_a
	for i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_sfx_players.append(p)

func _exit_tree() -> void:
	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()
	if _event_tween and _event_tween.is_valid():
		_event_tween.kill()
	for p in [_bgm_a, _bgm_b, _event_player] + _sfx_players:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_cache.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if OS.has_feature("android"):
			_paused_by_os = true
			AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if _paused_by_os:
			_paused_by_os = false
			AudioServer.set_bus_mute(0, not enabled)

func set_enabled(v: bool) -> void:
	enabled = v
	AudioServer.set_bus_mute(0, not enabled)
	if enabled and not _current_bgm_key.is_empty() and not _active_bgm.playing:
		var key := _current_bgm_key
		_current_bgm_key = ""
		play_bgm(key)

func _load_stream(audio_name: String, loop_audio: bool = false) -> AudioStream:
	var cache_key := audio_name + ("_loop" if loop_audio else "")
	if _cache.has(cache_key):
		return _cache[cache_key]
	var path := AUDIO_DIR + audio_name + ".ogg"
	if not ResourceLoader.exists(path):
		return null
	var res := load(path)
	if res is AudioStreamOggVorbis:
		var dup: AudioStreamOggVorbis = res.duplicate()
		dup.loop = loop_audio
		_cache[cache_key] = dup
		return dup
	_cache[cache_key] = res
	return res

func play_bgm(audio_name: String) -> void:
	if audio_name.is_empty() or audio_name == _current_bgm_key:
		return
	_current_bgm_key = audio_name
	var stream := _load_stream(audio_name, true)
	if stream == null:
		return
	var incoming := _bgm_b if _active_bgm == _bgm_a else _bgm_a
	var outgoing := _active_bgm
	_active_bgm = incoming

	incoming.stream = stream
	incoming.volume_db = -40.0
	incoming.play()

	if _bgm_tween and _bgm_tween.is_valid():
		_bgm_tween.kill()
	_bgm_tween = create_tween().set_parallel(true)
	var target_db := -12.0 if _event_player.playing else 0.0
	_bgm_tween.tween_property(incoming, "volume_db", target_db, 1.0)
	if outgoing.playing:
		_bgm_tween.tween_property(outgoing, "volume_db", -45.0, 1.0)
		_bgm_tween.chain().tween_callback(outgoing.stop)

func play_event_music(audio_name: String) -> void:
	if audio_name.is_empty():
		return
	var stream := _load_stream(audio_name, true)
	if stream == null:
		return
	_event_player.stream = stream
	_event_player.volume_db = -40.0
	_event_player.play()
	if _event_tween and _event_tween.is_valid():
		_event_tween.kill()
	_event_tween = create_tween().set_parallel(true)
	_event_tween.tween_property(_event_player, "volume_db", 0.0, 1.2)
	if _active_bgm.playing:
		_event_tween.tween_property(_active_bgm, "volume_db", -14.0, 1.2)

func stop_event_music() -> void:
	if not _event_player.playing:
		return
	if _event_tween and _event_tween.is_valid():
		_event_tween.kill()
	_event_tween = create_tween().set_parallel(true)
	_event_tween.tween_property(_event_player, "volume_db", -45.0, 1.0)
	if _active_bgm.playing:
		_event_tween.tween_property(_active_bgm, "volume_db", 0.0, 1.0)
	_event_tween.chain().tween_callback(_event_player.stop)

func play_sfx(audio_name: String) -> void:
	if not enabled or audio_name.is_empty():
		return
	var stream := _load_stream(audio_name, false)
	if stream == null:
		return
	var p := _sfx_players[_sfx_idx]
	_sfx_idx = (_sfx_idx + 1) % _sfx_players.size()
	p.stream = stream
	p.volume_db = 0.0
	p.play()

func play_footstep() -> void:
	play_sfx("footsteps-%d" % randi_range(1, 5))

func play_weapon_sfx(weapon_key: String) -> void:
	match weapon_key:
		"fists":
			play_sfx("weapon-unarmed-%d" % randi_range(1, 3))
		"bone spear", "iron sword", "steel sword", "bayonet", "energy blade":
			play_sfx("weapon-melee-%d" % randi_range(1, 3))
		"rifle", "laser rifle", "plasma rifle", "grenade", "bolas", "disruptor":
			play_sfx("weapon-ranged-%d" % randi_range(1, 3))

func set_bgm_volume_linear(vol: float) -> void:
	if _active_bgm and _active_bgm.playing:
		_active_bgm.volume_db = linear_to_db(clampf(vol, 0.001, 1.0))
