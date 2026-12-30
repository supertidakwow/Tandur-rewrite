class_name QuestSystem
extends RefCounted
## Sistem misi data-driven dari quests.json.
## Mendukung tipe objektif: action, harvest, earn, discover, memory (+ memory_id L-09), sit, paid_total, debt_free (H-02).

const KEY: String = "quests"

var defs: Dictionary = {}       # id -> Dictionary
var order: Array[String] = []
var state: Dictionary
var error: String = ""


func _init(path: String, game_state: Dictionary) -> void:
	state = game_state
	if not state.has(KEY) or typeof(state[KEY]) != TYPE_DICTIONARY:
		state[KEY] = {}
	load_quests(path)
	refresh()


func load_quests(path: String) -> bool:
	defs.clear()
	order.clear()
	error = ""
	if not FileAccess.file_exists(path):
		error = "quests.json tidak ditemukan: " + path
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_ARRAY:
		error = "quests.json harus berupa Array"
		return false
	for q in raw:
		if typeof(q) != TYPE_DICTIONARY:
			continue
		var qid: String = str(q["id"])
		var objs: Array[Dictionary] = []
		for o in q.get("objectives", []):
			objs.append({
				"type": str(o["type"]),
				"n": int(o["n"]),
				"kind": str(o.get("kind", "")),
				"crop": str(o.get("crop", "")),
				"biome": str(o.get("biome", "")),
				"memory_id": str(o.get("memory_id", "")),
				"min_stars": int(o.get("min_stars", 0)),
				"label": str(o.get("label", "")),
			})
		var reqs: Array[String] = []
		for r in q.get("requires", []):
			reqs.append(str(r))
		defs[qid] = {
			"id": qid,
			"title": str(q["title"]),
			"desc": str(q["desc"]),
			"giver": str(q.get("giver", "Papan Desa")),
			"chapter": int(q.get("chapter", 1)),
			"requires": reqs,
			"objectives": objs,
			"reward": (q.get("reward", {}) as Dictionary).duplicate(true),
			"lesson": str(q.get("lesson", "")),
			"min_act": int(q.get("min_act", 0)),
		}
		order.append(qid)
	for qid in order:
		for r in defs[qid]["requires"]:
			if not defs.has(r):
				error = "quest '%s' requires unknown quest '%s'" % [qid, r]
				return false
	return true


func entries() -> Dictionary:
	if not state.has(KEY) or typeof(state[KEY]) != TYPE_DICTIONARY:
		state[KEY] = {}
	return state[KEY]


func status(qid: String) -> String:
	var es: Dictionary = entries()
	if not es.has(qid):
		return "locked"
	return str(es[qid].get("status", "locked"))


func refresh() -> Array[Dictionary]:
	var started: Array[Dictionary] = []
	var act_num: int = int(state.get("act", 0))
	var es: Dictionary = entries()
	for qid in order:
		if es.has(qid):
			continue
		var q: Dictionary = defs[qid]
		if act_num < int(q["min_act"]):
			continue
		var all_req: bool = true
		for r in q["requires"]:
			if status(r) != "done":
				all_req = false
				break
		if all_req:
			var p_arr: Array = []
			for _i in range((q["objectives"] as Array).size()):
				p_arr.append(0)
			es[qid] = {"status": "active", "p": p_arr}
			started.append(q)
	return started


func active() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var es: Dictionary = entries()
	for qid in order:
		if status(qid) == "active":
			out.append({"def": defs[qid], "entry": es[qid]})
	return out


func done() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for qid in order:
		if status(qid) == "done":
			out.append(defs[qid])
	return out


func progress(q: Dictionary, i: int) -> Vector2i:
	var qid: String = str(q["id"])
	var obj: Dictionary = q["objectives"][i]
	var t: String = str(obj["type"])
	var need: int = int(obj["n"])
	var cur: int = 0
	if t == "paid_total":
		cur = int(state.get("debt_paid", 0))
	elif t == "debt_free":
		# Perbaikan H-02: objektif hanya terpenuhi ketika debt_free benar-benar true (saldo 0).
		cur = 1 if bool(state.get("debt_free", false)) else 0
	else:
		var es: Dictionary = entries()
		if es.has(qid):
			var p_arr: Array = es[qid]["p"]
			cur = int(p_arr[i]) if i < p_arr.size() else 0
	return Vector2i(mini(cur, need), need)


func fraction(q: Dictionary) -> float:
	var objs: Array = q["objectives"]
	if objs.is_empty():
		return 1.0
	var sum_f: float = 0.0
	for i in range(objs.size()):
		var pr: Vector2i = progress(q, i)
		sum_f += clampf(float(pr.x) / float(maxi(1, pr.y)), 0.0, 1.0)
	return sum_f / float(objs.size())


static func _matches(obj: Dictionary, event_name: String, kw: Dictionary) -> bool:
	if str(obj["type"]) != event_name:
		return false
	var ok_kind: String = str(obj["kind"])
	if not ok_kind.is_empty() and ok_kind != str(kw.get("kind", "")):
		return false
	var ok_crop: String = str(obj["crop"])
	if not ok_crop.is_empty() and ok_crop != str(kw.get("crop", "")):
		return false
	var ok_biome: String = str(obj["biome"])
	if not ok_biome.is_empty() and ok_biome != str(kw.get("biome", "")):
		return false
	# Perbaikan L-09: dukung filter memory_id spesifik (mis. q_lantern -> "lantern").
	var ok_mem: String = str(obj.get("memory_id", ""))
	if not ok_mem.is_empty() and ok_mem != str(kw.get("memory_id", "")):
		return false
	return int(kw.get("stars", 3)) >= int(obj["min_stars"])


func notify(event_name: String, amount: int = 1, kw: Dictionary = {}) -> Dictionary:
	var completed: Array[Dictionary] = []
	for item in active():
		var q: Dictionary = item["def"]
		var e: Dictionary = item["entry"]
		var objs: Array = q["objectives"]
		var p_arr: Array = e["p"]
		for i in range(objs.size()):
			if _matches(objs[i], event_name, kw):
				p_arr[i] = mini(int(objs[i]["n"]), int(p_arr[i]) + amount)
		var all_done: bool = true
		for i in range(objs.size()):
			var pr: Vector2i = progress(q, i)
			if pr.x < pr.y:
				all_done = false
				break
		if all_done:
			e["status"] = "done"
			completed.append(q)
	var started: Array[Dictionary] = refresh()
	return {"completed": completed, "started": started}


func recheck() -> Dictionary:
	return notify("noop", 1, {})
