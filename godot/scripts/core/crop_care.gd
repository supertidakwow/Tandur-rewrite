class_name CropCare
extends RefCounted
## Inti Crop Growth & Maintenance (Pertumbuhan & Perawatan):
## 4 fase pertumbuhan, indikator kesehatan, katalog pupuk organik vs anorganik,
## pengaruh cuaca/musim/air/nutrisi terhadap produktivitas, serta rekomendasi perawatan.

const PHASES: Array[Dictionary] = [
	{"id": "germination", "name": "Perkecambahan", "short": "Kecambah", "focus": "Kelembapan & kedalaman tanam"},
	{"id": "vegetative", "name": "Vegetatif", "short": "Vegetatif", "focus": "Nitrogen (N) & kecukupan air"},
	{"id": "generative", "name": "Generatif", "short": "Generatif", "focus": "Fosfor (P), Kalium (K) & sinar cerah"},
	{"id": "maturation", "name": "Pematangan", "short": "Matang", "focus": "Siap dipanen"},
]

const CARE_SHOP_IDS: Array[String] = [
	"fertilizer",
	"liquid_compost",
	"urea",
	"npk_chemical",
	"pesticide_bio",
	"rat_trap",
	"fungicide",
]

const THREAT_ORDER: Array[String] = ["wereng", "tikus", "blas", "tungro"]

const THREATS: Dictionary = {
	"wereng": {
		"id": "wereng",
		"name": "Wereng",
		"status": "pest",
		"type_label": "Hama Serangga",
		"badge": "W",
		"color": Color(0.82, 0.36, 0.14),
		"peak_seasons": ["Panas", "Semi"],
		"cure_tool": "pesticide_bio",
		"cure_name": "Pestisida Nabati",
		"symptom_short": "Titik serangga cokelat di pangkal batang & daun mengering oranye (hopperburn).",
		"symptom_detail": "Terlihat titik-titik cokelat kecil bergerak di pangkal batang serta tepi daun mengering cokelat-oranye seperti terbakar.",
		"trigger_desc": "Dominan saat Panas/Semi; dipicu Nitrogen tinggi (N ≥ 80), jarak rapat, dan monokultur.",
		"spread_desc": "Meloncat ke 4 petak tetangga ortogonal (+) tiap malam. Setelah ≥ 1 malam dapat menularkan virus Tungro!",
		"solution_desc": "Semprot Pestisida Nabati (pesticide_bio) untuk membasmi Wereng, +18 sehat, dan aktifkan perisai 3 hari.",
		"prevention_desc": "Gunakan jarak lebar, tumpang sari beda klasifikasi, dan jangan berlebihan memupuk Urea.",
	},
	"tikus": {
		"id": "tikus",
		"name": "Tikus",
		"status": "pest",
		"type_label": "Hama Pengerat",
		"badge": "T",
		"color": Color(0.46, 0.34, 0.24),
		"peak_seasons": ["Gugur"],
		"cure_tool": "rat_trap",
		"cure_name": "Perangkap Tikus",
		"symptom_short": "Batang/buah tampak terpotong pendek & ada goresan tanah gelap di pinggir petak.",
		"symptom_detail": "Tanaman tampak tergerogoti lebih pendek dengan bekas tanah teracak di tepi petak; hasil panen berkurang tiap malam.",
		"trigger_desc": "Dominan saat Gugur & fase pematangan; muncul dari petak tepi kebun atau petak bergulma.",
		"spread_desc": "Menyusuri tepi kebun & gulma ke 1 petak tetangga (+). Diblokir total oleh Perangkap Tikus radius + (5 petak).",
		"solution_desc": "Pasang Perangkap Tikus (rat_trap) untuk mengusir tikus & melindungi petak ini + 4 tetangga (+) selama 5 hari.",
		"prevention_desc": "Bersihkan gulma dengan Cangkul dan pasang Perangkap Tikus di tepi kebun saat musim Gugur.",
	},
	"blas": {
		"id": "blas",
		"name": "Blas",
		"status": "disease",
		"type_label": "Penyakit Jamur",
		"badge": "B",
		"color": Color(0.42, 0.48, 0.56),
		"peak_seasons": ["Dingin", "Semi"],
		"cure_tool": "fungicide",
		"cure_name": "Fungisida Tembaga",
		"symptom_short": "Bercak belah ketupat abu-cokelat di daun dengan rona hijau pucat-kelabu.",
		"symptom_detail": "Muncul bercak lonjong abu-cokelat di permukaan daun dan tanaman terlihat kusam keabu-abuan.",
		"trigger_desc": "Dominan saat hujan, berkabut, atau Dingin; dipicu kelembapan tinggi (≥ 75%), jarak rapat, dan N tinggi.",
		"spread_desc": "Spora terbawa angin & hujan ke petak dalam radius 2 ubin (50% saat hujan/angin/kabut, 20% saat cerah).",
		"solution_desc": "Semprot Fungisida Tembaga (fungicide) untuk mengobati jamur Blas, +18 sehat, dan perisai anti-penyakit 3 hari.",
		"prevention_desc": "Kurangi penyiraman saat hujan, beri jarak lebar agar sirkulasi udara baik, dan seimbangkan P/K.",
	},
	"tungro": {
		"id": "tungro",
		"name": "Tungro",
		"status": "disease",
		"type_label": "Penyakit Virus",
		"badge": "V",
		"color": Color(0.92, 0.62, 0.10),
		"peak_seasons": ["Panas", "Semi"],
		"cure_tool": "hoe",
		"cure_name": "Cabut & Sanitasi (Cangkul)",
		"symptom_short": "Daun berubah kuning-jingga mencolok & pertumbuhan tanaman tampak kerdil.",
		"symptom_detail": "Daun menguning-jingga rata dari ujung dan tanaman jauh lebih pendek (kerdil). Obat kimia tidak mempan untuk virus!",
		"trigger_desc": "HANYA muncul bila ada vektor Wereng aktif di sekitar kebun (radius ≤ 2 ubin).",
		"spread_desc": "Menular ke tanaman muda (stage ≤ 2) HANYA melalui vektor Wereng. Berhenti total begitu Wereng dibasmi!",
		"solution_desc": "Cabut & sanitasi tanaman dengan Cangkul (pulihkan +10 N/P/K), lalu segera basmi Wereng sekitar dengan Pestisida Nabati.",
		"prevention_desc": "Cegah dan basmi Wereng sedini mungkin sebelum menularkan virus Tungro ke tanaman muda.",
	},
}

const FERTILIZERS: Dictionary = {
	"fertilizer": {
		"id": "fertilizer",
		"category": "organik",
		"category_label": "Organik",
		"n": 30,
		"p": 30,
		"k": 30,
		"ph_delta": 0.0,
		"health_delta": 5,
		"chem_delta": -1,
		"veg_boost": false,
		"gen_boost": false,
		"organic_days": 3,
		"effect_short": "+30 N/P/K · +5 sehat · aman pH",
	},
	"liquid_compost": {
		"id": "liquid_compost",
		"category": "organik",
		"category_label": "Organik",
		"n": 15,
		"p": 20,
		"k": 20,
		"ph_delta": 0.0,
		"health_delta": 20,
		"chem_delta": -1,
		"veg_boost": false,
		"gen_boost": false,
		"organic_days": 2,
		"effect_short": "+15 N, +20 P/K · +20 sehat · aman pH",
	},
	"urea": {
		"id": "urea",
		"category": "anorganik",
		"category_label": "Anorganik",
		"n": 55,
		"p": 5,
		"k": 5,
		"ph_delta": -0.25,
		"health_delta": 0,
		"chem_delta": 1,
		"veg_boost": true,
		"gen_boost": false,
		"organic_days": 0,
		"effect_short": "+55 N · pacu Vegetatif · pH -0.25",
	},
	"npk_chemical": {
		"id": "npk_chemical",
		"category": "anorganik",
		"category_label": "Anorganik",
		"n": 35,
		"p": 45,
		"k": 45,
		"ph_delta": -0.20,
		"health_delta": 5,
		"chem_delta": 1,
		"veg_boost": false,
		"gen_boost": true,
		"organic_days": 0,
		"effect_short": "+35 N, +45 P/K · pacu Generatif · pH -0.20",
	},
}


static func phase_info(stage: int) -> Dictionary:
	return PHASES[clampi(stage, 0, PHASES.size() - 1)]


static func phase_name(stage: int) -> String:
	return str(phase_info(stage)["name"])


static func health_tier(health: int) -> Dictionary:
	var h: int = clampi(health, 0, 100)
	if h >= 80:
		return {"id": "prima", "label": "Prima", "color": Color(0.24, 0.66, 0.30)}
	if h >= 55:
		return {"id": "cukup", "label": "Cukup Sehat", "color": Color(0.56, 0.72, 0.24)}
	if h >= 30:
		return {"id": "lemah", "label": "Lemah", "color": Color(0.86, 0.56, 0.18)}
	return {"id": "kritis", "label": "Kritis", "color": Color(0.86, 0.28, 0.24)}


static func fertilizer_catalog() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in ["fertilizer", "liquid_compost", "urea", "npk_chemical"]:
		out.append(FERTILIZERS[k])
	return out


static func fertilizer_def(item_id: String) -> Dictionary:
	return FERTILIZERS.get(item_id, {})


static func is_fertilizer_item(item_id: String) -> bool:
	return FERTILIZERS.has(item_id)


static func is_care_item(item_id: String) -> bool:
	return item_id in CARE_SHOP_IDS


static func care_category_badge(item_id: String) -> Dictionary:
	if item_id in ["fertilizer", "liquid_compost"]:
		return {"label": "Organik", "color": Color(0.22, 0.56, 0.28)}
	if item_id in ["urea", "npk_chemical"]:
		return {"label": "Anorganik", "color": Color(0.24, 0.46, 0.74)}
	if item_id == "pesticide_bio":
		return {"label": "Anti-Wereng", "color": Color(0.76, 0.38, 0.14)}
	if item_id == "rat_trap":
		return {"label": "Anti-Tikus", "color": Color(0.46, 0.34, 0.24)}
	if item_id == "fungicide":
		return {"label": "Anti-Blas", "color": Color(0.42, 0.48, 0.56)}
	return {"label": "Perawatan", "color": Color(0.45, 0.38, 0.28)}


static func threat_def(threat_id: String) -> Dictionary:
	return THREATS.get(threat_id, {})


static func effective_threat_id(plot: Dictionary) -> String:
	var tid: String = str(plot.get("threat_id", ""))
	if THREATS.has(tid):
		return tid
	var st_s: String = str(plot.get("status", ""))
	if st_s == "pest":
		return "wereng"
	if st_s == "disease":
		return "blas"
	return ""


static func seasonal_risk_summary(season: String, weather: String) -> Dictionary:
	var high: Array[String] = []
	var tip: String = ""
	if weather == "rain" or weather == "fog" or season == "Dingin":
		high.append("blas")
	if season == "Panas" or season == "Semi":
		high.append("wereng")
		high.append("tungro")
	if season == "Gugur":
		high.append("tikus")
	if high.is_empty():
		high.append("wereng")
	var names: Array[String] = []
	for hid in high:
		names.append(str(THREATS[hid]["name"]))
	if "blas" in high:
		tip = "Lembap/hujan memicu spora Blas — pakai jarak lebar & siapkan Fungisida Tembaga."
	elif "tikus" in high:
		tip = "Musim Gugur rawan Tikus dari tepi kebun — bersihkan gulma & pasang Perangkap Tikus."
	else:
		tip = "Waspada Wereng & penularan virus Tungro — hindari N berlebih & siapkan Pestisida Nabati."
	return {"ids": high, "names": names, "headline": "Risiko tinggi %s (%s): %s" % [season, str(GameClock.WEATHER_NAMES.get(weather, weather)), ", ".join(names)], "tip": tip}


static func wrong_tool_hint(threat_id: String, used_tool: String) -> String:
	var tdef: Dictionary = threat_def(threat_id)
	if tdef.is_empty():
		return "Alat/obat ini tidak cocok untuk masalah petak ini."
	var tname: String = str(tdef["name"])
	var cure: String = str(tdef["cure_name"])
	if threat_id == "tungro":
		return "Gejala virus Tungro tidak mempan obat kimia! Cabut & sanitasi tanaman ini dengan Cangkul, lalu basmi Wereng sekitar."
	if threat_id == "tikus":
		if used_tool == "pesticide_bio":
			return "Pestisida Nabati hanya untuk serangga (Wereng) — Tikus butuh %s!" % cure
		if used_tool == "fungicide":
			return "Fungisida Tembaga hanya untuk jamur (Blas) — Tikus butuh %s!" % cure
		return "Cangkul/penyiram tidak mengusir %s. Pasang %s (melindungi radius + 5 hari)!" % [tname, cure]
	if threat_id == "wereng":
		if used_tool == "fungicide":
			return "Fungisida Tembaga untuk jamur (Blas), bukan serangga %s. Gunakan %s!" % [tname, cure]
		if used_tool == "rat_trap":
			return "Perangkap Tikus tidak bisa menangkap serangga %s. Gunakan %s!" % [tname, cure]
		return "Perawatan biasa tidak membasmi %s. Semprot %s agar tidak memicu virus Tungro!" % [tname, cure]
	if threat_id == "blas":
		if used_tool == "pesticide_bio":
			return "Pestisida Nabati untuk serangga (Wereng), bukan jamur %s. Gunakan %s!" % [tname, cure]
		if used_tool == "rat_trap":
			return "Perangkap Tikus tidak mengobati jamur %s. Gunakan %s!" % [tname, cure]
		return "Cangkul/penyiram tidak mengobati spora %s. Semprot %s!" % [tname, cure]
	return "Penanganan kurang tepat. Untuk gejala ini gunakan %s." % cure


static func diagnose_hint(actual_id: String, guessed_id: String) -> Dictionary:
	var adef: Dictionary = threat_def(actual_id)
	var gdef: Dictionary = threat_def(guessed_id)
	if adef.is_empty() or gdef.is_empty():
		return {"ok": false, "message": "Pilih salah satu dugaan hama/penyakit."}
	if actual_id == guessed_id:
		return {
			"ok": true,
			"threat_id": actual_id,
			"message": "Diagnosis tepat: %s (%s)! Penanganan: %s" % [str(adef["name"]), str(adef["type_label"]), str(adef["solution_desc"])],
		}
	return {
		"ok": false,
		"threat_id": actual_id,
		"message": "Kurang tepat — %s biasanya ditandai: %s Di petak ini gejalanya: %s" % [
			str(gdef["name"]), str(gdef["symptom_short"]), str(adef["symptom_short"]),
		],
	}


static func weather_growth_mod(weather: String, season: String, is_drought: bool) -> Dictionary:
	if is_drought or weather == "drought" or weather == "dry":
		return {"score_delta": -16, "label": "Kemarau panas (penguapan tinggi)", "rate_mult": 0.72}
	match weather:
		"rain":
			return {"score_delta": 6, "label": "Hujan (air alami tercukupi)", "rate_mult": 1.08}
		"clear":
			return {"score_delta": 8 if season != "Dingin" else 2, "label": "Cerah (sinar matahari optimal)", "rate_mult": 1.15 if season != "Dingin" else 0.92}
		"fog":
			return {"score_delta": -6, "label": "Berkabut (cahaya berkurang)", "rate_mult": 0.85}
		"wind":
			return {"score_delta": -4, "label": "Berangin (stres ringan)", "rate_mult": 0.92}
		"snow":
			return {"score_delta": -14, "label": "Salju dingin (tumbuh melambat)", "rate_mult": 0.70}
	return {"score_delta": 0, "label": "Normal", "rate_mult": 1.0}


static func evaluate_environment(plot: Dictionary, tile: Vector2i, season: String, weather: String, is_drought: bool, catalog: SeedCatalog, farm: FarmField = null) -> Dictionary:
	var score: int = 72
	var factors: Array[String] = []
	var s_type: String = FarmField.soil_type_at(tile.x, tile.y)

	# 1. Cuaca & musim
	var wm: Dictionary = weather_growth_mod(weather, season, is_drought)
	score += int(wm["score_delta"])
	factors.append("Cuaca: %s" % str(wm["label"]))

	var crop_v: Variant = plot.get("crop", null)
	var st: int = int(plot.get("stage", 0))
	var fert: int = int(plot.get("soil_fertility", 75))
	var n_v: int = int(plot.get("nut_n", fert))
	var p_v: int = int(plot.get("nut_p", fert))
	var k_v: int = int(plot.get("nut_k", fert))
	var moist: int = int(plot.get("moisture", FarmField.default_moisture_for(s_type)))
	var ph: float = float(plot.get("soil_ph", FarmField.default_ph_for(s_type)))
	var health: int = clampi(int(plot.get("health", 100)), 0, 100)
	var status_s: String = str(plot.get("status", ""))
	var weed_l: int = int(plot.get("weed_level", 0))

	if crop_v != null and catalog != null:
		var cid: String = str(crop_v)
		var ms: Dictionary = catalog.season_suitability(cid, season)
		if ms["level"] == "optimal":
			score += 10
			factors.append("Musim %s sangat cocok" % season)
		elif ms["level"] == "kurang":
			score -= 12
			factors.append("Musim %s kurang sesuai" % season)
		var ss: Dictionary = catalog.soil_suitability(cid, s_type)
		if ss["level"] == "optimal":
			score += 6
		elif ss["level"] == "kurang":
			score -= 8

	# 2. Ketersediaan air & kelembapan
	var drained: bool = farm != null and farm.is_drained_tile(tile)
	if moist > 85 and not drained:
		score -= 16
		factors.append("Air berlebih / tergenang")
	elif moist < 25:
		score -= 14
		factors.append("Tanah terlalu kering")
	elif moist >= 40 and moist <= 75:
		score += 8
		factors.append("Kelembapan ideal (%d%%)" % moist)

	# 3. Nutrisi sesuai fase tumbuh
	if st == 1:
		if n_v >= 70:
			score += 8
			factors.append("Nitrogen tinggi mendukung Vegetatif")
		elif n_v < 40:
			score -= 12
			factors.append("Kurang Nitrogen (fase Vegetatif)")
	elif st == 2:
		var pk_avg: float = float(p_v + k_v) * 0.5
		if pk_avg >= 70.0:
			score += 10
			factors.append("Fosfor & Kalium prima untuk Generatif")
		elif pk_avg < 40.0:
			score -= 12
			factors.append("Kurang P/K (fase Generatif)")
	else:
		if fert >= 70:
			score += 6
		elif fert < 40:
			score -= 10
			factors.append("Kesuburan tanah rendah (%d%%)" % fert)

	# 4. pH & kesehatan tanaman
	if ph >= 6.0 and ph <= 7.0:
		score += 6
	elif ph < 5.5 or ph > 7.6:
		score -= 10
		factors.append("pH ekstrem (%.1f)" % ph)

	if health < 40:
		score -= 18
		factors.append("Kesehatan tanaman kritis (%d%%)" % health)
	elif health < 70:
		score -= 8
		factors.append("Kesehatan tanaman menurun (%d%%)" % health)

	# 5. Gulma, hama, penyakit, beban kimia & sistem pertanaman
	if weed_l > 0:
		score -= 6 * weed_l
		factors.append("Ada gulma di petak")
	if status_s == "pest" or status_s == "disease":
		var eff_tid: String = effective_threat_id(plot)
		var diag_ok: bool = bool(plot.get("threat_diagnosed", false))
		var pen: int = 26 if eff_tid == "tungro" else (20 if eff_tid == "tikus" else 22)
		score -= pen
		if diag_ok and THREATS.has(eff_tid):
			factors.append("Terserang %s (%s)" % [str(THREATS[eff_tid]["name"]), str(THREATS[eff_tid]["type_label"])])
		elif THREATS.has(eff_tid):
			factors.append("Gejala teramati: %s" % str(THREATS[eff_tid]["symptom_short"]))
		else:
			factors.append("Terserang hama" if status_s == "pest" else "Terserang penyakit")
	if int(plot.get("chem_load", 0)) >= 3:
		score -= 8
		factors.append("Beban pupuk kimia tinggi")
	if int(plot.get("organic_boost_days", 0)) > 0:
		score += 5
		factors.append("Tanah kaya bahan organik")

	if farm != null and crop_v != null:
		var csys: Dictionary = farm.cropping_system_at(tile)
		if str(csys["kind"]) == "intercrop_class":
			score += 6
			factors.append("Tumpang sari beda klasifikasi (+)")
		elif str(csys["kind"]) == "monoculture":
			score -= 6
			factors.append("Tekanan monokultur (-)")

	score = clampi(score, 0, 100)
	var tier_s: String = "Prima" if score >= 85 else ("Baik" if score >= 60 else ("Menurun" if score >= 35 else "Kritis"))
	var yield_mod: int = 1 if score >= 85 else (-1 if score < 35 else 0)
	var star_mod: int = 1 if score >= 85 else (-1 if score < 35 else 0)
	return {
		"score": score,
		"tier": tier_s,
		"yield_mod": yield_mod,
		"star_mod": star_mod,
		"rate_mult": clampf(float(wm["rate_mult"]) * (0.72 + float(score) / 180.0), 0.55, 1.30),
		"factors": factors,
	}


static func care_recommendations(plot: Dictionary, tile: Vector2i, season: String, weather: String, is_drought: bool, catalog: SeedCatalog, farm: FarmField = null) -> Array[String]:
	var recs: Array[String] = []
	if plot.is_empty():
		return recs
	var st: int = int(plot.get("stage", 0))
	var fert: int = int(plot.get("soil_fertility", 75))
	var n_v: int = int(plot.get("nut_n", fert))
	var p_v: int = int(plot.get("nut_p", fert))
	var k_v: int = int(plot.get("nut_k", fert))
	var moist: int = int(plot.get("moisture", 45))
	var ph: float = float(plot.get("soil_ph", 6.5))
	var health: int = clampi(int(plot.get("health", 100)), 0, 100)
	var status_s: String = str(plot.get("status", ""))
	var chem: int = int(plot.get("chem_load", 0))

	if status_s == "pest" or status_s == "disease":
		var eff_tid: String = effective_threat_id(plot)
		var diag_ok: bool = bool(plot.get("threat_diagnosed", false))
		if diag_ok and THREATS.has(eff_tid):
			recs.append(str(THREATS[eff_tid]["solution_desc"]))
			recs.append("Pencegahan: " + str(THREATS[eff_tid]["prevention_desc"]))
		else:
			recs.append("Amati gejala di lapangan lalu lakukan diagnosis di panel Rawat (K) untuk memilih strategi pengendalian yang tepat.")
			if THREATS.has(eff_tid):
				recs.append("Petunjuk gejala: " + str(THREATS[eff_tid]["symptom_short"]))
	if int(plot.get("weed_level", 0)) > 0:
		recs.append("Bersihkan gulma dengan Cangkul agar kesehatan tanaman tidak terus turun.")
	if moist > 85 and (farm == null or not farm.is_drained_tile(tile)):
		recs.append("Kurangi penyiraman sementara karena tanah terlalu basah.")
	elif moist < 30 or is_drought:
		recs.append("Siram petak secara rutin atau pasang Mulsa Organik untuk menahan air.")

	if chem >= 2:
		recs.append("Beban kimia mulai tinggi; selingi dengan Pupuk Kompos atau Organik Cair.")
	if health < 65:
		recs.append("Berikan Pupuk Organik Cair (+20 kesehatan) untuk memulihkan tanaman.")
	if st == 1 and n_v < 60:
		recs.append("Fase Vegetatif butuh Nitrogen tinggi — cocok diberi Pupuk Urea atau Kompos.")
	elif st == 2 and (p_v < 60 or k_v < 60):
		recs.append("Fase Generatif butuh Fosfor & Kalium — cocok diberi Pupuk NPK Mutiara.")
	elif st == 3 and plot.get("crop") != null:
		recs.append("Tanaman berada di fase Pematangan dan siap dipanen!")
	if ph < 5.8:
		recs.append("pH tanah masam (%.1f); tabur Kapur Dolomit sebelum memberi pupuk kimia." % ph)
	elif ph > 7.5:
		recs.append("pH tanah agak basa (%.1f); gunakan Mulsa Organik untuk menetralkan." % ph)

	if recs.is_empty():
		var env: Dictionary = evaluate_environment(plot, tile, season, weather, is_drought, catalog, farm)
		if int(env["score"]) >= 85:
			recs.append("Kondisi sangat prima! Pertahankan kelembapan hingga panen.")
		else:
			recs.append("Tanaman cukup sehat. Pantau air & nutrisi sesuai fase %s." % phase_name(st))
	return recs
