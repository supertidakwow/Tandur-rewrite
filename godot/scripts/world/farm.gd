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
	return {"kind": "fertilize", "ok": true, "message": "Pupuk +30 N/P/K! Kesuburan %d%%." % next_fert, "item": "fertilizer", "fertility": next_fert}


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
		p["transplant_fresh"] = false
		p["transplant_shock"] = false
	else:
		p["crop"] = null
		p["stage"] = 0
		p["progress"] = 0
		p["variety"] = "reguler"
		p["germinated"] = false
		p["status"] = ""
		p["method"] = "direct"
		p["seed_count"] = 1
		p["stress_days"] = 0
		p["transplant_fresh"] = false
		p["transplant_shock"] = false
		p["forked_root"] = false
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
	var advanced: int = 0
	var germ_ok: int = 0
	var germ_fail: int = 0
	var outbreaks: int = 0
	var water_deficit: int = 0
	var irrigated_cnt: int = 0
	var weeds_sprouted: int = 0
	var waterlogged_cnt: int = 0
	var withered_cnt: int = 0
	var transplant_withered_cnt: int = 0
	var overcrowded_withered_cnt: int = 0
	var depth_failed_cnt: int = 0
	var stressed_cnt: int = 0

	# Pastikan seluruh petak punya field tanah lengkap
	for k0 in plots.keys():
		_ensure_land_fields(plots[k0], k0.x, k0.y)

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
			# Petak bera memulihkan kesuburan alami (+6 N/P/K, +10 bila bermulsa)
			var rec: int = 10 if has_mulch else 6
			p["nut_n"] = mini(100, int(p["nut_n"]) + rec)
			p["nut_p"] = mini(100, int(p["nut_p"]) + rec)
			p["nut_k"] = mini(100, int(p["nut_k"]) + rec)
			sync_fertility(p)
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
					var ob: String = seed_catalog.roll_outbreak_adjusted(var_id, season, weather, rseed ^ 0x5A5A, risk_delta)
					if not ob.is_empty():
						p["status"] = ob
						st_s = ob
						outbreaks += 1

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

		if has_mulch:
			p["mulch_days"] = maxi(0, int(p["mulch_days"]) - 1)
		p["watered"] = false
		p["water_level"] = 0

	last_end_day_report = {
		"grown": advanced,
		"germinated": germ_ok,
		"failed_germination": germ_fail,
		"outbreaks": outbreaks,
		"water_deficit": water_deficit,
		"irrigated": irrigated_cnt,
		"weeds_sprouted": weeds_sprouted,
		"waterlogged": waterlogged_cnt,
		"withered": withered_cnt,
		"transplant_withered": transplant_withered_cnt,
		"overcrowded_withered": overcrowded_withered_cnt,
		"depth_failed": depth_failed_cnt,
		"stressed": stressed_cnt,
	}
	return advanced


func _clear_crop_state(p: Dictionary) -> void:
	p["crop"] = null
	p["stage"] = 0
	p["progress"] = 0
	p["variety"] = "reguler"
	p["germinated"] = false
	p["status"] = ""
	p["method"] = "direct"
	p["seed_count"] = 1
	p["stress_days"] = 0
	p["transplant_fresh"] = false
	p["transplant_shock"] = false
	p["forked_root"] = false


func use_tool(inv: ItemSystem.Inventory, tool_kind: String, crop_arg: String, x: int, y: int, variety: String = "reguler", cfg: Dictionary = {}) -> Dictionary:
	var key := Vector2i(x, y)
	if is_ripe(x, y):
		var hr: Dictionary = harvest(x, y)
		inv.add(hr["item"], int(hr["yield"]), 1)
		return hr
	if plots.has(key) and not str(plots[key].get("status", "")).is_empty() and (tool_kind == "hoe" or tool_kind == "can"):
		return treat(x, y)
	if tool_kind == "hoe":
		if plots.has(key) and int(plots[key].get("weed_level", 0)) > 0:
			return clear_weed(x, y)
		return till(x, y)
	if tool_kind == "can":
		return water(x, y)
	if tool_kind == "fertilizer":
		if inv.count("fertilizer") <= 0:
			return {"kind": "fertilize", "ok": false, "message": "Pupuk Kompos habis! Beli di panel Lahan (L).", "item": "fertilizer"}
		var fr: Dictionary = fertilize(x, y)
		if bool(fr["ok"]):
			inv.remove("fertilizer", 1)
		return fr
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
		}
		sync_fertility(plot)
		plots[key] = plot
