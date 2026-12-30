class_name MapData
extends RefCounted
## Data peta murni: legenda tanah, definisi objek, penempatan objek, entitas, validasi, dan API kolisi.

const GROUND_LEGEND: Dictionary = {
	"g": "grass",
	"d": "path",
	"s": "sand",
	"w": "water",
	"f": "farmland",
	"b": "planks",
	"c": "stone",
	"p": "paddy",
}
const NOT_WALKABLE: Dictionary = {"water": true, "paddy": true}
const SWAY_BY_CAT: Dictionary = {"tree": 1.6, "bush": 0.6, "flower": 0.9, "tuft": 1.2, "reed": 1.4}

var map_name: String = "Map"
var width: int = 0
var height: int = 0
var ground: Array[String] = []
var spawn: Vector2i = Vector2i.ZERO
var object_defs: Dictionary = {}       # type_name -> Dictionary
var objects: Array[Dictionary] = []    # sorted by depth: {def, x, y, lift, cx, cy, depth, world_pos}
var entities: Array[Dictionary] = []
var blockers: Dictionary = {}          # Vector2i -> true
var dynamic_blockers: Dictionary = {}  # Vector2i -> true
var error: String = ""


static func load_object_defs(path: String) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(path):
		return out
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for name in raw.keys():
		var d: Dictionary = raw[name]
		var cat: String = str(d.get("category", "decor"))
		var fp: Array = d.get("footprint", [1, 1])
		out[str(name)] = {
			"name": str(name),
			"sprite": str(d.get("sprite", name)),
			"category": cat,
			"fw": int(fp[0]),
			"fh": int(fp[1]),
			"blocking": bool(d.get("blocking", true)),
			"frames": int(d.get("frames", 1)),
			"fps": float(d.get("fps", 0.0)),
			"sway": float(d.get("sway", SWAY_BY_CAT.get(cat, 0.0))),
			"lit": str(d.get("lit", "")),
		}
	return out


func load_map(path: String, defs: Dictionary, limits: Dictionary = {}) -> bool:
	error = ""
	object_defs = defs
	if not FileAccess.file_exists(path):
		error = "Map file not found: " + path
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return load_from_dict(raw, defs, limits)


func load_from_dict(data: Variant, defs: Dictionary, limits: Dictionary = {}) -> bool:
	error = ""
	object_defs = defs
	objects.clear()
	entities.clear()
	ground.clear()
	blockers.clear()
	dynamic_blockers.clear()

	if typeof(data) != TYPE_DICTIONARY:
		error = "Invalid map dictionary"
		return false
	var g_arr: Variant = data.get("ground", [])
	if typeof(g_arr) != TYPE_ARRAY or g_arr.is_empty():
		error = "ground rows must not be empty"
		return false
	var row_len: int = str(g_arr[0]).length()
	for y in range(g_arr.size()):
		var row: String = str(g_arr[y])
		if row.length() != row_len:
			error = "ground rows must all have the same length"
			return false
		for x in range(row_len):
			var ch: String = row[x]
			if not GROUND_LEGEND.has(ch):
				error = "unknown ground char '%s' at (%d,%d)" % [ch, x, y]
				return false
		ground.append(row)

	width = row_len
	height = ground.size()
	map_name = str(data.get("name", "Map"))
	var sp: Array = data.get("spawn", [0, 0])
	spawn = Vector2i(int(sp[0]), int(sp[1]))

	for entry in data.get("objects", []):
		var t: String = str(entry.get("type", ""))
		if not defs.has(t):
			error = "unknown object type '%s'" % t
			return false
		var def: Dictionary = defs[t]
		var ox: int = int(entry["x"])
		var oy: int = int(entry["y"])
		var cx: float = float(ox) + float(def["fw"] - 1) * 0.5
		var cy: float = float(oy) + float(def["fh"] - 1) * 0.5
		objects.append({
			"def": def,
			"x": ox,
			"y": oy,
			"lift": 0.0,
			"cx": cx,
			"cy": cy,
			"depth": cx + cy,
			"world_pos": Iso.grid_to_world(cx, cy),
		})
	objects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))

	for e in data.get("entities", []):
		if typeof(e) == TYPE_DICTIONARY:
			entities.append((e as Dictionary).duplicate(true))

	for o in objects:
		var def: Dictionary = o["def"]
		if bool(def["blocking"]):
			for j in range(int(def["fh"])):
				for i in range(int(def["fw"])):
					blockers[Vector2i(int(o["x"]) + i, int(o["y"]) + j)] = true

	return validate(limits)


func validate(limits: Dictionary = {}) -> bool:
	var counts: Dictionary = {}
	for o in objects:
		var cat: String = o["def"]["category"]
		counts[cat] = int(counts.get(cat, 0)) + 1
	for cat in limits.keys():
		if int(counts.get(cat, 0)) > int(limits[cat]):
			error = "too many '%s' objects: %d > limit %d" % [cat, int(counts.get(cat, 0)), int(limits[cat])]
			return false

	var taken: Dictionary = {}
	for o in objects:
		var def: Dictionary = o["def"]
		for j in range(int(def["fh"])):
			for i in range(int(def["fw"])):
				var t := Vector2i(int(o["x"]) + i, int(o["y"]) + j)
				if not in_bounds(t.x, t.y):
					error = "%s at %s is outside the map" % [def["name"], str(t)]
					return false
				if bool(def["blocking"]):
					if taken.has(t):
						error = "%s at %s overlaps %s" % [def["name"], str(t), taken[t]]
						return false
					taken[t] = def["name"]
				var k: String = kind_at(t.x, t.y)
				var wet: bool = (k == "water" or k == "paddy")
				if wet != (def["category"] == "water"):
					error = "%s at %s %s" % [def["name"], str(t), "stands in water" if wet else "must float on water"]
					return false

	if not is_walkable(float(spawn.x), float(spawn.y)):
		error = "spawn %s is not walkable" % str(spawn)
		return false

	for e in entities:
		if not in_bounds(int(e.get("x", -1)), int(e.get("y", -1))):
			error = "entity %s is outside the map" % str(e.get("id", "?"))
			return false
	return true


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < width and y >= 0 and y < height


func kind_at(x: int, y: int) -> String:
	if not in_bounds(x, y):
		return ""
	return str(GROUND_LEGEND.get(ground[y][x], ""))


func is_walkable(gx: float, gy: float) -> bool:
	var t := Vector2i(roundi(gx), roundi(gy))
	var k: String = kind_at(t.x, t.y)
	if k.is_empty() or NOT_WALKABLE.has(k):
		return false
	return not blockers.has(t) and not dynamic_blockers.has(t)


func height_at(_x: int, _y: int) -> int:
	return 0   # Tahap 1: peta anchor datar; Tahap 2 menambahkan elevasi chunk 0..2


func lift_at(gx: float, gy: float) -> float:
	return float(height_at(roundi(gx), roundi(gy))) * Iso.LEVEL_PX


func passable(a: Vector2i, b: Vector2i) -> bool:
	return height_at(a.x, a.y) == height_at(b.x, b.y)
