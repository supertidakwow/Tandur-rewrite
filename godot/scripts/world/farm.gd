class_name FarmField
extends RefCounted
## Aturan bertani & manajemen lahan lengkap:
## pengolahan 2 tahap, kelembapan, pH, nutrisi N/P/K, irigasi & drainase (+),
## gulma, pemulihan bera/mulsa, rotasi vs monokultur, hama/penyakit, musim/tanah, dan panen.

const ORTHO_DIRS: Array[Vector2i] = [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const NPK_CROP_WEIGHTS: Dictionary = {
	"turnip": [1.0, 1.2, 1.2],
	"carrot": [0.9, 1.1, 1.4],
	"tomato": [1.3, 1.0, 1.3],
}

var map_data: MapData
var crops: Dictionary = {}   # id -> Dictionary{id, name, seed, produce, stage_days, regrow_days, final_stage}
var plots: Dictionary = {}   # Vector2i -> Dictionary (soil & crop state)
var seed_catalog: SeedCatalog = null
var last_end_day_report: Dictionary = {
	"grown": 0,
	"germinated": 0,
	"failed_germination": 0,
	"outbreaks": 0,
	"water_deficit": 0,
	"irrigated": 0,
	"weeds_sprouted": 0,
	"waterlogged": 0,
	"withered": 0,
	"transplant_withered": 0,
	"overcrowded_withered": 0,
	"depth_failed": 0,
	"stressed": 0,
}


func _init(tmap: MapData, crop_defs: Dictionary, catalog: SeedCatalog = null) -> void:
	map_data = tmap
	crops = crop_defs
	seed_catalog = catalog


static func soil_type_at(x: int, y: int) -> String:
	if x <= 15 or ((x + y) % 7 == 0):
		return "humus"
	if x >= 21 or ((x * 3 + y) % 9 == 0):
		return "berpasir"
	return "gembur"


static func default_moisture_for(soil: String) -> int:
	if soil == "humus":
		return 55
	if soil == "berpasir":
		return 35
	return 45


static func default_ph_for(soil: String) -> float:
	if soil == "humus":
		return 6.2
	if soil == "berpasir":
		return 7.2
	return 6.5


static func ph_status(ph: float) -> String:
	if ph < 5.5:
		return "Sangat Masam"
	if ph < 6.0:
		return "Masam"
	if ph <= 7.0:
		return "Ideal"
	if ph <= 7.6:
		return "Agak Basa"
	return "Basa"


static func sync_fertility(p: Dictionary) -> int:
	var n: int = clampi(int(p.get("nut_n", p.get("soil_fertility", 75))), 0, 100)
	var phos: int = clampi(int(p.get("nut_p", p.get("soil_fertility", 75))), 0, 100)
	var k: int = clampi(int(p.get("nut_k", p.get("soil_fertility", 75))), 0, 100)
	p["nut_n"] = n
	p["nut_p"] = phos
	p["nut_k"] = k
	var avg: int = roundi(float(n + phos + k) / 3.0)
	p["soil_fertility"] = avg
	return avg


static func load_crops(path: String) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(path):
		return out
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for cid in raw.keys():
		var v: Dictionary = raw[cid]
		var sd_arr: Array[int] = []
		for d in v.get("stage_days", []):
			sd_arr.append(int(d))
		var rg: Variant = v.get("regrow_days", null)
		out[str(cid)] = {
			"id": str(cid),
			"name": str(v.get("name", cid)),
			"seed": str(v.get("seed", str(cid) + "_seed")),
			"produce": str(v.get("produce", cid)),
			"stage_days": sd_arr,
			"final_stage": sd_arr.size(),
			"regrow_days": null if rg == null else int(rg),
		}
	return out


func is_farmable(x: int, y: int) -> bool:
	return map_data.kind_at(x, y) == "farmland" and not map_data.blockers.has(Vector2i(x, y))


func is_ripe(x: int, y: int) -> bool:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return false
	var p: Dictionary = plots[key]
	var crop_id: Variant = p["crop"]
	if crop_id == null or not crops.has(crop_id):
		return false
	return int(p["stage"]) >= int(crops[crop_id]["final_stage"])


func water_need_for(plot: Dictionary) -> int:
	if seed_catalog == null or plot.get("crop") == null:
		return 1
	var vdef: Dictionary = seed_catalog.get_variety(str(plot.get("variety", "reguler")))
	return maxi(1, int(vdef.get("water_need", 1)))


func _default_fertility(x: int, y: int) -> int:
	var s_type: String = soil_type_at(x, y)
	if seed_catalog != null:
		return seed_catalog.soil_base_fertility(s_type)
	return 90 if s_type == "humus" else (60 if s_type == "berpasir" else 75)


func _ensure_land_fields(p: Dictionary, x: int, y: int) -> void:
	var s_type: String = soil_type_at(x, y)
	var def_f: int = int(p.get("soil_fertility", _default_fertility(x, y)))
	if not p.has("till_stage"):
		p["till_stage"] = 1
	if not p.has("moisture"):
		p["moisture"] = default_moisture_for(s_type)
	if not p.has("soil_ph"):
		p["soil_ph"] = default_ph_for(s_type)
	if not p.has("nut_n"):
		p["nut_n"] = def_f
	if not p.has("nut_p"):
		p["nut_p"] = def_f
	if not p.has("nut_k"):
		p["nut_k"] = def_f
	sync_fertility(p)
	if not p.has("has_irrigation"):
		p["has_irrigation"] = false
	if not p.has("has_drainage"):
		p["has_drainage"] = false
	if not p.has("weed_level"):
		p["weed_level"] = 0
	if not p.has("weed_days"):
		p["weed_days"] = 0
	if not p.has("waterlog_days"):
		p["waterlog_days"] = 0
	if not p.has("mulch_days"):
		p["mulch_days"] = 0
	if not p.has("last_crop"):
		p["last_crop"] = ""
	if not p.has("repeat_count"):
		p["repeat_count"] = 0
	if not p.has("method"):
		p["method"] = "direct"
	if not p.has("spacing"):
		p["spacing"] = "sedang"
	if not p.has("depth"):
		p["depth"] = "sedang"
	if not p.has("seed_count"):
		p["seed_count"] = 1
	if not p.has("pattern"):
		p["pattern"] = "bebas"
	if not p.has("stress_days"):
		p["stress_days"] = 0
	if not p.has("transplant_fresh"):
		p["transplant_fresh"] = false
	if not p.has("transplant_shock"):
		p["transplant_shock"] = false
	if not p.has("forked_root"):
		p["forked_root"] = false
	if not p.has("crop_history") or typeof(p["crop_history"]) != TYPE_ARRAY:
		var init_hist: Array = []
		var lc: String = str(p.get("last_crop", ""))
		if not lc.is_empty():
			init_hist.append(lc)
		p["crop_history"] = init_hist
	if not p.has("health"):
		p["health"] = 100
	if not p.has("age_days"):
		p["age_days"] = 0
	if not p.has("day_growth_pct"):
		p["day_growth_pct"] = 0.0
	if not p.has("env_score_sum"):
		p["env_score_sum"] = 0.0
	if not p.has("env_score_days"):
		p["env_score_days"] = 0
	if not p.has("pest_shield_days"):
		p["pest_shield_days"] = 0
	if not p.has("disease_shield_days"):
		p["disease_shield_days"] = 0
	if not p.has("chem_load"):
		p["chem_load"] = 0
	if not p.has("organic_boost_days"):
		p["organic_boost_days"] = 0
	if not p.has("last_fert_kind"):
		p["last_fert_kind"] = ""
	if not p.has("threat_id"):
		p["threat_id"] = ""
	if not p.has("threat_days"):
		p["threat_days"] = 0
	if not p.has("threat_diagnosed"):
		p["threat_diagnosed"] = false
	if not p.has("rodent_damage"):
		p["rodent_damage"] = 0
	if not p.has("rodent_trap_days"):
		p["rodent_trap_days"] = 0


static func is_edge_plot(pos: Vector2i) -> bool:
	return pos.x <= 14 or pos.x >= 23 or pos.y <= 24 or pos.y >= 29


func is_rodent_protected(pos: Vector2i) -> bool:
	if plots.has(pos) and int(plots[pos].get("rodent_trap_days", 0)) > 0:
		return true
	for d in ORTHO_DIRS:
		var nb: Vector2i = pos + d
		if plots.has(nb) and int(plots[nb].get("rodent_trap_days", 0)) > 0:
			return true
	return false


func has_nearby_wereng(pos: Vector2i, radius: int = 2) -> bool:
	for k in plots.keys():
		var pk: Dictionary = plots[k]
		if pk["crop"] == null:
			continue
		if str(pk.get("threat_id", "")) != "wereng":
			continue
		var dist: int = absi(k.x - pos.x) + absi(k.y - pos.y)
		if dist <= radius:
			return true
	return false


func is_irrigated_tile(pos: Vector2i) -> bool:
	for d in ORTHO_DIRS:
		var nb: Vector2i = pos + d
		if plots.has(nb) and bool(plots[nb].get("has_irrigation", false)):
			return true
	return false


func is_drained_tile(pos: Vector2i) -> bool:
	for d in ORTHO_DIRS:
		var nb: Vector2i = pos + d
		if plots.has(nb) and bool(plots[nb].get("has_drainage", false)):
			return true
	return false


func _crop_class(crop_id: String) -> String:
	if seed_catalog != null:
		var c: String = seed_catalog.classification_of(crop_id)
		if not c.is_empty():
			return c
	return "sayuran_buah" if crop_id == "tomato" else "umbi"


func cropping_system_at(pos: Vector2i, override_pattern: String = "") -> Dictionary:
	if not plots.has(pos) or plots[pos].get("crop", null) == null:
		return {
			"kind": "empty",
			"label": "Kosong",
			"pest_mod": 0.0,
			"npk_mult": 1.0,
			"star_bonus": 0,
			"same_nb": 0,
			"diff_crop_nb": 0,
			"diff_class_nb": 0,
			"is_spatial_mono": false,
			"is_temporal_mono": false,
			"pattern_match": {"matched": false, "pattern": "bebas", "label": "Kosong"},
		}
	var p: Dictionary = plots[pos]
	_ensure_land_fields(p, pos.x, pos.y)
	var cid: String = str(p["crop"])
	var my_cls: String = _crop_class(cid)
	var same_nb: int = 0
	var diff_crop_nb: int = 0
	var diff_class_nb: int = 0
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var nb: Vector2i = pos + d
		if not plots.has(nb) or plots[nb].get("crop", null) == null:
			continue
		var ncid: String = str(plots[nb]["crop"])
		if ncid == cid:
			same_nb += 1
		else:
			diff_crop_nb += 1
			if _crop_class(ncid) != my_cls:
				diff_class_nb += 1
	var is_temporal_mono: bool = int(p.get("repeat_count", 0)) >= 2
	var is_spatial_mono: bool = same_nb >= 3
	var pat: String = override_pattern if not override_pattern.is_empty() else str(p.get("pattern", "bebas"))
	var pat_res: Dictionary = PlantingTechniques.evaluate_tile_pattern(self, pos, pat)

	if diff_class_nb >= 1:
		return {
			"kind": "intercrop_class",
			"label": "Tumpang Sari+",
			"pest_mod": -0.15,
			"npk_mult": 0.80,
			"star_bonus": 1,
			"same_nb": same_nb,
			"diff_crop_nb": diff_crop_nb,
			"diff_class_nb": diff_class_nb,
			"is_spatial_mono": is_spatial_mono,
			"is_temporal_mono": is_temporal_mono,
			"pattern_match": pat_res,
		}
	if diff_crop_nb >= 1:
		return {
			"kind": "intercrop_crop",
			"label": "Tumpang Sari",
			"pest_mod": -0.06,
			"npk_mult": 0.92,
			"star_bonus": 0,
			"same_nb": same_nb,
			"diff_crop_nb": diff_crop_nb,
			"diff_class_nb": diff_class_nb,
			"is_spatial_mono": is_spatial_mono,
			"is_temporal_mono": is_temporal_mono,
			"pattern_match": pat_res,
		}
	if is_spatial_mono or is_temporal_mono:
		return {
			"kind": "monoculture",
			"label": "Monokultur",
			"pest_mod": 0.12,
			"npk_mult": 1.15 if is_spatial_mono else 1.0,
			"star_bonus": 0,
			"same_nb": same_nb,
			"diff_crop_nb": diff_crop_nb,
			"diff_class_nb": diff_class_nb,
			"is_spatial_mono": is_spatial_mono,
			"is_temporal_mono": is_temporal_mono,
			"pattern_match": pat_res,
		}
	return {
		"kind": "single",
		"label": "Tunggal",
		"pest_mod": 0.0,
		"npk_mult": 1.0,
		"star_bonus": 0,
		"same_nb": same_nb,
		"diff_crop_nb": diff_crop_nb,
		"diff_class_nb": diff_class_nb,
		"is_spatial_mono": false,
		"is_temporal_mono": false,
		"pattern_match": pat_res,
	}


func planting_summary(active_pattern: String = "bebas") -> Dictionary:
	var ic_cls: int = 0
	var ic_crop: int = 0
	var mono: int = 0
	var pat_ok: int = 0
	var stressed: int = 0
	var transp: int = 0
	var direct: int = 0
	var rot_ready: int = 0
	for k in plots.keys():
		var p: Dictionary = plots[k]
		_ensure_land_fields(p, k.x, k.y)
		var hist: Array = p["crop_history"]
		if not hist.is_empty() and p["crop"] == null:
			rot_ready += 1
		if p["crop"] == null:
			continue
		if str(p["method"]) == "transplant":
			transp += 1
		else:
			direct += 1
		if int(p["stress_days"]) > 0 or bool(p["transplant_shock"]) or bool(p["forked_root"]):
			stressed += 1
		var csys: Dictionary = cropping_system_at(k, active_pattern)
		var ck: String = str(csys["kind"])
		if ck == "intercrop_class":
			ic_cls += 1
		elif ck == "intercrop_crop":
			ic_crop += 1
		elif ck == "monoculture":
			mono += 1
		if bool((csys["pattern_match"] as Dictionary).get("matched", false)):
			pat_ok += 1
	return {
		"intercrop_class": ic_cls,
		"intercrop_crop": ic_crop,
		"monoculture": mono,
		"pattern_matched": pat_ok,
		"stressed": stressed,
		"transplanted": transp,
		"direct_seeded": direct,
		"rotation_ready": rot_ready,
	}


func recommended_next_crop(pos: Vector2i) -> Dictionary:
	var last_c: String = ""
	var hist: Array = []
	if plots.has(pos):
		var p: Dictionary = plots[pos]
		_ensure_land_fields(p, pos.x, pos.y)
		last_c = str(p.get("last_crop", ""))
		hist = p.get("crop_history", [])
	var s_type: String = soil_type_at(pos.x, pos.y)
	if last_c.is_empty():
		var init_c: String = "tomato" if s_type == "humus" else ("carrot" if s_type == "berpasir" else "turnip")
		var init_name: String = str((crops.get(init_c, {}) as Dictionary).get("name", PlantingTechniques.crop_name_id(init_c, seed_catalog)))
		return {
			"crop": init_c,
			"bonus_npk": 0,
			"rotation_kind": "fresh",
			"reason": "Petak baru: %s cocok dengan tanah %s." % [init_name, s_type],
			"history": hist,
		}
	var last_cls: String = _crop_class(last_c)
	if last_cls == "umbi":
		return {
			"crop": "tomato",
			"bonus_npk": 8,
			"rotation_kind": "class",
			"reason": "Rotasi Umbi → Sayuran Buah (Tomat): +8 N/P/K & pH stabil +0.1!",
			"history": hist,
		}
	var next_umbi: String = "carrot" if s_type == "berpasir" else "turnip"
	var next_name: String = str((crops.get(next_umbi, {}) as Dictionary).get("name", PlantingTechniques.crop_name_id(next_umbi, seed_catalog)))
	return {
		"crop": next_umbi,
		"bonus_npk": 8,
		"rotation_kind": "class",
		"reason": "Rotasi Sayuran Buah → Umbi (%s): +8 N/P/K & pH stabil +0.1!" % next_name,
		"history": hist,
	}


func land_summary() -> Dictionary:
	var total: int = plots.size()
	if total == 0:
		return {
			"tilled": 0,
			"stage2": 0,
			"avg_fertility": 0,
			"avg_n": 0,
			"avg_p": 0,
			"avg_k": 0,
			"avg_moisture": 0,
			"avg_ph": 6.5,
			"weeds": 0,
			"waterlogged": 0,
			"irrigated": 0,
			"drained": 0,
			"irrigation_units": 0,
			"drainage_units": 0,
			"mulched": 0,
		}
	var sum_f: int = 0
	var sum_n: int = 0
	var sum_p: int = 0
	var sum_k: int = 0
	var sum_m: int = 0
	var sum_ph: float = 0.0
	var stage2: int = 0
	var weeds: int = 0
	var waterlogged: int = 0
	var irrigated: int = 0
	var drained: int = 0
	var irr_units: int = 0
	var dr_units: int = 0
	var mulched: int = 0
	for k in plots.keys():
		var p: Dictionary = plots[k]
		_ensure_land_fields(p, k.x, k.y)
		sum_f += int(p["soil_fertility"])
		sum_n += int(p["nut_n"])
		sum_p += int(p["nut_p"])
		sum_k += int(p["nut_k"])
		sum_m += int(p["moisture"])
		sum_ph += float(p["soil_ph"])
		if int(p["till_stage"]) >= 2:
			stage2 += 1
		if int(p["weed_level"]) > 0:
			weeds += 1
		if int(p["moisture"]) > 85 and not is_drained_tile(k):
			waterlogged += 1
		if is_irrigated_tile(k):
			irrigated += 1
		if is_drained_tile(k):
			drained += 1
		if bool(p["has_irrigation"]):
			irr_units += 1
		if bool(p["has_drainage"]):
			dr_units += 1
		if int(p["mulch_days"]) > 0:
			mulched += 1
	var tf: float = float(total)
	return {
		"tilled": total,
		"stage2": stage2,
		"avg_fertility": roundi(float(sum_f) / tf),
		"avg_n": roundi(float(sum_n) / tf),
		"avg_p": roundi(float(sum_p) / tf),
		"avg_k": roundi(float(sum_k) / tf),
		"avg_moisture": roundi(float(sum_m) / tf),
		"avg_ph": snappedf(sum_ph / tf, 0.01),
		"weeds": weeds,
		"waterlogged": waterlogged,
		"irrigated": irrigated,
		"drained": drained,
		"irrigation_units": irr_units,
		"drainage_units": dr_units,
		"mulched": mulched,
	}


func find_block(x: int, y: int) -> Array[Vector2i]:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return []
	var crop_id: Variant = plots[key]["crop"]
	if crop_id == null:
		return []
	for ox in [0, -1]:
		for oy in [0, -1]:
			var tiles: Array[Vector2i] = []
			var all_match: bool = true
			for i in [0, 1]:
				for j in [0, 1]:
					var t := Vector2i(x + ox + i, y + oy + j)
					if not is_ripe(t.x, t.y) or plots[t]["crop"] != crop_id:
						all_match = false
						break
					tiles.append(t)
				if not all_match:
					break
			if all_match:
				return tiles
	return []


func plots_with_crops() -> int:
	var n: int = 0
	for p in plots.values():
		if p["crop"] != null:
			n += 1
	return n


func till(x: int, y: int) -> Dictionary:
	if not is_farmable(x, y):
		return {"kind": "till", "ok": false, "message": "Hanya bisa mencangkul di dalam kebun.", "item": ""}
	var key := Vector2i(x, y)
	if not plots.has(key):
		var s_type: String = soil_type_at(x, y)
		var f0: int = _default_fertility(x, y)
		plots[key] = {
			"watered": false,
			"crop": null,
			"stage": 0,
			"progress": 0,
			"variety": "reguler",
			"germinated": false,
			"water_level": 0,
			"soil_fertility": f0,
			"status": "",
			"till_stage": 1,
			"moisture": default_moisture_for(s_type),
			"soil_ph": default_ph_for(s_type),
			"nut_n": f0,
			"nut_p": f0,
			"nut_k": f0,
			"has_irrigation": false,
			"has_drainage": false,
			"weed_level": 0,
			"weed_days": 0,
			"waterlog_days": 0,
			"mulch_days": 0,
			"last_crop": "",
			"repeat_count": 0,
			"method": "direct",
			"spacing": "sedang",
			"depth": "sedang",
			"seed_count": 1,
			"pattern": "bebas",
			"stress_days": 0,
			"transplant_fresh": false,
			"transplant_shock": false,
			"forked_root": false,
			"crop_history": [],
			"health": 100,
			"age_days": 0,
			"day_growth_pct": 0.0,
			"env_score_sum": 0.0,
			"env_score_days": 0,
			"pest_shield_days": 0,
			"disease_shield_days": 0,
			"chem_load": 0,
			"organic_boost_days": 0,
			"last_fert_kind": "",
			"threat_id": "",
			"threat_days": 0,
			"threat_diagnosed": false,
			"rodent_damage": 0,
			"rodent_trap_days": 0,
		}
		return {"kind": "till", "ok": true, "message": "Tanah dicangkul (Tahap 1). Cangkul lagi untuk gemburkan.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if p["crop"] == null and int(p["weed_level"]) == 0 and int(p["till_stage"]) < 2:
		p["till_stage"] = 2
		return {"kind": "loosen", "ok": true, "message": "Tanah digemburkan sempurna (Tahap 2)!", "item": ""}
	return {"kind": "till", "ok": false, "message": "Tanah ini sudah digemburkan.", "item": ""}


func clear_weed(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "clear_weed", "ok": false, "message": "", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if int(p["weed_level"]) <= 0:
		return {"kind": "clear_weed", "ok": false, "message": "Tidak ada gulma di petak ini.", "item": ""}
	p["weed_level"] = 0
	p["weed_days"] = 0
	return {"kind": "clear_weed", "ok": true, "message": "Gulma berhasil dibersihkan!", "item": ""}


func water(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "water", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var need: int = water_need_for(p)
	var wl: int = int(p.get("water_level", 1 if bool(p["watered"]) else 0))
	if wl >= need:
		return {"kind": "water", "ok": false, "message": "Tanah ini sudah cukup basah.", "item": ""}
	wl += 1
	p["water_level"] = wl
	p["watered"] = true
	p["moisture"] = mini(100, int(p["moisture"]) + 35)
	return {"kind": "water", "ok": true, "message": "", "item": "", "water_level": wl, "water_need": need, "moisture": int(p["moisture"])}


func fertilize(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "fertilize", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if int(p["nut_n"]) >= 100 and int(p["nut_p"]) >= 100 and int(p["nut_k"]) >= 100:
		return {"kind": "fertilize", "ok": false, "message": "Nutrisi N/P/K tanah sudah maksimal (100%).", "item": ""}
	p["nut_n"] = mini(100, int(p["nut_n"]) + 30)
	p["nut_p"] = mini(100, int(p["nut_p"]) + 30)
	p["nut_k"] = mini(100, int(p["nut_k"]) + 30)
	var next_fert: int = sync_fertility(p)
	p["health"] = mini(100, int(p["health"]) + 5)
	p["chem_load"] = maxi(0, int(p["chem_load"]) - 1)
	p["organic_boost_days"] = maxi(int(p["organic_boost_days"]), 3)
	p["last_fert_kind"] = "organik"
	return {"kind": "fertilize", "ok": true, "message": "Pupuk +30 N/P/K! Kesuburan %d%%." % next_fert, "item": "fertilizer", "fertility": next_fert}


func apply_fertilizer(x: int, y: int, item_id: String) -> Dictionary:
	if item_id == "fertilizer":
		return fertilize(x, y)
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "fertilize", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var fdef: Dictionary = CropCare.fertilizer_def(item_id)
	if fdef.is_empty():
		return {"kind": "fertilize", "ok": false, "message": "Jenis pupuk tidak dikenal.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var cur_h: int = int(p["health"])
	var all_max: bool = int(p["nut_n"]) >= 100 and int(p["nut_p"]) >= 100 and int(p["nut_k"]) >= 100
	var need_health: bool = int(fdef["health_delta"]) > 0 and cur_h < 100
	if all_max and not need_health:
		return {"kind": "fertilize", "ok": false, "message": "Nutrisi & kesehatan petak sudah maksimal (100%).", "item": ""}
	p["nut_n"] = clampi(int(p["nut_n"]) + int(fdef["n"]), 0, 100)
	p["nut_p"] = clampi(int(p["nut_p"]) + int(fdef["p"]), 0, 100)
	p["nut_k"] = clampi(int(p["nut_k"]) + int(fdef["k"]), 0, 100)
	var next_fert: int = sync_fertility(p)
	p["health"] = clampi(cur_h + int(fdef["health_delta"]), 0, 100)
	var chem_d: int = int(fdef["chem_delta"])
	p["chem_load"] = maxi(0, int(p["chem_load"]) + chem_d)
	var ph_d: float = float(fdef["ph_delta"])
	if absf(ph_d) > 0.001:
		p["soil_ph"] = clampf(snappedf(float(p["soil_ph"]) + ph_d, 0.01), 4.5, 8.5)
	var org_d: int = int(fdef["organic_days"])
	if org_d > 0:
		p["organic_boost_days"] = maxi(int(p["organic_boost_days"]), org_d)
	p["last_fert_kind"] = str(fdef["category"])

	var notes: Array[String] = []
	if bool(fdef["veg_boost"]) and p["crop"] != null and int(p["stage"]) == 1:
		p["progress"] = int(p["progress"]) + 1
		notes.append("Vegetatif dipercepat")
	if bool(fdef["gen_boost"]) and p["crop"] != null and int(p["stage"]) == 2:
		p["env_score_sum"] = float(p["env_score_sum"]) + 15.0
		p["health"] = mini(100, int(p["health"]) + 5)
		notes.append("Generatif didorong")
	if str(fdef["category"]) == "anorganik" and int(p["chem_load"]) >= 3:
		p["soil_ph"] = maxf(4.5, snappedf(float(p["soil_ph"]) - 0.10, 0.01))
		p["health"] = maxi(10, int(p["health"]) - 8)
		notes.append("beban kimia tinggi!")

	var msg: String = "%s dipakai (%s). Subur %d%%" % [
		"Pupuk Organik Cair" if item_id == "liquid_compost" else ("Pupuk Urea" if item_id == "urea" else "Pupuk NPK Mutiara"),
		str(fdef["category_label"]),
		next_fert,
	]
	if not notes.is_empty():
		msg += " · " + ", ".join(notes)
	return {
		"kind": "fertilize",
		"ok": true,
		"message": msg,
		"item": item_id,
		"category": str(fdef["category"]),
		"fertility": next_fert,
		"health": int(p["health"]),
		"soil_ph": float(p["soil_ph"]),
		"chem_load": int(p["chem_load"]),
	}


func diagnose_plot(x: int, y: int, guessed_id: String) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"ok": false, "message": "Petak belum diolah."}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var actual: String = CropCare.effective_threat_id(p)
	if actual.is_empty():
		return {"ok": false, "message": "Tanaman ini sedang sehat."}
	var res: Dictionary = CropCare.diagnose_hint(actual, guessed_id)
	if bool(res["ok"]):
		p["threat_id"] = actual
		p["threat_diagnosed"] = true
	return res


func apply_pest_control(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "pest_control", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var cur_tid: String = str(p.get("threat_id", ""))
	if not cur_tid.is_empty() and cur_tid != "wereng":
		return {"kind": "pest_control", "ok": false, "message": CropCare.wrong_tool_hint(cur_tid, "pesticide_bio"), "item": ""}
	var was_pest: bool = (cur_tid == "wereng") or (cur_tid.is_empty() and str(p.get("status", "")) == "pest")
	if not was_pest and int(p["pest_shield_days"]) >= 3 and int(p["health"]) >= 100:
		return {"kind": "pest_control", "ok": false, "message": "Petak sudah terlindungi perisai anti-Wereng.", "item": ""}
	if was_pest:
		p["status"] = ""
		p["threat_id"] = ""
		p["threat_days"] = 0
		p["threat_diagnosed"] = false
	p["health"] = mini(100, int(p["health"]) + 18)
	p["pest_shield_days"] = 3
	var msg: String = "Wereng dibasmi! Kesehatan %d%% & perisai 3 hari (mencegah Tungro)." % int(p["health"]) if was_pest else "Perisai anti-Wereng aktif 3 hari (-60% risiko)."
	return {"kind": "pest_control", "ok": true, "message": msg, "item": "pesticide_bio", "cured": was_pest, "cured_threat": "wereng" if was_pest else "", "health": int(p["health"])}


func apply_rat_trap(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "rat_trap", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var cur_tid: String = str(p.get("threat_id", ""))
	if not cur_tid.is_empty() and cur_tid != "tikus":
		return {"kind": "rat_trap", "ok": false, "message": CropCare.wrong_tool_hint(cur_tid, "rat_trap"), "item": ""}
	var was_rat: bool = (cur_tid == "tikus")
	if not was_rat and int(p["rodent_trap_days"]) >= 5:
		return {"kind": "rat_trap", "ok": false, "message": "Perangkap Tikus aktif penuh di petak ini.", "item": ""}
	if was_rat:
		p["status"] = ""
		p["threat_id"] = ""
		p["threat_days"] = 0
		p["threat_diagnosed"] = false
		p["health"] = mini(100, int(p["health"]) + 10)
	p["rodent_trap_days"] = 5
	var msg: String = "Tikus diusir! Perangkap melindungi petak & 4 tetangga (+) selama 5 hari." if was_rat else "Perangkap Tikus dipasang! Radius (+) aman 5 hari."
	return {"kind": "rat_trap", "ok": true, "message": msg, "item": "rat_trap", "cured": was_rat, "cured_threat": "tikus" if was_rat else "", "health": int(p["health"])}


func apply_disease_control(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "disease_control", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var cur_tid: String = str(p.get("threat_id", ""))
	if not cur_tid.is_empty() and cur_tid != "blas":
		return {"kind": "disease_control", "ok": false, "message": CropCare.wrong_tool_hint(cur_tid, "fungicide"), "item": ""}
	var was_dis: bool = (cur_tid == "blas") or (cur_tid.is_empty() and str(p.get("status", "")) == "disease")
	if not was_dis and int(p["disease_shield_days"]) >= 3 and int(p["health"]) >= 100:
		return {"kind": "disease_control", "ok": false, "message": "Petak sudah terlindungi perisai anti-Blas.", "item": ""}
	if was_dis:
		p["status"] = ""
		p["threat_id"] = ""
		p["threat_days"] = 0
		p["threat_diagnosed"] = false
	p["health"] = mini(100, int(p["health"]) + 18)
	p["disease_shield_days"] = 3
	var msg: String = "Jamur Blas diobati! Kesehatan %d%% & perisai 3 hari." % int(p["health"]) if was_dis else "Perisai anti-Blas aktif 3 hari (-60% risiko)."
	return {"kind": "disease_control", "ok": true, "message": msg, "item": "fungicide", "cured": was_dis, "cured_threat": "blas" if was_dis else "", "health": int(p["health"])}


func eradicate_tungro(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "eradicate", "ok": false, "message": "Petak kosong.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if str(p.get("threat_id", "")) != "tungro":
		return {"kind": "eradicate", "ok": false, "message": "Hanya tanaman terinfeksi virus Tungro yang perlu dicabut untuk sanitasi.", "item": ""}
	_clear_crop_state(p)
	p["nut_n"] = mini(100, int(p["nut_n"]) + 10)
	p["nut_p"] = mini(100, int(p["nut_p"]) + 10)
	p["nut_k"] = mini(100, int(p["nut_k"]) + 10)
	sync_fertility(p)
	return {"kind": "eradicate", "ok": true, "message": "Tanaman Tungro dicabut & disanitasi! (+10 N/P/K). Basmi Wereng sekitar dengan Pestisida Nabati.", "item": "", "cured_threat": "tungro"}


func tick_growth(minutes_delta: float, season: String, weather: String, is_drought: bool) -> void:
	if minutes_delta <= 0.0:
		return
	var base_pct: float = (minutes_delta / 720.0) * 100.0   # 12 jam siang = 100%
	for k in plots.keys():
		var p: Dictionary = plots[k]
		if p["crop"] == null or is_ripe(k.x, k.y):
			continue
		if not bool(p["watered"]) or not str(p.get("status", "")).is_empty():
			continue
		_ensure_land_fields(p, k.x, k.y)
		var env: Dictionary = CropCare.evaluate_environment(p, k, season, weather, is_drought, seed_catalog, self)
		var rate: float = float(env["rate_mult"])
		p["day_growth_pct"] = minf(100.0, float(p["day_growth_pct"]) + base_pct * rate)


func care_summary(season: String = "Semi", weather: String = "clear", is_drought: bool = false) -> Dictionary:
	var planted: int = 0
	var ripe_n: int = 0
	var need_care: int = 0
	var sum_h: int = 0
	var sum_env: int = 0
	for k in plots.keys():
		var p: Dictionary = plots[k]
		if p["crop"] == null:
			continue
		_ensure_land_fields(p, k.x, k.y)
		planted += 1
		var h: int = int(p["health"])
		sum_h += h
		var env: Dictionary = CropCare.evaluate_environment(p, k, season, weather, is_drought, seed_catalog, self)
		sum_env += int(env["score"])
		if is_ripe(k.x, k.y):
			ripe_n += 1
		if h < 65 or not str(p.get("status", "")).is_empty() or int(p["weed_level"]) > 0 or (int(p["moisture"]) > 85 and not is_drained_tile(k)):
			need_care += 1
	return {
		"planted": planted,
		"ripe": ripe_n,
		"need_care": need_care,
		"avg_health": roundi(float(sum_h) / float(planted)) if planted > 0 else 100,
		"avg_env": roundi(float(sum_env) / float(planted)) if planted > 0 else 0,
	}


func apply_lime(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "lime", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var ph: float = float(p["soil_ph"])
	if ph >= 7.0:
		return {"kind": "lime", "ok": false, "message": "pH tanah sudah netral/basa (%.1f)." % ph, "item": ""}
	var next_ph: float = minf(7.2, snappedf(ph + 0.8, 0.01))
	p["soil_ph"] = next_ph
	return {"kind": "lime", "ok": true, "message": "Kapur ditabur! pH tanah naik ke %.1f (%s)." % [next_ph, ph_status(next_ph)], "item": "lime", "soil_ph": next_ph}


func apply_mulch(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "mulch", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	p["mulch_days"] = 5
	var ph: float = float(p["soil_ph"])
	if ph < 6.5:
		p["soil_ph"] = minf(6.5, snappedf(ph + 0.4, 0.01))
	elif ph > 6.5:
		p["soil_ph"] = maxf(6.5, snappedf(ph - 0.4, 0.01))
	return {"kind": "mulch", "ok": true, "message": "Mulsa terpasang 5 hari! Penguapan turun 50%.", "item": "mulch", "soil_ph": float(p["soil_ph"])}


func install_irrigation(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "irrigation", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if bool(p["has_irrigation"]):
		return {"kind": "irrigation", "ok": false, "message": "Unit irigasi sudah terpasang di sini.", "item": ""}
	p["has_irrigation"] = true
	return {"kind": "irrigation", "ok": true, "message": "Unit Irigasi dipasang! Melindungi petak ini & 4 tetangga (+).", "item": "irrigation"}


func install_drainage(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "drainage", "ok": false, "message": "Cangkul tanahnya dulu.", "item": ""}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if bool(p["has_drainage"]):
		return {"kind": "drainage", "ok": false, "message": "Unit drainase sudah terpasang di sini.", "item": ""}
	p["has_drainage"] = true
	for d in ORTHO_DIRS:
		var nb: Vector2i = key + d
		if plots.has(nb):
			_ensure_land_fields(plots[nb], nb.x, nb.y)
			if int(plots[nb]["moisture"]) > 75:
				plots[nb]["moisture"] = 75
			plots[nb]["waterlog_days"] = 0
	return {"kind": "drainage", "ok": true, "message": "Unit Drainase dipasang! Genangan petak (+) terbuang.", "item": "drainage"}


func treat(x: int, y: int) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "treat", "ok": false, "message": "", "item": ""}
	var p: Dictionary = plots[key]
	var st_s: String = str(p.get("status", ""))
	if st_s.is_empty():
		return {"kind": "treat", "ok": false, "message": "Tanaman ini sehat.", "item": ""}
	p["status"] = ""
	var msg: String = "Hama berhasil dibersihkan!" if st_s == "pest" else "Penyakit tanaman diobati!"
	return {"kind": "treat", "ok": true, "message": msg, "item": "", "prev_status": st_s}


func _apply_rotation(p: Dictionary, crop_id: String) -> Dictionary:
	var prev_crop: String = str(p.get("last_crop", ""))
	var rotated: bool = false
	var rotation_kind: String = "none"
	var mono_warn: bool = false
	if prev_crop == crop_id:
		p["repeat_count"] = int(p.get("repeat_count", 0)) + 1
		mono_warn = int(p["repeat_count"]) >= 2
	elif not prev_crop.is_empty():
		p["repeat_count"] = 0
		rotated = true
		if _crop_class(prev_crop) != _crop_class(crop_id):
			rotation_kind = "class"
			p["nut_n"] = mini(100, int(p["nut_n"]) + 8)
			p["nut_p"] = mini(100, int(p["nut_p"]) + 8)
			p["nut_k"] = mini(100, int(p["nut_k"]) + 8)
			var ph: float = float(p["soil_ph"])
			if ph < 6.5:
				p["soil_ph"] = minf(6.5, snappedf(ph + 0.1, 0.01))
			elif ph > 6.5:
				p["soil_ph"] = maxf(6.5, snappedf(ph - 0.1, 0.01))
		else:
			rotation_kind = "crop"
			p["nut_n"] = mini(100, int(p["nut_n"]) + 5)
			p["nut_p"] = mini(100, int(p["nut_p"]) + 5)
			p["nut_k"] = mini(100, int(p["nut_k"]) + 5)
		sync_fertility(p)
	else:
		p["repeat_count"] = 0

	p["last_crop"] = crop_id
	var hist: Array = (p.get("crop_history", []) as Array).duplicate()
	hist.append(crop_id)
	while hist.size() > 3:
		hist.pop_front()
	p["crop_history"] = hist
	return {"rotated": rotated, "rotation_kind": rotation_kind, "mono_warn": mono_warn}


func plant(x: int, y: int, crop_id: String, has_seed: bool, variety: String = "reguler", cfg: Dictionary = {}) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "plant", "ok": false, "message": "Cangkul tanahnya dulu.", "item": "", "variety": variety}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if p["crop"] != null:
		return {"kind": "plant", "ok": false, "message": "Sudah ada tanaman di sini.", "item": "", "variety": variety}
	if not has_seed:
		return {"kind": "plant", "ok": false, "message": "Benihnya habis. Beli di Lapak Darto.", "item": "", "variety": variety}
	var var_id: String = variety if not variety.is_empty() else "reguler"
	var c: Dictionary = PlantingTechniques.sanitize_config(cfg)
	var rot: Dictionary = _apply_rotation(p, crop_id)
	p["crop"] = crop_id
	p["stage"] = 0
	p["progress"] = 0
	p["variety"] = var_id
	p["germinated"] = false
	p["status"] = ""
	p["method"] = "direct"
	p["spacing"] = str(c["spacing"])
	p["depth"] = str(c["depth"])
	p["seed_count"] = int(c["seed_count"])
	p["pattern"] = str(c["pattern"])
	p["stress_days"] = 0
	p["transplant_fresh"] = false
	p["transplant_shock"] = false
	p["forked_root"] = false
	var msg: String = ""
	if bool(rot["rotated"]):
		msg = "Rotasi antar klasifikasi! +8 N/P/K & pH stabil." if str(rot["rotation_kind"]) == "class" else "Rotasi tanaman! Bonus +5 N/P/K."
	elif bool(rot["mono_warn"]):
		msg = "Tanam berulang! Hasil & tanah bisa menurun."
	return {
		"kind": "plant",
		"ok": true,
		"message": msg,
		"item": SeedCatalog.seed_id_for(crop_id, var_id),
		"variety": var_id,
		"seed_count": int(c["seed_count"]),
		"rotated": bool(rot["rotated"]),
		"rotation_kind": str(rot["rotation_kind"]),
		"repeat_count": int(p["repeat_count"]),
	}


func transplant(x: int, y: int, crop_id: String, has_seedling: bool, variety: String = "reguler", cfg: Dictionary = {}) -> Dictionary:
	var key := Vector2i(x, y)
	if not plots.has(key):
		return {"kind": "transplant", "ok": false, "message": "Cangkul tanahnya dulu.", "item": "", "variety": variety}
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	if p["crop"] != null:
		return {"kind": "transplant", "ok": false, "message": "Sudah ada tanaman di sini.", "item": "", "variety": variety}
	if not has_seedling:
		return {"kind": "transplant", "ok": false, "message": "Bibit siap pindah habis! Semai dulu di Persemaian (T).", "item": "", "variety": variety}
	var var_id: String = variety if not variety.is_empty() else "reguler"
	var c: Dictionary = PlantingTechniques.sanitize_config(cfg)
	var rot: Dictionary = _apply_rotation(p, crop_id)
	p["crop"] = crop_id
	p["stage"] = 1
	p["progress"] = 0
	p["variety"] = var_id
	p["germinated"] = true
	p["status"] = ""
	p["method"] = "transplant"
	p["spacing"] = str(c["spacing"])
	p["depth"] = str(c["depth"])
	p["seed_count"] = 1
	p["pattern"] = str(c["pattern"])
	p["stress_days"] = 0
	p["transplant_fresh"] = true
	p["transplant_shock"] = false
	p["forked_root"] = false
	var msg: String = "Bibit dipindah (mulai Tahap 1)! Siram malam ini."
	if _crop_class(crop_id) == "umbi" and int(p["till_stage"]) < 2:
		msg = "Pindah umbi di tanah Lv.1 — rawan gagal 25% & hasil -1!"
	elif bool(rot["rotated"]):
		msg = "Tanam pindah + rotasi! " + ("+8 N/P/K & pH stabil." if str(rot["rotation_kind"]) == "class" else "+5 N/P/K.")
	elif bool(rot["mono_warn"]):
		msg = "Bibit dipindah, tapi waspada tanam berulang!"
	return {
		"kind": "transplant",
		"ok": true,
		"message": msg,
		"item": SeedCatalog.seedling_id_for(crop_id, var_id),
		"variety": var_id,
		"rotated": bool(rot["rotated"]),
		"rotation_kind": str(rot["rotation_kind"]),
		"repeat_count": int(p["repeat_count"]),
	}


func harvest(x: int, y: int, roll_seed: int = -1) -> Dictionary:
	if not is_ripe(x, y):
		return {"kind": "harvest", "ok": false, "message": "", "item": "", "variety": "reguler", "yield": 0, "afflicted": false}
	var key := Vector2i(x, y)
	var p: Dictionary = plots[key]
	_ensure_land_fields(p, x, y)
	var crop_id: String = str(p["crop"])
	var cdef: Dictionary = crops[crop_id]
	var var_id: String = str(p.get("variety", "reguler"))
	var fert: int = int(p["soil_fertility"])
	var rep: int = int(p["repeat_count"])
	var was_afflicted: bool = not str(p.get("status", "")).is_empty()
	var was_stressed: bool = int(p["stress_days"]) > 0
	var was_forked: bool = bool(p["forked_root"])
	var cur_method: String = str(p["method"])
	var cur_spacing: String = str(p["spacing"])
	var cur_sc: int = int(p["seed_count"])
	var csys: Dictionary = cropping_system_at(key)
	var eff_seed: int = roll_seed if roll_seed >= 0 else ((x * 73856093) ^ (y * 19349663) ^ Time.get_ticks_usec())

	var yield_qty: int = 1
	var nut_base: float = 8.0
	if seed_catalog != null:
		var vdef: Dictionary = seed_catalog.get_variety(var_id)
		var soil_mod: int = int(seed_catalog.soil_suitability(crop_id, soil_type_at(x, y))["yield_mod"])
		var low_fert: bool = fert < int(vdef.get("min_fertility", 50))
		yield_qty = seed_catalog.roll_yield_adjusted(var_id, eff_seed, soil_mod, low_fert)
		var nut_need: int = int(vdef.get("nutrient_need", 2))
		nut_base = float(nut_need * 6 + 2)
	if cur_spacing == "rapat" and not was_stressed and not was_afflicted:
		yield_qty += 1
	if cur_sc == 2 and not was_stressed and (absi(eff_seed) % 100) < 35:
		yield_qty += 1
	if was_forked:
		yield_qty = maxi(1, yield_qty - 1)

	var nut_mult: float = 1.0
	if cur_spacing == "rapat":
		nut_mult *= 1.25
	elif cur_spacing == "lebar":
		nut_mult *= 0.80
	if cur_sc == 2:
		nut_mult *= 1.10
	elif cur_sc >= 3:
		nut_mult *= 1.25
	nut_mult *= float(csys["npk_mult"])
	nut_base *= nut_mult

	if rep >= 2:
		nut_base *= 1.5
		yield_qty = maxi(1, yield_qty - 1)
		p["soil_ph"] = maxf(4.5, snappedf(float(p["soil_ph"]) - 0.15, 0.01))

	var env_days: int = int(p.get("env_score_days", 0))
	var env_avg: float = (float(p.get("env_score_sum", 0.0)) / float(env_days)) if env_days > 0 else 0.0
	var cur_health: int = int(p.get("health", 100))
	var env_star_mod: int = 0
	if env_days > 0:
		if env_avg >= 85.0 and cur_health >= 80:
			yield_qty += 1
			env_star_mod = 1
		elif env_avg < 35.0 or cur_health < 30:
			yield_qty = maxi(1, yield_qty - 1)
			env_star_mod = -1
	var r_dmg: int = int(p.get("rodent_damage", 0))
	if r_dmg > 0:
		yield_qty = maxi(1, yield_qty - r_dmg)

	var w: Array = NPK_CROP_WEIGHTS.get(crop_id, [1.0, 1.0, 1.0])
	p["nut_n"] = maxi(10, int(p["nut_n"]) - roundi(nut_base * float(w[0])))
	p["nut_p"] = maxi(10, int(p["nut_p"]) - roundi(nut_base * float(w[1])))
	p["nut_k"] = maxi(10, int(p["nut_k"]) - roundi(nut_base * float(w[2])))
	sync_fertility(p)

	if cdef["regrow_days"] != null:
		var sd: Array = cdef["stage_days"]
		p["stage"] = int(cdef["final_stage"]) - 1
		p["progress"] = int(sd[sd.size() - 1]) - int(cdef["regrow_days"])
		p["variety"] = var_id
		p["germinated"] = true
		p["status"] = ""
		p["threat_id"] = ""
		p["threat_days"] = 0
		p["threat_diagnosed"] = false
		p["rodent_damage"] = 0
		p["transplant_fresh"] = false
		p["transplant_shock"] = false
		p["day_growth_pct"] = 0.0
	else:
		_clear_crop_state(p)
	return {
		"kind": "harvest",
		"ok": true,
		"message": "",
		"item": str(cdef["produce"]),
		"variety": var_id,
		"yield": yield_qty,
		"afflicted": was_afflicted,
		"intercrop_star_bonus": int(csys["star_bonus"]),
		"stressed": was_stressed,
		"cropping_kind": str(csys["kind"]),
		"method": cur_method,
		"forked_root": was_forked,
		"env_avg": roundi(env_avg),
		"env_star_mod": env_star_mod,
		"health": cur_health,
	}


func water_all() -> void:
	for k in plots.keys():
		var p: Dictionary = plots[k]
		_ensure_land_fields(p, k.x, k.y)
		p["water_level"] = water_need_for(p)
		p["watered"] = true
		var next_m: int = mini(100, int(p["moisture"]) + 55)
		p["moisture"] = mini(75, next_m) if is_drained_tile(k) else next_m


func end_day(day_seed: int = 1, season: String = "Semi", weather: String = "clear", storage: SeedStorage = null, water_state: Dictionary = {}) -> int:
	last_end_day_report = {
		"grown": 0,
		"germinated": 0,
		"failed_germination": 0,
		"outbreaks": 0,
		"spreads": 0,
		"threat_counts": {"wereng": 0, "tikus": 0, "blas": 0, "tungro": 0},
		"water_deficit": 0,
		"irrigated": 0,
		"weeds_sprouted": 0,
		"waterlogged": 0,
		"withered": 0,
		"transplant_withered": 0,
		"overcrowded_withered": 0,
		"depth_failed": 0,
		"stressed": 0,
		"unhealthy": 0,
	}
	var advanced: int = 0
	var germ_ok: int = 0
	var germ_fail: int = 0
	var outbreaks: int = 0
	var spreads: int = 0
	var threat_counts: Dictionary = {"wereng": 0, "tikus": 0, "blas": 0, "tungro": 0}
	var water_deficit: int = 0
	var irrigated_cnt: int = 0
	var weeds_sprouted: int = 0
	var waterlogged_cnt: int = 0
	var withered_cnt: int = 0
	var transplant_withered_cnt: int = 0
	var overcrowded_withered_cnt: int = 0
	var depth_failed_cnt: int = 0
	var stressed_cnt: int = 0
	var unhealthy_cnt: int = 0

	# Pastikan seluruh petak punya field tanah lengkap
	for k0 in plots.keys():
		_ensure_land_fields(plots[k0], k0.x, k0.y)

	# Snapshot ancaman aktif sebelum mutasi agar penyebaran tidak berantai ganda dalam 1 malam
	var active_threats: Dictionary = {}
	for kt in plots.keys():
		var pt_t: Dictionary = plots[kt]
		if pt_t["crop"] != null:
			var tid_t: String = str(pt_t.get("threat_id", ""))
			if not tid_t.is_empty():
				active_threats[kt] = {"id": tid_t, "days": int(pt_t.get("threat_days", 0))}

	# Tahap A: Penyebaran spesifik tiap ancaman yang sudah aktif
	var sp_idx: int = 0
	for src_k in active_threats.keys():
		var info: Dictionary = active_threats[src_k]
		var tid_s: String = str(info["id"])
		var tdays_s: int = int(info["days"])
		sp_idx += 1
		var s_seed: int = ((day_seed * 131) ^ (src_k.x * 73856093) ^ (src_k.y * 19349663) ^ (sp_idx * 97)) & 0x7FFFFFFF
		if tid_s == "wereng":
			# Meloncat ke 4 tetangga ortogonal (+)
			for di in range(ORTHO_DIRS.size()):
				var nb: Vector2i = src_k + ORTHO_DIRS[di]
				if not plots.has(nb):
					continue
				var pnb: Dictionary = plots[nb]
				if pnb["crop"] == null or not str(pnb.get("status", "")).is_empty():
					continue
				var ch_w: int = 55
				if str(pnb["spacing"]) == "lebar":
					ch_w -= 20
				if str(cropping_system_at(nb)["kind"]) == "intercrop_class":
					ch_w -= 15
				var rh_w: int = ((s_seed + di * 37) ^ 0x4A31) & 0x7FFFFFFF
				if int(pnb["pest_shield_days"]) > 0 and (rh_w % 100) < 60:
					continue
				if ((rh_w >> 3) % 100) < maxi(10, ch_w):
					_inflict_threat(pnb, "wereng")
					spreads += 1
			# Vektor Tungro: Wereng yang dibiarkan >= 1 malam menularkan virus ke petak muda sekitar
			if tdays_s >= 1:
				for ky in plots.keys():
					var dist_t: int = absi(ky.x - src_k.x) + absi(ky.y - src_k.y)
					if dist_t == 0 or dist_t > 2:
						continue
					var py_t: Dictionary = plots[ky]
					if py_t["crop"] == null or int(py_t["stage"]) > 2 or not str(py_t.get("status", "")).is_empty():
						continue
					var rh_tv: int = ((s_seed + ky.x * 13 + ky.y * 29) ^ 0x7B19) & 0x7FFFFFFF
					if (rh_tv % 100) < 35:
						_inflict_threat(py_t, "tungro")
						spreads += 1
						break
		elif tid_s == "tikus":
			# Menyerang 1 tetangga ortogonal jika tidak terlindungi Perangkap Tikus (+)
			for di_r in range(ORTHO_DIRS.size()):
				var nb_r: Vector2i = src_k + ORTHO_DIRS[di_r]
				if not plots.has(nb_r) or is_rodent_protected(nb_r):
					continue
				var pnb_r: Dictionary = plots[nb_r]
				if pnb_r["crop"] == null or not str(pnb_r.get("status", "")).is_empty():
					continue
				var ch_r: int = 45 + (15 if int(pnb_r["weed_level"]) > 0 else 0)
				var rh_r: int = ((s_seed + di_r * 53) ^ 0x2D51) & 0x7FFFFFFF
				if (rh_r % 100) < ch_r:
					_inflict_threat(pnb_r, "tikus")
					spreads += 1
					break
		elif tid_s == "blas":
			# Spora terbawa angin & hujan ke radius Manhattan <= 2
			var ch_b_base: int = 50 if (weather in ["rain", "wind", "fog"]) else 20
			for kb in plots.keys():
				var dist_b: int = absi(kb.x - src_k.x) + absi(kb.y - src_k.y)
				if dist_b == 0 or dist_b > 2:
					continue
				var pb: Dictionary = plots[kb]
				if pb["crop"] == null or not str(pb.get("status", "")).is_empty():
					continue
				var ch_b: int = ch_b_base - (15 if str(pb["spacing"]) == "lebar" else 0)
				var rh_b: int = ((s_seed + kb.x * 19 + kb.y * 41) ^ 0x6C23) & 0x7FFFFFFF
				if int(pb["disease_shield_days"]) > 0 and (rh_b % 100) < 60:
					continue
				if ((rh_b >> 2) % 100) < maxi(8, ch_b):
					_inflict_threat(pb, "blas")
					spreads += 1
		elif tid_s == "tungro":
			# Virus HANYA menular bila masih ada vektor Wereng aktif dalam radius <= 2
			if has_nearby_wereng(src_k, 2):
				for kt2 in plots.keys():
					var dist_t2: int = absi(kt2.x - src_k.x) + absi(kt2.y - src_k.y)
					if dist_t2 == 0 or dist_t2 > 2:
						continue
					var pt2: Dictionary = plots[kt2]
					if pt2["crop"] == null or int(pt2["stage"]) > 2 or not str(pt2.get("status", "")).is_empty():
						continue
					var rh_t2: int = ((s_seed + kt2.x * 31 + kt2.y * 17) ^ 0x1E7F) & 0x7FFFFFFF
					if (rh_t2 % 100) < 40:
						_inflict_threat(pt2, "tungro")
						spreads += 1
						break

	# 1. Irigasi otomatis (setiap unit memakai -3 air dari water_state bila diberikan)
	var use_ws: bool = water_state.has("water_supply")
	for k_i in plots.keys():
		var pi: Dictionary = plots[k_i]
		if not bool(pi["has_irrigation"]):
			continue
		if use_ws:
			var ws: int = int(water_state.get("water_supply", 0))
			if ws < 3:
				continue
			water_state["water_supply"] = ws - 3
		for d in ORTHO_DIRS:
			var nb: Vector2i = k_i + d
			if plots.has(nb):
				var pnb: Dictionary = plots[nb]
				pnb["water_level"] = water_need_for(pnb)
				pnb["watered"] = true
				pnb["moisture"] = mini(100, maxi(int(pnb["moisture"]), 65))
				irrigated_cnt += 1

	# 2. Drainase menjaga kelembapan maks 75% & reset waterlog_days
	for k_d in plots.keys():
		if is_drained_tile(k_d):
			var pd: Dictionary = plots[k_d]
			if int(pd["moisture"]) > 75:
				pd["moisture"] = 75
			pd["waterlog_days"] = 0

	var is_rain: bool = (weather == "rain")
	var is_hot: bool = (season == "Panas" or weather == "drought" or weather == "dry")
	var base_evap: int = 0 if is_rain else (28 if is_hot else 18)

	for k in plots.keys():
		var p: Dictionary = plots[k]
		var rseed: int = (day_seed * 73856093) ^ (k.x * 19349663) ^ (k.y * 83492791)
		var rhash: int = (rseed ^ 0x2F6E2B1) & 0x7FFFFFFF
		var has_mulch: bool = int(p["mulch_days"]) > 0
		var drained: bool = is_drained_tile(k)
		var pre_evap_moist: int = int(p["moisture"])
		var s_type: String = soil_type_at(k.x, k.y)
		var pat_match: bool = false
		if p["crop"] != null and str(p["pattern"]) != "bebas":
			pat_match = bool(PlantingTechniques.evaluate_tile_pattern(self, k, str(p["pattern"]))["matched"])

		# Penguapan kelembapan (mulsa -50%, pola Baris sesuai -10%)
		var evap: int = base_evap
		if has_mulch:
			evap = roundi(float(evap) * 0.5)
		if pat_match and str(p["pattern"]) == "baris":
			evap = roundi(float(evap) * 0.9)
		p["moisture"] = maxi(0, int(p["moisture"]) - evap)

		# Deteksi genangan berlebih (>85% tanpa drainase)
		if int(p["moisture"]) > 85 and not drained:
			p["waterlog_days"] = int(p["waterlog_days"]) + 1
			waterlogged_cnt += 1
		else:
			p["waterlog_days"] = maxi(0, int(p["waterlog_days"]) - 1)

		# Pertumbuhan gulma (dicegah oleh mulsa)
		if not has_mulch and int(p["weed_level"]) < 2:
			var weed_chance: int = 12 if p["crop"] == null else 8
			if (rhash % 100) < weed_chance:
				p["weed_level"] = int(p["weed_level"]) + 1
				weeds_sprouted += 1
		if int(p["weed_level"]) > 0 and p["crop"] != null:
			p["weed_days"] = int(p["weed_days"]) + 1
		elif int(p["weed_level"]) == 0:
			p["weed_days"] = 0

		# Layu ketat: gulma atau genangan 3 hari beruntun mematikan tanaman
		if p["crop"] != null and (int(p["weed_days"]) >= 3 or int(p["waterlog_days"]) >= 3):
			_clear_crop_state(p)
			p["weed_days"] = 0
			p["waterlog_days"] = 0
			p["watered"] = false
			p["water_level"] = 0
			if has_mulch:
				p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
			withered_cnt += 1
			continue

		if p["crop"] == null:
			# Petak bera memulihkan kesuburan alami (+6 N/P/K, +10 bila bermulsa, +2 bila kaya organik)
			var rec: int = 10 if has_mulch else 6
			if int(p["organic_boost_days"]) > 0:
				rec += 2
			p["nut_n"] = mini(100, int(p["nut_n"]) + rec)
			p["nut_p"] = mini(100, int(p["nut_p"]) + rec)
			p["nut_k"] = mini(100, int(p["nut_k"]) + rec)
			sync_fertility(p)
			p["chem_load"] = maxi(0, int(p["chem_load"]) - 1)
			p["pest_shield_days"] = maxi(0, int(p["pest_shield_days"]) - 1)
			p["disease_shield_days"] = maxi(0, int(p["disease_shield_days"]) - 1)
			p["organic_boost_days"] = maxi(0, int(p["organic_boost_days"]) - 1)
			p["day_growth_pct"] = 0.0
			p["watered"] = false
			p["water_level"] = 0
			if has_mulch:
				p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
			continue

		# Stres & risiko realistis ketat: pindah tanam (malam pertama)
		if bool(p["transplant_fresh"]):
			var crop_tf: String = str(p["crop"])
			if not bool(p["watered"]) and pre_evap_moist < 35:
				_clear_crop_state(p)
				p["watered"] = false
				p["water_level"] = 0
				if has_mulch:
					p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
				withered_cnt += 1
				transplant_withered_cnt += 1
				continue
			if _crop_class(crop_tf) == "umbi" and int(p["till_stage"]) < 2:
				p["forked_root"] = true
				if (rhash % 100) < 25:
					_clear_crop_state(p)
					p["watered"] = false
					p["water_level"] = 0
					if has_mulch:
						p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
					withered_cnt += 1
					transplant_withered_cnt += 1
					continue
			var ph_tf: float = float(p["soil_ph"])
			var soil_lvl: String = str(seed_catalog.soil_suitability(crop_tf, s_type)["level"]) if seed_catalog != null else "sedang"
			if ph_tf < 5.5 or ph_tf > 7.6 or soil_lvl == "kurang":
				p["transplant_shock"] = true
			p["transplant_fresh"] = false

		# Stres & layu akibat kepadatan: 3 benih + Rapat di kesuburan < 45%
		if int(p["seed_count"]) >= 3 and str(p["spacing"]) == "rapat" and int(p["soil_fertility"]) < 45:
			p["stress_days"] = int(p["stress_days"]) + 1
			stressed_cnt += 1
			if int(p["stress_days"]) >= 2:
				_clear_crop_state(p)
				p["watered"] = false
				p["water_level"] = 0
				if has_mulch:
					p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
				withered_cnt += 1
				overcrowded_withered_cnt += 1
				continue
		elif int(p["soil_fertility"]) >= 45:
			p["stress_days"] = maxi(0, int(p["stress_days"]) - 1)

		if bool(p["watered"]):
			var crop_id: String = str(p["crop"])
			var st: int = int(p["stage"])
			var var_id: String = str(p.get("variety", "reguler"))
			var depth_s: String = str(p["depth"])
			var spacing_s: String = str(p["spacing"])
			var sc_n: int = int(p["seed_count"])

			if st == 0 and not bool(p.get("germinated", false)):
				var depth_penalty_active: bool = false
				var force_rot: bool = false
				var eff_rate: float = 1.0
				if seed_catalog != null:
					var sid: String = SeedCatalog.seed_id_for(crop_id, var_id)
					var fresh: float = storage.freshness_of(sid) if storage != null else 100.0
					eff_rate = seed_catalog.effective_germination(crop_id, var_id, season, s_type, fresh)
				if int(p["till_stage"]) >= 2:
					eff_rate += 0.05
				if sc_n == 2:
					eff_rate += 0.12
				elif sc_n >= 3:
					eff_rate += 0.20
				if depth_s == "dalam":
					if pre_evap_moist > 90:
						force_rot = true
						depth_penalty_active = true
					elif pre_evap_moist > 80:
						eff_rate -= 0.40
						depth_penalty_active = true
					elif s_type == "berpasir" or pre_evap_moist < 40 or is_hot:
						eff_rate += 0.10
				elif depth_s == "dangkal":
					if pre_evap_moist < 25 or weather == "drought":
						eff_rate -= 0.40
						depth_penalty_active = true
					elif s_type == "humus" or pre_evap_moist >= 55:
						eff_rate += 0.08
				if pat_match:
					eff_rate += 0.05
				eff_rate = 0.0 if force_rot else clampf(eff_rate, 0.0, 1.0)
				var germinated_ok: bool = false
				if force_rot or eff_rate <= 0.0:
					germinated_ok = false
				elif seed_catalog != null:
					germinated_ok = seed_catalog.roll_germination_rate(eff_rate, rseed)
				else:
					germinated_ok = true
				if not germinated_ok:
					_clear_crop_state(p)
					p["watered"] = false
					p["water_level"] = 0
					if has_mulch:
						p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
					germ_fail += 1
					if depth_penalty_active:
						depth_failed_cnt += 1
					continue
				p["germinated"] = true
				germ_ok += 1

			var cdef: Dictionary = crops[crop_id]
			if st < int(cdef["final_stage"]):
				var csys: Dictionary = cropping_system_at(k)
				var risk_delta: float = float(csys["pest_mod"])
				if spacing_s == "rapat":
					risk_delta += 0.10
				elif spacing_s == "lebar":
					risk_delta -= 0.10
				if pat_match and str(p["pattern"]) == "zigzag":
					risk_delta -= 0.05

				var st_s: String = str(p.get("status", ""))
				if seed_catalog != null and st_s.is_empty():
					var new_tid: String = _roll_specific_threat(k, p, season, weather, rseed ^ 0x5A5A, risk_delta)
					if not new_tid.is_empty():
						_inflict_threat(p, new_tid)
						st_s = str(p["status"])
						outbreaks += 1
						threat_counts[new_tid] = int(threat_counts.get(new_tid, 0)) + 1

				if st_s.is_empty():
					var extra_days: int = 0
					var need_w: int = water_need_for(p)
					var cur_wl: int = int(p.get("water_level", 1 if bool(p["watered"]) else 0))
					if cur_wl < need_w:
						extra_days += 1
						water_deficit += 1
					var ph: float = float(p["soil_ph"])
					if ph < 5.5 or ph > 7.6:
						extra_days += 1
					if int(p["weed_level"]) >= 2:
						extra_days += 1
					if int(p["repeat_count"]) >= 2:
						extra_days += 1
					if int(p["stress_days"]) >= 1:
						extra_days += 1
					if bool(p["transplant_shock"]):
						extra_days += 1
					if st == 0 and depth_s == "dalam" and s_type == "humus" and pre_evap_moist > 65:
						extra_days += 1
					if seed_catalog != null:
						extra_days += int(seed_catalog.season_suitability(crop_id, season)["extra_days"])
						var min_fert: int = int(seed_catalog.get_variety(var_id).get("min_fertility", 50))
						if int(p["soil_fertility"]) < min_fert:
							extra_days += 1

					var pr: int = int(p["progress"]) + 1
					var need_d: int = int((cdef["stage_days"] as Array)[st]) + extra_days
					if pr >= need_d:
						p["stage"] = st + 1
						p["progress"] = 0
						p["transplant_shock"] = false
						advanced += 1
					else:
						p["progress"] = pr

		# Evaluasi produktivitas lingkungan harian & pembaruan indikator kesehatan tanaman
		if p["crop"] != null:
			var env_d: Dictionary = CropCare.evaluate_environment(p, k, season, weather, weather == "drought" or weather == "dry", seed_catalog, self)
			p["env_score_sum"] = float(p["env_score_sum"]) + float(env_d["score"])
			p["env_score_days"] = int(p["env_score_days"]) + 1
			p["age_days"] = int(p["age_days"]) + 1
			var h_delta: int = 0
			if not bool(p["watered"]) and pre_evap_moist < 30:
				h_delta -= 16 if (weather == "drought" or weather == "dry") else 12
			elif bool(p["watered"]) and int(p.get("water_level", 1)) < water_need_for(p):
				h_delta -= 8
			if int(p["moisture"]) > 85 and not drained:
				h_delta -= 15
			if int(p["weed_level"]) > 0:
				h_delta -= 6 * int(p["weed_level"])
			var cur_st_s: String = str(p.get("status", ""))
			var cur_tid_e: String = str(p.get("threat_id", ""))
			if cur_st_s == "pest" or cur_st_s == "disease":
				var eff_e: String = cur_tid_e if not cur_tid_e.is_empty() else ("wereng" if cur_st_s == "pest" else "blas")
				if eff_e == "wereng":
					h_delta -= 22
				elif eff_e == "tikus":
					h_delta -= 16
					p["rodent_damage"] = int(p.get("rodent_damage", 0)) + 1
					if int(p["stage"]) >= 3 and int(p.get("threat_days", 0)) >= 2:
						_clear_crop_state(p)
						withered_cnt += 1
						p["rodent_trap_days"] = maxi(0, int(p["rodent_trap_days"]) - 1)
						p["watered"] = false
						p["water_level"] = 0
						continue
				elif eff_e == "blas":
					h_delta -= 20
				elif eff_e == "tungro":
					h_delta -= 14
				p["threat_days"] = int(p.get("threat_days", 0)) + 1
			var st_now: int = int(p["stage"])
			if st_now == 1 and int(p["nut_n"]) < 40:
				h_delta -= 8
			elif st_now == 2 and (float(int(p["nut_p"]) + int(p["nut_k"])) * 0.5) < 40.0:
				h_delta -= 8
			if bool(p["watered"]) and cur_st_s.is_empty() and int(env_d["score"]) >= 70:
				h_delta += 10
			p["health"] = clampi(int(p["health"]) + h_delta, 0, 100)
			if int(p["health"]) <= 0:
				_clear_crop_state(p)
				withered_cnt += 1
			elif int(p["health"]) < 55:
				unhealthy_cnt += 1

		p["pest_shield_days"] = maxi(0, int(p["pest_shield_days"]) - 1)
		p["disease_shield_days"] = maxi(0, int(p["disease_shield_days"]) - 1)
		p["organic_boost_days"] = maxi(0, int(p["organic_boost_days"]) - 1)
		p["rodent_trap_days"] = maxi(0, int(p["rodent_trap_days"]) - 1)
		p["day_growth_pct"] = 0.0
		if has_mulch:
			p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
		p["watered"] = false
		p["water_level"] = 0

	last_end_day_report = {
		"grown": advanced,
		"germinated": germ_ok,
		"failed_germination": germ_fail,
		"outbreaks": outbreaks,
		"spreads": spreads,
		"threat_counts": threat_counts,
		"water_deficit": water_deficit,
		"irrigated": irrigated_cnt,
		"weeds_sprouted": weeds_sprouted,
		"waterlogged": waterlogged_cnt,
		"withered": withered_cnt,
		"transplant_withered": transplant_withered_cnt,
		"overcrowded_withered": overcrowded_withered_cnt,
		"depth_failed": depth_failed_cnt,
		"stressed": stressed_cnt,
		"unhealthy": unhealthy_cnt,
	}
	return advanced


func _inflict_threat(p: Dictionary, tid: String) -> void:
	var tdef: Dictionary = CropCare.threat_def(tid)
	if tdef.is_empty():
		return
	p["status"] = str(tdef["status"])
	p["threat_id"] = tid
	p["threat_days"] = 0
	p["threat_diagnosed"] = false


func _roll_specific_threat(pos: Vector2i, p: Dictionary, season: String, weather: String, rseed: int, risk_delta: float) -> String:
	var var_id: String = str(p.get("variety", "reguler"))
	var base_risk: float = 0.14
	if seed_catalog != null:
		var vdef: Dictionary = seed_catalog.get_variety(var_id)
		var res_lvl: float = float(vdef.get("pest_resistance", 2))
		base_risk = clampf(0.24 - res_lvl * 0.045, 0.04, 0.24)
	var rh: int = (rseed ^ 0x9E3779B) & 0x7FFFFFFF
	var roll: float = float(rh % 1000) / 1000.0
	var adj: float = clampf(base_risk + risk_delta, 0.02, 0.45)

	# Hitung bobot spesifik sesuai ekologi masing-masing ancaman
	var w_wereng: float = adj * (1.35 if season in ["Panas", "Semi"] else 0.45)
	if int(p.get("nut_n", 60)) >= 80:
		w_wereng *= 1.45
	if str(p.get("spacing", "sedang")) == "rapat":
		w_wereng *= 1.25
	if int(p.get("pest_shield_days", 0)) > 0:
		w_wereng *= 0.40

	var w_tikus: float = 0.0
	if not is_rodent_protected(pos) and (is_edge_plot(pos) or int(p.get("weed_level", 0)) >= 1):
		w_tikus = adj * (1.45 if season == "Gugur" else 0.65)
		if int(p.get("stage", 0)) >= 2:
			w_tikus *= 1.35
		if int(p.get("weed_level", 0)) >= 1:
			w_tikus *= 1.35

	var w_blas: float = adj * (1.50 if (weather in ["rain", "fog"] or season == "Dingin") else 0.50)
	if int(p.get("moisture", 45)) >= 75:
		w_blas *= 1.35
	if str(p.get("spacing", "sedang")) == "rapat":
		w_blas *= 1.25
	if int(p.get("disease_shield_days", 0)) > 0:
		w_blas *= 0.40

	var w_tungro: float = 0.25 if (has_nearby_wereng(pos, 2) and int(p.get("stage", 0)) <= 2) else 0.0

	var tot: float = w_wereng + w_tikus + w_blas + w_tungro
	if tot <= 0.0 or roll >= minf(0.55, tot):
		return ""
	var pick: float = float((rh >> 6) % 1000) / 1000.0 * tot
	if pick < w_wereng:
		return "wereng"
	pick -= w_wereng
	if pick < w_tikus:
		return "tikus"
	pick -= w_tikus
	if pick < w_blas:
		return "blas"
	return "tungro" if w_tungro > 0.0 else ""


func _clear_crop_state(p: Dictionary) -> void:
	p["crop"] = null
	p["stage"] = 0
	p["progress"] = 0
	p["variety"] = "reguler"
	p["germinated"] = false
	p["status"] = ""
	p["threat_id"] = ""
	p["threat_days"] = 0
	p["threat_diagnosed"] = false
	p["rodent_damage"] = 0
	p["method"] = "direct"
	p["seed_count"] = 1
	p["stress_days"] = 0
	p["transplant_fresh"] = false
	p["transplant_shock"] = false
	p["forked_root"] = false
	p["health"] = 100
	p["age_days"] = 0
	p["day_growth_pct"] = 0.0
	p["env_score_sum"] = 0.0
	p["env_score_days"] = 0


func use_tool(inv: ItemSystem.Inventory, tool_kind: String, crop_arg: String, x: int, y: int, variety: String = "reguler", cfg: Dictionary = {}) -> Dictionary:
	var key := Vector2i(x, y)
	if is_ripe(x, y):
		var hr: Dictionary = harvest(x, y)
		inv.add(hr["item"], int(hr["yield"]), 1)
		return hr
	if plots.has(key) and not str(plots[key].get("status", "")).is_empty() and (tool_kind == "hoe" or tool_kind == "can"):
		var tid_u: String = str(plots[key].get("threat_id", ""))
		if tool_kind == "hoe" and tid_u == "tungro":
			return eradicate_tungro(x, y)
		if tool_kind == "hoe" and tid_u == "tikus" and int(plots[key].get("weed_level", 0)) > 0:
			return clear_weed(x, y)
		if not tid_u.is_empty():
			return {"kind": "wrong_tool", "ok": false, "message": CropCare.wrong_tool_hint(tid_u, tool_kind), "item": ""}
		return treat(x, y)
	if tool_kind == "hoe":
		if plots.has(key) and int(plots[key].get("weed_level", 0)) > 0:
			return clear_weed(x, y)
		return till(x, y)
	if tool_kind == "can":
		return water(x, y)
	if tool_kind == "fertilizer":
		if inv.count("fertilizer") <= 0:
			return {"kind": "fertilize", "ok": false, "message": "Pupuk Kompos habis! Beli di panel Rawat (K) atau Lahan (L).", "item": "fertilizer"}
		var fr: Dictionary = fertilize(x, y)
		if bool(fr["ok"]):
			inv.remove("fertilizer", 1)
		return fr
	if tool_kind in ["liquid_compost", "urea", "npk_chemical"]:
		if inv.count(tool_kind) <= 0:
			return {"kind": "fertilize", "ok": false, "message": "Stok habis! Beli di panel Rawat Tanaman (K).", "item": tool_kind}
		var fr2: Dictionary = apply_fertilizer(x, y, tool_kind)
		if bool(fr2["ok"]):
			inv.remove(tool_kind, 1)
		return fr2
	if tool_kind == "pesticide_bio":
		if inv.count("pesticide_bio") <= 0:
			return {"kind": "pest_control", "ok": false, "message": "Pestisida Nabati habis! Beli di panel Rawat Tanaman (K).", "item": "pesticide_bio"}
		var pcr: Dictionary = apply_pest_control(x, y)
		if bool(pcr["ok"]):
			inv.remove("pesticide_bio", 1)
		return pcr
	if tool_kind == "rat_trap":
		if inv.count("rat_trap") <= 0:
			return {"kind": "rat_trap", "ok": false, "message": "Perangkap Tikus habis! Beli di panel Rawat Tanaman (K).", "item": "rat_trap"}
		var rtr: Dictionary = apply_rat_trap(x, y)
		if bool(rtr["ok"]):
			inv.remove("rat_trap", 1)
		return rtr
	if tool_kind == "fungicide":
		if inv.count("fungicide") <= 0:
			return {"kind": "disease_control", "ok": false, "message": "Fungisida Tembaga habis! Beli di panel Rawat Tanaman (K).", "item": "fungicide"}
		var dcr: Dictionary = apply_disease_control(x, y)
		if bool(dcr["ok"]):
			inv.remove("fungicide", 1)
		return dcr
	if tool_kind == "lime":
		if inv.count("lime") <= 0:
			return {"kind": "lime", "ok": false, "message": "Kapur Dolomit habis! Beli di panel Lahan (L).", "item": "lime"}
		var lr: Dictionary = apply_lime(x, y)
		if bool(lr["ok"]):
			inv.remove("lime", 1)
		return lr
	if tool_kind == "mulch":
		if inv.count("mulch") <= 0:
			return {"kind": "mulch", "ok": false, "message": "Mulsa Organik habis! Beli di panel Lahan (L).", "item": "mulch"}
		var mr: Dictionary = apply_mulch(x, y)
		if bool(mr["ok"]):
			inv.remove("mulch", 1)
		return mr
	if tool_kind == "irrigation":
		if inv.count("irrigation") <= 0:
			return {"kind": "irrigation", "ok": false, "message": "Unit Irigasi habis! Beli di panel Lahan (L).", "item": "irrigation"}
		var ir: Dictionary = install_irrigation(x, y)
		if bool(ir["ok"]):
			inv.remove("irrigation", 1)
		return ir
	if tool_kind == "drainage":
		if inv.count("drainage") <= 0:
			return {"kind": "drainage", "ok": false, "message": "Unit Drainase habis! Beli di panel Lahan (L).", "item": "drainage"}
		var dr: Dictionary = install_drainage(x, y)
		if bool(dr["ok"]):
			inv.remove("drainage", 1)
		return dr
	if tool_kind == "seed":
		var var_id: String = variety if not variety.is_empty() else "reguler"
		var seed_id: String = SeedCatalog.seed_id_for(crop_arg, var_id)
		var c: Dictionary = PlantingTechniques.sanitize_config(cfg)
		var need_seeds: int = int(c["seed_count"])
		var have_seeds: int = inv.count(seed_id)
		if have_seeds > 0 and have_seeds < need_seeds:
			return {"kind": "plant", "ok": false, "message": "Butuh %d benih (stok %d). Ubah jumlah benih di Teknik (T)." % [need_seeds, have_seeds], "item": seed_id}
		var pr: Dictionary = plant(x, y, crop_arg, have_seeds >= need_seeds, var_id, c)
		if bool(pr["ok"]):
			inv.remove(seed_id, need_seeds)
		return pr
	if tool_kind == "seedling":
		var var_id_s: String = variety if not variety.is_empty() else "reguler"
		var seedling_id: String = SeedCatalog.seedling_id_for(crop_arg, var_id_s)
		var tr: Dictionary = transplant(x, y, crop_arg, inv.count(seedling_id) > 0, var_id_s, cfg)
		if bool(tr["ok"]):
			inv.remove(seedling_id, 1)
		return tr
	if tool_kind == "empty":
		return {"kind": "empty", "ok": false, "message": "Slot kosong. Buka Tas (G) untuk memasang bibit atau sarana.", "item": ""}
	return {"kind": "none", "ok": false, "message": "", "item": ""}


func preview(inv: ItemSystem.Inventory, tool_kind: String, crop_arg: String, x: int, y: int, variety: String = "reguler", cfg: Dictionary = {}) -> String:
	if not map_data.in_bounds(x, y) or not is_farmable(x, y):
		return "info"
	if is_ripe(x, y):
		return "ok"
	var key := Vector2i(x, y)
	var has_plot: bool = plots.has(key)
	var p: Dictionary = plots[key] if has_plot else {}
	var has_status: bool = has_plot and not str(p.get("status", "")).is_empty()
	if tool_kind == "hoe":
		if not has_plot or has_status:
			return "ok"
		if int(p.get("weed_level", 0)) > 0:
			return "ok"
		if p["crop"] == null and int(p.get("till_stage", 1)) < 2:
			return "ok"
		return "bad"
	if tool_kind == "can":
		if not has_plot:
			return "bad"
		var wl: int = int(p.get("water_level", 1 if bool(p["watered"]) else 0))
		return "ok" if (wl < water_need_for(p) or has_status) else "bad"
	if tool_kind == "fertilizer":
		if not has_plot or inv.count("fertilizer") <= 0:
			return "bad"
		var n_low: bool = int(p.get("nut_n", p.get("soil_fertility", 75))) < 100
		var p_low: bool = int(p.get("nut_p", p.get("soil_fertility", 75))) < 100
		var k_low: bool = int(p.get("nut_k", p.get("soil_fertility", 75))) < 100
		return "ok" if (n_low or p_low or k_low) else "bad"
	if tool_kind in ["liquid_compost", "urea", "npk_chemical"]:
		if not has_plot or inv.count(tool_kind) <= 0:
			return "bad"
		var npk_open: bool = int(p.get("nut_n", 75)) < 100 or int(p.get("nut_p", 75)) < 100 or int(p.get("nut_k", 75)) < 100
		var h_open: bool = (tool_kind == "liquid_compost" and int(p.get("health", 100)) < 100)
		return "ok" if (npk_open or h_open) else "bad"
	if tool_kind == "pesticide_bio":
		var tid_pb: String = str(p.get("threat_id", "")) if has_plot else ""
		var valid_pb: bool = has_plot and inv.count("pesticide_bio") > 0 and (tid_pb == "wereng" or (tid_pb.is_empty() and (str(p.get("status", "")) == "pest" or int(p.get("pest_shield_days", 0)) < 3)))
		return "ok" if valid_pb else "bad"
	if tool_kind == "rat_trap":
		var tid_rt: String = str(p.get("threat_id", "")) if has_plot else ""
		var valid_rt: bool = has_plot and inv.count("rat_trap") > 0 and (tid_rt == "tikus" or (tid_rt.is_empty() and int(p.get("rodent_trap_days", 0)) < 5))
		return "ok" if valid_rt else "bad"
	if tool_kind == "fungicide":
		var tid_fg: String = str(p.get("threat_id", "")) if has_plot else ""
		var valid_fg: bool = has_plot and inv.count("fungicide") > 0 and (tid_fg == "blas" or (tid_fg.is_empty() and (str(p.get("status", "")) == "disease" or int(p.get("disease_shield_days", 0)) < 3)))
		return "ok" if valid_fg else "bad"
	if tool_kind == "lime":
		return "ok" if (has_plot and inv.count("lime") > 0 and float(p.get("soil_ph", 6.5)) < 7.0) else "bad"
	if tool_kind == "mulch":
		return "ok" if (has_plot and inv.count("mulch") > 0) else "bad"
	if tool_kind == "irrigation":
		return "ok" if (has_plot and inv.count("irrigation") > 0 and not bool(p.get("has_irrigation", false))) else "bad"
	if tool_kind == "drainage":
		return "ok" if (has_plot and inv.count("drainage") > 0 and not bool(p.get("has_drainage", false))) else "bad"
	if tool_kind == "seed":
		var var_id: String = variety if not variety.is_empty() else "reguler"
		var seed_id: String = SeedCatalog.seed_id_for(crop_arg, var_id)
		var need_seeds: int = clampi(int(cfg.get("seed_count", 1)), 1, 3) if not cfg.is_empty() else 1
		return "ok" if (has_plot and p["crop"] == null and inv.count(seed_id) >= need_seeds) else "bad"
	if tool_kind == "seedling":
		var var_id_s: String = variety if not variety.is_empty() else "reguler"
		var seedling_id: String = SeedCatalog.seedling_id_for(crop_arg, var_id_s)
		return "ok" if (has_plot and p["crop"] == null and inv.count(seedling_id) > 0) else "bad"
	if tool_kind == "empty":
		return "info"
	return "bad"


func to_dict() -> Array:
	var out: Array = []
	for k in plots.keys():
		var p: Dictionary = plots[k]
		_ensure_land_fields(p, k.x, k.y)
		var ext: Dictionary = {
			"till_stage": int(p["till_stage"]),
			"moisture": int(p["moisture"]),
			"soil_ph": float(p["soil_ph"]),
			"nut_n": int(p["nut_n"]),
			"nut_p": int(p["nut_p"]),
			"nut_k": int(p["nut_k"]),
			"has_irrigation": bool(p["has_irrigation"]),
			"has_drainage": bool(p["has_drainage"]),
			"weed_level": int(p["weed_level"]),
			"weed_days": int(p["weed_days"]),
			"waterlog_days": int(p["waterlog_days"]),
			"mulch_days": int(p["mulch_days"]),
			"last_crop": str(p["last_crop"]),
			"repeat_count": int(p["repeat_count"]),
			"method": str(p["method"]),
			"spacing": str(p["spacing"]),
			"depth": str(p["depth"]),
			"seed_count": int(p["seed_count"]),
			"pattern": str(p["pattern"]),
			"stress_days": int(p["stress_days"]),
			"transplant_fresh": bool(p["transplant_fresh"]),
			"transplant_shock": bool(p["transplant_shock"]),
			"forked_root": bool(p["forked_root"]),
			"crop_history": (p["crop_history"] as Array).duplicate(),
			"health": int(p["health"]),
			"age_days": int(p["age_days"]),
			"day_growth_pct": float(p["day_growth_pct"]),
			"env_score_sum": float(p["env_score_sum"]),
			"env_score_days": int(p["env_score_days"]),
			"pest_shield_days": int(p["pest_shield_days"]),
			"disease_shield_days": int(p["disease_shield_days"]),
			"chem_load": int(p["chem_load"]),
			"organic_boost_days": int(p["organic_boost_days"]),
			"last_fert_kind": str(p["last_fert_kind"]),
			"threat_id": str(p["threat_id"]),
			"threat_days": int(p["threat_days"]),
			"threat_diagnosed": bool(p["threat_diagnosed"]),
			"rodent_damage": int(p["rodent_damage"]),
			"rodent_trap_days": int(p["rodent_trap_days"]),
		}
		out.append([
			k.x,
			k.y,
			bool(p["watered"]),
			p["crop"],
			int(p["stage"]),
			int(p["progress"]),
			str(p.get("variety", "reguler")),
			bool(p.get("germinated", false)),
			int(p.get("water_level", 1 if bool(p["watered"]) else 0)),
			int(p["soil_fertility"]),
			str(p.get("status", "")),
			ext,
		])
	return out


func load_dict(data: Array) -> void:
	plots.clear()
	for row in data:
		var x_i: int = int(row[0])
		var y_i: int = int(row[1])
		var key := Vector2i(x_i, y_i)
		var s_type: String = soil_type_at(x_i, y_i)
		var w_b: bool = bool(row[2])
		var st_n: int = int(row[4])
		var has_8: bool = row.size() >= 8
		var has_11: bool = row.size() >= 11
		var has_12: bool = row.size() >= 12 and typeof(row[11]) == TYPE_DICTIONARY
		var def_f: int = int(row[9]) if has_11 else _default_fertility(x_i, y_i)
		var ext: Dictionary = row[11] if has_12 else {}
		var lc_s: String = str(ext.get("last_crop", ""))
		var hist_raw: Variant = ext.get("crop_history", null)
		var hist_arr: Array = []
		if typeof(hist_raw) == TYPE_ARRAY:
			for h in (hist_raw as Array):
				var hs: String = str(h)
				if not hs.is_empty():
					hist_arr.append(hs)
			while hist_arr.size() > 3:
				hist_arr.pop_front()
		elif not lc_s.is_empty():
			hist_arr.append(lc_s)
		var sp_s: String = str(ext.get("spacing", "sedang"))
		if not (sp_s in PlantingTechniques.SPACINGS):
			sp_s = "sedang"
		var dp_s: String = str(ext.get("depth", "sedang"))
		if not (dp_s in PlantingTechniques.DEPTHS):
			dp_s = "sedang"
		var pat_s: String = str(ext.get("pattern", "bebas"))
		if not (pat_s in PlantingTechniques.PATTERNS):
			pat_s = "bebas"
		var plot: Dictionary = {
			"watered": w_b,
			"crop": row[3],
			"stage": st_n,
			"progress": int(row[5]),
			"variety": str(row[6]) if has_8 else "reguler",
			"germinated": bool(row[7]) if has_8 else (st_n > 0),
			"water_level": int(row[8]) if has_11 else (1 if w_b else 0),
			"soil_fertility": def_f,
			"status": str(row[10]) if has_11 else "",
			"till_stage": clampi(int(ext.get("till_stage", 1)), 1, 2),
			"moisture": clampi(int(ext.get("moisture", default_moisture_for(s_type))), 0, 100),
			"soil_ph": clampf(float(ext.get("soil_ph", default_ph_for(s_type))), 4.5, 8.5),
			"nut_n": clampi(int(ext.get("nut_n", def_f)), 0, 100),
			"nut_p": clampi(int(ext.get("nut_p", def_f)), 0, 100),
			"nut_k": clampi(int(ext.get("nut_k", def_f)), 0, 100),
			"has_irrigation": bool(ext.get("has_irrigation", false)),
			"has_drainage": bool(ext.get("has_drainage", false)),
			"weed_level": clampi(int(ext.get("weed_level", 0)), 0, 2),
			"weed_days": clampi(int(ext.get("weed_days", 0)), 0, 3),
			"waterlog_days": clampi(int(ext.get("waterlog_days", 0)), 0, 3),
			"mulch_days": clampi(int(ext.get("mulch_days", 0)), 0, 5),
			"last_crop": lc_s,
			"repeat_count": maxi(0, int(ext.get("repeat_count", 0))),
			"method": "transplant" if str(ext.get("method", "direct")) == "transplant" else "direct",
			"spacing": sp_s,
			"depth": dp_s,
			"seed_count": clampi(int(ext.get("seed_count", 1)), 1, 3),
			"pattern": pat_s,
			"stress_days": clampi(int(ext.get("stress_days", 0)), 0, 3),
			"transplant_fresh": bool(ext.get("transplant_fresh", false)),
			"transplant_shock": bool(ext.get("transplant_shock", false)),
			"forked_root": bool(ext.get("forked_root", false)),
			"crop_history": hist_arr,
			"health": clampi(int(ext.get("health", 100)), 0, 100),
			"age_days": maxi(0, int(ext.get("age_days", 0))),
			"day_growth_pct": clampf(float(ext.get("day_growth_pct", 0.0)), 0.0, 100.0),
			"env_score_sum": maxf(0.0, float(ext.get("env_score_sum", 0.0))),
			"env_score_days": maxi(0, int(ext.get("env_score_days", 0))),
			"pest_shield_days": clampi(int(ext.get("pest_shield_days", 0)), 0, 3),
			"disease_shield_days": clampi(int(ext.get("disease_shield_days", 0)), 0, 3),
			"chem_load": maxi(0, int(ext.get("chem_load", 0))),
			"organic_boost_days": clampi(int(ext.get("organic_boost_days", 0)), 0, 3),
			"last_fert_kind": str(ext.get("last_fert_kind", "")),
			"threat_id": str(ext.get("threat_id", "")),
			"threat_days": maxi(0, int(ext.get("threat_days", 0))),
			"threat_diagnosed": bool(ext.get("threat_diagnosed", false)),
			"rodent_damage": maxi(0, int(ext.get("rodent_damage", 0))),
			"rodent_trap_days": clampi(int(ext.get("rodent_trap_days", 0)), 0, 5),
		}
		sync_fertility(plot)
		plots[key] = plot
