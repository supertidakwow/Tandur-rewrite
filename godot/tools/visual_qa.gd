extends Node
## Visual QA tool: merender 11 screenshot layar kunci Godot 4.6.3 ke direktori --out.
## Jalankan:
##   godot --path godot res://tools/visual_qa.tscn -- --out C:/path/to/qa_shots

var _out_dir: String = ""


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i in range(args.size()):
		if args[i] == "--out" and i + 1 < args.size():
			_out_dir = args[i + 1]
	if _out_dir.is_empty():
		_out_dir = ProjectSettings.globalize_path("user://qa_shots")
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run_shots")


func _wait_frames(n: int) -> void:
	for _i in range(n):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _save_shot(filename: String) -> void:
	await _wait_frames(3)
	var img: Image = get_viewport().get_texture().get_image()
	var full: String = _out_dir.path_join(filename)
	var err: int = img.save_png(full)
	if err == OK:
		print("[QA] saved ", filename, " (", img.get_width(), "x", img.get_height(), ")")
	else:
		printerr("[QA] FAILED ", filename, " err=", err)


func _run_shots() -> void:
	# 1. TitleScene
	Game.new_game()
	var title_node: Node = (load("res://scenes/title.tscn") as PackedScene).instantiate()
	add_child(title_node)
	for _i in range(45):
		await get_tree().process_frame
	await _save_shot("01_title.png")
	title_node.queue_free()
	await _wait_frames(2)

	# 2. PlayScene + Intro VN (lewati wait 0.4 agar dialog pembuka terbaca penuh)
	Game.new_game()
	var play: Node2D = (load("res://scenes/play.tscn") as PackedScene).instantiate()
	add_child(play)
	for _i in range(40):
		await get_tree().process_frame
		if play.vn_overlay.rt != null and play.vn_overlay.rt.mode == "say":
			break
	if play.vn_overlay.rt != null:
		play.vn_overlay._shown_chars = float(play.vn_overlay.rt.text.length())
		play.vn_overlay._sync_display(0.05)
	await _save_shot("02_intro_vn.png")

	# 3. Desa Sekar Hari 1 Prolog (kabut H-01, HUD, tracker, kompas, NPC, hewan)
	Game.set_var("intro_done", true)
	play.vn_overlay._close()
	play._intro_banner_done = true
	play._banner_age = -1.0
	play._banner_panel.visible = false
	play.player.gx = 20.0
	play.player.gy = 18.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(15)
	await _save_shot("03_village_fog.png")

	# 4. VNOverlay dengan potret Kakek Wira & menu pilihan
	play.vn_overlay.start_script("wira_talk")
	await _wait_frames(6)
	while play.vn_overlay.rt != null and play.vn_overlay.rt.mode == "say":
		play.vn_overlay.rt.advance()
		play.vn_overlay._sync_display(0.05)
	for _i in range(12):
		play.vn_overlay._sync_display(0.05)
	await _save_shot("04_vn_wira.png")
	play.vn_overlay._close()

	# 5. Malam hari (21:30, Babak 1, cerah): shader pencahayaan 6-pita 24-lampu + halo + kunang-kunang
	Game.set_var("act", StorySystem.BERTAHAN)
	Game.clock.day = 2
	Game.clock.minutes = 21.5 * 60.0
	play.weather = "clear"
	play.world_view.weather = "clear"
	play.hud.weather_label = "Cerah"
	play.player.gx = 23.0
	play.player.gy = 16.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(15)
	await _save_shot("05_night_lights.png")

	# 6. Bukit 2 tingkat & Air Terjun Lentera (-2, 1) pada Babak 4 siang
	Game.set_var("act", StorySystem.LENTERA)
	Game.clock.minutes = 12.0 * 60.0
	play.world_view.lanterns_lit = true
	play.world_view.dry = false
	play.world_view._light_key = ""
	play.map_data.reveal(-2, 1, false)
	play.player.gx = -27.0
	play.player.gy = 21.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(15)
	await _save_shot("06_hills_falls.png")

	# Kembalikan ke alun-alun siang untuk overlay UI
	play.player.gx = 20.0
	play.player.gy = 18.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos

	# 7. QuestOverlay
	Game.set_var("last_lesson", ["Tanah yang Gembur", "Tanah yang digemburkan membuat akar mudah menembus dan air meresap merata."])
	play.quest_overlay.open()
	await _save_shot("07_quest_overlay.png")
	play.quest_overlay.close()

	# 8. JournalOverlay
	Game.journal.unlock(["turnip_first", "carrot_first"])
	play.journal_overlay.open()
	await _save_shot("08_journal_overlay.png")
	play.journal_overlay.close()

	# 9. InventoryOverlay (Tas & Atur Hotbar 1-7 + tab kategori)
	Game.inv.add("turnip_seed", 4, 1)
	Game.inv.add("carrot_seed", 2, 1)
	Game.inv.add("turnip", 3, 2)
	Game.inv.add("tomato", 5, 3)
	Game.inv.add("lime", 2, 1)
	Game.inv.add("mulch", 2, 1)
	Game.inv.add("tomato_seedling_unggul", 2, 1)
	play.inv_overlay.open(Game.inv)
	await _save_shot("09_inventory_overlay.png")
	play.inv_overlay.close()

	# 10. MinigameOverlay (TurnipPull)
	play.minigame_overlay.start_minigame("turnip", [Vector2i(18, 25)], false, 3)
	for _i in range(45):
		await get_tree().process_frame
	await _save_shot("10_minigame.png")
	play.minigame_overlay._close(false)

	# 11. SitOverlay sinematik
	play.sit_overlay.open(18.5 * 60.0)
	Game.clock.minutes = 18.5 * 60.0
	play.sit_overlay._t = 2.0
	await _save_shot("11_sit_cinematic.png")
	play.sit_overlay.active = false
	play.sit_overlay.visible = false
	play.hud.visible = true
	play.tracker.visible = true
	play._banner_layer.visible = true

	# 12. SeedCatalogOverlay (Tab Katalog & Beli langsung)
	Game.inv.add("turnip_seed_lokal", 3, 1)
	Game.inv.add("turnip_seed_unggul", 2, 1)
	Game.inv.add("carrot_seed_premium", 1, 1)
	Game.inv.add("fertilizer", 4, 1)
	Game.set_var("gold", 300)
	play.seed_catalog_overlay.open(false, "turnip", SeedCatalogOverlay.TAB_CATALOG)
	await _save_shot("12_seed_catalog.png")
	play.seed_catalog_overlay.close()

	# 13. SeedCatalogOverlay (Tab Penyimpanan & Stok)
	play.seed_catalog_overlay.open(true, "tomato", SeedCatalogOverlay.TAB_STORAGE)
	await _save_shot("13_seed_shop.png")
	play.seed_catalog_overlay.close()

	# 14. VNOverlay menu panjang Pak Darto (7 opsi, scrollable di atas kotak dialog)
	Game.set_var("darto_met", true)
	play.vn_overlay.start_script("darto_talk")
	await _wait_frames(4)
	while play.vn_overlay.rt != null and play.vn_overlay.rt.mode == "say":
		play.vn_overlay.rt.advance()
		play.vn_overlay._sync_display(0.05)
	for _i in range(12):
		play.vn_overlay._sync_display(0.05)
	await _save_shot("14_vn_darto.png")
	play.vn_overlay._close()

	# 15. LandManagementOverlay (Tab Ringkasan & Petak — Tech Lv.1)
	play.farm.till(14, 24)
	play.farm.till(14, 24)
	play.farm.plant(14, 24, "turnip", true, "unggul")
	play.farm.till(15, 24)
	play.farm.plots[Vector2i(15, 24)]["moisture"] = 94
	play.farm.till(16, 24)
	play.farm.plots[Vector2i(16, 24)]["weed_level"] = 2
	play.farm.plots[Vector2i(16, 24)]["weed_days"] = 2
	play.farm.till(17, 24)
	play.farm.till(18, 24)
	play.farm.apply_mulch(18, 24)
	play.farm.till(19, 24)
	play.farm.plots[Vector2i(19, 24)]["soil_ph"] = 5.2
	Game.inv.add("lime", 3, 1)
	Game.inv.add("mulch", 2, 1)
	Game.set_var("water_supply", 76)
	play.land_overlay.open(play.farm, LandManagementOverlay.TAB_OVERVIEW, Vector2i(16, 24))
	await _save_shot("15_land_management.png")
	play.land_overlay.close()

	# 16. LandManagementOverlay (Tab Toko Sarana Lahan)
	play.land_overlay.open(play.farm, LandManagementOverlay.TAB_SHOP)
	await _save_shot("16_land_shop.png")
	play.land_overlay.close()

	# 17. PlantingTechniquesOverlay (Tab Persemaian & Tanam Pindah)
	Game.inv.add("tomato_seed_unggul", 3, 1)
	Game.inv.add("carrot_seed_lokal", 2, 1)
	Game.nursery.sow(Game.inv, "tomato", "unggul")
	Game.nursery.water_slot(0, Game.state)
	Game.nursery.sow(Game.inv, "turnip", "reguler")
	Game.nursery.sow(Game.inv, "carrot", "lokal")
	Game.nursery.end_day(11, "Semi", "clear", Game.seeds, Game.storage)
	Game.nursery.sow(Game.inv, "tomato", "premium")
	Game.nursery.slots()[1]["ready"] = true
	play.planting_overlay.open(play.farm, PlantingTechniquesOverlay.TAB_NURSERY, Vector2i(14, 24))
	await _save_shot("17_planting_nursery.png")
	play.planting_overlay.close()

	# 18. PlantingTechniquesOverlay (Tab Atur Teknik & Rekomendasi)
	Game.set_planting_config({"spacing": "rapat", "depth": "dalam", "seed_count": 3, "pattern": "zigzag", "show_guide": true})
	play.farm.plots[Vector2i(15, 24)]["moisture"] = 92
	play.farm.plots[Vector2i(15, 24)]["nut_n"] = 35
	play.farm.plots[Vector2i(15, 24)]["nut_p"] = 35
	play.farm.plots[Vector2i(15, 24)]["nut_k"] = 35
	FarmField.sync_fertility(play.farm.plots[Vector2i(15, 24)])
	play.planting_overlay.open(play.farm, PlantingTechniquesOverlay.TAB_TECHNIQUE, Vector2i(15, 24), "turnip", "lokal")
	await _save_shot("18_planting_config.png")
	play.planting_overlay.close()

	# 19. PlantingTechniquesOverlay (Tab Pola, Tumpang Sari, Monokultur & Rotasi 10x6)
	play.farm.till(15, 25)
	play.farm.plant(15, 25, "tomato", true, "unggul", Game.planting_config())
	play.farm.till(16, 25)
	play.farm.plant(16, 25, "turnip", true, "reguler", {"spacing": "sedang", "depth": "sedang", "seed_count": 1, "pattern": "zigzag"})
	play.farm.till(14, 25)
	play.farm.transplant(14, 25, "tomato", true, "unggul", {"spacing": "lebar", "depth": "sedang", "pattern": "zigzag"})
	play.planting_overlay.open(play.farm, PlantingTechniquesOverlay.TAB_ANALYSIS, Vector2i(15, 25))
	await _save_shot("19_planting_analysis.png")
	play.planting_overlay.close()

	# 20. Dunia Kebun dengan Bedengan Semai (15,22), panduan pola zigzag, aura tumpang sari & Pill Teknik HUD
	play.selected_slot = 2
	play.hud.set_selected(2)
	play.player.gx = 15.0
	play.player.gy = 24.2
	play.player.facing = "down"
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(12)
	await _save_shot("20_farm_planting_world.png")

	# 21. Responsif Half-Screen Windows Snap (960x1008) — HUD & kamera
	DisplayServer.window_set_size(Vector2i(960, 1008))
	await _wait_frames(10)
	play.hud._relayout()
	play._apply_camera_zoom()
	play.player.gx = 20.0
	play.player.gy = 18.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(8)
	await _save_shot("21_half_screen_hud.png")

	# 22. Responsif Half-Screen Windows Snap (960x1008) — LandManagementOverlay
	play.land_overlay.open(play.farm, LandManagementOverlay.TAB_OVERVIEW, Vector2i(16, 24))
	await _wait_frames(6)
	await _save_shot("22_half_screen_land.png")
	play.land_overlay.close()

	# 23. CropCareOverlay (1280x720 — Tab Pantau & Kesehatan)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(8)
	play.farm.plots[Vector2i(14, 24)]["stage"] = 2
	play.farm.plots[Vector2i(14, 24)]["health"] = 92
	play.farm.plots[Vector2i(14, 24)]["age_days"] = 3
	play.farm.plots[Vector2i(14, 24)]["day_growth_pct"] = 64.0
	play.farm.plots[Vector2i(14, 24)]["pest_shield_days"] = 3
	play.farm.plots[Vector2i(15, 25)]["stage"] = 1
	play.farm.plots[Vector2i(15, 25)]["health"] = 48
	play.farm.plots[Vector2i(15, 25)]["chem_load"] = 2
	play.farm.plots[Vector2i(16, 25)]["status"] = "pest"
	play.farm.plots[Vector2i(16, 25)]["threat_id"] = "wereng"
	play.farm.plots[Vector2i(16, 25)]["threat_days"] = 1
	play.farm.plots[Vector2i(16, 25)]["health"] = 58
	play.farm.till(14, 24)
	play.farm.plant(14, 24, "turnip", true, "reguler")
	play.farm.plots[Vector2i(14, 24)]["status"] = "pest"
	play.farm.plots[Vector2i(14, 24)]["threat_id"] = "tikus"
	play.farm.plots[Vector2i(14, 24)]["threat_diagnosed"] = true
	play.farm.plots[Vector2i(14, 24)]["rodent_trap_days"] = 4
	play.farm.plots[Vector2i(15, 25)]["status"] = "disease"
	play.farm.plots[Vector2i(15, 25)]["threat_id"] = "blas"
	play.farm.plots[Vector2i(15, 25)]["threat_diagnosed"] = true
	play.farm.till(17, 25)
	play.farm.plant(17, 25, "tomato", true, "reguler")
	play.farm.plots[Vector2i(17, 25)]["status"] = "disease"
	play.farm.plots[Vector2i(17, 25)]["threat_id"] = "tungro"
	play.farm.plots[Vector2i(17, 25)]["threat_diagnosed"] = true
	play.farm.plots[Vector2i(14, 25)]["stage"] = 3
	play.farm.plots[Vector2i(14, 25)]["health"] = 96
	Game.inv.add("liquid_compost", 2, 1)
	Game.inv.add("urea", 3, 1)
	Game.inv.add("npk_chemical", 2, 1)
	Game.inv.add("pesticide_bio", 2, 1)
	Game.inv.add("rat_trap", 2, 1)
	Game.inv.add("fungicide", 1, 1)
	play.crop_care_overlay.open(play.farm, CropCareOverlay.TAB_MONITOR, Vector2i(16, 25), "clear")
	await _save_shot("23_crop_care_monitor.png")
	play.crop_care_overlay.close()

	# 24. CropCareOverlay (1280x720 — Tab Toko Pupuk & Obat)
	play.crop_care_overlay.open(play.farm, CropCareOverlay.TAB_SHOP, Vector2i(14, 24), "clear")
	await _save_shot("24_crop_care_shop.png")
	play.crop_care_overlay.close()

	# 24b. CropCareOverlay (1280x720 — Tab Panduan Hama & Penyakit)
	play.crop_care_overlay.open(play.farm, CropCareOverlay.TAB_GUIDE, Vector2i(14, 24), "rain")
	await _save_shot("35_crop_care_guide.png")
	play.crop_care_overlay.close()

	# 25. WorldMapOverlay (1280x720 — Desa Sekar terbuka penuh bergaya ilustrasi pixel-art + Pin merah + wilayah lain terkunci)
	Game.state["map_regions"] = {"home": true}
	Game.set_waypoint(18, 26, "Kebun Sekar", "landmark")
	play.player.gx = 20.0
	play.player.gy = 18.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	play.map_overlay.open(play.map_data, play.farm, play.player, play.npcs, play._story_target_info(), play.world_view.dry, MapExploration.HOME_REGION)
	await _wait_frames(10)
	await _save_shot("25_world_map_fog.png")
	play.map_overlay.close()

	# 26. WorldMapOverlay (1280x720 — Setelah eksplorasi Air Terjun Lentera -2,1)
	play.map_data.reveal(-2, 1, false)
	Game.exploration.explore_around(-27.0, 21.0, play.map_data)
	play.map_overlay.open(play.map_data, play.farm, play.player, play.npcs, play._story_target_info(), play.world_view.dry, "-2,1")
	await _wait_frames(10)
	await _save_shot("26_world_map_outer_region.png")
	play.map_overlay.close()

	# 27. Half-Screen (960x1008) — Mini-Map Desa Sekar terbuka penuh, 7 tombol Quick Menu persegi 48x48 & penunjuk arah aktif
	DisplayServer.window_set_size(Vector2i(960, 1008))
	await _wait_frames(10)
	play.hud._relayout()
	play._apply_camera_zoom()
	play.player.gx = 20.0
	play.player.gy = 18.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	play.tracker._mm_timer = 99.0
	await _wait_frames(10)
	await _save_shot("27_half_screen_map.png")

	# 28–30. MarketOverlay (1280x720 — Bursa & Transaksi, Grafik & Analitik, Kontrak)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	await _wait_frames(8)
	Game.inv.add("turnip", 4, 1)
	Game.inv.add("turnip", 2, 2)
	Game.inv.add("carrot", 3, 2)
	Game.inv.add("tomato", 4, 3)
	Game.market.record_player_harvest("turnip", 6)
	Game.market.record_player_harvest("tomato", 4)
	Game.market.end_day(101, 2, "Semi", "clear", false)
	Game.market.end_day(102, 3, "Semi", "rain", false)
	Game.market.add_reputation(140, "QA")
	Game.market.end_day(103, 4, "Panas", "clear", true)
	play._sync_visiting_brokers()
	Game.clock.day = 4
	play.market_overlay.open(MarketOverlay.TAB_TRADE)
	await _save_shot("28_market_trade.png")
	play.market_overlay.open(MarketOverlay.TAB_ANALYTICS)
	await _save_shot("29_market_analytics.png")
	var br_qa: Dictionary = Game.market.visiting_brokers()[0]
	Game.market.accept_broker_deal(str(br_qa["id"]))
	play.market_overlay.open(MarketOverlay.TAB_CONTRACTS)
	await _save_shot("30_market_contracts.png")
	play.market_overlay.close()

	# 31. Desa Sekar yang tenang (pasar kecil Pak Darto + jalan timur ke Pusat Kota)
	Game.clock.minutes = 10.5 * 60.0
	play.weather = "clear"
	play.world_view.weather = "clear"
	play.world_view.dry = false
	play.hud.weather_label = "Cerah"
	for n in play.npcs:
		n.snap(Game.clock.minutes)
	play.player.gx = 26.0
	play.player.gy = 16.5
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(12)
	await _save_shot("31_village_small_market.png")

	# 32. Pusat Kota · Kota Lembah (Pasar Besar dengan 8 lapak spesialis, keramaian NPC, & Tengkulak berkoin emas)
	play.map_data.update_reveal(44.0, 15.0, 0.2, 1)
	for ch_c in ChunkWorld.CITY_CHUNKS:
		if play.map_data.chunks.has(ch_c):
			play.map_data.chunks[ch_c]["state"] = "revealed"
			play.map_data.chunks[ch_c]["t"] = ChunkWorld.REVEAL_SECONDS
	play._try_spawn_city_crowd()
	Game.exploration.explore_around(60.0, 28.0, play.map_data)
	for n in play.npcs:
		n.snap(Game.clock.minutes)
	# Jalankan beberapa tick agar pengunjung & tengkulak aktif berjalan di boulevard saat difoto
	for _t in range(36):
		play._tick_living_world(0.05, false)
	play.player.gx = 63.0
	play.player.gy = 24.0
	play._cam_pos = play.player.world_position()
	play.camera.position = play._cam_pos
	await _wait_frames(15)
	await _save_shot("32_city_grand_market.png")

	# 33. Peta Wilayah region Pusat Kota (32x32 ilustrasi pixel-art + 10 landmark + badge kembali ke Desa Sekar)
	play.map_overlay.open(play.map_data, play.farm, play.player, play.npcs, play._story_target_info(), play.world_view.dry, MapExploration.CITY_REGION)
	await _wait_frames(10)
	await _save_shot("33_world_map_city.png")
	play.map_overlay.close()

	# 34. Dialog negosiasi tatap muka langsung dengan Tengkulak di Pusat Kota
	var br_dlg: Dictionary = Game.market.visiting_brokers()[1]
	play._start_broker_dialog(str(br_dlg["id"]))
	await _wait_frames(6)
	while play.vn_overlay.rt != null and play.vn_overlay.rt.mode == "say":
		play.vn_overlay.rt.advance()
		play.vn_overlay._sync_display(0.05)
	for _i in range(12):
		play.vn_overlay._sync_display(0.05)
	await _save_shot("34_tengkulak_negotiation.png")
	play.vn_overlay._close()

	print("[QA] DONE -> ", _out_dir)
	get_tree().quit(0)
