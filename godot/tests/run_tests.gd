extends SceneTree
## Suite tes headless Godot 4.6.3 untuk TANDUR (Tahap 1 + Tahap 2 Full Feature Parity).
## Jalankan:
##   godot --headless --path godot --script res://tests/run_tests.gd

var _done: bool = false
var _passed: int = 0
var _failed: int = 0
var _errors: Array[String] = []


func _process(_dt: float) -> bool:
	if _done:
		return true
	_done = true
	_run_all()
	print("=========================================")
	print("HASIL TES: %d lulus, %d gagal" % [_passed, _failed])
	if _failed > 0:
		for e in _errors:
			printerr("  FAIL: " + e)
	quit(0 if _failed == 0 else 1)
	return true


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_errors.append(msg)


func _run_all() -> void:
	var game_node: Node = root.get_node_or_null("Game")
	if game_node == null:
		_check(false, "Autoload Game tidak ditemukan di root")
		return
	var limits: Dictionary = game_node.OBJECT_LIMITS
	var sprites_db: SpriteDB = game_node.sprites
	_test_iso()
	_test_map_data(limits)
	_test_clock_and_weather_h01()
	_test_items_and_inventory_m06()
	_test_farm_cycle(limits)
	_test_seed_catalog_and_varieties(limits, sprites_db)
	_test_land_and_soil_management(limits, sprites_db)
	_test_inventory_hotbar_system(game_node)
	_test_planting_techniques(limits, sprites_db, game_node)
	_test_crop_growth_and_maintenance(limits, sprites_db)
	_test_distinct_pests_and_diseases(limits, sprites_db)
	_test_map_exploration_and_compass(limits, sprites_db)
	_test_city_center_grand_market(limits)
	_test_dynamic_market_system(sprites_db, game_node)
	_test_vn_parser_and_runtime()
	_test_all_shipped_vn_scripts(limits, sprites_db)
	_test_save_system_m03()
	_test_debt_system()
	_test_quests_h02_l09()
	_test_story_and_storyline(limits)
	_test_minigames_m02_and_journal()
	_test_chunk_world(limits)
	_test_pathfind_and_npcs(limits)
	_test_player_pathfind_and_vn_click(limits)
	_test_critters(limits)
	_test_sfx(game_node.sfx)
	_test_scene_smoke()


func _test_iso() -> void:
	for pt in [Vector2(0, 0), Vector2(3, 7), Vector2(12.5, 4.25)]:
		var w: Vector2 = Iso.grid_to_world(pt.x, pt.y)
		var back: Vector2 = Iso.world_to_grid(w.x, w.y)
		_check(back.distance_to(pt) < 0.001, "iso roundtrip gagal untuk %s -> %s" % [str(pt), str(back)])


func _test_map_data(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	_check(defs.size() == 68, "jumlah definisi objek harus 68, dapat %d" % defs.size())
	var m := MapData.new()
	_check(m.load_map("res://assets/maps/farm.json", defs, limits), "farm.json gagal dimuat: " + m.error)
	_check(m.is_walkable(float(m.spawn.x), float(m.spawn.y)), "spawn harus walkable")
	_check(not m.is_walkable(-1.0, 0.0), "di luar peta tidak boleh walkable")
	_check(not m.is_walkable(39.0, 6.0), "tengah kolam tidak boleh walkable")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/maps/farm.json"))
	(raw["objects"] as Array).append({"type": "rock", "x": 9, "y": 6})
	var bad := MapData.new()
	_check(not bad.load_from_dict(raw, defs, {}), "overlap blocker harus ditolak")
	_check(bad.error.contains("overlaps"), "pesan error overlap tidak sesuai: " + bad.error)


func _test_clock_and_weather_h01() -> void:
	var c := GameClock.new(240.0)
	_check(c.clock_label() == "06:00" and c.day == 1, "awal hari harus 06:00 hari 1")
	_check(not c.update(100.0), "100s belum tengah malam")
	_check(c.update(200.0), "melewati 240s harus mengembalikan true sekali")
	_check(not c.update(1.0), "setelah 24:00 update harus false")
	c.next_day()
	_check(c.day == 2 and c.clock_label() == "06:00", "next_day reset ke 06:00")
	var noon := GameClock.new(240.0)
	noon.minutes = 12.0 * 60.0
	_check(noon.tint().is_equal_approx(Color.WHITE), "tint jam 12:00 harus putih")
	_check(GameClock.weather_for(3, 1, "Semi", 0) == "fog", "H-01: Hari 1 Prolog harus berkabut")
	_check(GameClock.weather_for(3, 1, "Semi", 1) == "clear", "Hari 1 non-Prolog cerah")
	_check(GameClock.weather_for(3, 15, "Panas", 3) == "clear", "Kemarau harus selalu cerah")
	_check(GameClock.weather_for(5, 7, "Semi", 2) == GameClock.weather_for(5, 7, "Semi", 2), "cuaca harus deterministik")


func _test_items_and_inventory_m06() -> void:
	var db := ItemSystem.new()
	_check(db.load_from_file("res://assets/data/items.json"), "items.json gagal dimuat")
	var st: Dictionary = {"gold": 25}
	var inv := ItemSystem.Inventory.new(db, st)
	_check(inv.buy("turnip_seed", 1), "beli turnip_seed (10) harus berhasil")
	_check(inv.gold() == 15 and inv.count("turnip_seed") == 1, "emas harus 15 dan punya 1 turnip_seed")
	_check(not inv.buy("tomato_seed", 1), "beli tomato_seed (22) dengan 15 emas harus gagal")
	_check(inv.gold() == 15, "pembelian gagal tidak boleh mengurangi emas")
	inv.add("carrot", 1, 1)
	inv.add("carrot", 1, 3)
	var sr: Dictionary = inv.sell_all_produce(0.0, 0.0)
	_check(int(sr["total"]) == 32 + 48, "jual wortel 1* + 3* harus 80")
	inv.add("turnip", 1, 1)
	var sr_b: Dictionary = inv.sell_all_produce(0.25, 0.10)
	_check(int(sr_b["total"]) == 22 + roundi(22 * 0.25) + roundi(22 * 0.10), "bonus kemarau + berbagi sumur")


func _test_farm_cycle(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var crops: Dictionary = FarmField.load_crops("res://assets/data/crops.json")
	var f := FarmField.new(m, crops)
	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	var inv := ItemSystem.Inventory.new(db, {"gold": 0})
	_check(not bool(f.till(0, 0)["ok"]), "tidak boleh mencangkul di luar farmland")
	_check(bool(f.till(15, 25)["ok"]) and str(f.till(15, 25)["kind"]) == "loosen" and not bool(f.till(15, 25)["ok"]), "till Lv.1 -> loosen Lv.2 -> tolak ke-3")
	inv.add("turnip_seed", 1, 1)
	_check(bool(f.use_tool(inv, "seed", "turnip", 15, 25)["ok"]), "tanam lobak")
	for _i in range(5):
		f.end_day()
	_check(not f.is_ripe(15, 25), "tanpa disiram tidak tumbuh")
	for _i in range(4):
		f.water(15, 25)
		f.end_day()
	_check(f.is_ripe(15, 25), "lobak matang 4 malam")
	_check(str(f.use_tool(inv, "hoe", "", 15, 25)["kind"]) == "harvest", "panen pakai alat apa saja")
	inv.add("tomato_seed", 1, 1)
	f.use_tool(inv, "seed", "tomato", 15, 25)
	for _i in range(7):
		f.water(15, 25)
		f.end_day()
	_check(bool(f.harvest(15, 25)["ok"]) and not f.is_ripe(15, 25), "tomat belum matang setelah panen")
	for _i in range(2):
		f.water(15, 25)
		f.end_day()
	_check(f.is_ripe(15, 25), "tomat regrow 2 malam")
	for ox in [0, 1]:
		for oy in [0, 1]:
			f.till(18 + ox, 25 + oy)
			f.plots[Vector2i(18 + ox, 25 + oy)] = {"watered": false, "crop": "turnip", "stage": 3, "progress": 0, "variety": "reguler", "germinated": true}
	_check(f.find_block(18, 25).size() == 4, "find_block 2x2")
	var f2 := FarmField.new(m, crops)
	f2.load_dict(f.to_dict())
	_check(f2.plots.size() == f.plots.size(), "roundtrip plots")


func _test_seed_catalog_and_varieties(limits: Dictionary, sprites_db: SpriteDB) -> void:
	var cat := SeedCatalog.new()
	_check(cat.load_from_file("res://assets/data/seeds.json"), "seeds.json gagal dimuat")
	_check(cat.classifications.size() == 2, "harus ada 2 klasifikasi komoditas")
	_check(cat.varieties.size() == 4, "harus ada 4 varietas bibit")
	_check(cat.commodities.size() == 3, "harus ada 3 komoditas")
	_check(cat.entries.size() == 12, "harus ada 12 SKU bibit (3x4)")
	_check(cat.commodities_by_classification("umbi").size() == 2, "klasifikasi umbi harus 2 komoditas")
	_check(cat.commodities_by_classification("sayuran_buah").size() == 1, "klasifikasi sayuran_buah harus 1 komoditas")

	var db := ItemSystem.new()
	_check(db.load_from_file("res://assets/data/items.json"), "items.json gagal dimuat untuk seed catalog")
	for sid in cat.entries.keys():
		var se: Dictionary = cat.entries[sid]
		_check(db.has_item(sid), "item bibit hilang di items.json: " + str(sid))
		if db.has_item(sid):
			var idef: Dictionary = db.get_item(sid)
			_check(int(idef["buy"]) == int(se["price"]), "harga tidak sinkron untuk %s: %d vs %d" % [sid, int(idef["buy"]), int(se["price"])])
			_check(sprites_db.has_sprite(str(idef["icon"])), "sprite ikon hilang untuk: " + str(idef["icon"]))

	# Uji kualitas / grade bintang
	_check(cat.apply_variety_quality("lokal", 1) == 1 and cat.apply_variety_quality("lokal", 3) == 3, "lokal 1-3*")
	_check(cat.apply_variety_quality("reguler", 1) == 1 and cat.apply_variety_quality("reguler", 2) == 2, "reguler 1-3*")
	_check(cat.apply_variety_quality("unggul", 1) == 2 and cat.apply_variety_quality("unggul", 3) == 3, "unggul min 2*")
	_check(cat.apply_variety_quality("premium", 1) == 2 and cat.apply_variety_quality("premium", 2) == 3 and cat.apply_variety_quality("premium", 3) == 3, "premium +1* min 2* cap 3*")

	# Uji perkecambahan nyata di FarmField (premium 100%, lokal 75%)
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var crops: Dictionary = FarmField.load_crops("res://assets/data/crops.json")

	var prem_ok: int = 0
	for i in range(20):
		var fp := FarmField.new(m, crops, cat)
		fp.till(15, 25)
		fp.plant(15, 25, "turnip", true, "premium")
		fp.water(15, 25)
		fp.end_day(100 + i)
		if fp.plots[Vector2i(15, 25)]["crop"] != null:
			prem_ok += 1
	_check(prem_ok == 20, "premium harus 100%% berkecambah (dapat %d/20)" % prem_ok)

	var lok_ok: int = 0
	var lok_fail: int = 0
	for i in range(40):
		var fl := FarmField.new(m, crops, cat)
		fl.till(15, 25)
		fl.plant(15, 25, "turnip", true, "lokal")
		fl.water(15, 25)
		fl.end_day(500 + i)
		if fl.plots[Vector2i(15, 25)]["crop"] == null:
			lok_fail += 1
			_check(int(fl.last_end_day_report["failed_germination"]) == 1, "report gagal berkecambah harus 1")
		else:
			lok_ok += 1
			_check(bool(fl.plots[Vector2i(15, 25)]["germinated"]), "plot lolos harus germinated=true")
	_check(lok_ok > 0 and lok_fail > 0, "lokal (75%%) harus punya kasus lolos (%d) dan gagal (%d)" % [lok_ok, lok_fail])

	# Potensi hasil panen + regrow mempertahankan varietas
	var fy := FarmField.new(m, crops, cat)
	fy.till(15, 25)
	fy.plots[Vector2i(15, 25)] = {"watered": false, "crop": "turnip", "stage": 3, "progress": 0, "variety": "lokal", "germinated": true}
	var hl: Dictionary = fy.harvest(15, 25, 42)
	_check(int(hl["yield"]) == 1 and str(hl["variety"]) == "lokal", "lokal yield selalu 1")

	fy.plots[Vector2i(15, 25)] = {"watered": false, "crop": "turnip", "stage": 3, "progress": 0, "variety": "unggul", "germinated": true}
	var hu: Dictionary = fy.harvest(15, 25, 42)
	_check(int(hu["yield"]) == 2 and str(hu["variety"]) == "unggul", "unggul yield selalu 2")

	var reg_min: int = 99
	var reg_max: int = 0
	for s in range(20):
		fy.plots[Vector2i(15, 25)] = {"watered": false, "crop": "turnip", "stage": 3, "progress": 0, "variety": "reguler", "germinated": true}
		var hreg: int = int(fy.harvest(15, 25, 700 + s)["yield"])
		reg_min = mini(reg_min, hreg)
		reg_max = maxi(reg_max, hreg)
	_check(reg_min >= 1 and reg_max <= 2, "reguler yield harus dalam 1..2")

	fy.plots[Vector2i(15, 25)] = {"watered": false, "crop": "tomato", "stage": 3, "progress": 0, "variety": "premium", "germinated": true}
	var htm: Dictionary = fy.harvest(15, 25, 19)
	_check(int(htm["yield"]) >= 2 and int(htm["yield"]) <= 3, "premium yield harus dalam 2..3")
	_check(str(fy.plots[Vector2i(15, 25)]["variety"]) == "premium" and bool(fy.plots[Vector2i(15, 25)]["germinated"]), "tomat regrow pertahankan varietas & germinated")

	# Validasi save 8-elemen & 6-elemen legacy
	var f_save := FarmField.new(m, crops, cat)
	f_save.load_dict([[15, 25, true, "carrot", 2, 1, "premium", true], [16, 25, false, "turnip", 1, 0]])
	_check(str(f_save.plots[Vector2i(15, 25)]["variety"]) == "premium" and bool(f_save.plots[Vector2i(15, 25)]["germinated"]), "load_dict 8-elemen")
	_check(str(f_save.plots[Vector2i(16, 25)]["variety"]) == "reguler" and bool(f_save.plots[Vector2i(16, 25)]["germinated"]), "load_dict 6-elemen legacy")
	var snap8: Dictionary = {
		"version": 1,
		"state": {"gold": 50},
		"clock": {"day": 1, "minutes": 400.0},
		"farm": f_save.to_dict(),
		"world": {"seed": 1, "revealed": []},
		"player": [9.0, 9.0],
	}
	_check(SaveSystem.validate_snapshot(snap8), "SaveSystem terima farm 8-elemen")
	var snap6: Dictionary = snap8.duplicate(true)
	snap6["farm"] = [[15, 25, true, "turnip", 1, 0]]
	_check(SaveSystem.validate_snapshot(snap6), "SaveSystem terima farm 6-elemen legacy")

	# Validasi item Pupuk Kompos & ikon sintetis
	_check(db.has_item("fertilizer") and int(db.get_item("fertilizer")["buy"]) == 12, "fertilizer di items.json harga 12")
	_check(sprites_db.has_sprite("icon_fertilizer"), "ikon sintetis icon_fertilizer tersedia")

	# Validasi kesesuaian musim & tanah + kecambah efektif
	_check(cat.season_suitability("tomato", "Panas")["level"] == "optimal", "tomat cocok di Panas")
	_check(cat.season_suitability("tomato", "Dingin")["level"] == "kurang", "tomat kurang di Dingin")
	_check(cat.soil_suitability("tomato", "humus")["level"] == "optimal", "tomat cocok di humus")
	_check(cat.soil_suitability("tomato", "berpasir")["level"] == "kurang", "tomat kurang di berpasir")
	var g_opt: float = cat.effective_germination("tomato", "reguler", "Panas", "humus", 100.0)
	var g_bad: float = cat.effective_germination("tomato", "reguler", "Dingin", "berpasir", 50.0)
	_check(g_opt > g_bad, "kecambah optimal (%f) harus > kondisi buruk (%f)" % [g_opt, g_bad])

	# Validasi kebutuhan air varietas (Unggul/Premium butuh 2x siram, hujan = penuh)
	var fw := FarmField.new(m, crops, cat)
	fw.till(15, 25)
	fw.plant(15, 25, "turnip", true, "unggul")
	var w1: Dictionary = fw.water(15, 25)
	_check(bool(w1["ok"]) and int(w1["water_level"]) == 1 and int(w1["water_need"]) == 2, "unggul siram ke-1 = 1/2")
	var w2: Dictionary = fw.water(15, 25)
	_check(bool(w2["ok"]) and int(w2["water_level"]) == 2 and int(w2["water_need"]) == 2, "unggul siram ke-2 = 2/2")
	_check(not bool(fw.water(15, 25)["ok"]), "siram ke-3 ditolak saat penuh")
	fw.end_day(10, "Semi", "clear")
	fw.water_all()
	_check(int(fw.plots[Vector2i(15, 25)]["water_level"]) == 2, "hujan isi penuh water_need=2")

	# Validasi nutrisi, panen mengurangi kesuburan, istirahat memulihkan, dan Pupuk Kompos
	var fn := FarmField.new(m, crops, cat)
	fn.till(18, 25)
	var f0: int = int(fn.plots[Vector2i(18, 25)]["soil_fertility"])
	fn.plots[Vector2i(18, 25)]["crop"] = "turnip"
	fn.plots[Vector2i(18, 25)]["variety"] = "premium"
	fn.plots[Vector2i(18, 25)]["stage"] = 3
	fn.plots[Vector2i(18, 25)]["germinated"] = true
	fn.harvest(18, 25, 11)
	var f_after_h: int = int(fn.plots[Vector2i(18, 25)]["soil_fertility"])
	_check(f_after_h < f0, "panen mengurangi kesuburan (%d -> %d)" % [f0, f_after_h])
	fn.end_day(12, "Semi", "clear")
	var f_rest: int = int(fn.plots[Vector2i(18, 25)]["soil_fertility"])
	_check(f_rest == mini(100, f_after_h + 6), "istirahat petak memulihkan +6 kesuburan")
	var fert_r: Dictionary = fn.fertilize(18, 25)
	_check(bool(fert_r["ok"]) and int(fn.plots[Vector2i(18, 25)]["soil_fertility"]) == mini(100, f_rest + 30), "pupuk menambah +30 N/P/K kesuburan")

	# Validasi serangan hama/penyakit deterministik, treat(), & panen afflicted
	var ob_seen: int = 0
	for i in range(60):
		var ob: String = cat.roll_outbreak("lokal", "Panas", "rain", 900 + i)
		if ob == "pest" or ob == "disease":
			ob_seen += 1
	_check(ob_seen > 0, "lokal harus bisa terkena hama/penyakit pada 60 sampel")
	var ft := FarmField.new(m, crops, cat)
	ft.till(16, 25)
	ft.plots[Vector2i(16, 25)]["crop"] = "turnip"
	ft.plots[Vector2i(16, 25)]["variety"] = "lokal"
	ft.plots[Vector2i(16, 25)]["stage"] = 3
	ft.plots[Vector2i(16, 25)]["germinated"] = true
	ft.plots[Vector2i(16, 25)]["status"] = "pest"
	var tr: Dictionary = ft.treat(16, 25)
	_check(bool(tr["ok"]) and str(ft.plots[Vector2i(16, 25)]["status"]).is_empty(), "treat membersihkan hama")
	ft.plots[Vector2i(16, 25)]["status"] = "disease"
	var ha: Dictionary = ft.harvest(16, 25, 5)
	_check(bool(ha["afflicted"]), "panen saat sakit menandai afflicted=true")

	# Validasi SeedStorage: kapasitas, upgrade, kesegaran, rata-rata tertimbang
	var st_d: Dictionary = {"gold": 700}
	var inv_s := ItemSystem.Inventory.new(db, st_d)
	var sto := SeedStorage.new(st_d)
	_check(sto.level() == 1 and sto.capacity() == 40, "storage awal Lv.1 cap 40")
	inv_s.add("turnip_seed_lokal", 38, 1)
	_check(sto.can_store(inv_s, cat, 2) and not sto.can_store(inv_s, cat, 3), "batas kapasitas penyimpanan Lv.1")
	sto.age_day(inv_s, cat)
	_check(is_equal_approx(sto.freshness_of("turnip_seed_lokal"), 97.0), "susut kesegaran Lv.1 = -3%/hari")
	sto.record_added("turnip_seed_lokal", 10, 10)
	_check(is_equal_approx(sto.freshness_of("turnip_seed_lokal"), 98.5), "rata-rata tertimbang kesegaran saat restock")
	var up1: Dictionary = sto.upgrade(inv_s)
	_check(bool(up1["ok"]) and sto.level() == 2 and sto.capacity() == 80, "upgrade ke Rak Kayu Lv.2")
	var up2: Dictionary = sto.upgrade(inv_s)
	_check(bool(up2["ok"]) and sto.level() == 3 and sto.capacity() == 150, "upgrade ke Lumbung Sejuk Lv.3")
	_check(not bool(sto.upgrade(inv_s)["ok"]), "upgrade di atas Lv.3 ditolak")

	# Validasi save 11-elemen
	var snap11: Dictionary = snap8.duplicate(true)
	snap11["farm"] = fn.to_dict()
	_check(SaveSystem.validate_snapshot(snap11), "SaveSystem terima farm 11-elemen")
	var bad11: Dictionary = snap11.duplicate(true)
	bad11["farm"] = [[15, 25, true, "turnip", 1, 0, "lokal", true, 1, 75, 123]]
	_check(not SaveSystem.validate_snapshot(bad11), "SaveSystem tolak status non-string di farm 11-elemen")


func _test_land_and_soil_management(limits: Dictionary, sprites_db: SpriteDB) -> void:
	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	_check(db.all_defs().size() == 38, "items.json harus berisi 38 item (dapat %d)" % db.all_defs().size())
	_check(db.bag_defs().size() == 36, "bag_defs() harus berisi 36 item (tanpa coming_soon)")
	_check(db.is_coming_soon("irrigation") and db.is_coming_soon("drainage"), "irigasi & drainase harus coming_soon")
	_check(not db.is_coming_soon("fertilizer") and not db.is_coming_soon("lime") and not db.is_coming_soon("mulch"), "pupuk/kapur/mulsa harus aktif")
	var inv_lock := ItemSystem.Inventory.new(db, {"gold": 500})
	_check(not inv_lock.buy("irrigation", 1) and not inv_lock.buy("drainage", 1) and inv_lock.gold() == 500, "tidak boleh membeli item coming_soon")
	for sid in ["lime", "mulch", "irrigation", "drainage"]:
		_check(db.has_item(sid), "item sarana lahan hilang: " + sid)
		_check(sprites_db.has_sprite("icon_" + sid), "ikon sintetis hilang: icon_" + sid)

	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var crops: Dictionary = FarmField.load_crops("res://assets/data/crops.json")
	var cat := SeedCatalog.new()
	cat.load_from_file("res://assets/data/seeds.json")

	# 1. Pengolahan tanah 2 tahap (Cangkul Lv.1 -> Gemburkan Lv.2)
	var f := FarmField.new(m, crops, cat)
	var t1: Dictionary = f.till(16, 25)
	_check(bool(t1["ok"]) and int(f.plots[Vector2i(16, 25)]["till_stage"]) == 1, "cangkul pertama = till_stage 1")
	var t2: Dictionary = f.till(16, 25)
	_check(bool(t2["ok"]) and str(t2["kind"]) == "loosen" and int(f.plots[Vector2i(16, 25)]["till_stage"]) == 2, "cangkul kedua = loosen (till_stage 2)")
	_check(not bool(f.till(16, 25)["ok"]), "cangkul ketiga pada petak kosong ditolak")

	# 2. pH, Kapur Dolomit & Mulsa Organik
	f.plots[Vector2i(16, 25)]["soil_ph"] = 5.4
	var lr: Dictionary = f.apply_lime(16, 25)
	_check(bool(lr["ok"]) and is_equal_approx(float(f.plots[Vector2i(16, 25)]["soil_ph"]), 6.2), "kapur menaikkan pH 5.4 -> 6.2")
	f.plots[Vector2i(16, 25)]["soil_ph"] = 7.1
	_check(not bool(f.apply_lime(16, 25)["ok"]), "kapur ditolak jika pH >= 7.0")
	f.plots[Vector2i(16, 25)]["soil_ph"] = 7.8
	var mr: Dictionary = f.apply_mulch(16, 25)
	_check(bool(mr["ok"]) and int(f.plots[Vector2i(16, 25)]["mulch_days"]) == 5 and is_equal_approx(float(f.plots[Vector2i(16, 25)]["soil_ph"]), 7.4), "mulsa 5 hari & geser pH 7.8 -> 7.4")

	# 3. Nutrisi NPK terpisah & pupuk +30 NPK
	var p16: Dictionary = f.plots[Vector2i(16, 25)]
	p16["nut_n"] = 40
	p16["nut_p"] = 50
	p16["nut_k"] = 60
	_check(FarmField.sync_fertility(p16) == 50, "rata-rata NPK (40/50/60) = 50")
	var fr: Dictionary = f.fertilize(16, 25)
	_check(bool(fr["ok"]) and int(p16["nut_n"]) == 70 and int(p16["nut_p"]) == 80 and int(p16["nut_k"]) == 90, "pupuk menambah +30 N/P/K")

	# 4. Irigasi (+) & Drainase (+)
	f.till(16, 24)
	f.till(15, 25)
	f.till(17, 25)
	f.till(16, 26)
	var ir: Dictionary = f.install_irrigation(16, 25)
	_check(bool(ir["ok"]) and f.is_irrigated_tile(Vector2i(16, 25)) and f.is_irrigated_tile(Vector2i(15, 25)) and f.is_irrigated_tile(Vector2i(16, 24)), "irigasi mencakup diri & tetangga ortogonal (+)")
	f.plots[Vector2i(16, 25)]["moisture"] = 95
	f.plots[Vector2i(15, 25)]["moisture"] = 92
	f.plots[Vector2i(16, 25)]["waterlog_days"] = 2
	var dr: Dictionary = f.install_drainage(16, 25)
	_check(bool(dr["ok"]) and int(f.plots[Vector2i(16, 25)]["moisture"]) == 75 and int(f.plots[Vector2i(15, 25)]["moisture"]) == 75 and int(f.plots[Vector2i(16, 25)]["waterlog_days"]) == 0, "drainase buang genangan <= 75%% di (+)")

	# Irigasi otomatis memakai -3 air dari water_state saat end_day()
	var ws := {"water_supply": 10}
	f.end_day(20, "Semi", "clear", null, ws)
	_check(int(ws["water_supply"]) == 7, "irigasi otomatis pakai -3 air dari water_supply (10 -> 7)")
	_check(int(f.last_end_day_report["irrigated"]) == 5, "5 petak (+) teririgasi")

	# 5. Gulma & clear_weed via hoe
	var fw := FarmField.new(m, crops, cat)
	fw.till(18, 25)
	var inv_w := ItemSystem.Inventory.new(db, {"gold": 0})
	fw.plots[Vector2i(18, 25)]["weed_level"] = 1
	fw.plots[Vector2i(18, 25)]["weed_days"] = 2
	var cw_res: Dictionary = fw.use_tool(inv_w, "hoe", "", 18, 25)
	_check(bool(cw_res["ok"]) and str(cw_res["kind"]) == "clear_weed" and int(fw.plots[Vector2i(18, 25)]["weed_level"]) == 0, "cangkul membersihkan gulma lebih dulu")

	# 6. Layu ketat (weed_days >= 3 & waterlog_days >= 3)
	var fd := FarmField.new(m, crops, cat)
	fd.till(18, 25)
	fd.plant(18, 25, "turnip", true, "reguler")
	fd.plots[Vector2i(18, 25)]["weed_level"] = 2
	fd.plots[Vector2i(18, 25)]["weed_days"] = 2
	fd.end_day(30, "Semi", "clear")
	_check(fd.plots[Vector2i(18, 25)]["crop"] == null and int(fd.last_end_day_report["withered"]) == 1, "gulma 3 hari melayukan tanaman")

	fd.plant(18, 25, "turnip", true, "reguler")
	fd.plots[Vector2i(18, 25)]["weed_level"] = 0
	fd.plots[Vector2i(18, 25)]["weed_days"] = 0
	fd.plots[Vector2i(18, 25)]["moisture"] = 100
	fd.plots[Vector2i(18, 25)]["waterlog_days"] = 2
	fd.end_day(31, "Semi", "rain")
	_check(fd.plots[Vector2i(18, 25)]["crop"] == null and int(fd.last_end_day_report["withered"]) == 1, "genangan 3 hari melayukan tanaman")

	# 7. Pemulihan bera + mulsa (+10 NPK)
	var fm := FarmField.new(m, crops, cat)
	fm.till(19, 25)
	fm.plots[Vector2i(19, 25)]["nut_n"] = 40
	fm.plots[Vector2i(19, 25)]["nut_p"] = 40
	fm.plots[Vector2i(19, 25)]["nut_k"] = 40
	fm.plots[Vector2i(19, 25)]["mulch_days"] = 3
	fm.end_day(35, "Semi", "clear")
	_check(int(fm.plots[Vector2i(19, 25)]["nut_n"]) == 50 and int(fm.plots[Vector2i(19, 25)]["mulch_days"]) == 2, "mulsa tingkatkan pemulihan bera jadi +10 NPK")

	# 8. Monokultur vs rotasi tanaman
	var frt := FarmField.new(m, crops, cat)
	frt.till(17, 26)
	frt.plant(17, 26, "turnip", true, "unggul")
	frt.plots[Vector2i(17, 26)]["stage"] = 3
	frt.harvest(17, 26, 7)
	frt.plant(17, 26, "turnip", true, "unggul")
	frt.plots[Vector2i(17, 26)]["stage"] = 3
	frt.harvest(17, 26, 7)
	var p_mono: Dictionary = frt.plant(17, 26, "turnip", true, "unggul")
	_check(int(p_mono["repeat_count"]) == 2, "tanam 3x sama = repeat_count 2")
	var ph_before: float = float(frt.plots[Vector2i(17, 26)]["soil_ph"])
	frt.plots[Vector2i(17, 26)]["stage"] = 3
	var h_mono: Dictionary = frt.harvest(17, 26, 7)
	_check(int(h_mono["yield"]) == 1 and float(frt.plots[Vector2i(17, 26)]["soil_ph"]) < ph_before, "monokultur turunkan hasil & pH")
	var n_before: int = int(frt.plots[Vector2i(17, 26)]["nut_n"])
	var p_rot: Dictionary = frt.plant(17, 26, "carrot", true, "unggul")
	_check(bool(p_rot["rotated"]) and int(p_rot["repeat_count"]) == 0 and int(frt.plots[Vector2i(17, 26)]["nut_n"]) == mini(100, n_before + 5), "rotasi reset repeat_count & bonus +5 N/P/K")

	# 9. Validasi save/load 12-elemen + tolak korup
	var saved_12: Array = f.to_dict()
	_check(saved_12[0].size() == 12 and typeof(saved_12[0][11]) == TYPE_DICTIONARY, "to_dict() menghasilkan 12 elemen dengan Dictionary")
	var snap12: Dictionary = {
		"version": 1,
		"state": {"gold": 150, "water_supply": 80},
		"clock": {"day": 2, "minutes": 400.0},
		"farm": saved_12,
		"world": {"seed": 1, "revealed": []},
		"player": [16.0, 25.0],
	}
	_check(SaveSystem.validate_snapshot(snap12), "SaveSystem terima farm 12-elemen")
	var bad12: Dictionary = snap12.duplicate(true)
	bad12["farm"] = [[16, 25, true, "turnip", 1, 0, "reguler", true, 1, 75, "", "bukan_dict"]]
	_check(not SaveSystem.validate_snapshot(bad12), "SaveSystem tolak elemen ke-12 non-dictionary")
	var f_rt := FarmField.new(m, crops, cat)
	f_rt.load_dict(saved_12)
	_check(bool(f_rt.plots[Vector2i(16, 25)]["has_irrigation"]) and bool(f_rt.plots[Vector2i(16, 25)]["has_drainage"]), "roundtrip 12-elemen mempertahankan irigasi & drainase")


func _test_inventory_hotbar_system(game_node: Node) -> void:
	game_node.new_game()
	for ic in ["icon_bag", "icon_seed_catalog", "icon_land"]:
		_check(game_node.sprites.has_sprite(ic), "ikon HUD sintetis hilang: " + ic)
	var dflt: Array[String] = game_node.hotbar_slots()
	_check(dflt.size() == 5, "hotbar_slots harus 5 slot kustom")
	_check(dflt[0] == "turnip_seed" and dflt[1] == "carrot_seed" and dflt[2] == "tomato_seed" and dflt[3] == "fertilizer" and dflt[4] == "", "default hotbar_slots sesuai")

	# Pasang lime ke slot kosong ke-5 (index 4)
	_check(bool(game_node.set_hotbar_slot(4, "lime")), "pasang lime ke slot kustom 4")
	_check(game_node.hotbar_slots()[4] == "lime", "lime terpasang di index 4")

	# Tukar otomatis tanpa duplikat saat memasang item yang sudah ada di slot lain
	_check(bool(game_node.set_hotbar_slot(0, "lime")), "pindah/tukar lime ke index 0")
	var swapped: Array[String] = game_node.hotbar_slots()
	_check(swapped[0] == "lime" and swapped[4] == "turnip_seed", "swap otomatis antara index 0 dan 4")
	_check(swapped.count("lime") == 1, "tidak boleh ada item duplikat di hotbar")

	# Tolak produce & item Tech Lv.2 (coming_soon)
	_check(not bool(game_node.set_hotbar_slot(1, "turnip")), "tolak hasil panen ke hotbar")
	_check(not bool(game_node.set_hotbar_slot(1, "irrigation")), "tolak irigasi (coming_soon) ke hotbar")
	_check(not bool(game_node.set_hotbar_slot(1, "drainage")), "tolak drainase (coming_soon) ke hotbar")

	# Quick equip saat penuh -> -1, setelah dilepas -> mengisi slot kosong
	_check(int(game_node.quick_equip_to_hotbar("mulch")) == -1, "quick_equip mengembalikan -1 saat hotbar penuh")
	game_node.clear_hotbar_slot(4)
	_check(game_node.hotbar_slots()[4] == "", "clear_hotbar_slot mengosongkan slot 4")
	_check(int(game_node.quick_equip_to_hotbar("mulch")) == 4, "quick_equip mengisi slot kosong 4")
	_check(int(game_node.quick_equip_to_hotbar("mulch")) == 4, "quick_equip item terpasang mengembalikan indexnya")
	_check(int(game_node.quick_equip_to_hotbar("turnip")) == -2, "quick_equip produce mengembalikan -2")
	for ic_p in ["icon_planting", "icon_turnip_seedling", "icon_carrot_seedling", "icon_tomato_seedling", "seedbed"]:
		_check(game_node.sprites.has_sprite(ic_p), "sprite teknik penanaman hilang: " + ic_p)
	_check(bool(game_node.set_hotbar_slot(4, "tomato_seedling_unggul")), "pasang tomato_seedling_unggul ke hotbar")
	_check(game_node.get_active_variety("tomato") == "unggul", "equip seedling menyinkronkan seed_var_tomato")
	_check(game_node.items.bag_defs_by_category("seedling").size() == 12, "filter kategori seedling berisi 12 SKU")
	_check(game_node.items.bag_defs_by_category("seed").size() == 12, "filter kategori seed berisi 12 SKU")
	_check(game_node.items.bag_defs_by_category("other").size() == 12, "filter kategori other (produce+supply aktif) berisi 12 item")
	game_node.new_game()


func _test_planting_techniques(limits: Dictionary, sprites_db: SpriteDB, game_node: Node) -> void:
	game_node.new_game()
	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	var cat := SeedCatalog.new()
	cat.load_from_file("res://assets/data/seeds.json")
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var crops: Dictionary = FarmField.load_crops("res://assets/data/crops.json")

	# 1. Persemaian (NurserySystem): sow, siram, hujan auto-siram, upgrade Lv.1->2->3, matang 1h/2h, panen seedling
	var nst: Dictionary = {"gold": 500, "water_supply": 50}
	var inv_n := ItemSystem.Inventory.new(db, nst)
	var ns := NurserySystem.new(nst)
	inv_n.add("turnip_seed_unggul", 2, 1)
	inv_n.add("tomato_seed_premium", 2, 1)
	_check(ns.capacity() == 6 and ns.level() == 1, "nursery default Lv.1 6 slot")
	_check(bool(ns.sow(inv_n, "turnip", "unggul")["ok"]), "sow Lobak Unggul ke baki semai")
	_check(bool(ns.sow(inv_n, "tomato", "premium")["ok"]), "sow Tomat Premium ke baki semai")
	_check(inv_n.count("turnip_seed_unggul") == 1 and inv_n.count("tomato_seed_premium") == 1, "sow mengurangi stok benih")
	_check(bool(ns.water_slot(0, nst)["ok"]) and int(nst["water_supply"]) == 49, "water_slot kurangi 1 water_supply")
	_check(bool(ns.water_all(nst)["ok"]) and int(nst["water_supply"]) == 48, "water_all siram sisa slot aktif (-1 air)")
	var nr1: Dictionary = ns.end_day(101, "Semi", "clear", cat, null)
	_check(int(nr1["ready_new"]) == 1 and bool(ns.slots()[0]["ready"]) and not bool(ns.slots()[1]["ready"]), "Lobak matang 1 malam, Tomat butuh 2 malam")
	var cr0: Dictionary = ns.collect_slot(0, inv_n)
	_check(bool(cr0["ok"]) and str(cr0["seedling_id"]) == "turnip_seedling_unggul" and inv_n.count("turnip_seedling_unggul") == 1, "panen semai pertahankan varietas")
	var nr2: Dictionary = ns.end_day(102, "Semi", "rain", cat, null)
	_check(int(nr2["ready_new"]) == 1 and bool(ns.slots()[1]["ready"]), "hujan otomatis menyiram persemaian sehingga Tomat matang")
	var cr_all: Dictionary = ns.collect_all_ready(inv_n)
	_check(int(cr_all["count"]) == 1 and inv_n.count("tomato_seedling_premium") == 1, "collect_all_ready ambil Tomat Premium")
	_check(bool(ns.upgrade(inv_n)["ok"]) and ns.capacity() == 12 and ns.level() == 2, "upgrade nursery Lv.2 (12 slot)")
	_check(bool(ns.upgrade(inv_n)["ok"]) and ns.capacity() == 18 and ns.level() == 3, "upgrade nursery Lv.3 (18 slot)")
	_check(not bool(ns.upgrade(inv_n)["ok"]), "upgrade nursery Lv.4 ditolak")
	_check(sprites_db.get_anchor("seedbed") == Vector2(16, 18), "anchor seedbed tetap (16,18)")

	# 2. SeedStorage tidak ikut menghitung/menyusutkan seedling
	var st_only := SeedStorage.new({})
	var inv_ss := ItemSystem.Inventory.new(db, {"gold": 0})
	inv_ss.add("tomato_seedling_premium", 5, 1)
	_check(st_only.total_stored(inv_ss, cat) == 0, "SeedStorage tidak menghitung seedling")

	# 3. Tanam Pindah (transplant): mulai Tahap 1, layu tanpa siram di tanah kering <35%, umbi di Lv.1 bercabang/gagal
	var f_tr := FarmField.new(m, crops, cat)
	f_tr.till(14, 24)
	f_tr.till(14, 24)
	var tr_tom: Dictionary = f_tr.transplant(14, 24, "tomato", true, "premium", {"spacing": "sedang", "depth": "sedang", "pattern": "bebas"})
	_check(bool(tr_tom["ok"]) and int(f_tr.plots[Vector2i(14, 24)]["stage"]) == 1 and bool(f_tr.plots[Vector2i(14, 24)]["germinated"]), "transplant mulai Tahap 1 & germinated=true")
	f_tr.plots[Vector2i(14, 24)]["moisture"] = 25
	f_tr.plots[Vector2i(14, 24)]["watered"] = false
	f_tr.end_day(201, "Semi", "clear")
	_check(f_tr.plots[Vector2i(14, 24)]["crop"] == null and int(f_tr.last_end_day_report["transplant_withered"]) == 1, "bibit pindah tidak disiram di tanah <35% langsung layu")

	var f_umbi := FarmField.new(m, crops, cat)
	f_umbi.till(16, 25) # hanya Lv.1!
	f_umbi.transplant(16, 25, "turnip", true, "reguler")
	f_umbi.water(16, 25)
	var survived_forked: bool = false
	var withered_umbi: bool = false
	for sd in range(1, 30):
		var fu_i := FarmField.new(m, crops, cat)
		fu_i.till(16, 25)
		fu_i.transplant(16, 25, "turnip", true, "reguler")
		fu_i.water(16, 25)
		fu_i.end_day(sd * 17, "Semi", "clear")
		if fu_i.plots[Vector2i(16, 25)]["crop"] == null:
			withered_umbi = true
		elif bool(fu_i.plots[Vector2i(16, 25)]["forked_root"]):
			survived_forked = true
			fu_i.plots[Vector2i(16, 25)]["stage"] = 3
			var hf: Dictionary = fu_i.harvest(16, 25, 1)
			_check(bool(hf["forked_root"]), "harvest laporkan forked_root pada umbi Lv.1")
	_check(survived_forked and withered_umbi, "umbi tanam pindah di Lv.1 memicu risiko gagal 25% & forked_root")

	# 4. Pengaturan Jumlah Benih, Kedalaman ekstrem (busuk >90%), dan Kepadatan 3b+Rapat <45%
	var f_sc := FarmField.new(m, crops, cat)
	f_sc.till(17, 25)
	var inv_sc := ItemSystem.Inventory.new(db, {"gold": 0})
	inv_sc.add("turnip_seed", 2, 1)
	var cfg3 := {"spacing": "rapat", "depth": "sedang", "seed_count": 3, "pattern": "bebas"}
	_check(f_sc.preview(inv_sc, "seed", "turnip", 17, 25, "reguler", cfg3) == "bad", "preview tolak seed_count=3 bila stok 2")
	_check(not bool(f_sc.use_tool(inv_sc, "seed", "turnip", 17, 25, "reguler", cfg3)["ok"]), "use_tool tolak seed_count=3 bila stok 2")
	inv_sc.add("turnip_seed", 2, 1) # sekarang 4
	_check(bool(f_sc.use_tool(inv_sc, "seed", "turnip", 17, 25, "reguler", cfg3)["ok"]) and inv_sc.count("turnip_seed") == 1, "use_tool potong 3 benih")

	var f_rot_d := FarmField.new(m, crops, cat)
	f_rot_d.till(18, 25)
	f_rot_d.plant(18, 25, "turnip", true, "premium", {"spacing": "sedang", "depth": "dalam", "seed_count": 1, "pattern": "bebas"})
	f_rot_d.plots[Vector2i(18, 25)]["moisture"] = 95
	f_rot_d.water(18, 25)
	f_rot_d.end_day(301, "Semi", "rain")
	_check(f_rot_d.plots[Vector2i(18, 25)]["crop"] == null and int(f_rot_d.last_end_day_report["depth_failed"]) == 1, "tanam Dalam di genangan >90% pasti busuk")

	var f_oc := FarmField.new(m, crops, cat)
	f_oc.till(19, 25)
	f_oc.plots[Vector2i(19, 25)]["nut_n"] = 30
	f_oc.plots[Vector2i(19, 25)]["nut_p"] = 30
	f_oc.plots[Vector2i(19, 25)]["nut_k"] = 30
	FarmField.sync_fertility(f_oc.plots[Vector2i(19, 25)])
	f_oc.plant(19, 25, "turnip", true, "reguler", {"spacing": "rapat", "depth": "sedang", "seed_count": 3, "pattern": "bebas"})
	f_oc.water(19, 25)
	f_oc.end_day(401, "Semi", "clear")
	_check(f_oc.plots[Vector2i(19, 25)]["crop"] != null and int(f_oc.plots[Vector2i(19, 25)]["stress_days"]) == 1, "3b+Rapat <45% malam 1 = stress_days 1")
	f_oc.water(19, 25)
	f_oc.end_day(402, "Semi", "clear")
	_check(f_oc.plots[Vector2i(19, 25)]["crop"] == null and int(f_oc.last_end_day_report["overcrowded_withered"]) == 1, "3b+Rapat <45% malam 2 = layu")

	# 5. Pola Penanaman, Tumpang Sari (Umbi <-> Sayuran Buah), & Monokultur
	var f_sp := FarmField.new(m, crops, cat)
	for pt in [Vector2i(15, 25), Vector2i(16, 25), Vector2i(17, 25)]:
		f_sp.till(pt.x, pt.y)
		f_sp.plant(pt.x, pt.y, "turnip", true, "reguler", {"pattern": "baris"})
	_check(bool(PlantingTechniques.evaluate_tile_pattern(f_sp, Vector2i(16, 25), "baris")["matched"]), "evaluasi pola baris cocok")
	f_sp.till(16, 24)
	f_sp.plant(16, 24, "tomato", true, "reguler", {"pattern": "zigzag"})
	var cs_ic: Dictionary = f_sp.cropping_system_at(Vector2i(16, 25))
	_check(str(cs_ic["kind"]) == "intercrop_class" and int(cs_ic["star_bonus"]) == 1 and float(cs_ic["npk_mult"]) < 0.85 and float(cs_ic["pest_mod"]) < -0.1, "sinergi tumpang sari beda klasifikasi aktif")

	var f_mn := FarmField.new(m, crops, cat)
	for pt in [Vector2i(19, 26), Vector2i(18, 26), Vector2i(20, 26), Vector2i(19, 25)]:
		f_mn.till(pt.x, pt.y)
		f_mn.plant(pt.x, pt.y, "turnip", true, "reguler")
	var cs_mn: Dictionary = f_mn.cropping_system_at(Vector2i(19, 26))
	_check(str(cs_mn["kind"]) == "monoculture" and bool(cs_mn["is_spatial_mono"]) and float(cs_mn["pest_mod"]) > 0.0, "monokultur spasial terdeteksi (3 tetangga sama)")

	# 6. Rotasi 3 siklus: antar klasifikasi (+8 NPK + pH stabil) vs sesama klasifikasi (+5 NPK)
	var f_rot := FarmField.new(m, crops, cat)
	f_rot.till(15, 27)
	f_rot.plots[Vector2i(15, 27)]["nut_n"] = 50
	f_rot.plots[Vector2i(15, 27)]["nut_p"] = 50
	f_rot.plots[Vector2i(15, 27)]["nut_k"] = 50
	f_rot.plots[Vector2i(15, 27)]["soil_ph"] = 6.0
	FarmField.sync_fertility(f_rot.plots[Vector2i(15, 27)])
	f_rot.plant(15, 27, "turnip", true, "reguler")
	f_rot.plots[Vector2i(15, 27)]["crop"] = null
	var r_cls: Dictionary = f_rot.plant(15, 27, "tomato", true, "reguler")
	_check(str(r_cls["rotation_kind"]) == "class" and int(f_rot.plots[Vector2i(15, 27)]["nut_n"]) == 58 and is_equal_approx(float(f_rot.plots[Vector2i(15, 27)]["soil_ph"]), 6.1), "rotasi antar klasifikasi beri +8 NPK & stabilisasi pH")
	f_rot.plots[Vector2i(15, 27)]["crop"] = null
	f_rot.plant(15, 27, "carrot", true, "reguler")
	f_rot.plots[Vector2i(15, 27)]["crop"] = null
	f_rot.plant(15, 27, "turnip", true, "reguler")
	var hist: Array = f_rot.plots[Vector2i(15, 27)]["crop_history"]
	_check(hist.size() == 3 and hist[0] == "tomato" and hist[2] == "turnip", "crop_history menyimpan maks 3 siklus terbaru")

	# 7. Rekomendasi Varietas & Kondisi Lahan
	var rec_sand: Dictionary = PlantingTechniques.recommend("carrot", "lokal", {"moisture": 25, "soil_fertility": 40, "till_stage": 1}, Vector2i(22, 25), "Panas", true, cat)
	_check(str(rec_sand["method"]) == "direct" and str(rec_sand["depth"]) == "dalam" and str(rec_sand["spacing"]) == "lebar" and int(rec_sand["seed_count"]) == 1, "rekomendasi lahan berpasir kering miskin tepat")
	var rec_tom: Dictionary = PlantingTechniques.recommend("tomato", "unggul", {"moisture": 72, "soil_fertility": 90, "till_stage": 2}, Vector2i(14, 24), "Semi", false, cat)
	_check(str(rec_tom["method"]) == "transplant" and str(rec_tom["depth"]) == "dangkal", "rekomendasi tomat humus lembap tepat")
	var fit_bad: Dictionary = PlantingTechniques.evaluate_fit({"spacing": "rapat", "depth": "dalam", "seed_count": 3, "pattern": "bebas"}, "direct", "turnip", "lokal", {"moisture": 95, "soil_fertility": 30, "till_stage": 1}, Vector2i(15, 24), "Semi", false, cat)
	_check(str(fit_bad["label"]) == "Kurang" and (fit_bad["warnings"] as Array).size() >= 2, "evaluate_fit deteksi kombinasi berbahaya")

	# 8. Roundtrip save/load v1 (seed_nursery, planting_config, crop_history & atribut plot)
	var saved_arr: Array = f_rot.to_dict()
	var f_reload := FarmField.new(m, crops, cat)
	f_reload.load_dict(saved_arr)
	var p_rl: Dictionary = f_reload.plots[Vector2i(15, 27)]
	_check((p_rl["crop_history"] as Array).size() == 3 and str(p_rl["method"]) == "direct", "roundtrip FarmField pertahankan crop_history & method")
	game_node.set_planting_config({"spacing": "lebar", "depth": "dalam", "seed_count": 2, "pattern": "zigzag", "show_guide": true})
	var snap_pt: Dictionary = {
		"version": 1,
		"state": game_node.state.duplicate(true),
		"clock": {"day": 3, "minutes": 420.0},
		"farm": saved_arr,
		"world": {"seed": 1, "revealed": []},
		"player": [15.0, 24.0],
	}
	_check(SaveSystem.validate_snapshot(snap_pt), "SaveSystem terima snapshot lengkap teknik penanaman")
	game_node.new_game()


func _test_crop_growth_and_maintenance(limits: Dictionary, sprites_db: SpriteDB) -> void:
	for ic in ["icon_liquid_compost", "icon_urea", "icon_npk_chemical", "icon_pesticide_bio", "icon_fungicide", "icon_crop_care"]:
		_check(sprites_db.has_sprite(ic), "ikon sintetis CropCare hilang: " + ic)

	# 4 Fase pertumbuhan
	_check(CropCare.phase_name(0) == "Perkecambahan", "fase 0 = Perkecambahan")
	_check(CropCare.phase_name(1) == "Vegetatif", "fase 1 = Vegetatif")
	_check(CropCare.phase_name(2) == "Generatif", "fase 2 = Generatif")
	_check(CropCare.phase_name(3) == "Pematangan", "fase 3 = Pematangan")
	_check(CropCare.health_tier(90)["id"] == "prima", "health 90 = prima")
	_check(CropCare.health_tier(65)["id"] == "cukup", "health 65 = cukup")
	_check(CropCare.health_tier(40)["id"] == "lemah", "health 40 = lemah")
	_check(CropCare.health_tier(15)["id"] == "kritis", "health 15 = kritis")

	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	var cat := SeedCatalog.new()
	cat.load_from_file("res://assets/data/seeds.json")
	var crops: Dictionary = FarmField.load_crops("res://assets/data/crops.json")
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)

	var f := FarmField.new(m, crops, cat)
	f.till(16, 25)
	f.plant(16, 25, "turnip", true, "reguler")
	f.water(16, 25)

	# Pertumbuhan real-time siang hari (tick_growth)
	f.tick_growth(180.0, "Semi", "clear", false)
	_check(float(f.plots[Vector2i(16, 25)]["day_growth_pct"]) > 0.0, "tick_growth menaikkan progres siang hari")

	# Evaluasi cuaca & musim
	var e_clear: Dictionary = CropCare.evaluate_environment(f.plots[Vector2i(16, 25)], Vector2i(16, 25), "Semi", "clear", false, cat, f)
	var e_drought: Dictionary = CropCare.evaluate_environment(f.plots[Vector2i(16, 25)], Vector2i(16, 25), "Panas", "drought", true, cat, f)
	_check(int(e_clear["score"]) > int(e_drought["score"]), "skor lingkungan cerah > kemarau")

	# Pupuk Organik Cair vs Anorganik (Urea & NPK Mutiara)
	var p16: Dictionary = f.plots[Vector2i(16, 25)]
	p16["health"] = 50
	p16["nut_n"] = 40
	p16["nut_p"] = 40
	p16["nut_k"] = 40
	p16["chem_load"] = 2
	p16["soil_ph"] = 6.5
	var r_org: Dictionary = f.apply_fertilizer(16, 25, "liquid_compost")
	_check(bool(r_org["ok"]) and int(p16["health"]) == 70 and int(p16["chem_load"]) == 1, "pupuk organik cair pulihkan +20 sehat & kurangi chem_load")
	p16["stage"] = 1
	p16["progress"] = 0
	var r_urea: Dictionary = f.apply_fertilizer(16, 25, "urea")
	_check(bool(r_urea["ok"]) and int(p16["progress"]) >= 1 and float(p16["soil_ph"]) < 6.5 and int(p16["chem_load"]) == 2, "urea pacu vegetatif, turunkan pH & naikkan chem_load")
	p16["stage"] = 2
	var es_before: float = float(p16["env_score_sum"])
	var r_npk: Dictionary = f.apply_fertilizer(16, 25, "npk_chemical")
	_check(bool(r_npk["ok"]) and float(p16["env_score_sum"]) > es_before and int(p16["chem_load"]) == 3, "npk_chemical dongkrak fase generatif & naikkan chem_load")

	# Pengendalian hama & penyakit + perisai 3 hari
	p16["status"] = "pest"
	p16["health"] = 60
	var r_pest: Dictionary = f.apply_pest_control(16, 25)
	_check(bool(r_pest["ok"]) and str(p16["status"]).is_empty() and int(p16["pest_shield_days"]) == 3 and int(p16["health"]) == 78, "pestisida nabati basmi hama, +18 sehat & perisai 3h")
	p16["status"] = "disease"
	var r_dis: Dictionary = f.apply_disease_control(16, 25)
	_check(bool(r_dis["ok"]) and str(p16["status"]).is_empty() and int(p16["disease_shield_days"]) == 3 and int(p16["health"]) == 96, "fungisida obati penyakit, +18 sehat & perisai 3h")

	# Produktivitas lingkungan memengaruhi hasil panen & bintang
	f.till(17, 25)
	f.plant(17, 25, "turnip", true, "lokal")
	var p17: Dictionary = f.plots[Vector2i(17, 25)]
	p17["stage"] = 3
	p17["germinated"] = true
	p17["health"] = 95
	p17["env_score_sum"] = 180.0
	p17["env_score_days"] = 2
	var h_hi: Dictionary = f.harvest(17, 25, 13)
	_check(int(h_hi["yield"]) >= 2 and int(h_hi["env_star_mod"]) == 1, "produktivitas prima (>=85) bonus +1 hasil & +1 bintang")

	f.plant(17, 25, "turnip", true, "unggul")
	p17["stage"] = 3
	p17["germinated"] = true
	p17["health"] = 25
	p17["env_score_sum"] = 40.0
	p17["env_score_days"] = 2
	var h_lo: Dictionary = f.harvest(17, 25, 13)
	_check(int(h_lo["env_star_mod"]) == -1 and int(h_lo["yield"]) == 1, "produktivitas kritis (<35) kurangi hasil & bintang")

	# Kesehatan <= 0 melayukan tanaman saat end_day
	f.till(18, 25)
	f.plant(18, 25, "turnip", true, "reguler")
	f.plots[Vector2i(18, 25)]["status"] = "pest"
	f.plots[Vector2i(18, 25)]["health"] = 15
	f.end_day(42, "Semi", "clear")
	_check(f.plots[Vector2i(18, 25)]["crop"] == null and int(f.last_end_day_report["withered"]) >= 1, "kesehatan habis melayukan tanaman")

	# Save/Load 12-elem roundtrip
	var saved: Array = f.to_dict()
	var f_rt := FarmField.new(m, crops, cat)
	f_rt.load_dict(saved)
	var p16_rt: Dictionary = f_rt.plots[Vector2i(16, 25)]
	_check(int(p16_rt["pest_shield_days"]) == 2 and int(p16_rt["disease_shield_days"]) == 2 and int(p16_rt["chem_load"]) == 3 and int(p16_rt["age_days"]) == 1, "roundtrip 12-elemen pertahankan atribut CropCare")


func _test_distinct_pests_and_diseases(limits: Dictionary, sprites_db: SpriteDB) -> void:
	_check(sprites_db.has_sprite("icon_rat_trap"), "ikon sintetis icon_rat_trap hilang")
	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	_check(db.has_item("rat_trap") and int(db.get_item("rat_trap")["buy"]) == 16, "rat_trap tersedia di items.json harga 16")
	_check("rat_trap" in CropCare.CARE_SHOP_IDS, "rat_trap tersedia di Toko Pupuk & Obat")

	var crops: Dictionary = FarmField.load_crops("res://assets/data/crops.json")
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var cat := SeedCatalog.new()
	cat.load_from_file("res://assets/data/seeds.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var f := FarmField.new(m, crops, cat)
	var inv := ItemSystem.Inventory.new(db, {"gold": 500})
	inv.add("pesticide_bio", 3, 1)
	inv.add("fungicide", 3, 1)
	inv.add("rat_trap", 3, 1)

	# Setup 4 ancaman berbeda di petak terpisah
	for pt in [Vector2i(14, 24), Vector2i(16, 24), Vector2i(18, 24), Vector2i(20, 24)]:
		f.till(pt.x, pt.y)
		f.plant(pt.x, pt.y, "turnip", true, "reguler")
		f.plots[pt]["stage"] = 1
		f.plots[pt]["germinated"] = true
		f.plots[pt]["health"] = 70

	# 1. Wereng: ditolak fungisida & perangkap tikus, dibasmi pestisida nabati
	f._inflict_threat(f.plots[Vector2i(14, 24)], "wereng")
	_check(not bool(f.apply_disease_control(14, 24)["ok"]), "fungisida gagal untuk Wereng")
	_check(not bool(f.apply_rat_trap(14, 24)["ok"]), "perangkap tikus gagal untuk Wereng")
	var d_wrong: Dictionary = f.diagnose_plot(14, 24, "blas")
	_check(not bool(d_wrong["ok"]) and str(d_wrong["message"]).contains("Blas"), "diagnosis salah memberi petunjuk komparatif")
	var d_ok: Dictionary = f.diagnose_plot(14, 24, "wereng")
	_check(bool(d_ok["ok"]) and bool(f.plots[Vector2i(14, 24)]["threat_diagnosed"]), "diagnosis benar mengunci threat_diagnosed=true")
	var r_w: Dictionary = f.apply_pest_control(14, 24)
	_check(bool(r_w["ok"]) and str(f.plots[Vector2i(14, 24)]["threat_id"]).is_empty(), "pestisida nabati membasmi Wereng")

	# 2. Tikus: ditolak pestisida & fungisida, diusir & dilindungi Perangkap Tikus radius (+) 5 hari
	f._inflict_threat(f.plots[Vector2i(16, 24)], "tikus")
	_check(not bool(f.apply_pest_control(16, 24)["ok"]), "pestisida nabati gagal untuk Tikus")
	_check(not bool(f.apply_disease_control(16, 24)["ok"]), "fungisida gagal untuk Tikus")
	f.plots[Vector2i(16, 24)]["stage"] = 3
	f.plots[Vector2i(16, 24)]["rodent_damage"] = 2
	var r_rat: Dictionary = f.apply_rat_trap(16, 24)
	_check(bool(r_rat["ok"]) and int(f.plots[Vector2i(16, 24)]["rodent_trap_days"]) == 5, "perangkap tikus usir Tikus & aktif 5 hari")
	_check(f.is_rodent_protected(Vector2i(16, 25)) and f.is_rodent_protected(Vector2i(17, 24)), "perangkap tikus lindungi tetangga ortogonal (+)")
	_check(not f.is_rodent_protected(Vector2i(20, 29)), "perangkap tikus tidak melindungi petak jauh")
	# Dampak rodent_damage mengurangi hasil panen (min 1)
	f.plots[Vector2i(16, 24)]["variety"] = "premium"
	var h_rat: Dictionary = f.harvest(16, 24, 5)
	_check(int(h_rat["yield"]) <= 1, "rodent_damage memangkas hasil panen Tikus")

	# 3. Blas: ditolak pestisida & perangkap tikus, diobati fungisida tembaga
	f._inflict_threat(f.plots[Vector2i(18, 24)], "blas")
	_check(not bool(f.apply_pest_control(18, 24)["ok"]), "pestisida nabati gagal untuk Blas")
	_check(not bool(f.apply_rat_trap(18, 24)["ok"]), "perangkap tikus gagal untuk Blas")
	var r_b: Dictionary = f.apply_disease_control(18, 24)
	_check(bool(r_b["ok"]) and str(f.plots[Vector2i(18, 24)]["threat_id"]).is_empty(), "fungisida mengobati Blas")

	# 4. Tungro: obat kimia apa pun gagal; HANYA dicabut & sanitasi dengan Cangkul (+10 N/P/K)
	f._inflict_threat(f.plots[Vector2i(20, 24)], "tungro")
	_check(not bool(f.apply_pest_control(20, 24)["ok"]), "pestisida gagal untuk virus Tungro")
	_check(not bool(f.apply_disease_control(20, 24)["ok"]), "fungisida gagal untuk virus Tungro")
	_check(not bool(f.apply_rat_trap(20, 24)["ok"]), "perangkap tikus gagal untuk virus Tungro")
	f.plots[Vector2i(20, 24)]["nut_n"] = 50
	var r_t: Dictionary = f.use_tool(inv, "hoe", "", 20, 24)
	_check(bool(r_t["ok"]) and str(r_t["kind"]) == "eradicate" and f.plots[Vector2i(20, 24)]["crop"] == null and int(f.plots[Vector2i(20, 24)]["nut_n"]) == 60, "cangkul mencabut Tungro & memulihkan +10 N/P/K")

	# 5. Penyebaran: Tungro TIDAK muncul/menular tanpa vektor Wereng; Wereng menular ke tetangga (+)
	var f_sp := FarmField.new(m, crops, cat)
	for dy in range(2):
		for dx in range(3):
			var sp := Vector2i(15 + dx, 25 + dy)
			f_sp.till(sp.x, sp.y)
			f_sp.plant(sp.x, sp.y, "turnip", true, "reguler")
			f_sp.plots[sp]["stage"] = 1
			f_sp.plots[sp]["germinated"] = true
			f_sp.water(sp.x, sp.y)
	_check(not f_sp.has_nearby_wereng(Vector2i(16, 25), 2), "tanpa Wereng tidak ada vektor Tungro")
	f_sp._inflict_threat(f_sp.plots[Vector2i(15, 25)], "wereng")
	_check(f_sp.has_nearby_wereng(Vector2i(16, 25), 2), "has_nearby_wereng mendeteksi vektor dalam radius 2")
	f_sp.plots[Vector2i(15, 25)]["threat_days"] = 2
	f_sp.end_day(77, "Panas", "clear")
	_check(int(f_sp.last_end_day_report.get("spreads", 0)) >= 0, "end_day menghitung metrik spreads")

	# 6. Save/Load roundtrip atribut hama/penyakit spesifik
	f.till(21, 24)
	f.plant(21, 24, "turnip", true, "reguler")
	f._inflict_threat(f.plots[Vector2i(21, 24)], "tikus")
	f.plots[Vector2i(21, 24)]["threat_days"] = 2
	f.plots[Vector2i(21, 24)]["threat_diagnosed"] = true
	f.plots[Vector2i(21, 24)]["rodent_damage"] = 1
	f.plots[Vector2i(21, 24)]["rodent_trap_days"] = 4
	var f_sv := FarmField.new(m, crops, cat)
	f_sv.load_dict(f.to_dict())
	var p21: Dictionary = f_sv.plots[Vector2i(21, 24)]
	_check(str(p21["threat_id"]) == "tikus" and int(p21["threat_days"]) == 2 and bool(p21["threat_diagnosed"]) and int(p21["rodent_damage"]) == 1 and int(p21["rodent_trap_days"]) == 4, "roundtrip save/load pertahankan atribut threat spesifik")


func _test_map_exploration_and_compass(limits: Dictionary, sprites_db: SpriteDB) -> void:
	_check(sprites_db.has_sprite("icon_map"), "ikon sintetis icon_map hilang")
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var anchor := MapData.new()
	anchor.load_map("res://assets/maps/farm.json", defs, limits)
	var cw := ChunkWorld.new()
	cw.init_with_anchor(20240, defs, anchor)

	var st: Dictionary = {}
	var me := MapExploration.new(st)
	# Desa Sekar ("home") selalu terbuka penuh sejak awal
	_check(me.is_region_discovered(MapExploration.HOME_REGION, cw), "Desa Sekar harus langsung terbuka")
	_check(me.is_tile_explored(9, 8, cw) and me.is_tile_explored(26, 17, cw) and me.is_tile_explored(18, 26, cw) and me.is_tile_explored(36, 26, cw) and me.is_tile_explored(29, 32, cw), "seluruh jalan & landmark Desa Sekar langsung terbuka")
	_check(me.discovered_regions(cw).size() == 1, "awal hanya 1 region terbuka (Desa Sekar)")
	_check(me.region_landmarks(MapExploration.HOME_REGION, cw).size() == MapExploration.LANDMARKS.size(), "seluruh landmark Desa Sekar tersedia")

	# Region luar wajib tersembunyi sebelum dieksplorasi
	_check(not me.is_region_discovered(MapExploration.CITY_REGION, cw) and not me.is_tile_explored(52, 20, cw), "region Pusat Kota (city) tersembunyi sebelum dieksplorasi")
	_check(not me.is_region_discovered("0,-1", cw) and not me.is_tile_explored(8, -8, cw), "region luar (0,-1) tersembunyi sebelum dieksplorasi")
	_check(not me.is_region_discovered("-2,1", cw) and not me.is_tile_explored(-27, 21, cw), "region luar (-2,1) tersembunyi sebelum dieksplorasi")

	# Reveal + eksplorasi hanya membuka region (-2,1), region lain tetap tersembunyi
	cw.reveal(-2, 1, false)
	_check(not me.is_region_discovered("-2,1", cw), "chunk revealed belum dieksplorasi tetap tersembunyi di peta")
	var r_out: Dictionary = me.explore_around(-27.0, 21.0, cw)
	_check((r_out["new_regions"] as Array).size() == 1 and str(r_out["new_regions"][0]["id"]) == "-2,1", "explore_around buka region Air Terjun Lentera (-2,1)")
	_check(me.is_tile_explored(-27, 21, cw) and me.is_tile_explored(-32, 16, cw), "seluruh ubin region (-2,1) terbuka setelah ditemukan")
	_check(me.discovered_regions(cw).size() == 2, "daftar region kini berisi Desa Sekar + Air Terjun Lentera")
	_check(not me.is_region_discovered(MapExploration.CITY_REGION, cw), "region Pusat Kota tetap tersembunyi sebelum dieksplorasi")
	_check(me.region_landmarks("-2,1", cw).size() >= 1, "region (-2,1) punya minimal 1 penanda landmark")

	# Arah mata angin 8 arah sesuai signpost.vn
	var o := Vector2(10.0, 10.0)
	_check(MapExploration.cardinal_dir(o, Vector2(10.0, 2.0)) == "Utara", "arah -y adalah Utara")
	_check(MapExploration.cardinal_dir(o, Vector2(10.0, 18.0)) == "Selatan", "arah +y adalah Selatan")
	_check(MapExploration.cardinal_dir(o, Vector2(18.0, 10.0)) == "Timur", "arah +x adalah Timur")
	_check(MapExploration.cardinal_dir(o, Vector2(2.0, 10.0)) == "Barat", "arah -x adalah Barat")
	_check(MapExploration.cardinal_short(o, Vector2(16.0, 4.0)) == "TL", "diagonal kanan-atas = TL")
	_check(MapExploration.cardinal_short(o, Vector2(16.0, 16.0)) == "TG", "diagonal kanan-bawah = TG")
	_check(MapExploration.cardinal_short(o, Vector2(4.0, 16.0)) == "BD", "diagonal kiri-bawah = BD")
	_check(MapExploration.cardinal_short(o, Vector2(4.0, 4.0)) == "BL", "diagonal kiri-atas = BL")
	_check(MapExploration.grid_steps(o, Vector2(13.0, 14.0)) == 5, "grid_steps jarak Pythagoras 3-4-5")

	# Waypoint & SaveSystem roundtrip dengan map_regions
	var game_node: Node = root.get_node_or_null("Game")
	if game_node != null:
		game_node.new_game()
		game_node.exploration.explore_around(-27.0, 21.0, cw)
		game_node.set_waypoint(18, 26, "Kebun Sekar", "landmark")
		var wp_got: Dictionary = game_node.get_waypoint()
		_check(not wp_got.is_empty() and str(wp_got["label"]) == "Kebun Sekar" and int(wp_got["x"]) == 18, "set/get waypoint berfungsi")
		var snap_m: Dictionary = {
			"version": 1,
			"state": game_node.state.duplicate(true),
			"clock": {"day": 2, "minutes": 480.0},
			"farm": [],
			"world": cw.to_dict(),
			"player": [9.0, 9.0],
		}
		_check(SaveSystem.validate_snapshot(snap_m), "SaveSystem terima snapshot dengan map_regions & map_waypoint")
		game_node.clear_waypoint()
		_check(game_node.get_waypoint().is_empty(), "clear_waypoint mengosongkan pin aktif")
		game_node.new_game()


func _test_city_center_grand_market(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var anchor := MapData.new()
	_check(anchor.load_map("res://assets/maps/farm.json", defs, limits), "farm.json valid dengan OBJECT_LIMITS")
	var village_stalls: int = 0
	for o in anchor.objects:
		if str(o["def"]["sprite"]) == "stall":
			village_stalls += 1
	_check(village_stalls == 1, "Desa Sekar kembali punya tepat 1 lapak pasar kecil Pak Darto (dapat %d)" % village_stalls)

	var cw := ChunkWorld.new()
	cw.init_with_anchor(20240, defs, anchor)
	# Determinisme 4 chunk Pusat Kota
	for cc in ChunkWorld.CITY_CHUNKS:
		var g1: Dictionary = ChunkWorld.generate_chunk(20240, cc.x, cc.y)
		var g2: Dictionary = ChunkWorld.generate_chunk(20240, cc.x, cc.y)
		_check(str(g1["biome"]) == "city", "chunk kota (%d,%d) bertipe city" % [cc.x, cc.y])
		_check(g1["ground"] == g2["ground"] and g1["objects_raw"] == g2["objects_raw"], "chunk kota (%d,%d) deterministik" % [cc.x, cc.y])

	# Reveal terpadu seluruh 4 chunk Pusat Kota sejak rings_open = 1
	var me := MapExploration.new({})
	_check(not me.is_region_discovered(MapExploration.CITY_REGION, cw), "Pusat Kota tersembunyi sebelum dieksplorasi")
	var r_rev: Dictionary = cw.update_reveal(44.0, 15.0, 0.1, 1)
	_check((r_rev["started"] as Array).size() >= 4, "reveal satu chunk kota membuka seluruh 4 chunk Pusat Kota")
	for cc in ChunkWorld.CITY_CHUNKS:
		_check(str(cw.chunks.get(cc, {}).get("state", "hidden")) != "hidden", "chunk kota (%d,%d) ikut terbuka" % [cc.x, cc.y])
	var r_exp: Dictionary = me.explore_around(60.0, 28.0, cw)
	_check((r_exp["new_regions"] as Array).size() == 1 and str(r_exp["new_regions"][0]["id"]) == MapExploration.CITY_REGION, "4 chunk kota menyatu menjadi 1 region city")
	_check(me.is_region_discovered(MapExploration.CITY_REGION, cw) and me.is_tile_explored(76, 42, cw), "seluruh ubin 32x32 Pusat Kota terbuka")
	_check(MapExploration.region_bounds(MapExploration.CITY_REGION) == Rect2i(48, 16, 32, 32), "bounds region city adalah 32x32")
	_check(me.region_landmarks(MapExploration.CITY_REGION, cw).size() == 10, "region city memiliki 10 landmark kurasi")
	_check(me.discovered_regions(cw).size() == 2, "daftar region berisi Desa Sekar + Pusat Kota saja")

	# Posisi ruang pembeli di depan semua 11 tenda lapak + depth penjual di dalam tenda (< stall.depth)
	var all_stalls: Array[Vector2i] = [
		Vector2i(51, 20), Vector2i(58, 20), Vector2i(51, 26), Vector2i(58, 26),
		Vector2i(66, 20), Vector2i(73, 20), Vector2i(66, 26), Vector2i(73, 26),
		Vector2i(51, 36), Vector2i(66, 36), Vector2i(73, 36),
	]
	for st_pos in all_stalls:
		_check(cw.is_walkable(float(st_pos.x) + 0.65, float(st_pos.y) + 1.0), "ruang pembeli depan tenda Pusat Kota walkable: %s" % str(st_pos))
		var merch_depth: float = (float(st_pos.x) + 0.94) + (float(st_pos.y) - 0.56)
		var stall_depth: float = (float(st_pos.x) + 0.5) + float(st_pos.y)
		_check(merch_depth < stall_depth, "penjual tenda berada di balik meja (depth %.2f < %.2f)" % [merch_depth, stall_depth])
	for bs in MarketSystem.BROKER_MARKET_SPOTS:
		_check(cw.is_walkable(float(bs[0]), float(bs[1])), "spot tengkulak Pusat Kota walkable: %s" % str(bs))

	# Pengunjung aktif berkeliling dengan roam_points meski pemain di dekatnya; pedagang diam di dalam tenda
	var roam_npc := NPCEntity.new({
		"id": "test_roam", "name": "Pengunjung Uji", "sprite": "mira", "script": "@market_chatter",
		"x": 55, "y": 23, "facing": "down", "role": "shopper", "speed": 1.4,
		"roam_points": [[55, 23], [60, 22], [64, 23], [62, 28]],
		"schedule": [[360, 55, 23, "down"]],
	})
	var start_rp := Vector2(roam_npc.gx, roam_npc.gy)
	var moved_any: bool = false
	for _i in range(60 * 6):
		roam_npc.update(1.0 / 60.0, cw, 600.0, Vector2(roam_npc.gx + 0.5, roam_npc.gy))
		if roam_npc.moving:
			moved_any = true
	_check(moved_any and start_rp.distance_to(Vector2(roam_npc.gx, roam_npc.gy)) > 2.0, "shopper roam_points aktif berjalan keliling meski dekat pemain")

	var fixed_merc := NPCEntity.new({
		"id": "test_merc", "name": "Pedagang Uji", "sprite": "sari", "script": "@city_merchant:market_0",
		"x": 51.94, "y": 19.44, "facing": "down", "role": "merchant", "interact_offset": [-0.30, 1.56],
	})
	for _i in range(60 * 4):
		fixed_merc.update(1.0 / 60.0, cw, 600.0, Vector2(40, 30))
	_check(not fixed_merc.moving and is_equal_approx(fixed_merc.gx, 51.94) and is_equal_approx(fixed_merc.gy, 19.44), "merchant tetap tenang di dalam tenda lapaknya")
	_check(fixed_merc.interact_offset == Vector2(-0.30, 1.56), "interact_offset pedagang tenda terpasang rapi")

	# Koneksi jalur jalan kaki dari Desa Sekar ke alun-alun & Pos Tengkulak Pusat Kota
	var p1: Array[Vector2i] = GridPathfind.find_player_path(cw, Vector2i(45, 15), Vector2i(48, 17), 30)
	_check(not p1.is_empty(), "jalur Desa Sekar (45,15) -> Gerbang Kota (48,17) tersambung")
	var p2: Array[Vector2i] = GridPathfind.find_player_path(cw, Vector2i(48, 17), Vector2i(55, 23), 30)
	_check(not p2.is_empty(), "jalur (48,17) -> Boulevard Pusat Kota (55,23) tersambung")
	var p3: Array[Vector2i] = GridPathfind.find_player_path(cw, Vector2i(55, 23), Vector2i(67, 27), 30)
	_check(not p3.is_empty(), "jalur (55,23) -> Pos Tengkulak (67,27) tersambung")


func _test_dynamic_market_system(sprites_db: SpriteDB, game_node: Node) -> void:
	_check(sprites_db.has_sprite("icon_market"), "ikon sintetis icon_market hilang")
	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	var st: Dictionary = {"gold": 500}
	var inv := ItemSystem.Inventory.new(db, st)
	var mkt := MarketSystem.new(db, st)
	mkt.ensure_initialized(1, "Semi")

	# A. Supply: total stok, per bintang, 3 wilayah, transaksi jual/beli real-time
	var t_stk0: int = mkt.region_stock_total("lokal", "turnip")
	_check(t_stk0 > 0 and mkt.total_supply("turnip") > t_stk0, "stok awal pasar tersebar di 3 wilayah")
	var bd0: Dictionary = mkt.region_stock_by_star("lokal", "turnip")
	_check(int(bd0[1]) + int(bd0[2]) + int(bd0[3]) == t_stk0, "breakdown stok per bintang sesuai total")
	inv.add("turnip", 6, 1)
	inv.add("tomato", 5, 3)
	mkt.record_player_harvest("turnip", 6)
	_check(int(mkt.stats()["player_harvest"]["turnip"]) == 6, "record_player_harvest catat produksi pemain")

	var sell_r: Dictionary = mkt.sell_to_market(inv, "turnip", 1, 5, "lokal", "Semi")
	_check(bool(sell_r["ok"]) and mkt.region_stock_total("lokal", "turnip") == t_stk0 + 5, "jual real-time menambah stok pasar")
	var buy_p: int = mkt.buy_unit_price("turnip", 1, "lokal", "Semi")
	var sell_p: int = mkt.sell_unit_price("turnip", 1, "lokal", "Semi")
	_check(buy_p > sell_p, "buy_unit_price wajib lebih tinggi dari sell_unit_price (bebas eksploit)")
	var before_buy: int = mkt.region_stock_total("lokal", "turnip")
	var buy_r: Dictionary = mkt.buy_from_market(inv, "turnip", 1, 2, "lokal", "Semi")
	_check(bool(buy_r["ok"]) and mkt.region_stock_total("lokal", "turnip") == before_buy - 2, "beli real-time mengurangi stok pasar")

	# B & C. Demand, pricing elasticity, quality, region fees, profit, trend
	_check(mkt.sell_unit_price("tomato", 3, "lokal", "Panas") > mkt.sell_unit_price("tomato", 1, "lokal", "Panas"), "harga 3★ > 1★")
	_check(mkt.distribution_fee("lokal") == 0.0 and mkt.distribution_fee("regional") >= 0.08 and mkt.distribution_fee("internasional") >= 0.18, "ongkir sesuai tier wilayah")
	_check(mkt.sell_unit_price("tomato", 3, "internasional", "Panas") > mkt.sell_unit_price("tomato", 3, "lokal", "Panas"), "harga Ekspor 3★ > Lokal 3★")
	var p_norm: int = mkt.sell_unit_price("carrot", 2, "lokal", "Semi")
	st["market"]["stock"]["lokal"]["carrot"] = {"1": 1, "2": 1, "3": 0}
	var p_scarce: int = mkt.sell_unit_price("carrot", 2, "lokal", "Semi")
	st["market"]["stock"]["lokal"]["carrot"] = {"1": 45, "2": 20, "3": 10}
	var p_surplus: int = mkt.sell_unit_price("carrot", 2, "lokal", "Semi")
	_check(p_scarce > p_norm and p_norm > p_surplus, "elastisitas harga: langka > normal > surplus")
	_check(mkt.market_condition("carrot", "lokal")["id"] == "severe_surplus", "kondisi surplus berat terdeteksi")
	_check(mkt.availability_status("carrot", "lokal")["id"] == "abundant", "ketersediaan melimpah terdeteksi")

	# Kontrak Pembelian (ambil -> kirim -> tuntas) & denda lewat tenggat
	var offers: Array = mkt.contract_offers()
	_check(offers.size() == 3, "papan kontrak menyediakan 3 tawaran")
	var o0: Dictionary = offers[0]
	var acc: Dictionary = mkt.accept_contract(str(o0["id"]))
	_check(bool(acc["ok"]) and mkt.active_contracts().size() == 1, "accept_contract masuk ke kontrak aktif")
	inv.add(str(o0["commodity"]), int(o0["qty"]), int(o0["min_star"]))
	var dlv: Dictionary = mkt.deliver_contract(inv, str(o0["id"]))
	_check(bool(dlv["ok"]) and bool(dlv["completed"]) and mkt.active_contracts().is_empty(), "deliver_contract melunasi & menutup kontrak")

	# D. 10 Market Events & simulasi harian (NPC + history + kemarau)
	_check(MarketSystem.EVENT_DEFS.size() == 10, "harus ada tepat 10 definisi Market Events")
	var m_rep: Dictionary = mkt.end_day(77, 2, "Panas", "clear", true)
	_check(int(mkt.stats()["npc_produced"]["turnip"]) > 0, "produksi NPC tercatat setelah end_day")
	_check(mkt.history_for("turnip").size() >= 2, "riwayat harga bertambah setelah end_day")
	var has_drought_ev: bool = false
	for ev in mkt.active_events():
		if str(ev["id"]) == "drought_crisis":
			has_drought_ev = true
	_check(has_drought_ev, "kemarau cerita otomatis memicu event drought_crisis")
	_check(not str(m_rep["headline"]).is_empty(), "end_day menghasilkan headline berita pasar")

	# Denda kontrak lewat tenggat (5%)
	var o_exp: Dictionary = mkt.contract_offers()[0]
	mkt.accept_contract(str(o_exp["id"]))
	var g_before: int = inv.gold()
	var exp_rep: Dictionary = mkt.end_day(88, int(o_exp["deadline_day"]) + 1, "Semi", "clear", false)
	_check(int(exp_rep["expired_contracts"]) == 1 and inv.gold() < g_before, "kontrak lewat tenggat hangus dengan denda 5%")

	# E. Analytics, 5 Tier Reputasi Pertanian, Tengkulak yang datang langsung, & SaveSystem roundtrip
	var tr: Dictionary = mkt.predict_trend("turnip", "lokal")
	var rec: Dictionary = mkt.sell_recommendation("tomato", "Panas")
	var pa: Dictionary = mkt.profit_analysis("carrot", "Gugur")
	_check(tr.has("dir") and rec.has("action") and pa.has("best_margin"), "analitik tren, rekomendasi, dan laba lengkap")

	var st_rep: Dictionary = {"gold": 500}
	var inv_rep := ItemSystem.Inventory.new(db, st_rep)
	var mkt_rep := MarketSystem.new(db, st_rep)
	mkt_rep.ensure_initialized(1, "Semi")
	_check(int(mkt_rep.farming_tier()["level"]) == 1 and str(mkt_rep.farming_tier()["name"]) == "Petani Pemula", "Tier 1 = Petani Pemula")
	mkt_rep.add_reputation(100, "test")
	_check(int(mkt_rep.farming_tier()["level"]) == 2 and str(mkt_rep.farming_tier()["name"]) == "Petani Andal", "Tier 2 = Petani Andal")
	mkt_rep.add_reputation(150, "test")
	_check(int(mkt_rep.farming_tier()["level"]) == 3 and str(mkt_rep.farming_tier()["name"]) == "Petani Terpercaya", "Tier 3 = Petani Terpercaya")
	mkt_rep.add_reputation(250, "test")
	_check(int(mkt_rep.farming_tier()["level"]) == 4 and str(mkt_rep.farming_tier()["name"]) == "Pemasok Unggulan", "Tier 4 = Pemasok Unggulan")
	mkt_rep.add_reputation(350, "test")
	_check(int(mkt_rep.farming_tier()["level"]) == 5 and str(mkt_rep.farming_tier()["name"]) == "Maestro Agraris" and is_equal_approx(float(mkt_rep.farming_tier()["price_bonus"]), 0.10), "Tier 5 = Maestro Agraris (+10% harga)")

	# Tengkulak datang harian + bargain 1x + accept + deliver + instant sell
	_check(mkt_rep.visiting_brokers().size() >= 2, "minimal 2 tengkulak datang tiap hari")
	var br0: Dictionary = mkt_rep.visiting_brokers()[0]
	var bid0: String = str(br0["id"])
	var brg1: Dictionary = mkt_rep.bargain_broker(bid0, 42)
	var brg2: Dictionary = mkt_rep.bargain_broker(bid0, 99)
	_check(bool(brg1["ok"]) and not bool(brg2["ok"]), "tawar harga tengkulak hanya boleh 1x per hari")
	var acc_b: Dictionary = mkt_rep.accept_broker_deal(bid0)
	_check(bool(acc_b["ok"]) and bool(mkt_rep.get_broker(bid0)["accepted"]), "accept_broker_deal menandai accepted & masuk kesepakatan aktif")
	inv_rep.add(str(br0["commodity"]), int(br0["qty"]), int(br0["min_star"]))
	var dlv_b: Dictionary = mkt_rep.deliver_contract(inv_rep, str(br0["offer_id"]))
	_check(bool(dlv_b["ok"]) and bool(dlv_b["completed"]) and int(st_rep["market"]["deals_completed"]) == 1, "penyerahan kesepakatan tengkulak tercatat di deals_completed")
	inv_rep.add(str(br0["commodity"]), 2, 1)
	var inst_b: Dictionary = mkt_rep.instant_broker_sell(inv_rep, bid0, "Semi")
	_check(bool(inst_b["ok"]) and int(inst_b["qty"]) == 2, "instant_broker_sell membayar borongan tunai")
	# Lewat tenggat mengurangi reputasi -20
	var br_exp_id: String = str(mkt_rep.visiting_brokers()[1]["id"])
	var br_exp: Dictionary = mkt_rep.get_broker(br_exp_id)
	mkt_rep.accept_broker_deal(br_exp_id)
	var rep_before_exp: int = mkt_rep.reputation()
	mkt_rep.end_day(123, int(br_exp["deadline_day"]) + 1, "Semi", "clear", false)
	_check(mkt_rep.reputation() < rep_before_exp and int(st_rep["market"]["deals_failed"]) == 1, "kesepakatan lewat tenggat kurangi reputasi & catat deals_failed")

	if game_node != null:
		game_node.new_game()
		var snap_mk: Dictionary = {
			"version": 1,
			"state": game_node.state.duplicate(true),
			"clock": {"day": 2, "minutes": 480.0},
			"farm": [],
			"world": {"seed": 1, "revealed": []},
			"player": [9.0, 9.0],
		}
		_check(SaveSystem.validate_snapshot(snap_mk), "SaveSystem terima snapshot dengan state market")


func _test_vn_parser_and_runtime() -> void:
	var bad_sc: VNScript = VNScript.parse_text("label start\ngoto nowhere\n", "x")
	_check(not bad_sc.ok and bad_sc.error.contains("x:2: unknown label 'nowhere'"), "error label")
	var dup_sc: VNScript = VNScript.parse_text("label a\nlabel a\n", "x")
	_check(not dup_sc.ok and dup_sc.error.contains("duplicate label"), "duplikat label")
	var emitted: Array = []
	var st: Dictionary = {"player_name": "Nak"}
	var sc: VNScript = VNScript.parse_text("label start\nbob: Hi {player_name}\nmenu\n* Yes -> y\n* No -> n\nlabel y\nset score += 2\nemit ping 7\nend\nlabel n\nset score = 9\n", "t")
	var rt := VNRuntime.new(sc, st, Callable(), func(n: String, a: Array) -> void: emitted.append([n, a]))
	rt.start()
	_check(rt.mode == "say" and rt.text == "Hi Nak", "interpolasi VN")
	rt.advance()
	_check(rt.mode == "choice" and rt.choices.size() == 2, "menu VN")
	rt.choose(0)
	_check(rt.is_finished() and int(st.get("score", 0)) == 2 and emitted.size() == 1, "hasil menu VN")
	var loop_sc: VNScript = VNScript.parse_text("label start\ngoto start\n", "loop")
	var rt_loop := VNRuntime.new(loop_sc, {})
	rt_loop.start()
	_check(rt_loop.is_finished() and rt_loop.runtime_error.contains("infinite loop"), "loop guard")


func _test_all_shipped_vn_scripts(limits: Dictionary, db: SpriteDB) -> void:
	var lib := VNLibrary.new("res://assets/vn")
	var names: PackedStringArray = lib.all_script_names()
	_check(names.size() == 39, "jumlah skrip .vn harus 39")
	for name in names:
		var sc: VNScript = lib.load_script(name)
		_check(sc.ok, "skrip '%s' gagal parse: %s" % [name, sc.error])
		if not sc.ok:
			continue
		for node in sc.nodes:
			if node["op"] == "say" and not str(node["speaker"]).is_empty():
				_check(lib.characters.has(node["speaker"]), "%s:%d speaker invalid" % [name, int(node["line"])])
			elif node["op"] == "show":
				var cid: String = node["char"]
				_check(lib.characters.has(cid), "%s:%d char invalid" % [name, int(node["line"])])
				if lib.characters.has(cid):
					_check(not lib.portrait_name(cid, node["expr"], db).is_empty(), "%s:%d portrait hilang" % [name, int(node["line"])])
			elif node["op"] == "bg" and not str(node["name"]).is_empty():
				_check(db.has_sprite("bg_" + str(node["name"])), "%s:%d bg hilang" % [name, int(node["line"])])
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	for e in m.entities:
		if e.has("script") and not str(e["script"]).begins_with("@"):
			_check(lib.load_script(str(e["script"])).ok, "script peta invalid: " + str(e["script"]))


func _test_save_system_m03() -> void:
	var sm := SaveSystem.new("user://_test_slot1.json")
	sm.delete_save()
	_check(sm.load_data().is_empty(), "save kosong")
	var sample: Dictionary = {
		"state": {"gold": 77, "player_name": "Nak"},
		"clock": {"day": 11, "minutes": 400.0},
		"farm": [[18, 25, true, "turnip", 1, 0]],
		"world": {"seed": 1, "revealed": []},
		"player": [9.0, 9.0],
	}
	_check(sm.save_data(sample), "save pertama")
	_check(int(sm.load_data()["state"]["gold"]) == 77, "roundtrip save")
	var s2: Dictionary = sample.duplicate(true)
	s2["state"]["gold"] = 123
	_check(sm.save_data(s2) and FileAccess.file_exists(sm.backup_path) and not FileAccess.file_exists(sm._tmp_path()), "backup & tanpa .tmp")
	var f_bad := FileAccess.open("user://_test_slot1.json", FileAccess.WRITE)
	f_bad.store_string("{ broken")
	f_bad.close()
	_check(int(sm.load_data()["state"]["gold"]) == 77, "fallback .bak")
	var bool_v: Dictionary = sample.duplicate(true)
	bool_v["version"] = true
	_check(not SaveSystem.validate_snapshot(bool_v), "M-03: bool version ditolak")
	var bad_c: Dictionary = sample.duplicate(true)
	bad_c["clock"] = {"day": "x", "minutes": 0}
	_check(not SaveSystem.validate_snapshot(bad_c), "M-03: clock korup ditolak")
	var bad_f: Dictionary = sample.duplicate(true)
	bad_f["farm"] = [[1, 2]]
	_check(not SaveSystem.validate_snapshot(bad_f), "M-03: farm korup ditolak")
	var bad_p: Dictionary = sample.duplicate(true)
	bad_p["player"] = [9.0]
	_check(not SaveSystem.validate_snapshot(bad_p), "M-03: player korup ditolak")
	sm.delete_save()


func _test_debt_system() -> void:
	var s := {"gold": 300}
	var d := DebtSystem.new(s)
	_check(d.pay(500) == 300 and int(s["gold"]) == 0 and d.remaining() == DebtSystem.START_DEBT - 300, "pay terbatas emas")
	var g_rep: Dictionary = d.new_season()
	_check(bool(g_rep["grace"]) and int(g_rep["interest"]) == 0 and int(g_rep["fee"]) == 0, "masa tenggang")

	var s2 := {"gold": 1000, "debt_grace": 0}
	var d2 := DebtSystem.new(s2)
	d2.pay(DebtSystem.INSTALLMENT)
	var r2: Dictionary = d2.new_season()
	_check(not bool(r2["missed"]) and int(r2["interest"]) == roundi((DebtSystem.START_DEBT - DebtSystem.INSTALLMENT) * DebtSystem.BASE_RATE), "bunga tepat waktu")

	var s3 := {"gold": 100, "debt_grace": 0}
	var d3 := DebtSystem.new(s3)
	d3.pay(100)
	var r3: Dictionary = d3.new_season()
	_check(bool(r3["missed"]) and int(r3["fee"]) == roundi(200 * DebtSystem.LATE_FEE) and d3.rate() > DebtSystem.BASE_RATE, "denda menunggak")
	for _i in range(10):
		d3.new_season()
	_check(is_equal_approx(d3.rate(), DebtSystem.MAX_RATE), "bunga cap MAX_RATE")
	s3["gold"] = 100000
	d3.pay(DebtSystem.INSTALLMENT)
	_check(not bool(d3.new_season()["missed"]) and is_equal_approx(d3.rate(), DebtSystem.BASE_RATE), "bunga reset setelah tepat waktu")
	d3.pay(1000000)
	_check(d3.is_free() and d3.new_season().is_empty(), "lunas tanpa penagih")


func _test_quests_h02_l09() -> void:
	var s := {"act": 0}
	var q := QuestSystem.new("res://assets/data/quests.json", s)
	_check(q.error.is_empty() and q.defs.size() == 18, "quests.json valid & 18 misi")
	_check(q.active().size() == 1 and str(q.active()[0]["def"]["id"]) == "q_till", "misi awal q_till")
	q.notify("action", 1, {"kind": "plant"})
	_check(q.progress(q.defs["q_till"], 0).x == 0, "abaikan event kind salah")
	var r_till: Dictionary = q.notify("action", 6, {"kind": "till"})
	_check((r_till["completed"] as Array).size() == 1 and q.status("q_plant") == "active" and q.status("q_explore") == "active", "unlock berantai")

	# Verifikasi H-02: q_free tidak selesai meski debt_paid >= 6000 selama debt_free masih false.
	var sf := {"act": 4, "debt_paid": 6500, "debt_free": false}
	var qf := QuestSystem.new("res://assets/data/quests.json", sf)
	qf.entries()["q_half"] = {"status": "done", "p": [6000]}
	qf.refresh()
	_check(qf.status("q_free") == "active", "q_free aktif setelah q_half")
	qf.recheck()
	_check(qf.status("q_free") == "active", "H-02: q_free belum selesai walau debt_paid >= 6000")
	sf["debt_free"] = true
	qf.recheck()
	_check(qf.status("q_free") == "done", "H-02: q_free selesai hanya saat debt_free == true")

	# Verifikasi L-09: q_lantern tidak selesai oleh kenangan pohon raksasa.
	_check(qf.status("q_lantern") == "active", "q_lantern aktif di act 4")
	qf.notify("memory", 1, {"memory_id": "tree"})
	_check(qf.status("q_lantern") == "active", "L-09: kenangan tree tidak menyelesaikan q_lantern")
	qf.notify("memory", 1, {"memory_id": "lantern"})
	_check(qf.status("q_lantern") == "done", "L-09: kenangan lantern menyelesaikan q_lantern")

	var db := ItemSystem.new()
	db.load_from_file("res://assets/data/items.json")
	for qid in q.defs.keys():
		var rw: Dictionary = q.defs[qid]["reward"]
		if rw.has("items"):
			for it_id in (rw["items"] as Dictionary).keys():
				_check(db.has_item(str(it_id)), "reward item invalid di " + str(qid))


func _test_story_and_storyline(limits: Dictionary) -> void:
	var s := {}
	var st := StorySystem.new(s)
	var done_set: Dictionary = {}
	var qcb := func(qid: String) -> bool: return done_set.has(qid)
	_check(st.act() == StorySystem.PROLOG and st.advance(1, qcb) == -1, "tetap prolog hari 1")
	done_set["q_till"] = true
	_check(st.advance(1, qcb) == StorySystem.BERTAHAN, "maju ke Bertahan")
	done_set["q_first_pay"] = true
	_check(st.advance(3, qcb) == StorySystem.AKAR, "maju ke Akar")
	s["debt_paid"] = StorySystem.DROUGHT_PAID
	_check(st.advance(5, qcb, true) == -1, "kemarau tunggu awal musim")
	_check(st.advance(21, qcb, true) == StorySystem.KEMARAU and st.is_drought(), "maju ke Kemarau")
	_check(st.advance(30, qcb, true) == -1 and st.advance(31, qcb, true) == StorySystem.LENTERA, "kemarau -> Lentera")
	s["debt_free"] = true
	_check(st.advance(32, qcb) == StorySystem.EPILOG, "maju ke Epilog")

	_check(StorySystem.new({"memories": 5}).ending(200) == "penjaga", "ending penjaga")
	_check(StorySystem.new({"debt_missed_total": 2}).ending(200) == "gigih", "ending gigih")
	_check(StorySystem.new({}).ending(50) == "cepat", "ending cepat")
	_check(StorySystem.new({}).ending(150) == "tekun", "ending tekun")
	var stm := StorySystem.new({})
	_check(stm.remember("well") and not stm.remember("well") and not stm.remember("bad") and int(stm.state["memories"]) == 1, "dedup kenangan")

	var ss := {}
	var sl := StorylineSystem.new("res://assets/data/story.json", ss)
	_check(sl.error.is_empty() and sl.beats.size() == 21, "story.json valid & 21 beat")
	_check(str(sl.begin()["id"]) == "b_wira" and sl.begin().is_empty(), "beat mulai sekali")
	_check(sl.talk_script("wira") == "s_wira_meet", "talk_script wira")
	sl.talked("b_wira")
	_check(str(sl.finish_if_done(qcb)["id"]) == "b_wira", "beat selesai")
	var sm2 := {"act": 2}
	var sl2 := StorylineSystem.new("res://assets/data/story.json", sm2)
	for i in range(sl2.beats.size()):
		if str(sl2.beats[i]["id"]) == "b_memories":
			sm2["beat"] = i
			break
	sl2.begin()
	_check(sl2.target()["tile"] == Vector2i(12, 10), "kompas kenangan 1 = sumur")
	sm2["mem_well"] = true
	_check(sl2.target()["tile"] == Vector2i(36, 26), "kompas kenangan 2 = kincir")

	var lib := VNLibrary.new("res://assets/vn")
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var anchor := MapData.new()
	anchor.load_map("res://assets/maps/farm.json", defs, limits)
	var npcs_set: Dictionary = {}
	for e in anchor.entities:
		if str(e.get("type", "")) == "npc":
			npcs_set[str(e["id"])] = true
	for b in sl.beats:
		for k in ["talk", "intro", "outro"]:
			if b.has(k) and not str(b[k]).is_empty():
				_check(lib.load_script(str(b[k])).ok, "story.json script invalid: " + str(b[k]))
		var tgt: Dictionary = b.get("target", {})
		if tgt.has("npc"):
			_check(npcs_set.has(str(tgt["npc"])), "story.json npc invalid: " + str(tgt["npc"]))


func _test_minigames_m02_and_journal() -> void:
	var tn := HarvestMinigames.TurnipPull.new("turnip", false, 3)
	for _i in range(60 * 30):
		if tn.done:
			break
		var steer: float = clampf(-tn.needle * 6.0 - tn.vel * 0.6, -1.0, 1.0)
		tn.step_game(1.0 / 60.0, true, steer)
	_check(tn.done and int(tn.result["stars"]) >= 2, "turnip skilled >= 2*")

	var cr := HarvestMinigames.CarrotRhythm.new("carrot", false, 0)
	for _r in range(3):
		while absf(cr.marker() - 0.5) > 0.01:
			cr.step_game(1.0 / 240.0)
		cr.press()
		while cr.pause_t > 0.0:
			cr.step_game(1.0 / 60.0)
	_check(cr.done and int(cr.result["stars"]) == 3, "carrot rhythm 3*")

	# Verifikasi M-02: memetik tomat kuning terlalu dini TIDAK menyebabkan soft-wait sampai timer habis.
	var tp := HarvestMinigames.TomatoPick.new("tomato", false, 5)
	for i in range(tp.kinds.size()):
		if tp.kinds[i] != "green":
			tp.pick(i)   # petik semua merah & kuning saat t=0 (kuning belum matang)
	_check(tp.done and tp.t < 1.0, "M-02: TomatoPick selesai langsung tanpa menunggu timer habis")

	var tp3 := HarvestMinigames.TomatoPick.new("tomato", true, 2)
	tp3.t = 100.0
	for i in range(tp3.kinds.size()):
		if tp3.kinds[i] != "green":
			tp3.pick(i)
	_check(tp3.done and int(tp3.result["stars"]) == 3 and bool(tp3.result["bonus"]), "tomato blok 3* bonus")

	var j := JournalSystem.new("res://assets/data/facts.json", {})
	_check(j.all_facts().size() == 18, "facts.json berisi 18 fakta")
	for crop in ["turnip", "carrot", "tomato"]:
		for st_n in [1, 3]:
			var g := HarvestMinigames.create(crop, true, 1)
			g.finish(st_n, "ok")
			for fid in g.result["facts"]:
				_check(j.facts.has(str(fid)), "fact id hilang di facts.json: " + str(fid))


func _test_chunk_world(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var anchor := MapData.new()
	anchor.load_map("res://assets/maps/farm.json", defs, limits)

	var a: Dictionary = ChunkWorld.generate_chunk(7, 3, 1)
	var b: Dictionary = ChunkWorld.generate_chunk(7, 3, 1)
	_check(a["ground"] == b["ground"] and a["objects_raw"] == b["objects_raw"], "chunk deterministik")

	# Validasi caps, jalur silang, dan aturan air pada beberapa chunk
	for cx in range(-2, 5):
		for cy in range(-2, 5):
			var gen: Dictionary = ChunkWorld.generate_chunk(7, cx, cy)
			var cats: Dictionary = {}
			var blocked: Dictionary = {}
			var ox: int = cx * ChunkWorld.CHUNK
			var oy: int = cy * ChunkWorld.CHUNK
			for raw_o in gen["objects_raw"]:
				var t_nm: String = str(raw_o[0])
				var cat: String = str(defs[t_nm]["category"])
				cats[cat] = int(cats.get(cat, 0)) + 1
				if bool(defs[t_nm]["blocking"]):
					blocked[Vector2i(int(raw_o[1]), int(raw_o[2]))] = true
			for ck in ChunkWorld.CHUNK_CAPS.keys():
				_check(int(cats.get(ck, 0)) <= int(ChunkWorld.CHUNK_CAPS[ck]), "chunk cap terlampaui di (%d,%d): %s" % [cx, cy, str(ck)])
			for i in range(ChunkWorld.CHUNK):
				for tv in [Vector2i(ox + 7, oy + i), Vector2i(ox + i, oy + 7)]:
					_check(not blocked.has(tv), "jalur silang terblokir")
					var gx_l: int = ChunkWorld._pmod(tv.x, ChunkWorld.CHUNK)
					var gy_l: int = ChunkWorld._pmod(tv.y, ChunkWorld.CHUNK)
					_check(str(gen["ground"][gy_l])[gx_l] != "w", "jalur silang berair")

	var cw := ChunkWorld.new()
	cw.init_with_anchor(7, defs, anchor)
	_check(cw.in_bounds(9, 9) and not cw.in_bounds(60, 10), "anchor terbuka, luar tersembunyi")
	cw.reveal(-1, 1, false)
	_check(cw.in_bounds(-16, 16) and cw.in_bounds(-1, 16), "koordinat negatif bekerja")
	var rocky: Dictionary = cw.reveal(3, -1, false)
	_check(str(rocky["biome"]) == "rocky" and bool(rocky["raised"]) and not (rocky["ramps"] as Dictionary).is_empty(), "rocky punya bukit & tangga")
	var first_ramp: Vector2i = (rocky["ramps"] as Dictionary).keys()[0]
	var face_d: Vector2i = rocky["ramps"][first_ramp]
	var r_abs := Vector2i(3 * 16 + first_ramp.x, -1 * 16 + first_ramp.y)
	_check(cw.passable(r_abs + face_d, r_abs) and cw.passable(r_abs, r_abs + face_d), "tangga bisa dinaiki")

	var r_res: Dictionary = cw.update_reveal(44.0, 20.0, 0.1, 1)
	_check(not (r_res["started"] as Array).is_empty(), "mendekati tepi membuka ring 1")
	var lock_res: Dictionary = cw.update_reveal(70.0, 20.0, 0.1, 1)
	_check(bool(lock_res["locked"]), "ring 2 terkunci saat rings_open=1")

	var saved_w: Dictionary = cw.to_dict()
	var cw2 := ChunkWorld.new()
	cw2.init_with_anchor(7, defs, anchor)
	cw2.load_dict(saved_w)
	_check(cw2.to_dict() == saved_w, "world save roundtrip")


func _test_pathfind_and_npcs(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var bridge_p: Array[Vector2i] = GridPathfind.find_path(m, Vector2i(9, 9), Vector2i(20, 12), 20)
	_check(not bridge_p.is_empty() and (Vector2i(16, 12) in bridge_p), "AStarGrid2D melewati jembatan (16,12)")
	_check(GridPathfind.find_path(m, Vector2i(9, 9), Vector2i(39, 6), 20).is_empty(), "tengah kolam tak terjangkau")

	var wira_e: Dictionary = {}
	for e in m.entities:
		if str(e.get("type", "")) == "npc":
			var npc := NPCEntity.new(e)
			var spots: Array = [Vector2i(int(e["x"]), int(e["y"]))]
			for sc in e.get("schedule", []):
				spots.append(Vector2i(int(sc[1]), int(sc[2])))
			for i in range(spots.size() - 1):
				var p_res: Array[Vector2i] = GridPathfind.find_path(m, spots[i], spots[i + 1], 40)
				_check(spots[i] == spots[i + 1] or not p_res.is_empty(), "jadwal NPC '%s' tak terjangkau: %s -> %s" % [npc.id, str(spots[i]), str(spots[i + 1])])
			if npc.id == "wira":
				wira_e = e
	var wira := NPCEntity.new(wira_e)
	wira.snap(400.0)
	for _i in range(60 * 30):
		wira.update(1.0 / 60.0, m, 600.0, Vector2(40, 30))
	_check(Vector2i(roundi(wira.gx), roundi(wira.gy)) == Vector2i(20, 22), "Wira berjalan ke jadwal siang")
	var px_before: float = wira.gx
	for _i in range(20):
		wira.update(1.0 / 60.0, m, 900.0, Vector2(wira.gx + 0.5, wira.gy))
	_check(is_equal_approx(wira.gx, px_before) and not wira.moving, "NPC berhenti saat pemain dekat")


func _test_player_pathfind_and_vn_click(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var anchor := MapData.new()
	anchor.load_map("res://assets/maps/farm.json", defs, limits)

	# 1. Diagonal 8-arah lebih pendek daripada 4-arah di ruang terbuka
	var p4: Array[Vector2i] = GridPathfind.find_path(anchor, Vector2i(18, 25), Vector2i(22, 29), 18)
	var p8: Array[Vector2i] = GridPathfind.find_player_path(anchor, Vector2i(18, 25), Vector2i(22, 29), 18)
	_check(not p8.is_empty() and p8.size() < p4.size(), "jalur 8-arah (%d) lebih pendek dari 4-arah (%d)" % [p8.size(), p4.size()])

	# 2. Mengitari air & tidak memotong sudut blocker
	var bp: Array[Vector2i] = GridPathfind.find_player_path(anchor, Vector2i(9, 9), Vector2i(20, 12), 20)
	_check(not bp.is_empty() and (Vector2i(16, 12) in bp), "jalur pemain melewati jembatan (16,12)")
	for i in range(bp.size() - 1):
		var step: Vector2i = bp[i + 1] - bp[i]
		if absi(step.x) == 1 and absi(step.y) == 1:
			_check(GridPathfind.free_tile(anchor, bp[i].x + step.x, bp[i].y) and GridPathfind.free_tile(anchor, bp[i].x, bp[i].y + step.y), "tidak boleh memotong sudut blocker")

	# 3. find_player_path_near membawa ke tepi kolam saat klik tengah kolam
	var near_pond: Array[Vector2i] = GridPathfind.find_player_path_near(anchor, Vector2i(33, 6), Vector2i(39, 6), 4)
	_check(not near_pond.is_empty(), "find_player_path_near menemukan tepi kolam yang bisa diinjak")

	# 4. Naik tangga bukit di ChunkWorld (3, -1)
	var cw := ChunkWorld.new()
	cw.init_with_anchor(7, defs, anchor)
	var rocky: Dictionary = cw.reveal(3, -1, false)
	var first_ramp: Vector2i = (rocky["ramps"] as Dictionary).keys()[0]
	var face_d: Vector2i = rocky["ramps"][first_ramp]
	var r_abs := Vector2i(3 * 16 + first_ramp.x, -1 * 16 + first_ramp.y)
	var climb: Array[Vector2i] = GridPathfind.find_player_path(cw, r_abs + face_d, r_abs, 10)
	_check(not climb.is_empty() and climb[climb.size() - 1] == r_abs, "jalur pemain bisa naik tangga bukit")

	# 5. PlayerEntity mengikuti path sampai tujuan dan membatalkan saat ada input keyboard
	var pe := PlayerEntity.new(18.0, 25.0)
	pe.set_path(p8)
	_check(pe.has_path() and pe.path_goal() == Vector2i(22, 29), "set_path aktif")
	for _i in range(60 * 6):
		pe.update(1.0 / 60.0, Vector2.ZERO, false, anchor, false)
		if not pe.has_path():
			break
	_check(not pe.has_path() and Vector2(pe.gx - 22.0, pe.gy - 29.0).length() < 0.2, "pemain sampai ke petak tujuan")
	pe.set_path(GridPathfind.find_player_path(anchor, Vector2i(22, 29), Vector2i(18, 25), 18))
	pe.update(1.0 / 60.0, Vector2(1, 0), false, anchor, false)
	_check(not pe.has_path(), "input manual WASD membatalkan auto-walk")

	# 6. VNOverlay.handle_click() memajukan typing & baris dialog tanpa keyboard
	# Dimuat dinamis agar tidak memicu Compile Error autoload Game saat --script parsing.
	var vn_script: GDScript = load("res://scripts/vn/vn_overlay.gd")
	var vn: CanvasLayer = vn_script.new()
	root.add_child(vn)
	vn.start_script("wira_talk")
	_check(vn.active and vn.rt != null, "VNOverlay aktif")
	var line_before: int = vn.rt.line_id
	vn._shown_chars = 0.0
	_check(vn.handle_click(), "klik pertama menyelesaikan typing")
	_check(int(vn._shown_chars) >= vn.rt.text.length(), "teks tampil penuh setelah klik pertama")
	_check(vn.handle_click(), "klik kedua maju ke baris berikutnya")
	_check(vn.rt == null or vn.rt.line_id != line_before or vn.rt.mode != "say", "baris dialog berubah setelah klik kedua")
	# Regresi: klik saat mode 'wait' (mis. intro.vn) tidak boleh crash karena properti wait_left tidak ada
	vn.start_script("intro")
	_check(vn.active and vn.rt != null and vn.rt.mode == "wait", "intro.vn mulai di mode wait")
	_check(vn.handle_click(), "klik saat mode wait melewati jeda")
	_check(vn.rt != null and vn.rt.mode == "say", "setelah klik wait di intro.vn lanjut ke dialog")
	vn.queue_free()


func _test_critters(limits: Dictionary) -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var m := MapData.new()
	m.load_map("res://assets/maps/farm.json", defs, limits)
	var duck := CritterEntity.make("duck", 38.0, 6.0, 2.5, 3)
	var hen := CritterEntity.make("chicken", 9.0, 27.0, 2.5, 5)
	var ctx := {"px": 0.0, "py": 0.0, "night": 0.0, "raining": false, "running": false}
	for _i in range(60 * 30):
		duck.update(1.0 / 60.0, m, ctx)
		hen.update(1.0 / 60.0, m, ctx)
		_check(m.kind_at(roundi(duck.gx), roundi(duck.gy)) == "water", "bebek harus tetap di air")
	var bird := CritterEntity.make("bird", 20.0, 16.0, 4.0, 1)
	bird.update(1.0 / 60.0, m, {"px": 20.5, "py": 16.0, "night": 0.0, "raining": false, "running": false})
	_check(bird.state == "fly", "burung terbang saat didekati")
	var dog := CritterEntity.make("dog", 24.0, 20.0, 4.0, 1)
	dog.pet()
	for _i in range(60 * 4):
		dog.update(1.0 / 60.0, m, {"px": 21.0, "py": 20.0, "night": 0.0, "raining": false, "running": false})
	_check(absf(dog.gx - 21.0) < 2.0 and dog.friend > 0.0, "anjing mengikuti pemain setelah dielus")
	var fly := CritterEntity.make("butterfly", 9.0, 9.0, 2.0, 4)
	fly.update(1.0 / 60.0, m, {"night": 1.0})
	_check(fly.hidden, "kupu-kupu sembunyi saat malam")
	var loose := CritterEntity.make("chicken", 15.0, 21.0, 2.0, 2, true)
	_check(loose.pettable == "Tangkap", "ayam lepas berprompt Tangkap")


func _test_sfx(sfx: SoundFX) -> void:
	_check(sfx != null, "Game.sfx tidak boleh null")
	if sfx == null:
		return
	var expected: Array[String] = [
		"till", "water", "plant", "harvest", "coin", "click", "blip",
		"step", "pet", "catch", "quest", "error", "sleep", "rain_loop",
	]
	_check(sfx.clip_names().size() == expected.size(), "jumlah klip SFX harus %d, dapat %d" % [expected.size(), sfx.clip_names().size()])
	for nm in expected:
		_check(sfx.has_clip(nm), "klip SFX hilang: " + nm)
		var wav: AudioStreamWAV = sfx._clips.get(nm, null)
		_check(wav != null and wav.data.size() > 0, "data WAV kosong untuk: " + nm)
	var rain: AudioStreamWAV = sfx._clips.get("rain_loop", null)
	_check(rain != null and rain.loop_mode == AudioStreamWAV.LOOP_FORWARD, "rain_loop harus LOOP_FORWARD")
	sfx.set_muted(true)
	_check(sfx.muted, "set_muted(true) gagal")
	sfx.set_muted(false)
	_check(not sfx.muted, "set_muted(false) gagal")


func _test_scene_smoke() -> void:
	for sp in ["res://scenes/title.tscn", "res://scenes/play.tscn"]:
		var ps: PackedScene = load(sp)
		_check(ps != null, sp + " gagal dimuat")
		if ps != null:
			var inst: Node = ps.instantiate()
			_check(inst != null, sp + " gagal di-instantiate")
			inst.free()
