class_name StorylineSystem
extends RefCounted
## Rantai 21 beat kisah utama dari story.json: satu tujuan aktif & sasaran kompas cerita.

const MEMORY_SPOTS: Array = [
	["well", Vector2i(12, 10)],
	["windmill", Vector2i(36, 26)],
	["scarecrow", Vector2i(26, 27)],
]

var beats: Array[Dictionary] = []
var state: Dictionary
var error: String = ""


func _init(path: String, game_state: Dictionary) -> void:
	state = game_state
	if not state.has("beat"):
		state["beat"] = 0
	if not state.has("beat_on"):
		state["beat_on"] = false
	load_beats(path)


func load_beats(path: String) -> bool:
	beats.clear()
	error = ""
	if not FileAccess.file_exists(path):
		error = "story.json tidak ditemukan: " + path
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_ARRAY:
		error = "story.json harus berupa Array"
		return false
	var seen: Dictionary = {}
	for b in raw:
		if typeof(b) != TYPE_DICTIONARY:
			continue
		var bid: String = str(b["id"])
		if seen.has(bid):
			error = "story.json: duplicate beat id '%s'" % bid
			return false
		seen[bid] = true
		beats.append((b as Dictionary).duplicate(true))
	return true


func index() -> int:
	return int(state.get("beat", 0))


func pending() -> Dictionary:
	var i: int = index()
	return beats[i] if (i >= 0 and i < beats.size()) else {}


func current() -> Dictionary:
	return pending() if bool(state.get("beat_on", false)) else {}


func begin(new_day: bool = false) -> Dictionary:
	var b: Dictionary = pending()
	if b.is_empty() or bool(state.get("beat_on", false)):
		return {}
	if int(state.get("act", 0)) < int(b.get("act", 0)):
		return {}
	if bool(b.get("morning", false)) and not new_day:
		return {}
	state["beat_on"] = true
	return b


func is_done(beat: Dictionary, quest_done_cb: Callable) -> bool:
	var d: Dictionary = beat.get("done", {})
	if d.has("quest"):
		return bool(quest_done_cb.call(str(d["quest"])))
	if d.has("flag"):
		return bool(state.get(str(d["flag"]), false))
	if d.has("var"):
		return int(state.get(str(d["var"]), 0)) >= int(d.get("min", 1))
	if d.has("act"):
		return int(state.get("act", 0)) >= int(d["act"])
	if bool(d.get("talk", false)):
		return bool(state.get("talked_%s" % str(beat["id"]), false))
	return false


func finish_if_done(quest_done_cb: Callable) -> Dictionary:
	var b: Dictionary = current()
	if b.is_empty() or not is_done(b, quest_done_cb):
		return {}
	state["beat"] = index() + 1
	state["beat_on"] = false
	return b


func talk_script(npc_id: String) -> String:
	var b: Dictionary = current()
	if b.is_empty() or not b.has("talk"):
		return ""
	var tgt: Dictionary = b.get("target", {})
	if str(tgt.get("npc", "")) == npc_id and not bool(state.get("talked_%s" % str(b["id"]), false)):
		return str(b["talk"])
	return ""


func talked(beat_id: String) -> void:
	state["talked_%s" % beat_id] = true


func target() -> Dictionary:
	var b: Dictionary = current()
	if b.is_empty() or not b.has("target"):
		return {}
	var t: Dictionary = b["target"]
	if t.has("npc"):
		return {"type": "npc", "id": str(t["npc"])}
	if bool(t.get("memory", false)):
		for pair in MEMORY_SPOTS:
			if not bool(state.get("mem_%s" % str(pair[0]), false)):
				return {"type": "tile", "tile": pair[1]}
		return {}
	if t.has("script"):
		var ta: Array = t.get("tile", [0, 0])
		return {"type": "script", "script": str(t["script"]), "tile": Vector2i(int(ta[0]), int(ta[1]))}
	if t.has("tile"):
		var ta2: Array = t["tile"]
		return {"type": "tile", "tile": Vector2i(int(ta2[0]), int(ta2[1]))}
	return {}
