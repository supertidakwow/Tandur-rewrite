class_name SeedStorage
extends RefCounted
## Sistem penyimpanan dan stok bibit (kapasitas bertingkat, kesegaran, dan upgrade).

const STATE_KEY: String = "seed_storage"
const MIN_FRESHNESS: float = 50.0

const TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Kotak Bibit", "capacity": 40, "decay": 3.0, "upgrade_cost": 150},
	{"level": 2, "name": "Rak Kayu", "capacity": 80, "decay": 1.5, "upgrade_cost": 400},
	{"level": 3, "name": "Lumbung Sejuk", "capacity": 150, "decay": 0.5, "upgrade_cost": 0},
]

var state: Dictionary


func _init(game_state: Dictionary) -> void:
	state = game_state
	_ensure()


func _ensure() -> Dictionary:
	if not state.has(STATE_KEY) or typeof(state[STATE_KEY]) != TYPE_DICTIONARY:
		state[STATE_KEY] = {"level": 1, "freshness": {}}
	var st: Dictionary = state[STATE_KEY]
	if not st.has("level"):
		st["level"] = 1
	if not st.has("freshness") or typeof(st["freshness"]) != TYPE_DICTIONARY:
		st["freshness"] = {}
	return st


func level() -> int:
	return clampi(int(_ensure()["level"]), 1, TIERS.size())


func tier_info() -> Dictionary:
	return TIERS[level() - 1]


func next_tier_info() -> Dictionary:
	var lv: int = level()
	if lv >= TIERS.size():
		return {}
	return TIERS[lv]


func capacity() -> int:
	return int(tier_info()["capacity"])


func total_stored(inv: ItemSystem.Inventory, catalog: SeedCatalog) -> int:
	if inv == null or catalog == null:
		return 0
	var total: int = 0
	for sid in catalog.entries.keys():
		total += inv.count(str(sid))
	return total


func free_space(inv: ItemSystem.Inventory, catalog: SeedCatalog) -> int:
	return maxi(0, capacity() - total_stored(inv, catalog))


func can_store(inv: ItemSystem.Inventory, catalog: SeedCatalog, qty: int) -> bool:
	return qty > 0 and free_space(inv, catalog) >= qty


func freshness_of(seed_id: String) -> float:
	var fr: Dictionary = _ensure()["freshness"]
	if not fr.has(seed_id):
		return 100.0
	return clampf(float(fr[seed_id]), MIN_FRESHNESS, 100.0)


func record_added(seed_id: String, prev_count: int, added_qty: int) -> void:
	if added_qty <= 0:
		return
	var fr: Dictionary = _ensure()["freshness"]
	var old_f: float = freshness_of(seed_id) if prev_count > 0 else 100.0
	var total_n: float = float(maxi(0, prev_count) + added_qty)
	var mixed: float = (float(maxi(0, prev_count)) * old_f + float(added_qty) * 100.0) / total_n
	fr[seed_id] = clampf(mixed, MIN_FRESHNESS, 100.0)


func age_day(inv: ItemSystem.Inventory, catalog: SeedCatalog) -> int:
	if inv == null or catalog == null:
		return 0
	var fr: Dictionary = _ensure()["freshness"]
	var dec: float = float(tier_info()["decay"])
	var aged_count: int = 0
	for sid_v in catalog.entries.keys():
		var sid: String = str(sid_v)
		if inv.count(sid) > 0:
			var cur: float = freshness_of(sid)
			var nxt: float = maxf(MIN_FRESHNESS, cur - dec)
			fr[sid] = nxt
			if nxt < cur:
				aged_count += 1
		elif fr.has(sid):
			fr[sid] = 100.0
	return aged_count


static func stock_status(count: int) -> String:
	if count <= 0:
		return "Habis"
	if count <= 2:
		return "Menipis"
	return "Aman"


func total_asset_value(inv: ItemSystem.Inventory, catalog: SeedCatalog) -> int:
	if inv == null or catalog == null:
		return 0
	var total: int = 0
	for sid_v in catalog.entries.keys():
		var sid: String = str(sid_v)
		var c: int = inv.count(sid)
		if c > 0:
			total += c * int(catalog.entries[sid]["price"])
	return total


func upgrade(inv: ItemSystem.Inventory) -> Dictionary:
	var nxt: Dictionary = next_tier_info()
	if nxt.is_empty():
		return {"ok": false, "message": "Penyimpanan sudah tingkat maksimal."}
	var cost: int = int(tier_info()["upgrade_cost"])
	if inv.gold() < cost:
		return {"ok": false, "message": "Keping emas kurang (%d dibutuhkan)." % cost}
	inv.state["gold"] = inv.gold() - cost
	_ensure()["level"] = int(nxt["level"])
	return {
		"ok": true,
		"level": int(nxt["level"]),
		"name": str(nxt["name"]),
		"capacity": int(nxt["capacity"]),
		"cost": cost,
		"message": "Penyimpanan naik ke %s (%d kapasitas)!" % [str(nxt["name"]), int(nxt["capacity"])],
	}
