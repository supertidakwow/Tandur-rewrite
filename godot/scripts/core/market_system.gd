class_name MarketSystem
extends RefCounted
## Sistem Pasar Dinamis & Supply-Demand (A–E lengkap):
## - Supply: stok total, stok per kualitas (1-3★), distribusi 3 wilayah, kontribusi pemain vs NPC, transaksi real-time.
## - Demand: permintaan konsumen per komoditas, kualitas, musim, 3 wilayah (Lokal/Regional/Ekspor), ekonomi, & kontrak.
## - Pricing: harga dasar, elastisitas supply/demand, mutu, kelangkaan, musim, fluktuasi, riwayat 14 hari, prediksi, jual/beli.
## - Events: 10 event pasar (termasuk sinkronisasi kemarau, hujan/banjir, surplus/defisit ekstrem, & event ekonomi/ekspor).
## - Analytics: statistik produksi, distribusi stok, profit analysis, & rekomendasi waktu penjualan.

const COMMODITIES: Array[String] = ["turnip", "carrot", "tomato"]
const REGION_ORDER: Array[String] = ["lokal", "regional", "internasional"]
const STAR_PRICE_MULT: Dictionary = {1: 1.0, 2: 1.28, 3: 1.60}
const BUY_SPREAD: float = 1.18
const DAILY_DECAY_RATE: float = 0.06
const HISTORY_LIMIT: int = 14
const NEWS_LIMIT: int = 12
const MAX_ACTIVE_CONTRACTS: int = 2
const CONTRACT_OFFER_COUNT: int = 3
const CONTRACT_PENALTY_RATE: float = 0.05

const REGIONS: Dictionary = {
	"lokal": {
		"id": "lokal",
		"name": "Pasar Desa Sekar",
		"short": "Lokal",
		"tier_label": "Lokal · Ongkir 0%",
		"price_mult": 1.00,
		"base_fee": 0.00,
		"min_fee": 0.00,
		"max_fee": 0.00,
		"demand_scale": 1.00,
		"stock_cap": 90,
		"base_demand": {"turnip": 14, "carrot": 12, "tomato": 16},
		"quality_weights": {"1": 0.50, "2": 0.35, "3": 0.15},
		"quality_price_mod": {"1": 1.00, "2": 1.00, "3": 1.02},
		"buyers": ["Warung Bu Lastri", "Dapur Desa Sekar", "Koperasi Tani Sekar"],
	},
	"regional": {
		"id": "regional",
		"name": "Pasar Kota Lembah",
		"short": "Regional",
		"tier_label": "Regional · Ongkir 8–15%",
		"price_mult": 1.22,
		"base_fee": 0.11,
		"min_fee": 0.08,
		"max_fee": 0.15,
		"demand_scale": 1.35,
		"stock_cap": 140,
		"base_demand": {"turnip": 20, "carrot": 18, "tomato": 22},
		"quality_weights": {"1": 0.32, "2": 0.44, "3": 0.24},
		"quality_price_mod": {"1": 0.96, "2": 1.04, "3": 1.08},
		"buyers": ["Resto Bukit Lembah", "Pasar Induk Lembah", "Toko Sayur Segar"],
	},
	"internasional": {
		"id": "internasional",
		"name": "Pelabuhan Ekspor Nusantara",
		"short": "Ekspor",
		"tier_label": "Internasional · Ongkir 18–25%",
		"price_mult": 1.52,
		"base_fee": 0.21,
		"min_fee": 0.18,
		"max_fee": 0.25,
		"demand_scale": 1.65,
		"stock_cap": 180,
		"base_demand": {"turnip": 24, "carrot": 22, "tomato": 28},
		"quality_weights": {"1": 0.12, "2": 0.40, "3": 0.48},
		"quality_price_mod": {"1": 0.80, "2": 1.05, "3": 1.15},
		"buyers": ["Firma Ekspor Timur", "Kapal Niaga Nusantara", "Bursa Kuliner Seberang"],
	},
}

const SEASON_DEMAND_MULT: Dictionary = {
	"Semi": {"turnip": 1.15, "carrot": 1.05, "tomato": 0.95},
	"Panas": {"turnip": 0.90, "carrot": 1.00, "tomato": 1.30},
	"Gugur": {"turnip": 1.10, "carrot": 1.25, "tomato": 0.92},
	"Dingin": {"turnip": 1.28, "carrot": 1.18, "tomato": 0.82},
}

const SEASON_PRICE_MULT: Dictionary = {
	"Semi": {"turnip": 1.04, "carrot": 1.00, "tomato": 1.02},
	"Panas": {"turnip": 0.96, "carrot": 1.02, "tomato": 1.14},
	"Gugur": {"turnip": 1.02, "carrot": 1.12, "tomato": 0.98},
	"Dingin": {"turnip": 1.15, "carrot": 1.08, "tomato": 1.10},
}

const NPC_PRODUCERS: Array[Dictionary] = [
	{"id": "sari", "name": "Bu Sari", "region": "lokal", "crop": "turnip", "min": 4, "max": 8},
	{"id": "lastri", "name": "Bu Lastri", "region": "lokal", "crop": "tomato", "min": 3, "max": 7},
	{"id": "wira", "name": "Kakek Wira", "region": "lokal", "crop": "carrot", "min": 3, "max": 6},
	{"id": "lembah_coop", "name": "Petani Lembah", "region": "regional", "crop": "all", "min": 6, "max": 11},
	{"id": "port_coop", "name": "Koperasi Pelabuhan", "region": "internasional", "crop": "all", "min": 8, "max": 14},
]

const EVENT_DEFS: Dictionary = {
	"mass_crop_failure": {
		"id": "mass_crop_failure", "name": "Gagal Panen Massal", "category": "Produksi",
		"desc": "Banyak lahan luar desa gagal panen; pasokan NPC turun drastis.",
		"npc_supply_mult": 0.45, "demand_mult": 1.05, "fee_delta": 0.0, "export_mult": 1.0, "economy_delta": -0.02, "price_mult": 1.24,
		"dur_min": 2, "dur_max": 3, "targeted": true,
	},
	"drought_crisis": {
		"id": "drought_crisis", "name": "Kekeringan Panjang", "category": "Cuaca",
		"desc": "Kemarau menekan pasokan air & panen NPC sehingga harga melonjak.",
		"npc_supply_mult": 0.55, "demand_mult": 1.15, "fee_delta": 0.01, "export_mult": 1.05, "economy_delta": -0.03, "price_mult": 1.22,
		"dur_min": 2, "dur_max": 4, "targeted": false,
	},
	"flood_disruption": {
		"id": "flood_disruption", "name": "Banjir & Gangguan Jalur", "category": "Cuaca",
		"desc": "Hujan lebat merendam sawah rendah dan menghambat pengiriman antarwilayah.",
		"npc_supply_mult": 0.65, "demand_mult": 1.04, "fee_delta": 0.03, "export_mult": 0.96, "economy_delta": -0.02, "price_mult": 1.15,
		"dur_min": 2, "dur_max": 3, "targeted": false,
	},
	"pest_outbreak": {
		"id": "pest_outbreak", "name": "Serangan Hama Wilayah", "category": "Produksi",
		"desc": "Hama merusak sebagian hasil panen regional; mutu tinggi jadi buruan.",
		"npc_supply_mult": 0.60, "demand_mult": 1.06, "fee_delta": 0.0, "export_mult": 1.0, "economy_delta": -0.01, "price_mult": 1.18,
		"dur_min": 2, "dur_max": 3, "targeted": true,
	},
	"overproduction": {
		"id": "overproduction", "name": "Kelebihan Produksi", "category": "Pasokan",
		"desc": "Panen raya membanjiri gudang pasar; harga jual melemah sementara.",
		"npc_supply_mult": 1.45, "demand_mult": 0.96, "fee_delta": -0.01, "export_mult": 1.0, "economy_delta": 0.01, "price_mult": 0.82,
		"dur_min": 2, "dur_max": 3, "targeted": true,
	},
	"commodity_shortage": {
		"id": "commodity_shortage", "name": "Kelangkaan Komoditas", "category": "Pasokan",
		"desc": "Stok pasar menipis di bawah batas aman; pembeli berebut pasokan baru.",
		"npc_supply_mult": 0.82, "demand_mult": 1.14, "fee_delta": 0.0, "export_mult": 1.08, "economy_delta": 0.0, "price_mult": 1.26,
		"dur_min": 2, "dur_max": 3, "targeted": true,
	},
	"demand_surge": {
		"id": "demand_surge", "name": "Peningkatan Permintaan", "category": "Permintaan",
		"desc": "Festival panen & pesta warga mendongkrak kebutuhan bahan segar.",
		"npc_supply_mult": 1.0, "demand_mult": 1.38, "fee_delta": 0.0, "export_mult": 1.05, "economy_delta": 0.03, "price_mult": 1.16,
		"dur_min": 2, "dur_max": 3, "targeted": true,
	},
	"distribution_cost_shift": {
		"id": "distribution_cost_shift", "name": "Perubahan Biaya Distribusi", "category": "Logistik",
		"desc": "Tarif angkut darat & kapal naik sehingga ongkir Regional/Ekspor membengkak.",
		"npc_supply_mult": 0.95, "demand_mult": 0.98, "fee_delta": 0.04, "export_mult": 0.98, "economy_delta": -0.01, "price_mult": 1.02,
		"dur_min": 2, "dur_max": 4, "targeted": false,
	},
	"export_demand_shift": {
		"id": "export_demand_shift", "name": "Lonjakan Permintaan Ekspor", "category": "Ekspor",
		"desc": "Kapal niaga luar negeri menambah kuota beli komoditas mutu 2★–3★.",
		"npc_supply_mult": 0.95, "demand_mult": 1.10, "fee_delta": -0.01, "export_mult": 1.38, "economy_delta": 0.04, "price_mult": 1.12,
		"dur_min": 2, "dur_max": 4, "targeted": false,
	},
	"macro_economy_shift": {
		"id": "macro_economy_shift", "name": "Dinamika Ekonomi Pasar", "category": "Ekonomi",
		"desc": "Daya beli konsumen bergeser mengikuti arus perdagangan antarwilayah.",
		"npc_supply_mult": 1.0, "demand_mult": 1.18, "fee_delta": 0.0, "export_mult": 1.08, "economy_delta": 0.08, "price_mult": 1.08,
		"dur_min": 3, "dur_max": 4, "targeted": false,
	},
}

const RANDOM_EVENT_POOL: Array[String] = [
	"mass_crop_failure", "pest_outbreak", "demand_surge",
	"distribution_cost_shift", "export_demand_shift", "macro_economy_shift",
]

const FARMING_TIERS: Array[Dictionary] = [
	{"level": 1, "name": "Petani Pemula", "min_rep": 0, "next_rep": 100, "max_deals": 2, "bargain_chance": 0.35, "price_bonus": 0.00, "unlocked": ["lokal"]},
	{"level": 2, "name": "Petani Andal", "min_rep": 100, "next_rep": 250, "max_deals": 2, "bargain_chance": 0.50, "price_bonus": 0.02, "unlocked": ["lokal", "regional"]},
	{"level": 3, "name": "Petani Terpercaya", "min_rep": 250, "next_rep": 500, "max_deals": 3, "bargain_chance": 0.65, "price_bonus": 0.05, "unlocked": ["lokal", "regional"]},
	{"level": 4, "name": "Pemasok Unggulan", "min_rep": 500, "next_rep": 850, "max_deals": 3, "bargain_chance": 0.78, "price_bonus": 0.08, "unlocked": ["lokal", "regional", "internasional"]},
	{"level": 5, "name": "Maestro Agraris", "min_rep": 850, "next_rep": 850, "max_deals": 4, "bargain_chance": 0.90, "price_bonus": 0.10, "unlocked": ["lokal", "regional", "internasional"]},
]

const BROKER_ROSTER: Array[Dictionary] = [
	{"id": "karman", "name": "Bang Karman", "sprite": "darto", "portrait": "darto", "region": "lokal", "tint": [1.00, 0.88, 0.74], "greeting": "Halo juragan tani! Ada panen segar hari ini? Aku siap borong untuk pasar desa."},
	{"id": "marni", "name": "Ibu Marni", "sprite": "lastri", "portrait": "lastri", "region": "lokal", "tint": [1.00, 0.94, 0.70], "greeting": "Wah, kebunmu makin ramai ya! Warung dan dapur warga sedang butuh pasokan bagus."},
	{"id": "udin", "name": "Pak Udin", "sprite": "joko", "portrait": "joko", "region": "lokal", "tint": [0.80, 0.96, 0.78], "greeting": "Saya keliling dari subuh cari hasil bumi segar. Kalau cocok, kita tekan kesepakatan di sini."},
	{"id": "anton", "name": "Koh Anton", "sprite": "rentenir", "portrait": "rentenir", "region": "regional", "tint": [0.78, 0.88, 1.00], "greeting": "Pasar Kota Lembah sedang panas! Reputasimu mulai terdengar di kota, jadi saya mampir langsung."},
	{"id": "ratna", "name": "Bu Ratna", "sprite": "sari", "portrait": "sari", "region": "regional", "tint": [0.96, 0.80, 0.98], "greeting": "Resto-resto bukit butuh suplai teratur. Berani pegang janji kirim tepat waktu?"},
	{"id": "wijaya", "name": "Tuan Wijaya", "sprite": "rentenir", "portrait": "rentenir", "region": "internasional", "tint": [1.00, 0.92, 0.60], "greeting": "Kapal niaga bersandar minggu ini. Hanya petani papan atas yang saya temui langsung untuk ekspor."},
	{"id": "laras", "name": "Nona Laras", "sprite": "mira", "portrait": "mira", "region": "internasional", "tint": [0.74, 0.94, 1.00], "greeting": "Bursa kuliner seberang mencari hasil mutu 2–3 bintang. Harganya sepadan kalau kamu jaga kualitas."},
]

const BROKER_MORNING_FARM := [19, 23]
const BROKER_MARKET_SPOTS: Array = [[62, 24], [68, 28], [60, 28]]
const BROKER_VILLAGE_FALLBACK := [25, 17]

var item_db: ItemSystem
var state: Dictionary


func _init(p_items: ItemSystem, game_state: Dictionary) -> void:
	item_db = p_items
	state = game_state
	_data()


func _data() -> Dictionary:
	if not state.has("market") or typeof(state["market"]) != TYPE_DICTIONARY:
		state["market"] = {}
	return state["market"]


func ensure_initialized(day_num: int = 1, season: String = "Semi") -> void:
	var m: Dictionary = _data()
	if m.has("initialized") and bool(m["initialized"]):
		return
	m["initialized"] = true
	m["day"] = maxi(1, day_num)
	m["economy_index"] = 1.0
	m["stock"] = {}
	m["demand"] = {}
	m["fees"] = {}
	m["fluctuation"] = {}
	m["history"] = {}
	m["active_events"] = []
	m["news_log"] = ["Hari %d: Bursa Desa Sekar, Kota Lembah, & Pelabuhan Ekspor resmi dibuka." % maxi(1, day_num)]
	m["contract_offers"] = []
	m["active_contracts"] = []
	m["next_contract_seq"] = 1
	m["reputation"] = 0
	m["deals_completed"] = 0
	m["deals_failed"] = 0
	m["visiting_brokers"] = []
	m["stats"] = {
		"player_harvest": {"turnip": 0, "carrot": 0, "tomato": 0},
		"player_sold": {"turnip": 0, "carrot": 0, "tomato": 0},
		"player_bought": {"turnip": 0, "carrot": 0, "tomato": 0},
		"npc_produced": {"turnip": 0, "carrot": 0, "tomato": 0},
		"player_today": {"turnip": 0, "carrot": 0, "tomato": 0},
		"npc_today": {"turnip": 0, "carrot": 0, "tomato": 0},
		"player_revenue": 0,
	}
	for rid in REGION_ORDER:
		var rdef: Dictionary = REGIONS[rid]
		m["fees"][rid] = float(rdef["base_fee"])
		m["stock"][rid] = {}
		m["demand"][rid] = {}
		var qw: Dictionary = rdef["quality_weights"]
		for cid in COMMODITIES:
			var bd: int = int(rdef["base_demand"][cid])
			var init_tot: int = bd + (4 if cid == "turnip" else (0 if cid == "carrot" else -3))
			var s1: int = maxi(1, roundi(float(init_tot) * float(qw["1"])))
			var s2: int = maxi(1, roundi(float(init_tot) * float(qw["2"])))
			var s3: int = maxi(1, init_tot - s1 - s2)
			m["stock"][rid][cid] = {"1": s1, "2": s2, "3": s3}
			m["demand"][rid][cid] = bd
	for cid in COMMODITIES:
		m["fluctuation"][cid] = 1.0
		m["history"][cid] = []
	_recompute_demand_and_fees(season, 101)
	_record_history(maxi(1, day_num), season)
	_refresh_contract_offers(maxi(1, day_num), season, 202)
	_refresh_visiting_brokers(maxi(1, day_num), season, 303)


func economy_index() -> float:
	return clampf(float(_data().get("economy_index", 1.0)), 0.80, 1.25)


func economy_label() -> String:
	var e: float = economy_index()
	if e >= 1.12:
		return "Melesat"
	if e >= 1.03:
		return "Kuat"
	if e <= 0.88:
		return "Lesu"
	if e <= 0.95:
		return "Melambat"
	return "Stabil"


func base_price(cid: String) -> int:
	if item_db == null or not item_db.has_item(cid):
		return 20
	return maxi(1, int(item_db.get_item(cid).get("sell", 20)))


func commodity_name(cid: String) -> String:
	if item_db == null or not item_db.has_item(cid):
		return cid.capitalize()
	return item_db.item_name(cid)


func region_name(rid: String) -> String:
	if REGIONS.has(rid):
		return str(REGIONS[rid]["name"])
	return rid


func region_stock_by_star(rid: String, cid: String) -> Dictionary:
	var st_all: Dictionary = _data().get("stock", {})
	var reg: Dictionary = st_all.get(rid, {})
	var d: Dictionary = reg.get(cid, {})
	return {
		1: int(d.get("1", 0)),
		2: int(d.get("2", 0)),
		3: int(d.get("3", 0)),
	}


func region_stock_total(rid: String, cid: String) -> int:
	var bd: Dictionary = region_stock_by_star(rid, cid)
	return int(bd[1]) + int(bd[2]) + int(bd[3])


func total_supply(cid: String) -> int:
	var tot: int = 0
	for rid in REGION_ORDER:
		tot += region_stock_total(rid, cid)
	return tot


func region_demand(rid: String, cid: String) -> int:
	var d_all: Dictionary = _data().get("demand", {})
	var reg: Dictionary = d_all.get(rid, {})
	return maxi(4, int(reg.get(cid, REGIONS.get(rid, {}).get("base_demand", {}).get(cid, 12))))


func total_demand(cid: String) -> int:
	var tot: int = 0
	for rid in REGION_ORDER:
		tot += region_demand(rid, cid)
	return tot


func active_events() -> Array:
	return _data().get("active_events", [])


func news_log() -> Array:
	return _data().get("news_log", [])


func contract_offers() -> Array:
	return _data().get("contract_offers", [])


func active_contracts() -> Array:
	return _data().get("active_contracts", [])


func stats() -> Dictionary:
	return _data().get("stats", {})


func history_for(cid: String) -> Array:
	var h: Dictionary = _data().get("history", {})
	return h.get(cid, [])


func distribution_fee(rid: String) -> float:
	if not REGIONS.has(rid):
		return 0.0
	var rdef: Dictionary = REGIONS[rid]
	var min_f: float = float(rdef["min_fee"])
	var max_f: float = float(rdef["max_fee"])
	if rid == "lokal":
		return 0.0
	return clampf(float(_data().get("fees", {}).get(rid, float(rdef["base_fee"]))), min_f, max_f)


func availability_status(cid: String, rid: String = "lokal") -> Dictionary:
	var s: int = region_stock_total(rid, cid)
	var d: int = maxi(1, region_demand(rid, cid))
	var ratio: float = float(s) / float(d)
	if ratio < 0.35:
		return {"id": "scarce", "label": "Langka", "color": Color(0.84, 0.22, 0.18), "ratio": ratio}
	if ratio < 0.80:
		return {"id": "limited", "label": "Terbatas", "color": Color(0.82, 0.48, 0.12), "ratio": ratio}
	if ratio <= 1.25:
		return {"id": "available", "label": "Tersedia", "color": Color(0.18, 0.56, 0.26), "ratio": ratio}
	return {"id": "abundant", "label": "Melimpah", "color": Color(0.16, 0.46, 0.72), "ratio": ratio}


func market_condition(cid: String, rid: String = "lokal") -> Dictionary:
	var s: int = region_stock_total(rid, cid)
	var d: int = maxi(1, region_demand(rid, cid))
	var delta: int = s - d
	var ratio: float = float(s) / float(d)
	if ratio < 0.50:
		return {"id": "severe_deficit", "label": "Defisit Berat", "delta": delta, "color": Color(0.82, 0.18, 0.16)}
	if ratio < 0.85:
		return {"id": "deficit", "label": "Defisit", "delta": delta, "color": Color(0.78, 0.42, 0.10)}
	if ratio <= 1.15:
		return {"id": "balanced", "label": "Seimbang", "delta": delta, "color": Color(0.22, 0.54, 0.28)}
	if ratio <= 1.50:
		return {"id": "surplus", "label": "Surplus", "delta": delta, "color": Color(0.16, 0.46, 0.72)}
	return {"id": "severe_surplus", "label": "Surplus Berat", "delta": delta, "color": Color(0.32, 0.36, 0.76)}


func _event_price_mult(cid: String, rid: String) -> float:
	var mult: float = 1.0
	for ev in active_events():
		var eid: String = str(ev.get("id", ""))
		var target_c: String = str(ev.get("commodity", ""))
		if not target_c.is_empty() and target_c != cid:
			continue
		var ed: Dictionary = EVENT_DEFS.get(eid, {})
		if ed.is_empty():
			continue
		mult *= float(ed.get("price_mult", 1.0))
		if rid == "internasional":
			mult *= float(ed.get("export_mult", 1.0))
	return clampf(mult, 0.65, 1.85)


func _sd_price_mult(cid: String, rid: String) -> float:
	var s: float = float(region_stock_total(rid, cid))
	var d: float = float(maxi(1, region_demand(rid, cid)))
	var ratio: float = s / d
	var mult: float = 1.0
	if ratio < 1.0:
		mult = 1.0 + clampf((1.0 - ratio) * 0.62, 0.0, 0.58)
		if ratio < 0.35:
			mult += 0.14   # premi kelangkaan ekstra
	else:
		mult = 1.0 - clampf((ratio - 1.0) * 0.36, 0.0, 0.38)
	return mult


func gross_unit_price(cid: String, star: int, rid: String, season: String) -> int:
	var rdef: Dictionary = REGIONS.get(rid, REGIONS["lokal"])
	var st_i: int = clampi(star, 1, 3)
	var base: float = float(base_price(cid))
	var r_mult: float = float(rdef["price_mult"])
	var sd_mult: float = _sd_price_mult(cid, rid)
	var star_m: float = float(STAR_PRICE_MULT.get(st_i, 1.0))
	var rq_m: float = float(rdef["quality_price_mod"].get(str(st_i), 1.0))
	var sea_m: float = float(SEASON_PRICE_MULT.get(season, {}).get(cid, 1.0))
	var econ_m: float = 0.85 + 0.30 * ((economy_index() - 0.80) / 0.45)
	var ev_m: float = _event_price_mult(cid, rid)
	var fl_m: float = clampf(float(_data().get("fluctuation", {}).get(cid, 1.0)), 0.92, 1.08)
	var raw: float = base * r_mult * sd_mult * star_m * rq_m * sea_m * econ_m * ev_m * fl_m
	var lo: float = base * star_m * 0.50
	var hi: float = base * star_m * 2.60
	return maxi(1, roundi(clampf(raw, lo, hi)))


func sell_unit_price(cid: String, star: int, rid: String, season: String) -> int:
	var gross: float = float(gross_unit_price(cid, star, rid, season))
	var fee: float = distribution_fee(rid)
	var bonus: float = float(farming_tier()["price_bonus"])
	return maxi(1, roundi(gross * (1.0 - fee) * (1.0 + bonus)))


func buy_unit_price(cid: String, star: int, rid: String, season: String) -> int:
	var gross: int = gross_unit_price(cid, star, rid, season)
	return maxi(gross + 2, roundi(float(gross) * BUY_SPREAD))


func predict_trend(cid: String, rid: String = "lokal") -> Dictionary:
	var hist: Array = history_for(cid)
	var slope: float = 0.0
	if hist.size() >= 2:
		var last_p: float = float(hist[hist.size() - 1].get(rid, base_price(cid)))
		var prev_p: float = float(hist[maxi(0, hist.size() - 3)].get(rid, last_p))
		if prev_p > 0.0:
			slope = (last_p - prev_p) / prev_p
	var cond: Dictionary = market_condition(cid, rid)
	var score: float = slope * 0.8
	var cid_cond: String = str(cond["id"])
	if cid_cond == "severe_deficit":
		score += 0.14
	elif cid_cond == "deficit":
		score += 0.07
	elif cid_cond == "surplus":
		score -= 0.06
	elif cid_cond == "severe_surplus":
		score -= 0.13
	for ev in active_events():
		var tc: String = str(ev.get("commodity", ""))
		if not tc.is_empty() and tc != cid:
			continue
		var pm: float = float(EVENT_DEFS.get(str(ev.get("id", "")), {}).get("price_mult", 1.0))
		score += (pm - 1.0) * 0.35
	var pct: int = clampi(roundi(score * 100.0), -35, 35)
	if pct >= 4:
		return {"dir": "naik", "pct": pct, "label": "↑ +%d%%" % pct, "color": Color(0.16, 0.56, 0.24), "reason": "Permintaan kuat / stok menipis."}
	if pct <= -4:
		return {"dir": "turun", "pct": pct, "label": "↓ %d%%" % pct, "color": Color(0.78, 0.22, 0.18), "reason": "Pasokan berlebih menekan harga."}
	return {"dir": "stabil", "pct": pct, "label": "→ Stabil", "color": Color(0.45, 0.40, 0.30), "reason": "Pasokan & permintaan seimbang."}


func sell_recommendation(cid: String, season: String) -> Dictionary:
	var best_r: String = "lokal"
	var best_p: int = -1
	for rid in REGION_ORDER:
		var p: int = sell_unit_price(cid, 2, rid, season)
		if p > best_p:
			best_p = p
			best_r = rid
	var tr: Dictionary = predict_trend(cid, best_r)
	var cond: Dictionary = market_condition(cid, best_r)
	var act: String = "jual"
	var sum_s: String = "Jual sekarang di %s (~%d keping/2★)." % [region_name(best_r), best_p]
	if str(tr["dir"]) == "naik" and str(cond["id"]).find("deficit") != -1:
		act = "tahan"
		sum_s = "Tahan 1–2 hari: harga %s berpotensi naik (%s)." % [commodity_name(cid), str(tr["label"])]
	elif best_r == "internasional" and sell_unit_price(cid, 3, "internasional", season) > sell_unit_price(cid, 3, "lokal", season) + 6:
		act = "ekspor"
		sum_s = "Kirim mutu 2★–3★ ke Ekspor untuk margin tertinggi (~%d/3★)." % sell_unit_price(cid, 3, "internasional", season)
	return {"action": act, "best_region": best_r, "best_price": best_p, "summary": sum_s, "trend": tr}


func profit_analysis(cid: String, season: String) -> Dictionary:
	var seed_id: String = cid + "_seed"
	var seed_cost: int = int(item_db.get_item(seed_id).get("buy", 12)) if (item_db != null and item_db.has_item(seed_id)) else 12
	var net_l1: int = sell_unit_price(cid, 1, "lokal", season) - seed_cost
	var net_l3: int = sell_unit_price(cid, 3, "lokal", season) - seed_cost
	var net_r2: int = sell_unit_price(cid, 2, "regional", season) - seed_cost
	var net_e3: int = sell_unit_price(cid, 3, "internasional", season) - seed_cost
	return {
		"seed_cost": seed_cost,
		"net_lokal_1": net_l1,
		"net_lokal_3": net_l3,
		"net_regional_2": net_r2,
		"net_ekspor_3": net_e3,
		"best_margin": maxi(maxi(net_l1, net_l3), maxi(net_r2, net_e3)),
	}


func reputation() -> int:
	return maxi(0, int(_data().get("reputation", 0)))


func farming_tier() -> Dictionary:
	var rep: int = reputation()
	var chosen: Dictionary = FARMING_TIERS[0]
	for t in FARMING_TIERS:
		if rep >= int(t["min_rep"]):
			chosen = t
	var out: Dictionary = chosen.duplicate(true)
	out["rep"] = rep
	return out


func add_reputation(delta: int, reason: String = "") -> Dictionary:
	var prev_lv: int = int(farming_tier()["level"])
	var nv: int = maxi(0, reputation() + delta)
	_data()["reputation"] = nv
	var now_t: Dictionary = farming_tier()
	var tier_up: bool = int(now_t["level"]) > prev_lv
	if tier_up:
		_push_news("Tier Pertanian naik ke %s (Tier %d)!" % [str(now_t["name"]), int(now_t["level"])])
	elif delta != 0 and not reason.is_empty():
		_push_news("Reputasi %s%d (%s)." % ["+" if delta > 0 else "", delta, reason])
	return {"rep": nv, "tier_up": tier_up, "new_tier_name": str(now_t["name"]), "level": int(now_t["level"])}


func visiting_brokers() -> Array:
	var m: Dictionary = _data()
	if not m.has("visiting_brokers") or typeof(m["visiting_brokers"]) != TYPE_ARRAY:
		m["visiting_brokers"] = []
	return m["visiting_brokers"]


func get_broker(broker_id: String) -> Dictionary:
	for b in visiting_brokers():
		if str(b.get("id", "")) == broker_id:
			return b
	return {}


func _refresh_visiting_brokers(day_num: int, season: String, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var tier: Dictionary = farming_tier()
	var unlocked: Array = tier["unlocked"]
	var locals: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for br in BROKER_ROSTER:
		var r_id: String = str(br["region"])
		if r_id == "lokal":
			locals.append(br)
		elif r_id in unlocked:
			others.append(br)

	var picked: Array[Dictionary] = []
	if not locals.is_empty():
		picked.append(locals[rng.randi_range(0, locals.size() - 1)])
	var target_count: int = 3 if int(tier["level"]) >= 3 else 2
	var pool: Array[Dictionary] = []
	for b in others:
		pool.append(b)
	for b in locals:
		if str(b["id"]) != str(picked[0]["id"]):
			pool.append(b)
	while picked.size() < target_count and not pool.is_empty():
		var idx: int = rng.randi_range(0, pool.size() - 1)
		picked.append(pool[idx])
		pool.remove_at(idx)

	var out: Array = []
	var seq: int = int(_data().get("next_contract_seq", 1))
	for i in range(picked.size()):
		var br: Dictionary = picked[i]
		var rid: String = str(br["region"])
		var cid: String = COMMODITIES[rng.randi_range(0, COMMODITIES.size() - 1)]
		var min_s: int = 1 if rid == "lokal" else (2 if rid == "regional" else rng.randi_range(2, 3))
		var qty: int = rng.randi_range(4, 7) if rid == "lokal" else (rng.randi_range(5, 9) if rid == "regional" else rng.randi_range(4, 8))
		var prem: float = rng.randf_range(1.18, 1.32) if rid == "lokal" else (rng.randf_range(1.24, 1.38) if rid == "regional" else rng.randf_range(1.30, 1.45))
		var base_u: int = sell_unit_price(cid, min_s, rid, season)
		var unit_p: int = maxi(base_u + 4, roundi(float(base_u) * prem))
		var dur: int = rng.randi_range(3, 5)
		var spot_aft: Array = BROKER_MARKET_SPOTS[i % BROKER_MARKET_SPOTS.size()]
		var spot_morn: Array = BROKER_MORNING_FARM if i == 0 else spot_aft
		var loc_lbl: String = "Tepi Kebun → Pusat Kota (Pasar Besar)" if i == 0 else "Pusat Kota (Pasar Besar, timur Desa Sekar)"
		out.append({
			"id": str(br["id"]),
			"name": str(br["name"]),
			"sprite": str(br["sprite"]),
			"portrait": str(br["portrait"]),
			"region": rid,
			"region_name": region_name(rid),
			"tint": br["tint"],
			"greeting": str(br["greeting"]),
			"location_label": loc_lbl,
			"spot_morning": spot_morn,
			"spot_afternoon": spot_aft,
			"offer_id": "br_%d_%d" % [day_num, seq],
			"commodity": cid,
			"min_star": min_s,
			"qty": qty,
			"unit_price": unit_p,
			"deadline_day": day_num + dur,
			"penalty": maxi(10, roundi(float(unit_p * qty) * CONTRACT_PENALTY_RATE)),
			"bargained": false,
			"accepted": false,
		})
		seq += 1
	_data()["visiting_brokers"] = out
	_data()["next_contract_seq"] = seq


func bargain_broker(broker_id: String, roll_seed: int = 0) -> Dictionary:
	var b: Dictionary = get_broker(broker_id)
	if b.is_empty():
		return {"ok": false, "reason": "Tengkulak tidak sedang berkunjung."}
	if bool(b.get("accepted", false)):
		return {"ok": false, "reason": "Kesepakatan sudah diteken."}
	if bool(b.get("bargained", false)):
		return {"ok": false, "reason": "Kamu sudah mencoba menawar hari ini."}
	b["bargained"] = true
	var rng := RandomNumberGenerator.new()
	rng.seed = (roll_seed if roll_seed != 0 else (int(_data().get("day", 1)) * 97 + broker_id.hash())) & 0x7FFFFFFF
	var chance: float = float(farming_tier()["bargain_chance"])
	var success: bool = rng.randf() <= chance
	var old_p: int = int(b["unit_price"])
	if success:
		var new_p: int = maxi(old_p + 2, roundi(float(old_p) * 1.10))
		b["unit_price"] = new_p
		b["penalty"] = maxi(10, roundi(float(new_p * int(b["qty"])) * CONTRACT_PENALTY_RATE))
		return {"ok": true, "success": true, "old_price": old_p, "new_price": new_p, "chance": roundi(chance * 100.0)}
	return {"ok": true, "success": false, "old_price": old_p, "new_price": old_p, "chance": roundi(chance * 100.0)}


func accept_broker_deal(broker_id: String) -> Dictionary:
	var b: Dictionary = get_broker(broker_id)
	if b.is_empty():
		return {"ok": false, "reason": "Tengkulak tidak sedang berkunjung."}
	if bool(b.get("accepted", false)):
		return {"ok": false, "reason": "Kesepakatan ini sudah kamu ambil."}
	var max_d: int = int(farming_tier()["max_deals"])
	var actives: Array = _data()["active_contracts"]
	if actives.size() >= max_d:
		return {"ok": false, "reason": "Maksimal %d kesepakatan aktif di Tier %d." % [max_d, int(farming_tier()["level"])]}
	b["accepted"] = true
	var deal: Dictionary = {
		"id": str(b["offer_id"]),
		"broker_id": str(b["id"]),
		"region": str(b["region"]),
		"region_name": str(b["region_name"]),
		"buyer": str(b["name"]),
		"commodity": str(b["commodity"]),
		"min_star": int(b["min_star"]),
		"qty": int(b["qty"]),
		"delivered": 0,
		"unit_price": int(b["unit_price"]),
		"deadline_day": int(b["deadline_day"]),
		"penalty": int(b["penalty"]),
	}
	actives.append(deal)
	_push_news("Kesepakatan dibuat dengan %s: %d %s (%d★+) @%d." % [str(b["name"]), int(b["qty"]), commodity_name(str(b["commodity"])), int(b["min_star"]), int(b["unit_price"])])
	return {"ok": true, "contract": deal}


func instant_broker_sell(inv: ItemSystem.Inventory, broker_id: String, season: String) -> Dictionary:
	var b: Dictionary = get_broker(broker_id)
	if b.is_empty():
		return {"ok": false, "reason": "Tengkulak tidak sedang berkunjung."}
	var cid: String = str(b["commodity"])
	var bd: Dictionary = inv.breakdown(cid)
	var tot_qty: int = 0
	var tot_gold: int = 0
	for s in [1, 2, 3]:
		var n: int = int(bd[s])
		if n > 0:
			var r: Dictionary = sell_to_market(inv, cid, s, n, "lokal", season, 0.08, 0.0)
			if bool(r["ok"]):
				tot_qty += n
				tot_gold += int(r["total"])
	if tot_qty <= 0:
		return {"ok": false, "reason": "Belum ada %s di tas untuk diborong." % commodity_name(cid)}
	var rep_r: Dictionary = add_reputation(4, "Borongan %s" % str(b["name"]))
	return {"ok": true, "qty": tot_qty, "total": tot_gold, "commodity": cid, "tier_up": bool(rep_r["tier_up"]), "new_tier_name": str(rep_r["new_tier_name"])}


func record_player_harvest(cid: String, qty: int, stars: int = 1) -> void:
	if qty <= 0 or not (cid in COMMODITIES):
		return
	var st: Dictionary = stats()
	st["player_harvest"][cid] = int(st["player_harvest"].get(cid, 0)) + qty
	st["player_today"][cid] = int(st["player_today"].get(cid, 0)) + qty
	var per_u: int = 5 if stars >= 3 else (2 if stars == 2 else 1)
	add_reputation(qty * per_u, "")


func _inv_star_key(item_id: String, star: int) -> String:
	return ItemSystem.PREFIX + item_id + ("" if star == 1 else "#%d" % star)


func sell_to_market(
	inv: ItemSystem.Inventory,
	cid: String,
	star: int,
	qty: int,
	rid: String,
	season: String,
	drought_bonus: float = 0.0,
	shared_bonus: float = 0.0
) -> Dictionary:
	if not (cid in COMMODITIES) or not REGIONS.has(rid) or qty <= 0:
		return {"ok": false, "reason": "Parameter tidak valid."}
	var st_i: int = clampi(star, 1, 3)
	var ikey: String = _inv_star_key(cid, st_i)
	var have: int = int(inv.state.get(ikey, 0))
	if have < qty:
		return {"ok": false, "reason": "Stok %s %d★ di tas tidak cukup." % [commodity_name(cid), st_i]}

	var old_unit: int = sell_unit_price(cid, st_i, rid, season)
	var gross_unit: int = gross_unit_price(cid, st_i, rid, season)
	var gross_total: int = gross_unit * qty
	var fee_rate: float = distribution_fee(rid)
	var fee_total: int = roundi(float(gross_total) * fee_rate)
	var net_base: int = maxi(qty, gross_total - fee_total)
	var b_dr: int = roundi(float(net_base) * drought_bonus) if drought_bonus > 0.0 else 0
	var b_sh: int = roundi(float(net_base) * shared_bonus) if shared_bonus > 0.0 else 0
	var total: int = net_base + b_dr + b_sh

	inv.state[ikey] = have - qty
	inv.state["gold"] = inv.gold() + total

	var reg_stock: Dictionary = _data()["stock"][rid][cid]
	var sk: String = str(st_i)
	var cap: int = int(REGIONS[rid]["stock_cap"])
	reg_stock[sk] = mini(cap, int(reg_stock.get(sk, 0)) + qty)

	var st: Dictionary = stats()
	st["player_sold"][cid] = int(st["player_sold"].get(cid, 0)) + qty
	st["player_revenue"] = int(st.get("player_revenue", 0)) + total
	add_reputation((4 if st_i >= 3 else 2) * mini(qty, 3), "")

	var new_unit: int = sell_unit_price(cid, st_i, rid, season)
	return {
		"ok": true,
		"commodity": cid,
		"star": st_i,
		"qty": qty,
		"region": rid,
		"old_unit_price": old_unit,
		"new_unit_price": new_unit,
		"fee_total": fee_total,
		"drought_bonus": b_dr,
		"shared_bonus": b_sh,
		"total": total,
	}


func sell_all_to_local(inv: ItemSystem.Inventory, season: String, drought_bonus: float = 0.0, shared_bonus: float = 0.0) -> Dictionary:
	var tot_base: int = 0
	var tot_dr: int = 0
	var tot_sh: int = 0
	var tot_qty: int = 0
	for cid in COMMODITIES:
		var bd: Dictionary = inv.breakdown(cid)
		for st_i in [1, 2, 3]:
			var n: int = int(bd[st_i])
			if n > 0:
				var r: Dictionary = sell_to_market(inv, cid, st_i, n, "lokal", season, drought_bonus, shared_bonus)
				if bool(r["ok"]):
					tot_qty += n
					tot_dr += int(r["drought_bonus"])
					tot_sh += int(r["shared_bonus"])
					tot_base += int(r["total"]) - int(r["drought_bonus"]) - int(r["shared_bonus"])
	return {
		"base": tot_base,
		"drought_bonus": tot_dr,
		"shared_bonus": tot_sh,
		"total": tot_base + tot_dr + tot_sh,
		"qty": tot_qty,
	}


func buy_from_market(inv: ItemSystem.Inventory, cid: String, star: int, qty: int, rid: String, season: String) -> Dictionary:
	if not (cid in COMMODITIES) or not REGIONS.has(rid) or qty <= 0:
		return {"ok": false, "reason": "Parameter tidak valid."}
	var st_i: int = clampi(star, 1, 3)
	var sk: String = str(st_i)
	var reg_stock: Dictionary = _data()["stock"][rid][cid]
	var have_mkt: int = int(reg_stock.get(sk, 0))
	if have_mkt < qty:
		return {"ok": false, "reason": "Stok pasar untuk %s %d★ habis/kurang." % [commodity_name(cid), st_i]}

	var old_unit: int = buy_unit_price(cid, st_i, rid, season)
	var cost: int = old_unit * qty
	if inv.gold() < cost:
		return {"ok": false, "reason": "Keping emas kurang (butuh %d)." % cost}

	inv.state["gold"] = inv.gold() - cost
	inv.add(cid, qty, st_i)
	reg_stock[sk] = have_mkt - qty

	var st: Dictionary = stats()
	st["player_bought"][cid] = int(st["player_bought"].get(cid, 0)) + qty
	var new_unit: int = buy_unit_price(cid, st_i, rid, season)
	return {
		"ok": true,
		"commodity": cid,
		"star": st_i,
		"qty": qty,
		"region": rid,
		"cost": cost,
		"old_unit_price": old_unit,
		"new_unit_price": new_unit,
	}


func accept_contract(offer_id: String) -> Dictionary:
	var actives: Array = _data()["active_contracts"]
	if actives.size() >= MAX_ACTIVE_CONTRACTS:
		return {"ok": false, "reason": "Maksimal %d kontrak aktif sekaligus." % MAX_ACTIVE_CONTRACTS}
	var offers: Array = _data()["contract_offers"]
	var found_i: int = -1
	for i in range(offers.size()):
		if str(offers[i].get("id", "")) == offer_id:
			found_i = i
			break
	if found_i < 0:
		return {"ok": false, "reason": "Tawaran kontrak tidak ditemukan."}
	var c: Dictionary = (offers[found_i] as Dictionary).duplicate(true)
	offers.remove_at(found_i)
	actives.append(c)
	_push_news("Kontrak diambil: %d %s (%d★+) ke %s." % [int(c["qty"]), commodity_name(str(c["commodity"])), int(c["min_star"]), str(c["buyer"])])
	return {"ok": true, "contract": c}


func deliver_contract(inv: ItemSystem.Inventory, contract_id: String) -> Dictionary:
	var actives: Array = _data()["active_contracts"]
	var idx: int = -1
	for i in range(actives.size()):
		if str(actives[i].get("id", "")) == contract_id:
			idx = i
			break
	if idx < 0:
		return {"ok": false, "reason": "Kontrak tidak ditemukan."}
	var c: Dictionary = actives[idx]
	var cid: String = str(c["commodity"])
	var min_s: int = int(c["min_star"])
	var need: int = int(c["qty"]) - int(c["delivered"])
	if need <= 0:
		return {"ok": false, "reason": "Kontrak sudah selesai."}
	var sent: int = 0
	for s in range(min_s, 4):
		var ikey: String = _inv_star_key(cid, s)
		var have: int = int(inv.state.get(ikey, 0))
		var take: int = mini(have, need - sent)
		if take > 0:
			inv.state[ikey] = have - take
			var sk: String = str(s)
			var rid: String = str(c["region"])
			var rs: Dictionary = _data()["stock"][rid][cid]
			rs[sk] = mini(int(REGIONS[rid]["stock_cap"]), int(rs.get(sk, 0)) + take)
			sent += take
		if sent >= need:
			break
	if sent <= 0:
		return {"ok": false, "reason": "Tidak ada %s mutu %d★+ di tas." % [commodity_name(cid), min_s]}

	c["delivered"] = int(c["delivered"]) + sent
	var payout: int = sent * int(c["unit_price"])
	inv.state["gold"] = inv.gold() + payout
	var st: Dictionary = stats()
	st["player_sold"][cid] = int(st["player_sold"].get(cid, 0)) + sent
	st["player_revenue"] = int(st.get("player_revenue", 0)) + payout
	var completed: bool = int(c["delivered"]) >= int(c["qty"])
	var rep_gain: int = 0
	var tier_up: bool = false
	var new_tier_nm: String = ""
	if completed:
		actives.remove_at(idx)
		_data()["deals_completed"] = int(_data().get("deals_completed", 0)) + 1
		var r_ct: String = str(c.get("region", "lokal"))
		rep_gain = 60 if r_ct == "internasional" else (40 if r_ct == "regional" else 25)
		var rr: Dictionary = add_reputation(rep_gain, "Kesepakatan %s" % str(c["buyer"]))
		tier_up = bool(rr["tier_up"])
		new_tier_nm = str(rr["new_tier_name"])
		_push_news("Kesepakatan tuntas! %s membayar penuh %d keping (+%d Rep)." % [str(c["buyer"]), int(c["qty"]) * int(c["unit_price"]), rep_gain])
	return {"ok": true, "sent": sent, "payout": payout, "completed": completed, "buyer": str(c["buyer"]), "rep_gain": rep_gain, "tier_up": tier_up, "new_tier_name": new_tier_nm}


func _push_news(text_s: String) -> void:
	var log_a: Array = _data()["news_log"]
	log_a.push_front(text_s)
	while log_a.size() > NEWS_LIMIT:
		log_a.pop_back()


func _has_event(ev_id: String) -> bool:
	for ev in active_events():
		if str(ev.get("id", "")) == ev_id:
			return true
	return false


func _add_event(ev_id: String, day_num: int, rng: RandomNumberGenerator, commodity: String = "") -> Dictionary:
	var ed: Dictionary = EVENT_DEFS.get(ev_id, {})
	if ed.is_empty() or _has_event(ev_id):
		return {}
	var tc: String = commodity
	if tc.is_empty() and bool(ed.get("targeted", false)):
		tc = COMMODITIES[rng.randi_range(0, COMMODITIES.size() - 1)]
	var dur: int = rng.randi_range(int(ed["dur_min"]), int(ed["dur_max"]))
	var t_lbl: String = (" (%s)" % commodity_name(tc)) if not tc.is_empty() else ""
	var imp_parts: Array[String] = []
	if float(ed["price_mult"]) != 1.0:
		var pd: int = roundi((float(ed["price_mult"]) - 1.0) * 100.0)
		imp_parts.append("Harga %s%d%%" % ["+" if pd > 0 else "", pd])
	if float(ed["npc_supply_mult"]) != 1.0:
		var sd: int = roundi((float(ed["npc_supply_mult"]) - 1.0) * 100.0)
		imp_parts.append("Stok NPC %s%d%%" % ["+" if sd > 0 else "", sd])
	if float(ed["fee_delta"]) != 0.0:
		var fd: int = roundi(float(ed["fee_delta"]) * 100.0)
		imp_parts.append("Ongkir %s%d%%" % ["+" if fd > 0 else "", fd])
	if float(ed["export_mult"]) != 1.0:
		var xd: int = roundi((float(ed["export_mult"]) - 1.0) * 100.0)
		imp_parts.append("Ekspor %s%d%%" % ["+" if xd > 0 else "", xd])
	var ev_obj: Dictionary = {
		"id": ev_id,
		"name": str(ed["name"]) + t_lbl,
		"category": str(ed["category"]),
		"desc": str(ed["desc"]),
		"commodity": tc,
		"days_left": dur,
		"impact_text": " · ".join(imp_parts),
	}
	_data()["active_events"].append(ev_obj)
	_push_news("Hari %d · %s: %s (%d hari)." % [day_num, str(ev_obj["name"]), str(ev_obj["impact_text"]), dur])
	return ev_obj


func _recompute_demand_and_fees(season: String, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var m: Dictionary = _data()
	var fee_shift: float = 0.0
	var econ_shift: float = 0.0
	for ev in active_events():
		var ed: Dictionary = EVENT_DEFS.get(str(ev.get("id", "")), {})
		fee_shift += float(ed.get("fee_delta", 0.0))
		econ_shift += float(ed.get("economy_delta", 0.0))
	m["economy_index"] = clampf(float(m.get("economy_index", 1.0)) + econ_shift * 0.25 + rng.randf_range(-0.02, 0.02), 0.80, 1.25)

	for rid in REGION_ORDER:
		var rdef: Dictionary = REGIONS[rid]
		if rid == "lokal":
			m["fees"][rid] = 0.0
		else:
			m["fees"][rid] = clampf(float(rdef["base_fee"]) + fee_shift, float(rdef["min_fee"]), float(rdef["max_fee"]))
		for cid in COMMODITIES:
			var d_base: float = float(rdef["base_demand"][cid])
			var sea_d: float = float(SEASON_DEMAND_MULT.get(season, {}).get(cid, 1.0))
			var econ_d: float = 0.90 + 0.25 * ((economy_index() - 0.80) / 0.45)
			var ev_d: float = 1.0
			for ev in active_events():
				var tc: String = str(ev.get("commodity", ""))
				if not tc.is_empty() and tc != cid:
					continue
				ev_d *= float(EVENT_DEFS.get(str(ev.get("id", "")), {}).get("demand_mult", 1.0))
			var noise: float = rng.randf_range(0.94, 1.06)
			m["demand"][rid][cid] = maxi(5, roundi(d_base * sea_d * econ_d * ev_d * noise))
	for cid in COMMODITIES:
		m["fluctuation"][cid] = snappedf(rng.randf_range(0.94, 1.06), 0.01)


func _record_history(day_num: int, season: String) -> void:
	for cid in COMMODITIES:
		var entry: Dictionary = {
			"day": day_num,
			"lokal": sell_unit_price(cid, 1, "lokal", season),
			"regional": sell_unit_price(cid, 1, "regional", season),
			"internasional": sell_unit_price(cid, 1, "internasional", season),
			"supply": total_supply(cid),
			"demand": total_demand(cid),
			"condition": str(market_condition(cid, "lokal")["id"]),
		}
		var arr: Array = _data()["history"][cid]
		arr.append(entry)
		while arr.size() > HISTORY_LIMIT:
			arr.pop_front()


func _refresh_contract_offers(day_num: int, season: String, seed_val: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var offers: Array = _data()["contract_offers"]
	var keep: Array = []
	for o in offers:
		if int(o.get("deadline_day", 0)) > day_num:
			keep.append(o)
	offers = keep
	var seq: int = int(_data().get("next_contract_seq", 1))

	for rid in REGION_ORDER:
		if offers.size() >= CONTRACT_OFFER_COUNT:
			break
		var exists_r: bool = false
		for o in offers:
			if str(o.get("region", "")) == rid:
				exists_r = true
				break
		if exists_r:
			continue
		var rdef: Dictionary = REGIONS[rid]
		var cid: String = COMMODITIES[rng.randi_range(0, COMMODITIES.size() - 1)]
		var min_s: int = 1 if rid == "lokal" else (2 if rid == "regional" else rng.randi_range(2, 3))
		var qty: int = rng.randi_range(4, 7) if rid == "lokal" else (rng.randi_range(5, 9) if rid == "regional" else rng.randi_range(4, 8))
		var prem: float = rng.randf_range(1.20, 1.35)
		var base_u: int = sell_unit_price(cid, min_s, rid, season)
		var unit_p: int = maxi(base_u + 4, roundi(float(base_u) * prem))
		var buyers: Array = rdef["buyers"]
		var buyer: String = str(buyers[rng.randi_range(0, buyers.size() - 1)])
		var dur: int = rng.randi_range(3, 5)
		var tot_val: int = unit_p * qty
		offers.append({
			"id": "ct_%d_%d" % [day_num, seq],
			"region": rid,
			"region_name": str(rdef["name"]),
			"buyer": buyer,
			"commodity": cid,
			"min_star": min_s,
			"qty": qty,
			"delivered": 0,
			"unit_price": unit_p,
			"deadline_day": day_num + dur,
			"penalty": maxi(10, roundi(float(tot_val) * CONTRACT_PENALTY_RATE)),
		})
		seq += 1

	_data()["contract_offers"] = offers
	_data()["next_contract_seq"] = seq


func end_day(day_seed: int, new_day: int, season: String, weather: String, is_drought: bool) -> Dictionary:
	ensure_initialized(maxi(1, new_day - 1), season)
	var rng := RandomNumberGenerator.new()
	rng.seed = day_seed * 31 + new_day * 17
	var m: Dictionary = _data()
	m["day"] = new_day

	# 1. Tick durasi event aktif
	var kept_evs: Array = []
	for ev in active_events():
		ev["days_left"] = int(ev.get("days_left", 1)) - 1
		if int(ev["days_left"]) > 0:
			kept_evs.append(ev)
	m["active_events"] = kept_evs

	# 2. Pemicuan Market Events (sinkron cuaca/cerita + ekstrem + acak)
	var new_evs: Array = []
	if is_drought and not _has_event("drought_crisis"):
		var ev_d: Dictionary = _add_event("drought_crisis", new_day, rng)
		if not ev_d.is_empty():
			new_evs.append(ev_d)
	if weather == "rain" and rng.randf() < 0.25 and not _has_event("flood_disruption"):
		var ev_f: Dictionary = _add_event("flood_disruption", new_day, rng)
		if not ev_f.is_empty():
			new_evs.append(ev_f)
	for cid in COMMODITIES:
		var cond_id: String = str(market_condition(cid, "lokal")["id"])
		if cond_id == "severe_surplus" and not _has_event("overproduction"):
			var ev_o: Dictionary = _add_event("overproduction", new_day, rng, cid)
			if not ev_o.is_empty():
				new_evs.append(ev_o)
		elif cond_id == "severe_deficit" and not _has_event("commodity_shortage"):
			var ev_s: Dictionary = _add_event("commodity_shortage", new_day, rng, cid)
			if not ev_s.is_empty():
				new_evs.append(ev_s)
	if active_events().size() < 2 and rng.randf() < 0.55:
		var pick_id: String = RANDOM_EVENT_POOL[rng.randi_range(0, RANDOM_EVENT_POOL.size() - 1)]
		var ev_r: Dictionary = _add_event(pick_id, new_day, rng)
		if not ev_r.is_empty():
			new_evs.append(ev_r)

	# 3. Recompute demand, fees, economy
	_recompute_demand_and_fees(season, day_seed + new_day * 13)

	# 4. Produksi NPC harian + konsumsi pasar + susut akumulasi
	var npc_mult: float = 1.0
	for ev in active_events():
		npc_mult *= float(EVENT_DEFS.get(str(ev.get("id", "")), {}).get("npc_supply_mult", 1.0))
	npc_mult = clampf(npc_mult, 0.35, 1.85)
	var st: Dictionary = stats()
	st["npc_today"] = {"turnip": 0, "carrot": 0, "tomato": 0}
	st["player_today"] = {"turnip": 0, "carrot": 0, "tomato": 0}

	for rid in REGION_ORDER:
		var cap: int = int(REGIONS[rid]["stock_cap"])
		for cid in COMMODITIES:
			var rs: Dictionary = m["stock"][rid][cid]
			var dem_cur: int = region_demand(rid, cid)
			# Konsumsi konsumen (serap stok mulai 1★ → 3★)
			var consume: int = maxi(2, roundi(float(dem_cur) * rng.randf_range(0.30, 0.50)))
			var left_c: int = consume
			for sk in ["1", "2", "3"]:
				var hv: int = int(rs.get(sk, 0))
				var tk: int = mini(hv, left_c)
				rs[sk] = hv - tk
				left_c -= tk
			# Susut harian wajar (akumulasi stok panen tidak penuh tak terbatas)
			for sk in ["1", "2", "3"]:
				rs[sk] = int(floor(float(int(rs.get(sk, 0))) * (1.0 - DAILY_DECAY_RATE)))

	for prod in NPC_PRODUCERS:
		var p_rid: String = str(prod["region"])
		var rdef: Dictionary = REGIONS[p_rid]
		var qw: Dictionary = rdef["quality_weights"]
		var cap: int = int(rdef["stock_cap"])
		var crops_p: Array = COMMODITIES if str(prod["crop"]) == "all" else [str(prod["crop"])]
		for cid in crops_p:
			var amt: int = maxi(1, roundi(float(rng.randi_range(int(prod["min"]), int(prod["max"]))) * npc_mult))
			var rs: Dictionary = m["stock"][p_rid][cid]
			var q1: int = roundi(float(amt) * float(qw["1"]))
			var q2: int = roundi(float(amt) * float(qw["2"]))
			var q3: int = maxi(0, amt - q1 - q2)
			rs["1"] = mini(cap, int(rs.get("1", 0)) + q1)
			rs["2"] = mini(cap, int(rs.get("2", 0)) + q2)
			rs["3"] = mini(cap, int(rs.get("3", 0)) + q3)
			st["npc_produced"][cid] = int(st["npc_produced"].get(cid, 0)) + amt
			st["npc_today"][cid] = int(st["npc_today"].get(cid, 0)) + amt

	# 5. Rekam riwayat harga & cek tenggat kontrak
	_record_history(new_day, season)
	var exp_cnt: int = 0
	var pen_tot: int = 0
	var keep_ct: Array = []
	for c in active_contracts():
		if new_day > int(c.get("deadline_day", 9999)):
			exp_cnt += 1
			var pen: int = mini(int(state.get("gold", 0)), int(c.get("penalty", 0)))
			state["gold"] = int(state.get("gold", 0)) - pen
			pen_tot += pen
			_data()["deals_failed"] = int(_data().get("deals_failed", 0)) + 1
			add_reputation(-20, "Lewat tenggat %s" % str(c["buyer"]))
			_push_news("Kesepakatan %s hangus! Denda %d keping (-20 Rep)." % [str(c["buyer"]), pen])
		else:
			keep_ct.append(c)
	m["active_contracts"] = keep_ct
	_refresh_contract_offers(new_day, season, day_seed + new_day * 29)
	_refresh_visiting_brokers(new_day, season, day_seed + new_day * 41)

	var head: String = ""
	if not new_evs.is_empty():
		head = "Pasar: %s!" % str(new_evs[0]["name"])
	elif exp_cnt > 0:
		head = "%d kontrak hangus (-%d keping)." % [exp_cnt, pen_tot]
	return {
		"headline": head,
		"new_events": new_evs,
		"expired_contracts": exp_cnt,
		"penalty_total": pen_tot,
	}
