class_name PlantingTechniques
extends RefCounted
## Definisi & evaluasi teknik penanaman: jarak, kedalaman, jumlah benih per lubang,
## pola penanaman (bebas/baris/zigzag/blok), serta rekomendasi varietas & kondisi lahan.

const STATE_KEY: String = "planting_config"

const SPACINGS: Array[String] = ["rapat", "sedang", "lebar"]
const DEPTHS: Array[String] = ["dangkal", "sedang", "dalam"]
const SEED_COUNTS: Array[int] = [1, 2, 3]
const PATTERNS: Array[String] = ["bebas", "baris", "zigzag", "blok"]

const SPACING_INFO: Dictionary = {
	"rapat": {"label": "Rapat", "desc": "Potensi hasil +1, tapi NPK x1.25 & risiko hama +10%. Hindari 3 benih di tanah miskin!"},
	"sedang": {"label": "Sedang", "desc": "Seimbang untuk sebagian besar komoditas dan kondisi lahan."},
	"lebar": {"label": "Lebar", "desc": "Hemat NPK x0.80 & tekan risiko hama -10%. Ideal untuk tanah kurang subur/lembap."},
}

const DEPTH_INFO: Dictionary = {
	"dangkal": {"label": "Dangkal", "desc": "Ideal di humus/lembap (+8% kecambah). Rawan kering -40% bila tanah <25% atau kemarau."},
	"sedang": {"label": "Sedang", "desc": "Aman di tanah lempung gembur dan kelembapan normal."},
	"dalam": {"label": "Dalam", "desc": "Ideal di berpasir/kering (+10% kecambah). Busuk -40% (>80% air) / gagal (>90% air)!"},
}

const PATTERN_INFO: Dictionary = {
	"bebas": {"label": "Bebas", "desc": "Tanpa panduan pola khusus di kebun."},
	"baris": {"label": "Baris", "desc": "Lajur horizontal sejenis. Penguapan berkurang -10% & bonus kecambah +5%."},
	"zigzag": {"label": "Zig-Zag", "desc": "Selang-seling catur (tumpang sari). Tekan hama -5% & bonus kecambah +5%."},
	"blok": {"label": "Blok 2×2", "desc": "Kelompok persegi 2×2 sejenis. Siap panen blok & bonus kecambah +5%."},
}

const DEFAULT_CONFIG: Dictionary = {
	"spacing": "sedang",
	"depth": "sedang",
	"seed_count": 1,
	"pattern": "bebas",
	"show_guide": false,
}


static func sanitize_config(raw: Variant) -> Dictionary:
	var src: Dictionary = raw if typeof(raw) == TYPE_DICTIONARY else {}
	var sp: String = str(src.get("spacing", "sedang"))
	if not (sp in SPACINGS):
		sp = "sedang"
	var dp: String = str(src.get("depth", "sedang"))
	if not (dp in DEPTHS):
		dp = "sedang"
	var sc: int = clampi(int(src.get("seed_count", 1)), 1, 3)
	var pat: String = str(src.get("pattern", "bebas"))
	if not (pat in PATTERNS):
		pat = "bebas"
	var guide: bool = bool(src.get("show_guide", false))
	return {
		"spacing": sp,
		"depth": dp,
		"seed_count": sc,
		"pattern": pat,
		"show_guide": guide,
	}


static func spacing_label(sp: String) -> String:
	return str((SPACING_INFO.get(sp, SPACING_INFO["sedang"]) as Dictionary)["label"])


static func depth_label(dp: String) -> String:
	return str((DEPTH_INFO.get(dp, DEPTH_INFO["sedang"]) as Dictionary)["label"])


static func pattern_label(pat: String) -> String:
	return str((PATTERN_INFO.get(pat, PATTERN_INFO["bebas"]) as Dictionary)["label"])


static func short_summary(cfg: Dictionary, method: String = "direct") -> String:
	var c: Dictionary = sanitize_config(cfg)
	var m_lbl: String = "Pindah" if method == "transplant" else "Langsung"
	var sc_txt: String = "1b" if method == "transplant" else ("%db" % int(c["seed_count"]))
	return "%s • %s • %s • %s • %s" % [
		m_lbl,
		spacing_label(str(c["spacing"])),
		depth_label(str(c["depth"])),
		sc_txt,
		pattern_label(str(c["pattern"])),
	]


static func pattern_zone(x: int, y: int, pattern: String) -> int:
	if pattern == "baris":
		return posmod(y, 2)
	if pattern == "zigzag":
		return posmod(x + y, 2)
	if pattern == "blok":
		var bx: int = floori(float(x - 14) / 2.0)
		var by: int = floori(float(y - 24) / 2.0)
		return posmod(bx + by, 2)
	return 0


static func evaluate_tile_pattern(farm: FarmField, pos: Vector2i, pattern: String) -> Dictionary:
	if pattern == "bebas" or farm == null or not farm.plots.has(pos):
		return {"matched": false, "pattern": pattern, "label": "Bebas"}
	var p: Dictionary = farm.plots[pos]
	var crop_id: Variant = p.get("crop", null)
	if crop_id == null:
		return {"matched": false, "pattern": pattern, "label": "Kosong"}
	var cid: String = str(crop_id)
	if pattern == "baris":
		var has_lr_same: bool = false
		for d in [Vector2i.LEFT, Vector2i.RIGHT]:
			var nb: Vector2i = pos + d
			if farm.plots.has(nb) and str(farm.plots[nb].get("crop", "")) == cid:
				has_lr_same = true
		var ud_conflict: bool = false
		for d2 in [Vector2i.UP, Vector2i.DOWN]:
			var nb2: Vector2i = pos + d2
			if farm.plots.has(nb2) and str(farm.plots[nb2].get("crop", "")) == cid:
				ud_conflict = true
		var ok_row: bool = has_lr_same and not ud_conflict
		return {"matched": ok_row, "pattern": "baris", "label": "Sesuai Baris" if ok_row else "Belum Baris"}
	if pattern == "zigzag":
		var ortho_same: bool = false
		var ortho_diff: bool = false
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var nb: Vector2i = pos + d
			if farm.plots.has(nb) and farm.plots[nb].get("crop", null) != null:
				if str(farm.plots[nb]["crop"]) == cid:
					ortho_same = true
				else:
					ortho_diff = true
		var diag_same: bool = false
		for dd in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			var nbd: Vector2i = pos + dd
			if farm.plots.has(nbd) and str(farm.plots[nbd].get("crop", "")) == cid:
				diag_same = true
		var ok_zz: bool = (not ortho_same) and (ortho_diff or diag_same)
		return {"matched": ok_zz, "pattern": "zigzag", "label": "Sesuai Zig-Zag" if ok_zz else "Belum Zig-Zag"}
	if pattern == "blok":
		var ok_blk: bool = false
		for ox in [0, -1]:
			for oy in [0, -1]:
				var all_same: bool = true
				for i in [0, 1]:
					for j in [0, 1]:
						var t := Vector2i(pos.x + ox + i, pos.y + oy + j)
						if not farm.plots.has(t) or str(farm.plots[t].get("crop", "")) != cid:
							all_same = false
							break
					if not all_same:
						break
				if all_same:
					ok_blk = true
					break
			if ok_blk:
				break
		return {"matched": ok_blk, "pattern": "blok", "label": "Sesuai Blok 2×2" if ok_blk else "Belum Blok"}
	return {"matched": false, "pattern": pattern, "label": "Bebas"}


static func crop_name_id(crop_id: String, catalog: SeedCatalog = null) -> String:
	if catalog != null:
		var nm: String = str(catalog.get_commodity(crop_id).get("name", ""))
		if not nm.is_empty():
			return nm
	if crop_id == "turnip":
		return "Lobak"
	if crop_id == "carrot":
		return "Wortel"
	if crop_id == "tomato":
		return "Tomat"
	return crop_id.capitalize()


static func recommend(crop_id: String, variety_id: String, plot: Dictionary, tile_pos: Vector2i, season: String, is_drought: bool, catalog: SeedCatalog) -> Dictionary:
	var s_type: String = FarmField.soil_type_at(tile_pos.x, tile_pos.y)
	var s_name: String = catalog.soil_name(s_type) if catalog != null else s_type
	var moist: int = int(plot.get("moisture", FarmField.default_moisture_for(s_type)))
	var fert: int = int(plot.get("soil_fertility", catalog.soil_base_fertility(s_type) if catalog != null else 75))
	var till_st: int = int(plot.get("till_stage", 1))
	var vdef: Dictionary = catalog.get_variety(variety_id) if catalog != null else {}
	var min_fert: int = int(vdef.get("min_fertility", 50))
	var cls_id: String = catalog.classification_of(crop_id) if catalog != null else ("sayuran_buah" if crop_id == "tomato" else "umbi")
	var c_label: String = crop_name_id(crop_id, catalog)

	var method: String = "transplant" if cls_id == "sayuran_buah" else "direct"
	var spacing: String = "sedang"
	var depth: String = "sedang"
	var seed_count: int = 1
	var reasons: Array[String] = []

	if method == "transplant":
		reasons.append("Sayuran buah (%s) ideal lewat persemaian lalu tanam pindah (hemat hari & mulai Tahap 1)." % c_label)
	else:
		reasons.append("Komoditas umbi (%s) ideal tanam langsung agar akar tumbuh lurus & tidak bercabang." % c_label)

	if variety_id == "lokal" and method == "direct":
		seed_count = 2
		reasons.append("Varietas Lokal (kecambah 75%) dianjurkan 2 benih/lubang agar peluang tumbuh lebih aman.")
	elif variety_id == "unggul" or variety_id == "premium":
		seed_count = 1
		if fert < min_fert + 10:
			spacing = "lebar"
			reasons.append("Varietas %s butuh nutrisi tinggi; jarak Lebar menghemat NPK." % variety_id.capitalize())
		else:
			reasons.append("Varietas %s bernutrisi tinggi: cukup 1 benih/lubang agar tak berebut unsur hara." % variety_id.capitalize())

	if s_type == "berpasir" or moist < 35 or is_drought:
		depth = "dalam"
		reasons.append("Tanah %s/kering (%d%%): tanam Dalam menahan kelembapan benih." % [s_name, moist])
		if is_drought:
			spacing = "lebar"
			reasons.append("Saat kemarau, jarak Lebar mengurangi kompetisi air & stres.")
	elif moist > 80 or (s_type == "humus" and moist >= 65):
		depth = "dangkal"
		spacing = "lebar"
		reasons.append("Tanah %s sangat lembap (%d%%): tanam Dangkal & Lebar mencegah busuk." % [s_name, moist])
	else:
		depth = "sedang"
		reasons.append("Kelembapan normal (%d%%) cocok dengan kedalaman Sedang." % moist)

	if fert < 50:
		spacing = "lebar"
		seed_count = 1
		reasons.append("Kesuburan rendah (%d%%): wajib jarak Lebar & 1 benih agar tidak stres/layu." % fert)

	if till_st < 2 and cls_id == "umbi":
		reasons.append("Tanah masih Lv.%d — cangkul ulang ke Lv.2 (gembur) terutama bila ingin tanam pindah umbi." % till_st)

	if season == "Panas" and depth == "dangkal" and moist < 45:
		depth = "sedang"

	return {
		"method": method,
		"spacing": spacing,
		"depth": depth,
		"seed_count": seed_count,
		"reasons": reasons,
		"soil_type": s_type,
		"soil_name": s_name,
		"soil_fertility": fert,
		"moisture": moist,
		"till_stage": till_st,
	}


static func evaluate_fit(cfg: Dictionary, method: String, crop_id: String, variety_id: String, plot: Dictionary, tile_pos: Vector2i, season: String, is_drought: bool, catalog: SeedCatalog) -> Dictionary:
	var c: Dictionary = sanitize_config(cfg)
	var spacing: String = str(c["spacing"])
	var depth: String = str(c["depth"])
	var seed_count: int = 1 if method == "transplant" else int(c["seed_count"])

	var s_type: String = FarmField.soil_type_at(tile_pos.x, tile_pos.y)
	var moist: int = int(plot.get("moisture", FarmField.default_moisture_for(s_type)))
	var fert: int = int(plot.get("soil_fertility", catalog.soil_base_fertility(s_type) if catalog != null else 75))
	var till_st: int = int(plot.get("till_stage", 1))
	var ph: float = float(plot.get("soil_ph", FarmField.default_ph_for(s_type)))
	var cls_id: String = catalog.classification_of(crop_id) if catalog != null else ("sayuran_buah" if crop_id == "tomato" else "umbi")
	var base_germ: float = catalog.effective_germination(crop_id, variety_id, season, s_type, 100.0) if catalog != null else 0.88
	if till_st >= 2:
		base_germ = minf(1.0, base_germ + 0.05)

	var score: int = 80
	var warnings: Array[String] = []
	var bonuses: Array[String] = []
	var germ_mod: float = 0.0

	if method == "transplant":
		if cls_id == "sayuran_buah":
			score += 15
			bonuses.append("Tanam pindah optimal untuk sayuran buah (+hemat waktu, mulai Tahap 1).")
		else:
			score -= 10
			if till_st < 2:
				score -= 25
				warnings.append("RISIKO KETAT: Umbi dipindah di tanah Lv.1 — gagal 25% & hasil -1 (umbi bercabang).")
			else:
				warnings.append("Umbi lebih cocok tanam langsung; tetap pastikan tanah gembur Lv.2.")
		if moist < 35:
			score -= 20
			warnings.append("PERINGATAN LAYU: Tanah kering (<35%) — wajib siram di malam pertama pindah tanam!")
		if ph < 5.5 or ph > 7.6:
			score -= 10
			warnings.append("pH ekstrem (%.1f) memicu stres pindah tanam (+1 hari)." % ph)
	else:
		if cls_id == "umbi":
			score += 10
			bonuses.append("Tanam langsung cocok untuk akar umbi.")
		else:
			score -= 5

		if seed_count == 2:
			germ_mod += 0.12
			bonuses.append("2 benih/lubang: daya kecambah +12% & peluang hasil +1.")
		elif seed_count == 3:
			germ_mod += 0.20
			bonuses.append("3 benih/lubang: daya kecambah +20%.")

		if depth == "dalam":
			if moist > 90:
				score -= 55
				germ_mod = -1.0
				warnings.append("BAHAYA BUSUK: Kedalaman Dalam di genangan >90% menggagalkan kecambah total!")
			elif moist > 80:
				score -= 35
				germ_mod -= 0.40
				warnings.append("RISIKO BUSUK: Kedalaman Dalam di tanah >80% lembap (-40% kecambah).")
			elif s_type == "berpasir" or moist < 40 or is_drought:
				score += 15
				germ_mod += 0.10
				bonuses.append("Kedalaman Dalam cocok di tanah berpasir/kering (+10% kecambah).")
			elif s_type == "humus" and moist > 65:
				score -= 10
				warnings.append("Tanah humus basah + tanam Dalam memperlambat tumbuh awal (+1 hari).")
		elif depth == "dangkal":
			if moist < 25 or is_drought:
				score -= 35
				germ_mod -= 0.40
				warnings.append("RISIKO KERING: Tanam Dangkal di tanah <25%/kemarau (-40% kecambah).")
			elif s_type == "humus" or moist >= 55:
				score += 12
				germ_mod += 0.08
				bonuses.append("Kedalaman Dangkal cocok di tanah humus/lembap (+8% kecambah).")

	if spacing == "rapat":
		if seed_count >= 3 and fert < 45:
			score -= 45
			warnings.append("BAHAYA LAYU: 3 benih + Rapat di kesuburan <45% melayukan tanaman dalam 2 malam!")
		elif fert < 55:
			score -= 20
			warnings.append("Tanah kurang subur untuk jarak Rapat (NPK x1.25).")
		else:
			bonuses.append("Jarak Rapat berpotensi hasil +1 (NPK x1.25, risiko hama +10%).")
	elif spacing == "lebar":
		score += 5
		bonuses.append("Jarak Lebar hemat NPK x0.80 & tekan hama -10%.")

	if str(c["pattern"]) != "bebas":
		bonuses.append("Pola aktif: %s (+5%% kecambah bila sesuai tata letak)." % pattern_label(str(c["pattern"])))

	var eff_germ: float = 1.0 if method == "transplant" else (0.0 if germ_mod <= -1.0 else clampf(base_germ + germ_mod, 0.0, 1.0))
	score = clampi(score, 0, 100)
	var label: String = "Optimal" if score >= 80 else ("Cukup" if score >= 55 else "Kurang")
	return {
		"score": score,
		"label": label,
		"warnings": warnings,
		"bonuses": bonuses,
		"germ_preview_pct": roundi(eff_germ * 100.0),
	}
