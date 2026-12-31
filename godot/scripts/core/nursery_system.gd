class_name NurserySystem
extends RefCounted
## Sistem persemaian bibit (baki/bedengan terpisah dengan 3 tingkat upgrade).
## Benih tumbuh 1-2 malam dengan bonus daya kecambah +15%, lalu dipanen menjadi item `seedling`.

const STATE_KEY: String = "seed_nursery"
const GERMINATION_BONUS: float = 0.15

const TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Baki Semai Kayu", "capacity": 6, "upgrade_cost": 120},
	{"level": 2, "name": "Bedengan Bambu", "capacity": 12, "upgrade_cost": 320},
	{"level": 3, "name": "Rumah Semai Mini", "capacity": 18, "upgrade_cost": 0},
]

var state: Dictionary


func _init(game_state: Dictionary) -> void:
	state = game_state
	_ensure()


func _ensure() -> Dictionary:
	if not state.has(STATE_KEY) or typeof(state[STATE_KEY]) != TYPE_DICTIONARY:
		state[STATE_KEY] = {"level": 1, "slots": []}
	var st: Dictionary = state[STATE_KEY]
	var lv: int = clampi(int(st.get("level", 1)), 1, TIERS.size())
	st["level"] = lv
	var cap: int = int(TIERS[lv - 1]["capacity"])
	if not st.has("slots") or typeof(st["slots"]) != TYPE_ARRAY:
		st["slots"] = []
	var arr: Array = st["slots"]
	while arr.size() < cap:
		arr.append({})
	if arr.size() > cap:
		arr.resize(cap)
	for i in range(arr.size()):
		if typeof(arr[i]) != TYPE_DICTIONARY:
			arr[i] = {}
	return st


static func need_days_for(crop_id: String) -> int:
	return 2 if crop_id == "tomato" else 1


func level() -> int:
	return int(_ensure()["level"])


func tier_info() -> Dictionary:
	return TIERS[level() - 1]


func next_tier_info() -> Dictionary:
	var lv: int = level()
	if lv >= TIERS.size():
		return {}
	return TIERS[lv]


func capacity() -> int:
	return int(tier_info()["capacity"])


func slots() -> Array:
	return _ensure()["slots"]


func is_slot_empty(slot: Variant) -> bool:
	return typeof(slot) != TYPE_DICTIONARY or (slot as Dictionary).is_empty() or not (slot as Dictionary).has("crop")


func sow(inv: ItemSystem.Inventory, crop_id: String, variety_id: String) -> Dictionary:
	var var_id: String = variety_id if not variety_id.is_empty() else "reguler"
	var seed_id: String = SeedCatalog.seed_id_for(crop_id, var_id)
	if inv == null or inv.count(seed_id) <= 0:
		return {"ok": false, "message": "Benih %s tidak cukup di Tas." % seed_id}
	var arr: Array = slots()
	var free_idx: int = -1
	for i in range(arr.size()):
		if is_slot_empty(arr[i]):
			free_idx = i
			break
	if free_idx == -1:
		return {"ok": false, "message": "Baki semai penuh! Panen bibit siap pindah atau upgrade baki."}
	if not inv.remove(seed_id, 1):
		return {"ok": false, "message": "Gagal mengambil benih dari Tas."}
	var need: int = need_days_for(crop_id)
	arr[free_idx] = {
		"crop": crop_id,
		"variety": var_id,
		"days": 0,
		"need_days": need,
		"watered": false,
		"ready": false,
		"failed": false,
	}
	return {
		"ok": true,
		"slot": free_idx,
		"seed_id": seed_id,
		"crop": crop_id,
		"variety": var_id,
		"need_days": need,
		"message": "Disemai di slot #%d (matang %d malam). Jangan lupa disiram!" % [free_idx + 1, need],
	}


func water_slot(idx: int, water_state: Dictionary) -> Dictionary:
	var arr: Array = slots()
	if idx < 0 or idx >= arr.size() or is_slot_empty(arr[idx]):
		return {"ok": false, "message": "Slot semai kosong."}
	var sl: Dictionary = arr[idx]
	if bool(sl.get("ready", false)) or bool(sl.get("failed", false)):
		return {"ok": false, "message": "Slot ini tidak perlu disiram."}
	if bool(sl.get("watered", false)):
		return {"ok": false, "message": "Slot #%d sudah disiram hari ini." % (idx + 1)}
	var use_ws: bool = water_state.has("water_supply")
	if use_ws and int(water_state.get("water_supply", 0)) < 1:
		return {"ok": false, "message": "Stok air habis! Ambil air di sumur desa atau panel Lahan (L)."}
	if use_ws:
		water_state["water_supply"] = int(water_state["water_supply"]) - 1
	sl["watered"] = true
	return {"ok": true, "slot": idx, "message": "Slot semai #%d disiram (-1 air)." % (idx + 1)}


func water_all(water_state: Dictionary) -> Dictionary:
	var arr: Array = slots()
	var watered_n: int = 0
	var out_of_water: bool = false
	var use_ws: bool = water_state.has("water_supply")
	for i in range(arr.size()):
		if is_slot_empty(arr[i]):
			continue
		var sl: Dictionary = arr[i]
		if bool(sl.get("ready", false)) or bool(sl.get("failed", false)) or bool(sl.get("watered", false)):
			continue
		if use_ws and int(water_state.get("water_supply", 0)) < 1:
			out_of_water = true
			break
		if use_ws:
			water_state["water_supply"] = int(water_state["water_supply"]) - 1
		sl["watered"] = true
		watered_n += 1
	if watered_n == 0:
		if out_of_water:
			return {"ok": false, "count": 0, "message": "Stok air habis! Isi ulang dulu."}
		return {"ok": false, "count": 0, "message": "Semua slot aktif sudah tersiram."}
	var msg: String = "%d slot semai disiram (-%d air)." % [watered_n, watered_n]
	if out_of_water:
		msg += " (Sebagian tertunda, air habis.)"
	return {"ok": true, "count": watered_n, "message": msg}


func water_all_rain() -> int:
	var arr: Array = slots()
	var cnt: int = 0
	for i in range(arr.size()):
		if is_slot_empty(arr[i]):
			continue
		var sl: Dictionary = arr[i]
		if bool(sl.get("ready", false)) or bool(sl.get("failed", false)):
			continue
		sl["watered"] = true
		cnt += 1
	return cnt


func end_day(day_seed: int, season: String, weather: String, catalog: SeedCatalog, storage: SeedStorage = null) -> Dictionary:
	var arr: Array = slots()
	var ready_new: int = 0
	var failed_new: int = 0
	var grown: int = 0
	var is_rain: bool = (weather == "rain")
	for i in range(arr.size()):
		if is_slot_empty(arr[i]):
			continue
		var sl: Dictionary = arr[i]
		if bool(sl.get("ready", false)) or bool(sl.get("failed", false)):
			sl["watered"] = false
			continue
		if is_rain:
			sl["watered"] = true
		if bool(sl.get("watered", false)):
			var crop_id: String = str(sl.get("crop", "turnip"))
			var var_id: String = str(sl.get("variety", "reguler"))
			var cur_days: int = int(sl.get("days", 0))
			var need: int = int(sl.get("need_days", need_days_for(crop_id)))
			if cur_days == 0 and catalog != null:
				var sid: String = SeedCatalog.seed_id_for(crop_id, var_id)
				var fresh: float = storage.freshness_of(sid) if storage != null else 100.0
				var eff_rate: float = clampf(catalog.effective_germination(crop_id, var_id, season, "gembur", fresh) + GERMINATION_BONUS, 0.25, 1.0)
				var rseed: int = (day_seed * 73856093) ^ ((i + 1) * 19349663) ^ 0x51A7
				if not catalog.roll_germination_rate(eff_rate, rseed):
					sl["failed"] = true
					sl["watered"] = false
					failed_new += 1
					continue
			cur_days += 1
			sl["days"] = cur_days
			grown += 1
			if cur_days >= need:
				sl["ready"] = true
				ready_new += 1
		sl["watered"] = false
	return {"ready_new": ready_new, "failed_new": failed_new, "grown": grown}


func collect_slot(idx: int, inv: ItemSystem.Inventory) -> Dictionary:
	var arr: Array = slots()
	if idx < 0 or idx >= arr.size() or is_slot_empty(arr[idx]):
		return {"ok": false, "message": "Slot semai kosong."}
	var sl: Dictionary = arr[idx]
	if not bool(sl.get("ready", false)):
		return {"ok": false, "message": "Bibit belum siap dipindah."}
	var crop_id: String = str(sl["crop"])
	var var_id: String = str(sl.get("variety", "reguler"))
	var seedling_id: String = SeedCatalog.seedling_id_for(crop_id, var_id)
	if inv != null:
		inv.add(seedling_id, 1, 1)
	arr[idx] = {}
	return {
		"ok": true,
		"seedling_id": seedling_id,
		"crop": crop_id,
		"variety": var_id,
		"message": "Dipanen: %s (siap tanam pindah)." % (inv.db.item_name(seedling_id) if inv != null else seedling_id),
	}


func collect_all_ready(inv: ItemSystem.Inventory) -> Dictionary:
	var arr: Array = slots()
	var got: int = 0
	var last_id: String = ""
	for i in range(arr.size()):
		if is_slot_empty(arr[i]):
			continue
		if bool((arr[i] as Dictionary).get("ready", false)):
			var r: Dictionary = collect_slot(i, inv)
			if bool(r["ok"]):
				got += 1
				last_id = str(r["seedling_id"])
	if got == 0:
		return {"ok": false, "count": 0, "last_id": "", "message": "Belum ada bibit siap pindah."}
	return {"ok": true, "count": got, "last_id": last_id, "message": "%d bibit siap pindah dipanen ke Tas!" % got}


func clear_slot(idx: int) -> bool:
	var arr: Array = slots()
	if idx < 0 or idx >= arr.size() or is_slot_empty(arr[idx]):
		return false
	arr[idx] = {}
	return true


func upgrade(inv: ItemSystem.Inventory) -> Dictionary:
	var nxt: Dictionary = next_tier_info()
	if nxt.is_empty():
		return {"ok": false, "message": "Bedengan semai sudah tingkat maksimal."}
	var cost: int = int(tier_info()["upgrade_cost"])
	if inv == null or inv.gold() < cost:
		return {"ok": false, "message": "Keping emas kurang (%d dibutuhkan)." % cost}
	inv.state["gold"] = inv.gold() - cost
	_ensure()["level"] = int(nxt["level"])
	_ensure()
	return {
		"ok": true,
		"level": int(nxt["level"]),
		"name": str(nxt["name"]),
		"capacity": int(nxt["capacity"]),
		"cost": cost,
		"message": "Persemaian naik ke %s (%d slot)!" % [str(nxt["name"]), int(nxt["capacity"])],
	}


func summary() -> Dictionary:
	var arr: Array = slots()
	var used: int = 0
	var ready: int = 0
	var growing: int = 0
	var unwatered: int = 0
	var failed: int = 0
	for s in arr:
		if is_slot_empty(s):
			continue
		used += 1
		var sl: Dictionary = s
		if bool(sl.get("failed", false)):
			failed += 1
		elif bool(sl.get("ready", false)):
			ready += 1
		else:
			growing += 1
			if not bool(sl.get("watered", false)):
				unwatered += 1
	var ti: Dictionary = tier_info()
	return {
		"level": int(ti["level"]),
		"name": str(ti["name"]),
		"used": used,
		"capacity": int(ti["capacity"]),
		"ready": ready,
		"growing": growing,
		"unwatered": unwatered,
		"failed": failed,
	}
