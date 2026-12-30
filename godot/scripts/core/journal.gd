class_name JournalSystem
extends RefCounted
## 'Catatan Tani': fakta pertanian yang dibuka lewat minigame panen (disimpan di GameState).

const KEY: String = "facts"

var facts: Dictionary = {}      # id -> Dictionary{id, title, text, crop}
var order: Array[String] = []
var state: Dictionary


func _init(path: String, game_state: Dictionary) -> void:
	state = game_state
	load_facts(path)


func load_facts(path: String) -> bool:
	facts.clear()
	order.clear()
	if not FileAccess.file_exists(path):
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		return false
	for key in raw.keys():
		var v: Dictionary = raw[key]
		var fid: String = str(key)
		var crop_v: Variant = v.get("crop", null)
		facts[fid] = {
			"id": fid,
			"title": str(v.get("title", fid)),
			"text": str(v.get("text", "")),
			"crop": "" if crop_v == null else str(crop_v),
		}
		order.append(fid)
	return true


func unlocked_ids() -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = state.get(KEY, [])
	if typeof(raw) == TYPE_ARRAY:
		for x in raw:
			out.append(str(x))
	return out


func is_unlocked(fid: String) -> bool:
	return fid in unlocked_ids()


func unlock(ids: Array) -> Array[Dictionary]:
	var have: Array[String] = unlocked_ids()
	var newly: Array[Dictionary] = []
	for raw_id in ids:
		var fid: String = str(raw_id)
		if facts.has(fid) and not (fid in have):
			have.append(fid)
			newly.append(facts[fid])
	state[KEY] = have
	return newly


func all_facts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for fid in order:
		out.append(facts[fid])
	return out
