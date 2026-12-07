# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
# Derived from A Dark Room (https://github.com/doublespeakgames/adarkroom).

class_name WorldSim
extends RefCounted

## Faithful 61x61 ASCII wasteland generator, fog-of-war, road carver, and compass.

const RADIUS := 30
const SIZE := 61
const VILLAGE_POS := Vector2i(30, 30)
const STICKINESS := 0.5
const LIGHT_RADIUS := 2

const T_VILLAGE := "A"
const T_IRON_MINE := "I"
const T_COAL_MINE := "C"
const T_SULPHUR_MINE := "S"
const T_FOREST := ";"
const T_FIELD := ","
const T_BARRENS := "."
const T_ROAD := "#"
const T_HOUSE := "H"
const T_CAVE := "V"
const T_TOWN := "O"
const T_CITY := "Y"
const T_OUTPOST := "P"
const T_SHIP := "W"
const T_BOREHOLE := "B"
const T_BATTLEFIELD := "F"
const T_SWAMP := "M"
const T_CACHE := "U"
const T_EXECUTIONER := "X"

const LANDMARKS: Dictionary = {
	"P": {"num": 0, "min_r": 0, "max_r": 0, "scene": "outpost", "label": "An&nbsp;Outpost"},
	"I": {"num": 1, "min_r": 5, "max_r": 5, "scene": "ironmine", "label": "Iron&nbsp;Mine"},
	"C": {"num": 1, "min_r": 10, "max_r": 10, "scene": "coalmine", "label": "Coal&nbsp;Mine"},
	"S": {"num": 1, "min_r": 20, "max_r": 20, "scene": "sulphurmine", "label": "Sulphur&nbsp;Mine"},
	"H": {"num": 10, "min_r": 0, "max_r": 45, "scene": "house", "label": "An&nbsp;Old&nbsp;House"},
	"V": {"num": 5, "min_r": 3, "max_r": 10, "scene": "cave", "label": "A&nbsp;Damp&nbsp;Cave"},
	"O": {"num": 10, "min_r": 10, "max_r": 20, "scene": "town", "label": "An&nbsp;Abandoned&nbsp;Town"},
	"Y": {"num": 20, "min_r": 20, "max_r": 45, "scene": "city", "label": "A&nbsp;Ruined&nbsp;City"},
	"W": {"num": 1, "min_r": 28, "max_r": 28, "scene": "ship", "label": "A&nbsp;Crashed&nbsp;Starship"},
	"B": {"num": 10, "min_r": 15, "max_r": 45, "scene": "borehole", "label": "A&nbsp;Borehole"},
	"F": {"num": 5, "min_r": 18, "max_r": 45, "scene": "battlefield", "label": "A&nbsp;Battlefield"},
	"M": {"num": 1, "min_r": 15, "max_r": 45, "scene": "swamp", "label": "A&nbsp;Murky&nbsp;Swamp"},
	"X": {"num": 1, "min_r": 28, "max_r": 28, "scene": "executioner", "label": "A&nbsp;Ravaged&nbsp;Battleship"},
	"U": {"num": 0, "min_r": 10, "max_r": 45, "scene": "cache", "label": "A&nbsp;Destroyed&nbsp;Village"},
}

static func is_terrain(tile: String) -> bool:
	return tile == T_FOREST or tile == T_FIELD or tile == T_BARRENS

static func generate_map(include_cache: bool = false) -> Array:
	var grid: Array = []
	for x in range(SIZE):
		var col: Array = []
		col.resize(SIZE)
		for y in range(SIZE):
			col[y] = ""
		grid.append(col)

	grid[RADIUS][RADIUS] = T_VILLAGE

	for r in range(1, RADIUS + 1):
		for t in range(r * 8):
			var x: int
			var y: int
			if t < 2 * r:
				x = RADIUS - r + t
				y = RADIUS - r
			elif t < 4 * r:
				x = RADIUS + r
				y = RADIUS - r + (t - 2 * r)
			elif t < 6 * r:
				x = RADIUS + r - (t - 4 * r)
				y = RADIUS + r
			else:
				x = RADIUS - r
				y = RADIUS + r - (t - 6 * r)
			grid[x][y] = _choose_tile(x, y, grid)

	for tile_ch: String in LANDMARKS.keys():
		var info: Dictionary = LANDMARKS[tile_ch]
		var count: int = int(info["num"])
		if tile_ch == T_CACHE and include_cache:
			count = 1
		for _i in range(count):
			place_landmark(int(info["min_r"]), int(info["max_r"]), tile_ch, grid)

	return grid

static func _choose_tile(x: int, y: int, grid: Array) -> String:
	var adj: Array[String] = []
	if y > 0:
		adj.append(str(grid[x][y - 1]))
	if y < SIZE - 1:
		adj.append(str(grid[x][y + 1]))
	if x < SIZE - 1:
		adj.append(str(grid[x + 1][y]))
	if x > 0:
		adj.append(str(grid[x - 1][y]))

	var chances: Dictionary = {}
	var non_sticky := 1.0
	for a in adj:
		if a == T_VILLAGE:
			return T_FOREST
		if not a.is_empty():
			chances[a] = float(chances.get(a, 0.0)) + STICKINESS
			non_sticky -= STICKINESS

	var probs := {T_FOREST: 0.15, T_FIELD: 0.35, T_BARRENS: 0.50}
	for k: String in probs.keys():
		chances[k] = float(chances.get(k, 0.0)) + float(probs[k]) * maxf(0.0, non_sticky)

	var total := 0.0
	for v in chances.values():
		total += float(v)
	var roll := randf() * total
	var acc := 0.0
	for k: String in chances.keys():
		acc += float(chances[k])
		if roll < acc:
			return k
	return T_BARRENS

static func place_landmark(min_r: int, max_r: int, tile_ch: String, grid: Array) -> Vector2i:
	for _attempt in range(400):
		var r := min_r if max_r <= min_r else randi_range(min_r, max_r)
		var x_dist := randi_range(0, r)
		var y_dist := r - x_dist
		if randf() < 0.5:
			x_dist = -x_dist
		if randf() < 0.5:
			y_dist = -y_dist
		var x := clampi(RADIUS + x_dist, 0, SIZE - 1)
		var y := clampi(RADIUS + y_dist, 0, SIZE - 1)
		if is_terrain(str(grid[x][y])):
			grid[x][y] = tile_ch
			return Vector2i(x, y)
	# Deterministic bounded fallback scan (guarantees critical landmarks are never missing)
	var fallback_min := mini(min_r, max_r)
	var fallback_max := maxi(min_r, max_r)
	for pass_idx in range(2):
		for x in range(SIZE):
			for y in range(SIZE):
				if not is_terrain(str(grid[x][y])):
					continue
				var d := absi(x - RADIUS) + absi(y - RADIUS)
				if pass_idx == 1 or (d >= fallback_min and d <= fallback_max):
					grid[x][y] = tile_ch
					return Vector2i(x, y)
	return VILLAGE_POS

static func new_mask(light_r: int = LIGHT_RADIUS) -> Array:
	var mask: Array = []
	for x in range(SIZE):
		var col: Array = []
		col.resize(SIZE)
		for y in range(SIZE):
			col[y] = false
		mask.append(col)
	light_map(RADIUS, RADIUS, mask, light_r)
	return mask

static func light_map(cx: int, cy: int, mask: Array, light_r: int) -> void:
	for x in range(maxi(0, cx - light_r), mini(SIZE, cx + light_r + 1)):
		for y in range(maxi(0, cy - light_r), mini(SIZE, cy + light_r + 1)):
			if absi(x - cx) + absi(y - cy) <= light_r:
				mask[x][y] = true

static func uncover_random_patch(mask: Array) -> void:
	# Faithful World.applyMap(): pick a random unseen tile and uncover Manhattan diamond radius 5
	var unseen: Array[Vector2i] = []
	for x in range(SIZE):
		for y in range(SIZE):
			if not bool(mask[x][y]):
				unseen.append(Vector2i(x, y))
	if unseen.is_empty():
		return
	var pick: Vector2i = unseen[randi() % unseen.size()]
	light_map(pick.x, pick.y, mask, 5)

static func is_seen_all(mask: Array) -> bool:
	if mask.is_empty():
		return false
	for x in range(SIZE):
		for y in range(SIZE):
			if not bool(mask[x][y]):
				return false
	return true

static func find_tile(grid: Array, target: String) -> Vector2i:
	for x in range(SIZE):
		for y in range(SIZE):
			var c := str(grid[x][y])
			if c.length() > 0 and c.substr(0, 1) == target:
				return Vector2i(x, y)
	return VILLAGE_POS

static func compass_dir(target_pos: Vector2i) -> String:
	var dx := target_pos.x - RADIUS
	var dy := target_pos.y - RADIUS
	var horz := "west" if dx < 0 else "east"
	var vert := "north" if dy < 0 else "south"
	if absi(dx) > absi(dy) * 2:
		return horz
	if absi(dy) > absi(dx) * 2:
		return vert
	return vert + horz

static func distance(a: Vector2i, b: Vector2i = VILLAGE_POS) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

static func draw_road(grid: Array, start_pos: Vector2i) -> void:
	var closest := VILLAGE_POS
	var best_dist := 9999
	for x in range(SIZE):
		for y in range(SIZE):
			if x == start_pos.x and y == start_pos.y:
				continue
			var tile := str(grid[x][y])
			if tile == T_ROAD or tile == T_VILLAGE or tile == T_OUTPOST:
				var d: int = absi(x - start_pos.x) + absi(y - start_pos.y)
				if d < best_dist:
					best_dist = d
					closest = Vector2i(x, y)

	var x_dist := start_pos.x - closest.x
	var y_dist := start_pos.y - closest.y
	var x_step := 1 if x_dist >= 0 else -1
	var y_step := 1 if y_dist >= 0 else -1

	var x_inter: int
	var y_inter: int
	if absi(x_dist) > absi(y_dist):
		x_inter = closest.x
		y_inter = closest.y + y_dist
	else:
		x_inter = closest.x + x_dist
		y_inter = closest.y

	for i in range(absi(x_dist)):
		var tx := closest.x + x_step * i
		if is_terrain(str(grid[tx][y_inter])):
			grid[tx][y_inter] = T_ROAD
	for j in range(absi(y_dist)):
		var ty := closest.y + y_step * j
		if is_terrain(str(grid[x_inter][ty])):
			grid[x_inter][ty] = T_ROAD

static func is_landmark_active(tile_str: String) -> bool:
	if tile_str.is_empty():
		return false
	if tile_str.ends_with("!"):
		return false
	return LANDMARKS.has(tile_str)
