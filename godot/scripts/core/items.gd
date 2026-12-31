class_name ItemSystem
extends RefCounted
## Database item dari items.json dan view inventori di atas Dictionary GameState.

const STAR_MULT: Dictionary = {1: 1.0, 2: 1.25, 3: 1.5}
const PREFIX: String = "item_"

var items: Dictionary = {}   # id -> Dictionary{id, name, kind, buy, sell, desc, icon, crop, variety}
var order: Array[String] = []


func load_from_file(path: String) -> bool:
	items.clear()
	order.clear()
	if not FileAccess.file_exists(path):
		push_error("ItemSystem: file tidak ditemukan: " + path)
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("ItemSystem: format JSON tidak valid: " + path)
		return false
	for key in raw.keys():
		var v: Dictionary = raw[key]
		var id: String = str(key)
		items[id] = {
			"id": id,
			"name": str(v.get("name", id)),
			"kind": str(v.get("kind", "produce")),
			"buy": int(v.get("buy", 0)),
			"sell": int(v.get("sell", 0)),
			"desc": str(v.get("desc", "")),
			"icon": str(v.get("icon", "icon_" + id)),
			"crop": str(v.get("crop", "")),
			"variety": str(v.get("variety", "")),
			"coming_soon": bool(v.get("coming_soon", false)),
			"tech_level": int(v.get("tech_level", 1)),
		}
		order.append(id)
	return true


func has_item(item_id: String) -> bool:
	return items.has(item_id)


func get_item(item_id: String) -> Dictionary:
	return items.get(item_id, {})


func item_name(item_id: String) -> String:
	return str(items[item_id]["name"]) if items.has(item_id) else item_id


func produce_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in order:
		if items[id]["kind"] == "produce":
			out.append(items[id])
	return out


func all_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in order:
		out.append(items[id])
	return out


func is_coming_soon(item_id: String) -> bool:
	if not items.has(item_id):
		return false
	return bool(items[item_id].get("coming_soon", false))


func is_equippable(item_id: String) -> bool:
	if not items.has(item_id):
		return false
	var def: Dictionary = items[item_id]
	if bool(def.get("coming_soon", false)):
		return false
	var k: String = str(def.get("kind", ""))
	return k == "seed" or k == "seedling" or k == "supply"


func bag_defs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in order:
		if not bool(items[id].get("coming_soon", false)):
			out.append(items[id])
	return out


func bag_defs_by_category(cat: String = "all") -> Array[Dictionary]:
	if cat.is_empty() or cat == "all":
		return bag_defs()
	var out: Array[Dictionary] = []
	for id in order:
		var def: Dictionary = items[id]
		if bool(def.get("coming_soon", false)):
			continue
		var k: String = str(def.get("kind", ""))
		if cat == "seed" and k == "seed":
			out.append(def)
		elif cat == "seedling" and k == "seedling":
			out.append(def)
		elif cat == "other" and (k == "produce" or k == "supply"):
			out.append(def)
	return out


class Inventory extends RefCounted:
	var db: ItemSystem
	var state: Dictionary

	func _init(item_db: ItemSystem, game_state: Dictionary) -> void:
		db = item_db
		state = game_state

	func _key(item_id: String, stars: int = 1) -> String:
		return PREFIX + item_id + ("" if stars == 1 else "#%d" % stars)

	func count(item_id: String) -> int:
		var total: int = 0
		for s in [1, 2, 3]:
			total += int(state.get(_key(item_id, s), 0))
		return total

	func breakdown(item_id: String) -> Dictionary:
		return {
			1: int(state.get(_key(item_id, 1), 0)),
			2: int(state.get(_key(item_id, 2), 0)),
			3: int(state.get(_key(item_id, 3), 0)),
		}

	func add(item_id: String, amount: int = 1, stars: int = 1) -> int:
		var k: String = _key(item_id, clampi(stars, 1, 3))
		var nv: int = int(state.get(k, 0)) + amount
		state[k] = nv
		return nv

	func remove(item_id: String, amount: int = 1) -> bool:
		if count(item_id) < amount:
			return false
		var left: int = amount
		for s in [1, 2, 3]:
			var k: String = _key(item_id, s)
			var have: int = int(state.get(k, 0))
			var take: int = mini(have, left)
			if take > 0:
				state[k] = have - take
				left -= take
			if left <= 0:
				break
		return true

	func gold() -> int:
		return int(state.get("gold", 0))

	func buy(item_id: String, amount: int = 1) -> bool:
		# Perbaikan M-06: harga beli selalu bersumber dari ItemDB (items.json).
		if not db.has_item(item_id) or amount <= 0:
			return false
		var def: Dictionary = db.get_item(item_id)
		if bool(def.get("coming_soon", false)):
			return false
		var unit_price: int = int(def["buy"])
		if unit_price <= 0:
			return false
		var total_cost: int = unit_price * amount
		var cur_gold: int = gold()
		if cur_gold < total_cost:
			return false
		state["gold"] = cur_gold - total_cost
		add(item_id, amount, 1)
		return true

	func sell_all_produce(drought_bonus: float = 0.0, shared_bonus: float = 0.0) -> Dictionary:
		var base: int = 0
		for item in db.produce_defs():
			var id: String = item["id"]
			var sell_price: int = int(item["sell"])
			var bd: Dictionary = breakdown(id)
			for s in [1, 2, 3]:
				var n: int = int(bd[s])
				if n > 0:
					base += n * roundi(float(sell_price) * float(STAR_MULT[s]))
					state[_key(id, s)] = 0
		var b_drought: int = roundi(float(base) * drought_bonus) if base > 0 and drought_bonus > 0.0 else 0
		var b_shared: int = roundi(float(base) * shared_bonus) if base > 0 and shared_bonus > 0.0 else 0
		var total: int = base + b_drought + b_shared
		state["gold"] = gold() + total
		return {
			"base": base,
			"drought_bonus": b_drought,
			"shared_bonus": b_shared,
			"total": total,
		}
