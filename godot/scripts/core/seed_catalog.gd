class_name SeedCatalog
extends RefCounted
## Katalog bibit, klasifikasi komoditas pertanian, 4 varietas (lokal/reguler/unggul/premium),
## grade kualitas, tingkat perkecambahan, potensi hasil, ketahanan hama/penyakit,
## kebutuhan air & nutrisi, serta kesesuaian musim dan kondisi tanah.

const VARIETY_ORDER: Array[String] = ["lokal", "reguler", "unggul", "premium"]

var classifications: Array[Dictionary] = []
var soils: Dictionary = {}              # soil_id -> Dictionary
var varieties: Dictionary = {}          # variety_id -> Dictionary
var commodities: Dictionary = {}        # crop_id -> Dictionary
var commodity_order: Array[String] = []
var entries: Dictionary = {}            # seed_id -> Dictionary (gabungan lengkap)


static func seed_id_for(crop_id: String, variety_id: String) -> String:
	if variety_id.is_empty() or variety_id == "reguler":
		return "%s_seed" % crop_id
	return "%s_seed_%s" % [crop_id, variety_id]


static func seedling_id_for(crop_id: String, variety_id: String) -> String:
	if variety_id.is_empty() or variety_id == "reguler":
		return "%s_seedling" % crop_id
	return "%s_seedling_%s" % [crop_id, variety_id]


func load_from_file(path: String) -> bool:
	classifications.clear()
	soils.clear()
	varieties.clear()
	commodities.clear()
	commodity_order.clear()
	entries.clear()
	if not FileAccess.file_exists(path):
		push_error("SeedCatalog: file tidak ditemukan: " + path)
		return false
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		push_error("SeedCatalog: format JSON tidak valid: " + path)
		return false

	for cl in raw.get("classifications", []):
		if typeof(cl) == TYPE_DICTIONARY:
			classifications.append({
				"id": str(cl.get("id", "")),
				"name": str(cl.get("name", "")),
				"desc": str(cl.get("desc", "")),
			})

	var raw_soils: Dictionary = raw.get("soils", {})
	for sk in raw_soils.keys():
		var sd: Dictionary = raw_soils[sk]
		soils[str(sk)] = {
			"id": str(sd.get("id", sk)),
			"name": str(sd.get("name", sk)),
			"base_fertility": clampi(int(sd.get("base_fertility", 75)), 0, 100),
			"desc": str(sd.get("desc", "")),
		}

	var raw_vars: Dictionary = raw.get("varieties", {})
	for vid in VARIETY_ORDER:
		if not raw_vars.has(vid):
			continue
		var v: Dictionary = raw_vars[vid]
		var hex_col: String = str(v.get("color", "#FFFFFF"))
		varieties[vid] = {
			"id": vid,
			"name": str(v.get("name", vid)),
			"grade": str(v.get("grade", "B")),
			"quality_score": int(v.get("quality_score", 80)),
			"quality_label": str(v.get("quality_label", "Baik")),
			"germination_rate": clampf(float(v.get("germination_rate", 1.0)), 0.0, 1.0),
			"yield_min": maxi(1, int(v.get("yield_min", 1))),
			"yield_max": maxi(1, int(v.get("yield_max", 1))),
			"min_stars": clampi(int(v.get("min_stars", 1)), 1, 3),
			"star_bonus": maxi(0, int(v.get("star_bonus", 0))),
			"pest_resistance": clampf(float(v.get("pest_resistance", 0.65)), 0.0, 1.0),
			"disease_resistance": clampf(float(v.get("disease_resistance", 0.70)), 0.0, 1.0),
			"water_need": maxi(1, int(v.get("water_need", 1))),
			"water_label": str(v.get("water_label", "Sedang")),
			"nutrient_need": clampi(int(v.get("nutrient_need", 2)), 1, 5),
			"nutrient_label": str(v.get("nutrient_label", "Sedang")),
			"min_fertility": clampi(int(v.get("min_fertility", 50)), 0, 100),
			"color_hex": hex_col,
			"color": Color.html(hex_col),
			"desc": str(v.get("desc", "")),
		}

	var raw_comms: Dictionary = raw.get("commodities", {})
	for cid_key in raw_comms.keys():
		var cid: String = str(cid_key)
		var c: Dictionary = raw_comms[cid_key]
		var prices_d: Dictionary = {}
		var raw_prices: Dictionary = c.get("prices", {})
		for vid in VARIETY_ORDER:
			if raw_prices.has(vid):
				prices_d[vid] = int(raw_prices[vid])
		var rg: Variant = c.get("regrow_days", null)
		var ideal_s: Array[String] = []
		for s in c.get("ideal_seasons", []):
			ideal_s.append(str(s))
		var tol_s: Array[String] = []
		for s in c.get("tolerable_seasons", []):
			tol_s.append(str(s))
		var ideal_soil: Array[String] = []
		for sl in c.get("ideal_soils", []):
			ideal_soil.append(str(sl))
		var tol_soil: Array[String] = []
		for sl in c.get("tolerable_soils", []):
			tol_soil.append(str(sl))

		commodities[cid] = {
			"id": cid,
			"name": str(c.get("name", cid)),
			"scientific": str(c.get("scientific", "")),
			"classification_id": str(c.get("classification_id", "")),
			"sub_classification": str(c.get("sub_classification", "")),
			"produce": str(c.get("produce", cid)),
			"icon": str(c.get("icon", "icon_" + cid)),
			"seed_icon": str(c.get("seed_icon", "icon_%s_seed" % cid)),
			"base_sell": int(c.get("base_sell", 0)),
			"cycle_days": int(c.get("cycle_days", 1)),
			"regrow_days": null if rg == null else int(rg),
			"ideal_seasons": ideal_s,
			"tolerable_seasons": tol_s,
			"ideal_soils": ideal_soil,
			"tolerable_soils": tol_soil,
			"desc": str(c.get("desc", "")),
			"prices": prices_d,
		}
		commodity_order.append(cid)

		for vid in VARIETY_ORDER:
			if not varieties.has(vid) or not prices_d.has(vid):
				continue
			var vdef: Dictionary = varieties[vid]
			var cdef: Dictionary = commodities[cid]
			var sid: String = seed_id_for(cid, vid)
			entries[sid] = {
				"seed_id": sid,
				"crop_id": cid,
				"variety_id": vid,
				"commodity_name": cdef["name"],
				"scientific": cdef["scientific"],
				"classification_id": cdef["classification_id"],
				"classification_name": classification_name(cdef["classification_id"]),
				"sub_classification": cdef["sub_classification"],
				"variety_name": vdef["name"],
				"grade": vdef["grade"],
				"quality_score": vdef["quality_score"],
				"quality_label": vdef["quality_label"],
				"germination_rate": vdef["germination_rate"],
				"yield_min": vdef["yield_min"],
				"yield_max": vdef["yield_max"],
				"min_stars": vdef["min_stars"],
				"star_bonus": vdef["star_bonus"],
				"pest_resistance": vdef["pest_resistance"],
				"disease_resistance": vdef["disease_resistance"],
				"water_need": vdef["water_need"],
				"water_label": vdef["water_label"],
				"nutrient_need": vdef["nutrient_need"],
				"nutrient_label": vdef["nutrient_label"],
				"min_fertility": vdef["min_fertility"],
				"ideal_seasons": cdef["ideal_seasons"],
				"tolerable_seasons": cdef["tolerable_seasons"],
				"ideal_soils": cdef["ideal_soils"],
				"tolerable_soils": cdef["tolerable_soils"],
				"price": int(prices_d[vid]),
				"icon": cdef["seed_icon"],
				"color": vdef["color"],
				"desc": vdef["desc"],
			}
	return true


func get_entry(seed_id: String) -> Dictionary:
	return entries.get(seed_id, {})


func get_entry_for(crop_id: String, variety_id: String) -> Dictionary:
	return entries.get(seed_id_for(crop_id, variety_id), {})


func get_variety(variety_id: String) -> Dictionary:
	return varieties.get(variety_id, varieties.get("reguler", {}))


func get_commodity(crop_id: String) -> Dictionary:
	return commodities.get(crop_id, {})


func classification_of(crop_id: String) -> String:
	var c: Dictionary = get_commodity(crop_id)
	return str(c.get("classification_id", ""))


func get_entry_for_item(item_id: String) -> Dictionary:
	if entries.has(item_id):
		return entries[item_id]
	if item_id.contains("_seedling"):
		var parts: PackedStringArray = item_id.split("_seedling")
		var crop_id: String = parts[0]
		var rest: String = parts[1] if parts.size() > 1 else ""
		var var_id: String = "reguler"
		if rest.begins_with("_") and rest.length() > 1:
			var_id = rest.substr(1)
		return get_entry_for(crop_id, var_id)
	return {}


func classification_name(class_id: String) -> String:
	for cl in classifications:
		if str(cl["id"]) == class_id:
			return str(cl["name"])
	return class_id


func soil_name(soil_id: String) -> String:
	if soils.has(soil_id):
		return str(soils[soil_id]["name"])
	return soil_id


func soil_base_fertility(soil_id: String) -> int:
	if soils.has(soil_id):
		return int(soils[soil_id]["base_fertility"])
	return 75


func commodities_by_classification(class_id: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cid in commodity_order:
		var cdef: Dictionary = commodities[cid]
		if class_id.is_empty() or class_id == "all" or str(cdef["classification_id"]) == class_id:
			out.append(cdef)
	return out


func variety_color(variety_id: String) -> Color:
	if varieties.has(variety_id):
		return varieties[variety_id]["color"]
	return Color.WHITE


func apply_variety_quality(variety_id: String, base_stars: int) -> int:
	var v: Dictionary = get_variety(variety_id)
	if v.is_empty():
		return clampi(base_stars, 1, 3)
	var min_s: int = int(v["min_stars"])
	var bonus_s: int = int(v["star_bonus"])
	return clampi(maxi(base_stars + bonus_s, min_s), 1, 3)


func yield_label(variety_id: String) -> String:
	var v: Dictionary = get_variety(variety_id)
	if v.is_empty():
		return "1"
	var mn: int = int(v["yield_min"])
	var mx: int = int(v["yield_max"])
	return str(mn) if mn == mx else "%d-%d" % [mn, mx]


func quality_effect_label(variety_id: String) -> String:
	var v: Dictionary = get_variety(variety_id)
	if v.is_empty():
		return "1-3*"
	var min_s: int = int(v["min_stars"])
	var bonus_s: int = int(v["star_bonus"])
	if bonus_s > 0:
		return "+%d* (min %d*)" % [bonus_s, min_s]
	if min_s > 1:
		return "Min %d*" % min_s
	return "1-3*"


func resistance_label(rate: float) -> String:
	if rate >= 0.90:
		return "Sangat Tinggi"
	if rate >= 0.80:
		return "Tinggi"
	if rate >= 0.60:
		return "Sedang"
	return "Rendah"


func season_suitability(crop_id: String, season: String) -> Dictionary:
	var c: Dictionary = get_commodity(crop_id)
	if c.is_empty():
		return {"level": "sedang", "label": "Sedang", "germ_mod": 0.0, "extra_days": 0}
	if season in (c["ideal_seasons"] as Array):
		return {"level": "optimal", "label": "Cocok", "germ_mod": 0.10, "extra_days": 0}
	if season in (c["tolerable_seasons"] as Array):
		return {"level": "sedang", "label": "Sedang", "germ_mod": 0.0, "extra_days": 0}
	return {"level": "kurang", "label": "Kurang", "germ_mod": -0.15, "extra_days": 1}


func soil_suitability(crop_id: String, soil_id: String) -> Dictionary:
	var c: Dictionary = get_commodity(crop_id)
	if c.is_empty():
		return {"level": "sedang", "label": "Sedang", "germ_mod": 0.0, "yield_mod": 0}
	if soil_id in (c["ideal_soils"] as Array):
		return {"level": "optimal", "label": "Cocok", "germ_mod": 0.05, "yield_mod": 0}
	if soil_id in (c["tolerable_soils"] as Array):
		return {"level": "sedang", "label": "Sedang", "germ_mod": 0.0, "yield_mod": 0}
	return {"level": "kurang", "label": "Kurang", "germ_mod": -0.10, "yield_mod": -1}


func effective_germination(crop_id: String, variety_id: String, season: String = "Semi", soil_id: String = "gembur", freshness: float = 100.0) -> float:
	var v: Dictionary = get_variety(variety_id)
	var base_rate: float = float(v.get("germination_rate", 1.0))
	var fresh_mult: float = 0.70 + 0.30 * (clampf(freshness, 50.0, 100.0) / 100.0)
	var s_mod: float = float(season_suitability(crop_id, season)["germ_mod"])
	var soil_mod: float = float(soil_suitability(crop_id, soil_id)["germ_mod"])
	return clampf(base_rate * fresh_mult + s_mod + soil_mod, 0.15, 1.0)


func roll_germination(variety_id: String, roll_seed: int) -> bool:
	var v: Dictionary = get_variety(variety_id)
	var rate: float = float(v.get("germination_rate", 1.0))
	return roll_germination_rate(rate, roll_seed)


func roll_germination_rate(eff_rate: float, roll_seed: int) -> bool:
	if eff_rate >= 1.0:
		return true
	if eff_rate <= 0.0:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	return rng.randf() < eff_rate


func roll_outbreak(variety_id: String, season: String, weather: String, roll_seed: int) -> String:
	return roll_outbreak_adjusted(variety_id, season, weather, roll_seed, 0.0)


func roll_outbreak_adjusted(variety_id: String, season: String, weather: String, roll_seed: int, risk_delta: float = 0.0) -> String:
	var v: Dictionary = get_variety(variety_id)
	if v.is_empty():
		return ""
	var p_res: float = float(v.get("pest_resistance", 0.65))
	var d_res: float = float(v.get("disease_resistance", 0.70))
	var scale_m: float = maxf(0.15, 1.0 + risk_delta)
	var pest_chance: float = clampf((1.0 - p_res) * (0.28 if (season == "Panas" or season == "Semi") else 0.14) * scale_m, 0.0, 0.65)
	var disease_chance: float = clampf((1.0 - d_res) * (0.28 if (weather == "rain" or season == "Gugur" or season == "Dingin") else 0.14) * scale_m, 0.0, 0.65)
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	var r: float = rng.randf()
	if r < pest_chance:
		return "pest"
	if r < pest_chance + disease_chance:
		return "disease"
	return ""


func roll_yield(variety_id: String, roll_seed: int) -> int:
	return roll_yield_adjusted(variety_id, roll_seed, 0, false)


func roll_yield_adjusted(variety_id: String, roll_seed: int, soil_mod: int = 0, low_fertility: bool = false) -> int:
	var v: Dictionary = get_variety(variety_id)
	var mn: int = int(v.get("yield_min", 1))
	var mx: int = maxi(mn, int(v.get("yield_max", 1)) + soil_mod)
	if low_fertility:
		return mn
	if mx <= mn:
		return mn
	var rng := RandomNumberGenerator.new()
	rng.seed = roll_seed
	return rng.randi_range(mn, mx)
