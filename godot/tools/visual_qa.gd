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

	print("[QA] DONE -> ", _out_dir)
	get_tree().quit(0)
