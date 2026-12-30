class_name VNLibrary
extends RefCounted
## Memuat dan meng-cache registry karakter (characters.json) serta skrip .vn.

var root_dir: String
var characters: Dictionary = {}   # id -> Dictionary{id, name, color, portrait, expressions}
var _scripts: Dictionary = {}


func _init(root: String = "res://assets/vn") -> void:
	root_dir = root
	_load_characters()


func _load_characters() -> void:
	var p: String = root_dir + "/characters.json"
	if not FileAccess.file_exists(p):
		push_error("VNLibrary: characters.json tidak ditemukan: " + p)
		return
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if typeof(raw) != TYPE_DICTIONARY:
		return
	for cid in raw.keys():
		var d: Dictionary = raw[cid]
		var id: String = str(cid)
		var col_hex: String = str(d.get("color", "#d9c48a"))
		characters[id] = {
			"id": id,
			"name": str(d.get("name", id)),
			"color": Color.from_string(col_hex, Color(0.85, 0.77, 0.54)),
			"portrait": str(d.get("portrait", "portrait_" + id)),
			"expressions": d.get("expressions", ["neutral"]),
		}


func get_char(char_id: String) -> Dictionary:
	return characters.get(char_id, {})


func portrait_name(char_id: String, expr: String, sprite_db: SpriteDB) -> String:
	if not characters.has(char_id):
		return ""
	var prefix: String = characters[char_id]["portrait"]
	var cand: String = "%s_%s" % [prefix, expr if not expr.is_empty() else "neutral"]
	if sprite_db.has_sprite(cand):
		return cand
	var fallback: String = "%s_neutral" % prefix
	return fallback if sprite_db.has_sprite(fallback) else ""


func load_script(name: String) -> VNScript:
	if _scripts.has(name):
		return _scripts[name]
	var p: String = "%s/scripts/%s.vn" % [root_dir, name]
	if not FileAccess.file_exists(p):
		var missing := VNScript.new()
		missing.script_name = name
		missing.ok = false
		missing.error = "VN script not found: " + p
		return missing
	var parsed: VNScript = VNScript.parse_text(FileAccess.get_file_as_string(p), name)
	if parsed.ok:
		_scripts[name] = parsed
	return parsed


func all_script_names() -> PackedStringArray:
	var out: Array[String] = []
	var dir := DirAccess.open(root_dir + "/scripts")
	if dir == null:
		return PackedStringArray()
	dir.list_dir_begin()
	var fn: String = dir.get_next()
	while not fn.is_empty():
		if not dir.current_is_dir() and fn.ends_with(".vn"):
			out.append(fn.trim_suffix(".vn"))
		fn = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return PackedStringArray(out)
