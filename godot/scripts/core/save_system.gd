class_name SaveSystem
extends RefCounted
## Persistensi JSON atomik (.tmp -> .bak -> rename) dengan validasi skema dalam (perbaikan M-03).

const SAVE_VERSION: int = 1
const REQUIRED_KEYS: Array[String] = ["version", "state", "clock", "farm", "world", "player"]

var path: String
var backup_path: String


func _init(custom_path: String = "user://slot1.json") -> void:
	path = custom_path
	backup_path = path.get_basename() + ".bak"


func _tmp_path() -> String:
	return path.get_basename() + ".tmp"


static func _is_num(v: Variant) -> bool:
	var t: int = typeof(v)
	return t == TYPE_INT or t == TYPE_FLOAT


static func _is_int_value(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return true
	if t == TYPE_FLOAT:
		return is_finite(v) and is_equal_approx(v, floor(v))
	return false


static func validate_snapshot(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = data
	for k in REQUIRED_KEYS:
		if not d.has(k):
			return false
	# JSON.parse_string mengembalikan angka sebagai float; TYPE_BOOL tetap ditolak.
	if not _is_int_value(d["version"]):
		return false
	var ver: int = int(d["version"])
	if ver < 1 or ver > SAVE_VERSION:
		return false
	if typeof(d["state"]) != TYPE_DICTIONARY:
		return false
	if typeof(d["world"]) != TYPE_DICTIONARY:
		return false
	# Validasi clock
	if typeof(d["clock"]) != TYPE_DICTIONARY:
		return false
	var c: Dictionary = d["clock"]
	if not c.has("day") or not c.has("minutes"):
		return false
	if not _is_int_value(c["day"]) or int(c["day"]) < 1:
		return false
	if not _is_num(c["minutes"]) or float(c["minutes"]) < 0.0:
		return false
	# Validasi farm: 6 (legacy), 8 (+variety, germinated), 11 (+water_level, soil_fertility, status), atau 12 (+land/soil dict)
	if typeof(d["farm"]) != TYPE_ARRAY:
		return false
	for entry in d["farm"]:
		if typeof(entry) != TYPE_ARRAY or not (entry.size() in [6, 8, 11, 12]):
			return false
		if not _is_int_value(entry[0]) or not _is_int_value(entry[1]):
			return false
		if typeof(entry[2]) != TYPE_BOOL:
			return false
		if entry[3] != null and typeof(entry[3]) != TYPE_STRING:
			return false
		if not _is_int_value(entry[4]) or not _is_int_value(entry[5]):
			return false
		if entry.size() >= 8:
			if typeof(entry[6]) != TYPE_STRING or typeof(entry[7]) != TYPE_BOOL:
				return false
		if entry.size() >= 11:
			if not _is_int_value(entry[8]) or not _is_int_value(entry[9]) or typeof(entry[10]) != TYPE_STRING:
				return false
		if entry.size() == 12:
			if typeof(entry[11]) != TYPE_DICTIONARY:
				return false
	# Validasi player: [gx, gy]
	if typeof(d["player"]) != TYPE_ARRAY or d["player"].size() != 2:
		return false
	if not _is_num(d["player"][0]) or not _is_num(d["player"][1]):
		return false
	return true


func save_data(data: Dictionary) -> bool:
	var payload: Dictionary = data.duplicate(true)
	payload["version"] = SAVE_VERSION
	payload["saved_at"] = Time.get_datetime_string_from_system(false, false)

	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_bak: String = ProjectSettings.globalize_path(backup_path)
	var abs_tmp: String = ProjectSettings.globalize_path(_tmp_path())
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())

	var f := FileAccess.open(abs_tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload))
	f.flush()
	f.close()

	if FileAccess.file_exists(abs_path):
		var err_cp: int = DirAccess.copy_absolute(abs_path, abs_bak)
		if err_cp != OK:
			DirAccess.remove_absolute(abs_tmp)
			return false

	# Di Windows, rename_absolute bisa gagal bila target sudah ada; hapus dulu setelah .bak aman.
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
	var err_rn: int = DirAccess.rename_absolute(abs_tmp, abs_path)
	if err_rn != OK:
		if FileAccess.file_exists(abs_bak) and not FileAccess.file_exists(abs_path):
			DirAccess.copy_absolute(abs_bak, abs_path)
		if FileAccess.file_exists(abs_tmp):
			DirAccess.remove_absolute(abs_tmp)
		return false
	return true


func _read_file(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var text: String = FileAccess.get_file_as_string(p)
	if text.is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	if not validate_snapshot(json.data):
		return {}
	return json.data


func load_data() -> Dictionary:
	for candidate in [path, backup_path]:
		var data: Dictionary = _read_file(candidate)
		if not data.is_empty():
			return data
	return {}


func has_save() -> bool:
	return not load_data().is_empty()


func info() -> Dictionary:
	var d: Dictionary = load_data()
	if d.is_empty():
		return {}
	var day_num: int = int(d["clock"].get("day", 1))
	var season_idx: int = ((day_num - 1) / GameClock.DAYS_PER_SEASON) % GameClock.SEASONS.size()
	var st: Dictionary = d["state"]
	return {
		"day": day_num,
		"season": GameClock.SEASONS[season_idx],
		"gold": int(st.get("gold", 0)),
		"debt": int(st.get("debt", 6000)),
		"saved_at": str(d.get("saved_at", "")),
	}


func delete_save() -> void:
	for p in [path, backup_path, _tmp_path()]:
		var abs_p: String = ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			DirAccess.remove_absolute(abs_p)
