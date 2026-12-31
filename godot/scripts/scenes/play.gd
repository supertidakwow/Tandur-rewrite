extends Node2D
## PlayScene (Tahap 2 — Full Feature Parity):
## ChunkWorld endless + elevasi 0-2, NPC AStarGrid2D, 7 Critter, 3 Minigame + Mastery,
## Utang/Misi/Cerita/Ending/Kompas, SitScene (NPC/hewan tetap hidup saat duduk L-07), VN 39 skrip, Save/Load atomik.

const WORLD_VIEW_HEIGHT: float = 360.0
const MOUSE_IDLE_SECONDS: float = 3.0
const SIT_TIME_SPEED: float = 8.0
const SHARE_PRICE_BONUS: float = 0.10
const LOOSE_CHICKENS: Array = [Vector2i(15, 21), Vector2i(12, 13), Vector2i(29, 13)]
const PARTICLE_COLORS: Dictionary = {
	"till": Color(0.50, 0.34, 0.20),
	"water": Color(0.52, 0.78, 0.96),
	"plant": Color(0.50, 0.80, 0.40),
	"harvest": Color(1.0, 0.90, 0.40),
}

var map_data: ChunkWorld
var farm: FarmField
var player: PlayerEntity
var npcs: Array[NPCEntity] = []
var critters: Array[CritterEntity] = []
var interactables: Array[Dictionary] = []
var hotbar: Array[Dictionary] = []
var _crop_defs: Dictionary = {}
var selected_slot: int = 0
var weather: String = "clear"

var world_view: WorldView
var camera: Camera2D
var hud: HudLayer
var tracker: TrackerCompass
var vn_overlay: VNOverlay
var pause_overlay: PauseInventory.PauseOverlay
var inv_overlay: PauseInventory.InventoryOverlay
var seed_catalog_overlay: SeedCatalogOverlay
var land_overlay: LandManagementOverlay
var planting_overlay: PlantingTechniquesOverlay
var quest_overlay: QuestJournal.QuestOverlay
var journal_overlay: QuestJournal.JournalOverlay
var minigame_overlay: MinigameOverlay
var sit_overlay: SitOverlay

var _atmo_layer: CanvasLayer
var _atmo_draw: _ScreenAtmo
var _prompt_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_lbl: Label
var _banner_layer: CanvasLayer
var _banner_panel: PanelContainer
var _banner_title: Label
var _banner_sub: Label
var _banner_age: float = -1.0
var _sleep_layer: CanvasLayer
var _sleep_rect: ColorRect
var _sleep_head: Label
var _sleep_day: Label
var _sleep_full: Label
var _sleep_rep: Label
var _float_layer: CanvasLayer
var _float_draw: _FloaterDraw

var _focus_it: Dictionary = {}
var _cam_pos: Vector2 = Vector2.ZERO
var _time: float = 0.0
var _last_mouse_pos: Vector2 = Vector2(-999, -999)
var _last_mouse_time: float = -99.0
var _fog_toast_t: float = -99.0
var _step_sfx_t: float = 0.0
var _sleep_state: Dictionary = {}
var _visit_report: Dictionary = {}
var _cutscenes: Array[Callable] = []
var _want_quests: bool = false
var _want_seed_shop: bool = false
var _intro_banner_done: bool = false
var _floaters: Array = []    # [[wx, wy, text, icon_name, age, Color], ...]
var _motes: Array = []
var _rng := RandomNumberGenerator.new()
var _active_talk_beat: Dictionary = {}
var _pending_action: Dictionary = {}   # {} | {"type": "interact", "target": Dictionary} | {"type": "farm", "tile": Vector2i}


func _ready() -> void:
	_rng.seed = int(Game.get_var("world_seed", 20240)) + 11
	_setup_data()
	_build_layers()
	_sync_planting_visuals()
	Game.vn_event.connect(_on_vn_event)
	Game.toast_requested.connect(_on_toast_requested)
	Game.hotbar_changed.connect(_rebuild_hotbar)
	Game.planting_config_changed.connect(_sync_planting_visuals)
	vn_overlay.finished.connect(_on_vn_finished)
	_start_day(true)
	var cur_beat: Dictionary = Game.storyline.current()
	if not cur_beat.is_empty() and str(cur_beat.get("spawn", "")) == "chickens":
		_spawn_loose_chickens(3 - int(Game.get_var("chickens_caught", 0)))
	if not bool(Game.get_var("intro_done", false)):
		vn_overlay.start_script("intro")


func _exit_tree() -> void:
	if Game.vn_event.is_connected(_on_vn_event):
		Game.vn_event.disconnect(_on_vn_event)
	if Game.toast_requested.is_connected(_on_toast_requested):
		Game.toast_requested.disconnect(_on_toast_requested)
	if Game.hotbar_changed.is_connected(_rebuild_hotbar):
		Game.hotbar_changed.disconnect(_rebuild_hotbar)
	if Game.planting_config_changed.is_connected(_sync_planting_visuals):
		Game.planting_config_changed.disconnect(_sync_planting_visuals)
	if Game.sfx != null:
		Game.sfx.set_rain_ambient(false)


func _sync_planting_visuals() -> void:
	if world_view == null:
		return
	var cfg: Dictionary = Game.planting_config()
	world_view.active_pattern = str(cfg["pattern"])
	world_view.show_pattern_guide = bool(cfg["show_guide"])


func _on_toast_requested(txt: String, ic: String) -> void:
	if hud != null and hud.toasts != null:
		hud.toasts.push_toast(txt, ic)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Game.last_mouse_down = false


func _setup_data() -> void:
	var defs: Dictionary = MapData.load_object_defs("res://assets/data/objects.json")
	var anchor := MapData.new()
	var ok: bool = anchor.load_map("res://assets/maps/farm.json", defs, Game.OBJECT_LIMITS)
	if not ok:
		push_error("Gagal memuat farm.json: " + anchor.error)

	var seed_val: int = int(Game.get_var("world_seed", 20240))
	map_data = ChunkWorld.new()
	map_data.init_with_anchor(seed_val, defs, anchor)

	var crop_defs: Dictionary = FarmField.load_crops("res://assets/data/crops.json")
	_crop_defs = crop_defs
	farm = FarmField.new(map_data, crop_defs, Game.seeds)
	player = PlayerEntity.new(float(map_data.spawn.x), float(map_data.spawn.y))

	_spawn_entities(map_data.entities)

	if not Game.pending_load.is_empty():
		var data: Dictionary = Game.pending_load
		Game.pending_load = {}
		farm.load_dict(data["farm"])
		map_data.load_dict(data["world"])
		for ch in map_data.chunks.values():
			if not bool(ch["anchor"]) and str(ch["state"]) != "hidden":
				_spawn_entities(ch["entities"])
		var p_arr: Array = data["player"]
		var px: float = float(p_arr[0])
		var py: float = float(p_arr[1])
		if map_data.is_walkable(px, py):
			player.gx = px
			player.gy = py

	_update_dynamic_blockers()
	_rebuild_hotbar()

	var mrng := RandomNumberGenerator.new()
	mrng.seed = seed_val
	for _i in range(90):
		_motes.append([mrng.randf(), mrng.randf(), mrng.randf_range(0.0, TAU), mrng.randf_range(0.7, 1.3)])


func _spawn_entities(ents: Array) -> void:
	for e in ents:
		var etype: String = str(e.get("type", ""))
		if etype == "npc":
			var npc := NPCEntity.new(e)
			npc.snap(Game.clock.minutes)
			npcs.append(npc)
			interactables.append({
				"id": npc.id,
				"gx": npc.gx,
				"gy": npc.gy,
				"script": npc.script_name,
				"prompt": npc.prompt,
				"npc": npc,
				"owner_critter": null,
				"lift": 50.0,
			})
		elif etype == "interact":
			interactables.append({
				"id": str(e["id"]),
				"gx": float(e["x"]),
				"gy": float(e["y"]),
				"script": str(e["script"]),
				"prompt": str(e.get("prompt", "Periksa")),
				"npc": null,
				"owner_critter": null,
				"lift": 40.0,
			})
		elif etype == "critter":
			var ckind: String = str(e.get("kind", "chicken"))
			var cnt: int = int(e.get("count", 1))
			var rad: float = float(e.get("radius", 3.0))
			for _i in range(cnt):
				for _try in range(10):
					var gx_: float = float(e["x"]) + _rng.randf_range(-1.0, 1.0)
					var gy_: float = float(e["y"]) + _rng.randf_range(-1.0, 1.0)
					var ok_s: bool = false
					if CritterEntity.FLOATING.has(ckind):
						ok_s = map_data.kind_at(roundi(gx_), roundi(gy_)) == "water" and map_data.height_at(roundi(gx_), roundi(gy_)) == 0
					elif CritterEntity.AIRBORNE.has(ckind):
						ok_s = true
					else:
						ok_s = map_data.is_walkable(gx_, gy_) and map_data.height_at(roundi(gx_), roundi(gy_)) == 0
					if ok_s:
						_add_critter(CritterEntity.make(ckind, gx_, gy_, rad, _rng.randi_range(0, 9999)))
						break


func _add_critter(cr: CritterEntity) -> void:
	critters.append(cr)
	if not cr.pettable.is_empty():
		interactables.append({
			"id": "critter_%d" % cr.get_instance_id(),
			"gx": cr.gx,
			"gy": cr.gy,
			"script": "@catch" if cr.loose else "@pet",
			"prompt": cr.pettable,
			"npc": null,
			"owner_critter": cr,
			"lift": 24.0,
		})


func _spawn_loose_chickens(n: int) -> void:
	for i in range(mini(maxi(0, n), LOOSE_CHICKENS.size())):
		var pt: Vector2i = LOOSE_CHICKENS[i]
		_add_critter(CritterEntity.make("chicken", float(pt.x), float(pt.y), 2.0, _rng.randi_range(0, 9999), true))


func _build_layers() -> void:
	world_view = WorldView.new()
	add_child(world_view)
	world_view.setup(map_data, farm, player, npcs, critters)

	camera = Camera2D.new()
	_cam_pos = player.world_position()
	camera.position = Vector2(roundf(_cam_pos.x), roundf(_cam_pos.y))
	add_child(camera)
	_apply_camera_zoom()

	_atmo_layer = CanvasLayer.new()
	_atmo_layer.layer = 5
	add_child(_atmo_layer)
	_atmo_draw = _ScreenAtmo.new()
	_atmo_draw.play = self
	_atmo_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_atmo_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atmo_layer.add_child(_atmo_draw)

	_float_layer = CanvasLayer.new()
	_float_layer.layer = 7
	add_child(_float_layer)
	_float_draw = _FloaterDraw.new()
	_float_draw.play = self
	_float_draw.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_float_layer.add_child(_float_draw)

	_prompt_layer = CanvasLayer.new()
	_prompt_layer.layer = 8
	add_child(_prompt_layer)
	_prompt_panel = UITheme.make_panel(Game.sprites, "paper", 10)
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.visible = false
	_prompt_layer.add_child(_prompt_panel)
	var phb := HBoxContainer.new()
	phb.add_theme_constant_override("separation", 8)
	_prompt_panel.add_child(phb)
	var key_p := PanelContainer.new()
	key_p.custom_minimum_size = Vector2(32, 32)
	key_p.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_keycap", Game.sprites, 4))
	phb.add_child(key_p)
	var kl: Label = UITheme.make_label("E", UITheme.SMALL, UITheme.INK, false)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_p.add_child(kl)
	_prompt_lbl = UITheme.make_label("", UITheme.UI, UITheme.INK, false)
	phb.add_child(_prompt_lbl)

	hud = HudLayer.new()
	add_child(hud)
	hud.setup_hotbar(hotbar)
	hud.quick_action_requested.connect(_on_hud_quick_action)
	hud.slot_selected.connect(func(idx: int) -> void:
		selected_slot = idx
		hud.set_selected(idx)
	)

	tracker = TrackerCompass.new()
	add_child(tracker)

	_banner_layer = CanvasLayer.new()
	_banner_layer.layer = 14
	add_child(_banner_layer)
	_banner_panel = UITheme.make_panel(Game.sprites, "wood", 20)
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.offset_left = -220
	_banner_panel.offset_right = 220
	_banner_panel.offset_top = -140
	_banner_panel.offset_bottom = -20
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.visible = false
	_banner_layer.add_child(_banner_panel)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	bvb.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_panel.add_child(bvb)
	_banner_title = UITheme.make_label("", UITheme.BODY, UITheme.CREAM, true)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bvb.add_child(_banner_title)
	var bsep := ColorRect.new()
	bsep.color = UITheme.GOLD
	bsep.custom_minimum_size = Vector2(120, 3)
	bsep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bvb.add_child(bsep)
	_banner_sub = UITheme.make_label("", UITheme.UI, UITheme.GOLD, true)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bvb.add_child(_banner_sub)

	sit_overlay = SitOverlay.new()
	add_child(sit_overlay)

	_sleep_layer = CanvasLayer.new()
	_sleep_layer.layer = 40
	_sleep_layer.visible = false
	add_child(_sleep_layer)
	_sleep_rect = ColorRect.new()
	_sleep_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sleep_rect.color = Color(0.03, 0.03, 0.07, 0.0)
	_sleep_layer.add_child(_sleep_rect)
	var svb := VBoxContainer.new()
	svb.anchor_left = 0.5
	svb.anchor_right = 0.5
	svb.anchor_top = 0.5
	svb.anchor_bottom = 0.5
	svb.offset_left = -360
	svb.offset_right = 360
	svb.offset_top = -120
	svb.offset_bottom = 120
	svb.add_theme_constant_override("separation", 12)
	svb.alignment = BoxContainer.ALIGNMENT_CENTER
	_sleep_layer.add_child(svb)
	_sleep_head = UITheme.make_label("", UITheme.UI, UITheme.DIM, true)
	_sleep_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(_sleep_head)
	_sleep_day = UITheme.make_label("", UITheme.TITLE, UITheme.CREAM, true)
	_sleep_day.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(_sleep_day)
	_sleep_full = UITheme.make_label("", UITheme.UI, UITheme.GOLD, true)
	_sleep_full.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(_sleep_full)
	_sleep_rep = UITheme.make_label("", UITheme.UI, UITheme.LEAF, true)
	_sleep_rep.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(_sleep_rep)

	pause_overlay = PauseInventory.PauseOverlay.new()
	add_child(pause_overlay)
	pause_overlay.save_requested.connect(func() -> void: save_game(false))
	pause_overlay.quit_to_title_requested.connect(func() -> void:
		save_game(true)
		get_tree().change_scene_to_file("res://scenes/title.tscn")
	)

	inv_overlay = PauseInventory.InventoryOverlay.new()
	add_child(inv_overlay)
	seed_catalog_overlay = SeedCatalogOverlay.new()
	add_child(seed_catalog_overlay)
	seed_catalog_overlay.variety_selected.connect(func(crop_id: String, var_id: String) -> void:
		var slots: Array[String] = Game.hotbar_slots()
		for i in range(slots.size()):
			var sid_cur: String = slots[i]
			if sid_cur.is_empty():
				continue
			var idef: Dictionary = Game.items.get_item(sid_cur)
			if str(idef.get("kind", "")) == "seed" and str(idef.get("crop", "")) == crop_id:
				Game.set_hotbar_slot(i, SeedCatalog.seed_id_for(crop_id, var_id))
				break
		var se: Dictionary = Game.seeds.get_entry_for(crop_id, var_id)
		if not se.is_empty():
			hud.toasts.push_toast("Varietas %s: %s (Grade %s)" % [str(se["commodity_name"]), str(se["variety_name"]), str(se["grade"])])
	)
	seed_catalog_overlay.seed_bought.connect(func(seed_id: String, qty: int) -> void:
		hud.toasts.push_toast("+%d  %s" % [qty, Game.items.item_name(seed_id)], Game.items.get_item(seed_id).get("icon", "icon_coin"))
	)
	land_overlay = LandManagementOverlay.new()
	add_child(land_overlay)
	land_overlay.supply_bought.connect(func(item_id: String, qty: int) -> void:
		var on_bar: bool = Game.find_hotbar_slot(item_id) != -1
		var suffix: String = "" if on_bar else " (pasang di Tas G)"
		hud.toasts.push_toast("+%d  %s%s" % [qty, Game.items.item_name(item_id), suffix], Game.items.get_item(item_id).get("icon", "icon_fertilizer"))
	)
	planting_overlay = PlantingTechniquesOverlay.new()
	add_child(planting_overlay)
	planting_overlay.config_changed.connect(_sync_planting_visuals)
	planting_overlay.equip_seedling_requested.connect(func(item_id: String) -> void:
		var r_eq: int = Game.quick_equip_to_hotbar(item_id)
		if r_eq >= 0:
			Game.sfx.play("click")
			hud.toasts.push_toast("%s dipasang di Hotbar %d" % [Game.items.item_name(item_id), r_eq + 3], Game.items.get_item(item_id).get("icon", "icon_planting"))
		else:
			Game.sfx.play("error")
			hud.toasts.push_toast("Hotbar penuh! Kosongkan slot 3–7 di Tas (G).")
	)
	quest_overlay = QuestJournal.QuestOverlay.new()
	add_child(quest_overlay)
	journal_overlay = QuestJournal.JournalOverlay.new()
	add_child(journal_overlay)
	minigame_overlay = MinigameOverlay.new()
	add_child(minigame_overlay)
	minigame_overlay.completed.connect(_on_minigame_completed)
	vn_overlay = VNOverlay.new()
	add_child(vn_overlay)


func _rebuild_hotbar() -> void:
	var entries: Array[Dictionary] = [
		{
			"kind": "hoe", "crop": "", "variety": "", "icon": "icon_hoe", "label": "Cangkul",
			"desc": "Gemburkan tanah di dalam kebun.\nEnergi -%d" % int(Game.ENERGY_COST["hoe"]), "item": "",
		},
		{
			"kind": "can", "crop": "", "variety": "", "icon": "icon_can", "label": "Penyiram",
			"desc": "Siram tanah agar tanaman tumbuh malam ini.\nEnergi -%d" % int(Game.ENERGY_COST["can"]), "item": "",
		},
	]
	for item_id in Game.hotbar_slots():
		if item_id.is_empty() or not Game.items.is_equippable(item_id):
			entries.append({
				"kind": "empty", "crop": "", "variety": "", "icon": "", "label": "Slot Kosong",
				"desc": "Buka Tas (G) untuk memasang bibit atau sarana.", "item": "",
			})
			continue
		var idef: Dictionary = Game.items.get_item(item_id)
		var kind_s: String = str(idef.get("kind", ""))
		if kind_s == "seed":
			var cid: String = str(idef.get("crop", ""))
			var vid: String = str(idef.get("variety", "reguler"))
			var cd: Dictionary = _crop_defs.get(cid, {})
			var days: int = 0
			for sd in cd.get("stage_days", []):
				days += int(sd)
			var extra: String = "\nPanen ulang tiap %d hari." % int(cd["regrow_days"]) if cd.get("regrow_days", null) != null else ""
			var cname: String = str(cd.get("name", cid.capitalize()))
			entries.append({
				"kind": "seed",
				"crop": cid,
				"variety": vid,
				"icon": str(idef.get("icon", "icon_" + cid + "_seed")),
				"label": "Benih " + cname,
				"desc": "Tanam di tanah tercangkul.\nSiap panen setelah %d malam disiram.%s\nEnergi -%d" % [days, extra, int(Game.ENERGY_COST["seed"])],
				"item": item_id,
			})
		elif kind_s == "seedling":
			var cid_sl: String = str(idef.get("crop", ""))
			var vid_sl: String = str(idef.get("variety", "reguler"))
			var cd_sl: Dictionary = _crop_defs.get(cid_sl, {})
			var cname_sl: String = str(cd_sl.get("name", cid_sl.capitalize()))
			entries.append({
				"kind": "seedling",
				"crop": cid_sl,
				"variety": vid_sl,
				"icon": str(idef.get("icon", "icon_" + cid_sl + "_seedling")),
				"label": "Bibit " + cname_sl,
				"desc": "Tanam pindah dari persemaian (mulai Tahap 1).\nWajib disiram malam pertama!\nEnergi -%d" % int(Game.ENERGY_COST.get("seedling", 1)),
				"item": item_id,
			})
		else:
			entries.append({
				"kind": item_id,
				"crop": "",
				"variety": "",
				"icon": str(idef.get("icon", "icon_fertilizer")),
				"label": str(idef.get("name", item_id)),
				"desc": "%s\nEnergi -1" % str(idef.get("desc", "")),
				"item": item_id,
			})
	hotbar = entries
	selected_slot = clampi(selected_slot, 0, maxi(0, hotbar.size() - 1))
	if hud != null:
		hud.selected_slot = selected_slot
		hud.setup_hotbar(hotbar)


func _apply_camera_zoom() -> void:
	var vp_h: float = get_viewport().get_visible_rect().size.y
	var z: int = maxi(1, int(floor(vp_h / WORLD_VIEW_HEIGHT)))
	camera.zoom = Vector2(float(z), float(z))


func _world_to_screen(wp: Vector2) -> Vector2:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	return vp_size * 0.5 + (wp - camera.position) * camera.zoom


func _update_dynamic_blockers() -> void:
	map_data.dynamic_blockers.clear()
	var me := Vector2i(roundi(player.gx), roundi(player.gy))
	for n in npcs:
		var t := Vector2i(roundi(n.gx), roundi(n.gy))
		if t != me:
			map_data.dynamic_blockers[t] = true


func _any_overlay_open() -> bool:
	return (
		not _sleep_state.is_empty()
		or vn_overlay.active
		or pause_overlay.is_open
		or inv_overlay.is_open
		or seed_catalog_overlay.is_open
		or land_overlay.is_open
		or planting_overlay.is_open
		or quest_overlay.is_open
		or journal_overlay.is_open
		or minigame_overlay.active
		or sit_overlay.active
	)


func _is_gameplay_active() -> bool:
	return not _any_overlay_open()


func _show_banner(title_s: String, sub_s: String) -> void:
	_banner_title.text = title_s
	_banner_sub.text = sub_s
	_banner_age = 0.0
	_banner_panel.visible = true


func _start_day(first: bool = false) -> void:
	var seed_val: int = int(Game.get_var("world_seed", 20240))
	weather = GameClock.weather_for(seed_val, Game.clock.day, Game.clock.season(), Game.story.act())
	world_view.dry = Game.story.is_drought()
	world_view.lanterns_lit = Game.story.act() >= StorySystem.LENTERA
	world_view.weather = weather
	world_view.wind_strength = 2.6 if weather == "wind" else (1.7 if weather == "rain" else 1.0)
	hud.weather_label = str(GameClock.WEATHER_NAMES.get(weather, "Cerah"))
	if Game.sfx != null:
		Game.sfx.set_rain_ambient(weather == "rain")
	if weather == "rain":
		if Game.nursery != null:
			Game.nursery.water_all_rain()
		if not farm.plots.is_empty():
			farm.water_all()
			if not first:
				hud.toasts.push_toast("Hujan turun. Seluruh kebun & persemaian tersiram.")


func _check_act(new_day: bool = false) -> void:
	var next_act: int = Game.story.advance(Game.clock.day, func(qid: String) -> bool: return Game.quests.status(qid) == "done", new_day)
	if next_act < 0:
		return
	world_view.dry = Game.story.is_drought()
	world_view.lanterns_lit = next_act >= StorySystem.LENTERA
	_start_day(true)
	var pair: Array = StorySystem.ACTS[next_act]
	var head: String = str(pair[0]).to_upper()
	var nm: String = str(pair[1])
	_cutscenes.append(func() -> void:
		_show_banner(head, nm)
		vn_overlay.start_script("act_%d" % next_act)
	)
	_process_quests(Game.quests.recheck())


func _update_story(new_day: bool = false) -> void:
	var sl: StorylineSystem = Game.storyline
	var started: Dictionary = sl.begin(new_day)
	if not started.is_empty():
		hud.toasts.push_toast("Tujuan baru: " + str(started["text"]), "ui_star")
		if str(started.get("spawn", "")) == "chickens":
			Game.set_var("chickens_caught", 0)
			_spawn_loose_chickens(3)
		var intro_sc: String = str(started.get("intro", ""))
		if not intro_sc.is_empty():
			_cutscenes.append(func() -> void: vn_overlay.start_script(intro_sc))
	var cur: Dictionary = sl.current()
	if cur.is_empty():
		return
	if cur.has("at"):
		var at_d: Dictionary = cur["at"]
		var fired_key: String = "at_fired_%s" % str(cur["id"])
		# Perbaikan L-08: simpan status trigger cutscene di GameState (persisten).
		if not bool(Game.get_var(fired_key, false)):
			var ta: Array = at_d["tile"]
			if Vector2(player.gx - float(ta[0]), player.gy - float(ta[1])).length() <= float(at_d.get("r", 2.5)):
				Game.set_var(fired_key, true)
				_sync_vn_vars()
				var asc: String = str(at_d["script"])
				_cutscenes.append(func() -> void: vn_overlay.start_script(asc))
				return
	var done_b: Dictionary = sl.finish_if_done(func(qid: String) -> bool: return Game.quests.status(qid) == "done")
	if not done_b.is_empty():
		var r: Dictionary = done_b.get("reward", {})
		hud.toasts.push_toast("Kisah berlanjut...", "ui_star")
		if int(r.get("gold", 0)) > 0:
			Game.add_var("gold", int(r["gold"]))
			hud.toasts.push_toast("+%s keping" % Game.fmt_num(int(r["gold"])), "icon_coin")
		if r.has("items"):
			for it_k in (r["items"] as Dictionary).keys():
				var qty: int = int(r["items"][it_k])
				Game.inv.add(str(it_k), qty, 1)
				hud.toasts.push_toast("+%d  %s" % [qty, Game.items.item_name(str(it_k))], "icon_" + str(it_k))
		var outro_sc: String = str(done_b.get("outro", ""))
		if not outro_sc.is_empty():
			_cutscenes.append(func() -> void: vn_overlay.start_script(outro_sc))
		_update_story(false)


func _story_target_world() -> Dictionary:
	for cr in critters:
		if cr.loose:
			var best_c: CritterEntity = cr
			var best_d: float = Vector2(cr.gx - player.gx, cr.gy - player.gy).length()
			for cr2 in critters:
				if cr2.loose:
					var d2: float = Vector2(cr2.gx - player.gx, cr2.gy - player.gy).length()
					if d2 < best_d:
						best_c = cr2
						best_d = d2
			var wp_l: Vector2 = best_c.world_position()
			return {"pos": Vector2(wp_l.x, wp_l.y - 22.0), "raw": wp_l}

	var t: Dictionary = Game.storyline.target()
	if t.is_empty():
		return {}
	if str(t["type"]) == "npc":
		var nid: String = str(t["id"])
		for n in npcs:
			if n.id == nid:
				var wpn: Vector2 = n.world_position()
				return {"pos": Vector2(wpn.x, wpn.y - 46.0), "raw": wpn}
		return {}
	var tile: Vector2i = t["tile"]
	if str(t["type"]) == "script":
		var want_sc: String = str(t["script"])
		var best_dist: float = 999999.0
		for it in interactables:
			if str(it["script"]) != want_sc:
				continue
			if want_sc == "@sit" and map_data.height_at(roundi(float(it["gx"])), roundi(float(it["gy"]))) == 0:
				continue
			var d_i: float = Vector2(float(it["gx"]) - player.gx, float(it["gy"]) - player.gy).length()
			if d_i < best_dist:
				best_dist = d_i
				tile = Vector2i(roundi(float(it["gx"])), roundi(float(it["gy"])))
	var wpt: Vector2 = Iso.grid_to_world(float(tile.x), float(tile.y))
	return {"pos": Vector2(wpt.x, wpt.y - 30.0 - map_data.lift_at(float(tile.x), float(tile.y))), "raw": wpt}


func _sync_vn_vars() -> void:
	var d: DebtSystem = Game.debt
	Game.set_var("t_debt", Game.fmt_num(d.remaining()))
	Game.set_var("t_min", Game.fmt_num(d.minimum()))
	Game.set_var("t_left", Game.fmt_num(d.season_left()))
	Game.set_var("t_rate", roundi(d.rate() * 100.0))
	Game.set_var("t_days", DebtSystem.days_until_visit(Game.clock.day))
	Game.set_var("t_gold", Game.fmt_num(Game.inv.gold()))
	Game.set_var("chapter", int(Game.get_var("rings_open", 1)))
	Game.set_var("t_drought", Game.story.drought_days_left(Game.clock.day))


func _quest(event_name: String, amount: int = 1, kw: Dictionary = {}) -> void:
	_process_quests(Game.quests.notify(event_name, amount, kw))


func _process_quests(res: Dictionary) -> void:
	var completed: Array = res.get("completed", [])
	var started: Array = res.get("started", [])
	for q in completed:
		Game.sfx.play("quest")
		var rw: Dictionary = q["reward"]
		hud.toasts.push_toast("Misi selesai: " + str(q["title"]), "icon_coin")
		if int(rw.get("gold", 0)) > 0:
			Game.add_var("gold", int(rw["gold"]))
			hud.toasts.push_toast("+%s keping" % Game.fmt_num(int(rw["gold"])))
		if rw.has("items"):
			for it_k in (rw["items"] as Dictionary).keys():
				var qty: int = int(rw["items"][it_k])
				Game.inv.add(str(it_k), qty, 1)
				hud.toasts.push_toast("+%d  %s" % [qty, Game.items.item_name(str(it_k))], "icon_" + str(it_k))
		if int(rw.get("rings", 0)) > int(Game.get_var("rings_open", 1)):
			Game.set_var("rings_open", int(rw["rings"]))
			hud.toasts.push_toast("Kabut menipis. Wilayah baru bisa dijelajahi!")
		if not str(q["lesson"]).is_empty():
			Game.set_var("last_lesson", [str(q["title"]), str(q["lesson"])])
	for q in started:
		hud.toasts.push_toast("Misi baru: " + str(q["title"]))
	if not completed.is_empty():
		_check_act(false)


func _on_vn_event(event_name: String, args: Array) -> void:
	match event_name:
		"give_item":
			var item_id: String = str(args[0]) if args.size() > 0 else ""
			var qty: int = int(args[1]) if args.size() > 1 else 1
			if not item_id.is_empty():
				Game.inv.add(item_id, qty, 1)
				hud.toasts.push_toast("+%d  %s" % [qty, Game.items.item_name(item_id)], "icon_" + item_id)
		"buy_item":
			var item_id: String = str(args[0]) if args.size() > 0 else ""
			var qty: int = int(args[1]) if args.size() > 1 else 1
			var bought: bool = Game.inv.buy(item_id, qty)
			Game.set_var("buy_ok", bought)
			if bought:
				Game.sfx.play("coin")
				hud.toasts.push_toast("+%d  %s" % [qty, Game.items.item_name(item_id)], "icon_" + item_id)
			else:
				Game.sfx.play("error")
		"sell_all":
			var drought_b: float = StorySystem.DROUGHT_PRICE_BONUS if Game.story.is_drought() else 0.0
			var shared_b: float = SHARE_PRICE_BONUS if bool(Game.get_var("shared_water", false)) else 0.0
			var res: Dictionary = Game.inv.sell_all_produce(drought_b, shared_b)
			var total: int = int(res["total"])
			if int(res["drought_bonus"]) > 0:
				hud.toasts.push_toast("Kemarau: harga naik, +%d keping" % int(res["drought_bonus"]))
			if int(res["shared_bonus"]) > 0:
				hud.toasts.push_toast("Harga sahabat: +%d keping" % int(res["shared_bonus"]))
			Game.set_var("last_sale", total)
			if total > 0:
				Game.sfx.play("coin")
				_quest("earn", total)
				hud.toasts.push_toast("Terjual! +%d keping" % total, "icon_coin")
			else:
				hud.toasts.push_toast("Belum ada hasil panen untuk dijual")
		"sleep":
			_begin_sleep(false)
		"pay_debt":
			var mode: String = str(args[0]) if args.size() > 0 else "min"
			var d: DebtSystem = Game.debt
			var want: int = DebtSystem.INSTALLMENT if mode == "min" else (1000 if mode == "big" else d.remaining())
			want = mini(want, d.remaining())
			var can_pay: bool = d.remaining() > 0 and (Game.inv.gold() >= want if mode != "max" else Game.inv.gold() > 0)
			var paid: int = d.pay(want) if can_pay else 0
			Game.set_var("pay_ok", paid > 0)
			Game.set_var("pay_amount", Game.fmt_num(paid))
			if paid > 0:
				Game.sfx.play("coin")
				hud.toasts.push_toast("Utang dibayar %s keping" % Game.fmt_num(paid), "icon_coin")
			else:
				Game.sfx.play("error")
			_sync_vn_vars()
			_process_quests(Game.quests.recheck())
		"open_quests":
			_want_quests = true
		"open_seed_shop":
			_want_seed_shop = true
		"refill_water":
			var before_w: int = Game.water_supply()
			var after_w: int = Game.add_water(50)
			if after_w > before_w:
				Game.sfx.play("water")
				hud.toasts.push_toast("Stok air diisi dari sumur (+%d -> %d/100)" % [after_w - before_w, after_w], "icon_can")
			else:
				hud.toasts.push_toast("Stok air sudah penuh (100/100).", "icon_can")
		"memory":
			var mname: String = str(args[0]) if args.size() > 0 else ""
			if Game.story.remember(mname):
				var n: int = int(Game.get_var("memories", 0))
				hud.toasts.push_toast("Kenangan Sekar ditemukan (%d/5)" % n)
				_quest("memory", 1, {"memory_id": mname})
		"take_produce":
			var need: int = int(args[0]) if args.size() > 0 else 5
			var produce: Array[Dictionary] = Game.items.produce_defs()
			produce.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["sell"]) < int(b["sell"]))
			var have_total: int = 0
			for p in produce:
				have_total += Game.inv.count(p["id"])
			if have_total >= need:
				var left: int = need
				for p in produce:
					var take: int = mini(left, Game.inv.count(p["id"]))
					if take > 0:
						Game.inv.remove(p["id"], take)
						left -= take
				Game.set_var("gave_ok", true)
				hud.toasts.push_toast("Kau menyerahkan %d hasil panen" % need)
			else:
				Game.set_var("gave_ok", false)


func _on_vn_finished(_sc_name: String) -> void:
	if not _active_talk_beat.is_empty():
		var b: Dictionary = _active_talk_beat
		_active_talk_beat = {}
		if bool((b.get("done", {}) as Dictionary).get("talk", false)):
			Game.storyline.talked(str(b["id"]))


func save_game(auto: bool = false) -> bool:
	var snapshot: Dictionary = {
		"state": Game.state,
		"clock": Game.clock.to_dict(),
		"farm": farm.to_dict(),
		"world": map_data.to_dict(),
		"player": [snappedf(player.gx, 0.01), snappedf(player.gy, 0.01)],
	}
	var ok: bool = Game.saves.save_data(snapshot)
	hud.toasts.push_toast(("Tersimpan otomatis" if auto else "Permainan tersimpan") if ok else "Gagal menyimpan permainan")
	return ok


func _tick_living_world(dt: float, running_player: bool) -> void:
	var ppos := Vector2(player.gx, player.gy)
	for n in npcs:
		n.update(dt, map_data, Game.clock.minutes, ppos)
	_update_dynamic_blockers()
	var ctx: Dictionary = {
		"px": player.gx,
		"py": player.gy,
		"night": Game.clock.night_factor(),
		"raining": weather == "rain",
		"running": running_player,
	}
	for cr in critters:
		cr.update(dt, map_data, ctx)
	for it in interactables:
		if it["npc"] != null:
			var ne: NPCEntity = it["npc"]
			it["gx"] = ne.gx
			it["gy"] = ne.gy
		elif it["owner_critter"] != null:
			var ce: CritterEntity = it["owner_critter"]
			it["gx"] = ce.gx
			it["gy"] = ce.gy


func _process(dt: float) -> void:
	_time += dt
	_apply_camera_zoom()
	world_view.night_amount = Game.clock.night_factor()
	world_view.current_tint = GameClock.world_tint(Game.clock.tint(), Game.clock.season(), weather, Game.story.is_drought())
	world_view.camera_center = camera.position
	world_view.view_size = get_viewport().get_visible_rect().size / camera.zoom
	var here_ch: Dictionary = map_data.chunk_at(roundi(player.gx), roundi(player.gy))
	var here_biome: String = str(here_ch.get("biome", "home"))
	world_view.fireflies_strength = 1.0 if (here_biome == "forest" or here_biome == "falls" or here_biome == "pond") else 0.35
	world_view.tick(dt, Game.clock.minutes)
	for fp in world_view.foam_points:
		if _rng.randf() < 0.18:
			world_view.burst(fp.x + _rng.randf_range(-6.0, 6.0), fp.y, Color(0.86, 0.95, 1.0), 2, 14.0, 0.5, 20.0)
	_atmo_draw.queue_redraw()
	_update_floaters(dt)

	if not _is_gameplay_active():
		hud.set_plot_info("", "", false)
	if not _sleep_state.is_empty():
		_update_sleep(dt)
		hud.refresh(dt, Game.clock, Game.inv.gold(), int(Game.get_var("energy", 100)), Game.ENERGY_MAX, Game.inv, false)
		tracker.refresh(dt, false, Vector2.ZERO, false, 0)
		_prompt_panel.visible = false
		return

	# Perbaikan L-07: saat duduk sejenak, sembunyikan HUD/banner & waktu 8x + NPC/hewan tetap hidup.
	if sit_overlay.active:
		hud.visible = false
		tracker.visible = false
		_banner_layer.visible = false
		_prompt_panel.visible = false
		if Game.clock.minutes < GameClock.DAY_END - 40.0:
			Game.clock.update(dt * SIT_TIME_SPEED)
		_tick_living_world(dt, false)
		var t_sit: float = 1.0 - exp(-3.0 * dt)
		_cam_pos = _cam_pos.lerp(player.world_position(), t_sit)
		camera.position = Vector2(roundf(_cam_pos.x), roundf(_cam_pos.y))
		return
	hud.visible = true
	tracker.visible = true
	_banner_layer.visible = true

	var active: bool = _is_gameplay_active()
	if active:
		if not _cutscenes.is_empty():
			var cs: Callable = _cutscenes.pop_front()
			cs.call()
			return
		if _want_quests:
			_want_quests = false
			_sync_vn_vars()
			quest_overlay.open()
			return
		if _want_seed_shop:
			_want_seed_shop = false
			var cur_entry: Dictionary = hotbar[selected_slot]
			var init_c: String = str(cur_entry.get("crop", "")) if str(cur_entry.get("kind", "")) == "seed" else ""
			seed_catalog_overlay.open(true, init_c)
			return
		if Game.clock.update(dt):
			_begin_sleep(true)
		if not _intro_banner_done and bool(Game.get_var("intro_done", false)):
			_intro_banner_done = true
			_show_banner(map_data.map_name.to_upper(), Game.clock.date_label())

		var move_vec := Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
		)
		var running: bool = Input.is_action_pressed("run")
		player.update(dt, move_vec, running, map_data, false)
		_update_pending_action(move_vec)
		if player.moving:
			_step_sfx_t -= dt
			if _step_sfx_t <= 0.0:
				_step_sfx_t = 0.20 if (running or player.path.size() >= 4) else 0.28
				Game.sfx.play("step", -10.0)
		else:
			_step_sfx_t = 0.0
		_update_world_reveal(dt)
		_tick_living_world(dt, player.moving and (running or player.path.size() >= 4))
		_update_story(false)
		_update_cursor_tile()
		_focus_it = _nearest_interactable()
	else:
		_cancel_auto_move()
		player.update(dt, Vector2.ZERO, false, map_data, true)
		_focus_it = {}

	if _banner_age >= 0.0:
		_banner_age += dt
		if _banner_age >= 4.0:
			_banner_age = -1.0
			_banner_panel.visible = false
		else:
			var drop: float = WorldView._ease_out_back(_banner_age / 0.7) if _banner_age < 3.2 else (1.0 - WorldView._ease_out_cubic((_banner_age - 3.2) / 0.8))
			_banner_panel.offset_top = -130.0 + drop * 150.0
			_banner_panel.offset_bottom = _banner_panel.offset_top + 116.0

	var t_cam: float = 1.0 - exp(-Game.CAMERA_SMOOTHING * dt)
	_cam_pos = _cam_pos.lerp(player.world_position(), t_cam)
	camera.position = Vector2(roundf(_cam_pos.x), roundf(_cam_pos.y))

	_update_prompt_bubble()
	var stgt: Dictionary = _story_target_world()
	var has_tgt: bool = not stgt.is_empty()
	var tgt_sc: Vector2 = _world_to_screen(stgt["pos"]) if has_tgt else Vector2.ZERO
	var steps_n: int = 0
	if has_tgt:
		var pp: Vector2 = player.world_position()
		var raw_t: Vector2 = stgt["raw"]
		steps_n = int(Vector2(raw_t.x - pp.x, (raw_t.y - pp.y) * 2.0).length() / 16.0)
	tracker.refresh(dt, active, tgt_sc, has_tgt, steps_n)
	hud.refresh(dt, Game.clock, Game.inv.gold(), int(Game.get_var("energy", 100)), Game.ENERGY_MAX, Game.inv, active)


func _cancel_auto_move() -> void:
	if player != null:
		player.clear_path()
	_pending_action.clear()


func _find_clicked_interactable(screen_pos: Vector2, tile: Vector2i) -> Dictionary:
	if _prompt_panel.visible and _prompt_panel.get_global_rect().has_point(screen_pos) and not _focus_it.is_empty():
		return _focus_it
	var best: Dictionary = {}
	var best_d: float = 999999.0
	for it in interactables:
		if it["owner_critter"] != null and (it["owner_critter"] as CritterEntity).hidden:
			continue
		var ix: float = float(it["gx"])
		var iy: float = float(it["gy"])
		var wp: Vector2 = Iso.grid_to_world(ix, iy)
		wp.y -= 14.0 + map_data.lift_at(ix, iy)
		var sp_d: float = screen_pos.distance_to(_world_to_screen(wp))
		var same_tile: bool = (Vector2i(roundi(ix), roundi(iy)) == tile)
		if sp_d <= 28.0 or same_tile:
			var score: float = sp_d if not same_tile else minf(sp_d, 10.0)
			if score < best_d:
				best = it
				best_d = score
	return best


func _handle_world_click(screen_pos: Vector2, force_move_only: bool) -> void:
	var tile: Vector2i = _mouse_to_tile(screen_pos)
	if not map_data.in_bounds(tile.x, tile.y):
		return
	var start_t := Vector2i(roundi(player.gx), roundi(player.gy))
	var my_lvl: int = map_data.height_at(start_t.x, start_t.y)

	if not force_move_only:
		var clicked_it: Dictionary = _find_clicked_interactable(screen_pos, tile)
		if not clicked_it.is_empty():
			var it_x: float = float(clicked_it["gx"])
			var it_y: float = float(clicked_it["gy"])
			var it_dist: float = Vector2(it_x - player.gx, it_y - player.gy).length()
			var same_lvl: bool = (map_data.height_at(roundi(it_x), roundi(it_y)) == my_lvl)
			if it_dist < Game.INTERACT_RADIUS and same_lvl:
				_cancel_auto_move()
				_interact(clicked_it)
				return
			var p_it: Array[Vector2i] = GridPathfind.find_player_path_near(map_data, start_t, Vector2i(roundi(it_x), roundi(it_y)), 2)
			if not p_it.is_empty():
				player.set_path(p_it)
				_pending_action = {"type": "interact", "target": clicked_it}
				return

		if farm.is_farmable(tile.x, tile.y):
			var entry: Dictionary = hotbar[selected_slot]
			var ek_clk: String = str(entry["kind"])
			var var_id: String = str(entry.get("variety", Game.get_active_variety(str(entry["crop"])))) if (ek_clk == "seed" or ek_clk == "seedling") else "reguler"
			var can_act: bool = farm.is_ripe(tile.x, tile.y) or farm.preview(Game.inv, entry["kind"], entry["crop"], tile.x, tile.y, var_id, Game.planting_config()) == "ok"
			if can_act:
				if Vector2(tile.x - player.gx, tile.y - player.gy).length() <= Game.TOOL_REACH:
					_cancel_auto_move()
					_use_tool_at(tile)
					return
				var p_farm: Array[Vector2i] = GridPathfind.find_player_path_near(map_data, start_t, tile, 1)
				if not p_farm.is_empty():
					player.set_path(p_farm)
					_pending_action = {"type": "farm", "tile": tile}
					return

	var p_move: Array[Vector2i] = GridPathfind.find_player_path_near(map_data, start_t, tile, 2)
	if not p_move.is_empty():
		player.set_path(p_move)
		_pending_action.clear()


func _update_pending_action(move_vec: Vector2) -> void:
	if _pending_action.is_empty():
		return
	if move_vec != Vector2.ZERO:
		_pending_action.clear()
		return
	var ptype: String = str(_pending_action.get("type", ""))
	if ptype == "interact":
		var tgt: Dictionary = _pending_action["target"]
		var tx: float = float(tgt["gx"])
		var ty: float = float(tgt["gy"])
		var d: float = Vector2(tx - player.gx, ty - player.gy).length()
		var same_lvl: bool = (map_data.height_at(roundi(tx), roundi(ty)) == map_data.height_at(roundi(player.gx), roundi(player.gy)))
		if d < Game.INTERACT_RADIUS and same_lvl:
			_cancel_auto_move()
			_interact(tgt)
		elif not player.has_path():
			_pending_action.clear()
	elif ptype == "farm":
		var ft: Vector2i = _pending_action["tile"]
		if Vector2(ft.x - player.gx, ft.y - player.gy).length() <= Game.TOOL_REACH:
			_cancel_auto_move()
			_use_tool_at(ft)
		elif not player.has_path():
			_pending_action.clear()


func _update_world_reveal(dt: float) -> void:
	var res: Dictionary = map_data.update_reveal(player.gx, player.gy, dt, int(Game.get_var("rings_open", 1)))
	for ch in res["started"]:
		_spawn_entities(ch["entities"])
		var seen_key: String = "seen_%s" % str(ch["biome"])
		if not bool(Game.get_var(seen_key, false)):
			Game.set_var(seen_key, true)
			hud.toasts.push_toast("Wilayah baru: " + str(ch["name"]), "icon_coin" if str(ch["biome"]) == "fields" else "")
		_quest("discover", 1, {"biome": str(ch["biome"])})
	if bool(res["locked"]) and (_time - _fog_toast_t) > 12.0:
		_fog_toast_t = _time
		hud.toasts.push_toast("Kabut tebal menghalangi jalan. Selesaikan misi di papan desa.")


func _on_hud_quick_action(action_name: String) -> void:
	if not _is_gameplay_active():
		return
	Game.sfx.play("click")
	match action_name:
		"inventory":
			inv_overlay.open(Game.inv)
		"seed_catalog":
			var cur_e: Dictionary = hotbar[selected_slot]
			var init_c: String = str(cur_e.get("crop", "")) if (str(cur_e.get("kind", "")) in ["seed", "seedling"]) else ""
			seed_catalog_overlay.open(false, init_c)
		"land_panel":
			land_overlay.open(farm, LandManagementOverlay.TAB_OVERVIEW, _front_tile())
		"planting_panel":
			var cur_ep: Dictionary = hotbar[selected_slot]
			var pc_crop: String = str(cur_ep.get("crop", "")) if (str(cur_ep.get("kind", "")) in ["seed", "seedling"]) else ""
			var pc_var: String = str(cur_ep.get("variety", "")) if (str(cur_ep.get("kind", "")) in ["seed", "seedling"]) else ""
			planting_overlay.open(farm, PlantingTechniquesOverlay.TAB_NURSERY, _front_tile(), pc_crop, pc_var)
		"planting_config":
			var cur_ec: Dictionary = hotbar[selected_slot]
			var cc_crop: String = str(cur_ec.get("crop", "")) if (str(cur_ec.get("kind", "")) in ["seed", "seedling"]) else ""
			var cc_var: String = str(cur_ec.get("variety", "")) if (str(cur_ec.get("kind", "")) in ["seed", "seedling"]) else ""
			planting_overlay.open(farm, PlantingTechniquesOverlay.TAB_TECHNIQUE, _front_tile(), cc_crop, cc_var)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("inventory"):
		if inv_overlay != null and inv_overlay.is_open:
			inv_overlay.close()
			get_viewport().set_input_as_handled()
			return
		elif _is_gameplay_active():
			inv_overlay.open(Game.inv)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("planting_panel"):
		if planting_overlay != null and planting_overlay.is_open:
			planting_overlay.close()
			get_viewport().set_input_as_handled()
			return
		elif _is_gameplay_active():
			var ce_t: Dictionary = hotbar[selected_slot]
			var tc: String = str(ce_t.get("crop", "")) if (str(ce_t.get("kind", "")) in ["seed", "seedling"]) else ""
			var tv: String = str(ce_t.get("variety", "")) if (str(ce_t.get("kind", "")) in ["seed", "seedling"]) else ""
			planting_overlay.open(farm, PlantingTechniquesOverlay.TAB_NURSERY, _front_tile(), tc, tv)
			get_viewport().set_input_as_handled()
			return
	if not _is_gameplay_active():
		return
	if event.is_action_pressed("seed_catalog"):
		var cur_e: Dictionary = hotbar[selected_slot]
		var init_c: String = str(cur_e.get("crop", "")) if (str(cur_e.get("kind", "")) in ["seed", "seedling"]) else ""
		seed_catalog_overlay.open(false, init_c)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("land_panel"):
		land_overlay.open(farm, LandManagementOverlay.TAB_OVERVIEW, _front_tile())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quests"):
		_sync_vn_vars()
		quest_overlay.open()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal"):
		journal_overlay.open()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_gameplay_active():
		return
	if event is InputEventMouseMotion:
		_last_mouse_pos = event.position
		_last_mouse_time = _time
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			selected_slot = (selected_slot - 1 + hotbar.size()) % hotbar.size()
			hud.set_selected(selected_slot)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			selected_slot = (selected_slot + 1) % hotbar.size()
			hud.set_selected(selected_slot)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			Game.last_mouse_down = event.pressed
			if event.pressed and not hud.is_mouse_over_ui(event.position):
				_last_mouse_pos = event.position
				_last_mouse_time = _time
				_handle_world_click(event.position, false)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if not hud.is_mouse_over_ui(event.position):
				_last_mouse_pos = event.position
				_last_mouse_time = _time
				_handle_world_click(event.position, true)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var idx: int = event.keycode - KEY_1
			if idx < hotbar.size():
				selected_slot = idx
				hud.set_selected(selected_slot)
				return

	if event.is_action_pressed("cancel"):
		pause_overlay.open()
	elif event.is_action_pressed("cycle_variety"):
		var ce: Dictionary = hotbar[selected_slot]
		var ck: String = str(ce.get("kind", ""))
		if (ck == "seed" or ck == "seedling") and selected_slot >= 2:
			var cid: String = str(ce["crop"])
			var cur_v: String = str(ce.get("variety", Game.get_active_variety(cid)))
			var idx_v: int = SeedCatalog.VARIETY_ORDER.find(cur_v)
			var nxt_v: String = SeedCatalog.VARIETY_ORDER[(idx_v + 1) % SeedCatalog.VARIETY_ORDER.size()]
			var nxt_sid: String = SeedCatalog.seedling_id_for(cid, nxt_v) if ck == "seedling" else SeedCatalog.seed_id_for(cid, nxt_v)
			Game.set_hotbar_slot(selected_slot - 2, nxt_sid)
			Game.sfx.play("click")
			var se_n: Dictionary = Game.seeds.get_entry_for(cid, nxt_v)
			var st_n: int = Game.inv.count(nxt_sid)
			var pref_v: String = "Bibit " if ck == "seedling" else ""
			hud.toasts.push_toast("%s%s: %s (Grade %s) — Stok: %d" % [pref_v, str(se_n["commodity_name"]), str(se_n["variety_name"]), str(se_n["grade"]), st_n])
	elif event.is_action_pressed("save_game"):
		save_game(false)
	elif event.is_action_pressed("interact") and not _focus_it.is_empty():
		_interact(_focus_it)
	elif event.is_action_pressed("use_tool") and not player.is_acting():
		_use_tool_at(_front_tile())


func _mouse_to_tile(screen_pos: Vector2) -> Vector2i:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var world_pt: Vector2 = camera.position + (screen_pos - vp_size * 0.5) / camera.zoom
	for lvl in range(Iso.MAX_LEVEL, -1, -1):
		var g: Vector2 = Iso.world_to_grid(world_pt.x, world_pt.y + float(lvl) * Iso.LEVEL_PX)
		var cand := Vector2i(roundi(g.x), roundi(g.y))
		if map_data.in_bounds(cand.x, cand.y) and map_data.height_at(cand.x, cand.y) == lvl:
			return cand
	var g0: Vector2 = Iso.world_to_grid(world_pt.x, world_pt.y)
	return Vector2i(roundi(g0.x), roundi(g0.y))


func _front_tile() -> Vector2i:
	var fp: Vector2 = player.front_world_point()
	var g: Vector2 = Iso.world_to_grid(fp.x, fp.y)
	return Vector2i(roundi(g.x), roundi(g.y))


func _update_cursor_tile() -> void:
	var use_mouse: bool = (_time - _last_mouse_time) < MOUSE_IDLE_SECONDS and not hud.is_mouse_over_ui(_last_mouse_pos)
	var tile: Vector2i = _mouse_to_tile(_last_mouse_pos) if use_mouse else _front_tile()
	if not map_data.in_bounds(tile.x, tile.y):
		world_view.cursor_tile = {}
		return
	var entry: Dictionary = hotbar[selected_slot]
	var ek: String = str(entry["kind"])
	var var_id: String = str(entry.get("variety", Game.get_active_variety(str(entry["crop"])))) if (ek == "seed" or ek == "seedling") else "reguler"
	var mode: String = farm.preview(Game.inv, entry["kind"], entry["crop"], tile.x, tile.y, var_id, Game.planting_config())
	var dist: float = Vector2(tile.x - player.gx, tile.y - player.gy).length()
	if dist > Game.TOOL_REACH and mode != "info":
		mode = "bad"
	world_view.cursor_tile = {"x": tile.x, "y": tile.y, "mode": mode}
	_update_plot_info_panel(tile, entry, var_id)


func _update_plot_info_panel(tile: Vector2i, entry: Dictionary, var_id: String) -> void:
	if not map_data.in_bounds(tile.x, tile.y) or not farm.is_farmable(tile.x, tile.y):
		hud.set_plot_info("", "", false)
		return
	var s_type: String = FarmField.soil_type_at(tile.x, tile.y)
	var s_name: String = Game.seeds.soil_name(s_type)
	var ek: String = str(entry["kind"])
	if not farm.plots.has(tile):
		var body_e: String = "Belum dicangkul. Air: %d/100" % Game.water_supply()
		if ek == "seed" or ek == "seedling":
			var cid_e: String = str(entry["crop"])
			var s_su: Dictionary = Game.seeds.soil_suitability(cid_e, s_type)
			var m_su: Dictionary = Game.seeds.season_suitability(cid_e, Game.clock.season())
			body_e += "\nTanah: %s | Musim: %s" % [str(s_su["label"]), str(m_su["label"])]
		hud.set_plot_info(s_name, body_e, true)
		return

	var pl: Dictionary = farm.plots[tile]
	var fert: int = int(pl.get("soil_fertility", Game.seeds.soil_base_fertility(s_type)))
	var till_st: int = int(pl.get("till_stage", 1))
	var moist: int = int(pl.get("moisture", FarmField.default_moisture_for(s_type)))
	var ph: float = float(pl.get("soil_ph", FarmField.default_ph_for(s_type)))
	var n_v: int = int(pl.get("nut_n", fert))
	var p_v: int = int(pl.get("nut_p", fert))
	var k_v: int = int(pl.get("nut_k", fert))
	var title_s: String = "%s • Lv.%d (%d%%)" % [s_name, till_st, fert]
	var lines: Array[String] = []
	lines.append("NPK %d/%d/%d | pH %.1f (%s)" % [n_v, p_v, k_v, ph, FarmField.ph_status(ph)])
	lines.append("Lembap %d%% | Stok air %d/100" % [moist, Game.water_supply()])
	var tags: Array[String] = []
	if farm.is_irrigated_tile(tile):
		tags.append("Irig+")
	if farm.is_drained_tile(tile):
		tags.append("Drain+")
	if int(pl.get("mulch_days", 0)) > 0:
		tags.append("Mulsa %dh" % int(pl["mulch_days"]))
	if not tags.is_empty():
		lines.append("Sarana: " + " · ".join(tags))
	if pl["crop"] != null:
		var cid_p: String = str(pl["crop"])
		var vid_p: String = str(pl.get("variety", "reguler"))
		var se_p: Dictionary = Game.seeds.get_entry_for(cid_p, vid_p)
		var wl: int = int(pl.get("water_level", 1 if bool(pl["watered"]) else 0))
		var wn: int = farm.water_need_for(pl)
		var csys_p: Dictionary = farm.cropping_system_at(tile, str(Game.planting_config()["pattern"]))
		var m_short: String = "Pindah" if str(pl.get("method", "direct")) == "transplant" else "Langsung"
		lines.append("%s %s | Siram %d/%d" % [str(se_p.get("commodity_name", cid_p)), str(se_p.get("variety_name", vid_p)), wl, wn])
		lines.append("%s • %s/%s • %db • %s" % [
			m_short,
			PlantingTechniques.spacing_label(str(pl.get("spacing", "sedang"))),
			PlantingTechniques.depth_label(str(pl.get("depth", "sedang"))),
			int(pl.get("seed_count", 1)),
			str(csys_p["label"]),
		])
		if farm.is_ripe(tile.x, tile.y):
			lines.append("Siap dipanen!")
	elif ek == "seed" or ek == "seedling":
		var cid_s: String = str(entry["crop"])
		var s_su2: Dictionary = Game.seeds.soil_suitability(cid_s, s_type)
		var m_su2: Dictionary = Game.seeds.season_suitability(cid_s, Game.clock.season())
		var fit_p: Dictionary = PlantingTechniques.evaluate_fit(Game.planting_config(), "transplant" if ek == "seedling" else "direct", cid_s, var_id, pl, tile, Game.clock.season(), Game.story.is_drought(), Game.seeds)
		lines.append("Cocok: %s / %s" % [str(s_su2["label"]), str(m_su2["label"])])
		lines.append("Teknik: %s (%d%% tumbuh)" % [str(fit_p["label"]), int(fit_p["germ_preview_pct"])])
	var warns: Array[String] = []
	var st_s: String = str(pl.get("status", ""))
	if st_s == "pest":
		warns.append("HAMA!")
	elif st_s == "disease":
		warns.append("PENYAKIT!")
	if int(pl.get("weed_level", 0)) > 0:
		warns.append("Gulma Lv.%d (%d/3h)" % [int(pl["weed_level"]), int(pl.get("weed_days", 0))])
	if moist > 85 and not farm.is_drained_tile(tile):
		warns.append("GENANG (%d/3h)" % int(pl.get("waterlog_days", 0)))
	if int(pl.get("stress_days", 0)) > 0:
		warns.append("Stres %d/2h" % int(pl["stress_days"]))
	if bool(pl.get("transplant_shock", false)):
		warns.append("SyokPindah")
	if bool(pl.get("forked_root", false)):
		warns.append("UmbiCabang")
	if int(pl.get("repeat_count", 0)) >= 2:
		warns.append("Monokultur!")
	if not warns.is_empty():
		lines.append(" ".join(warns))
	hud.set_plot_info(title_s, "\n".join(lines), true)


func _tool_cost(tool_kind: String, x: int, y: int) -> int:
	if farm.is_ripe(x, y):
		return 0
	var key := Vector2i(x, y)
	if farm.plots.has(key) and not str(farm.plots[key].get("status", "")).is_empty() and (tool_kind == "hoe" or tool_kind == "can"):
		return 2
	if tool_kind in ["fertilizer", "lime", "mulch", "irrigation", "drainage"]:
		return 1
	var extra: int = StorySystem.DROUGHT_WATER_COST if (tool_kind == "can" and Game.story.is_drought()) else 0
	if extra > 0 and bool(Game.get_var("shared_water", false)):
		extra += 1
	return int(Game.ENERGY_COST.get(tool_kind, 0)) + extra


func _use_tool_at(tile: Vector2i) -> void:
	if not map_data.in_bounds(tile.x, tile.y):
		return
	if Vector2(tile.x - player.gx, tile.y - player.gy).length() > Game.TOOL_REACH:
		hud.toasts.push_toast("Terlalu jauh untuk dijangkau")
		return
	if farm.is_ripe(tile.x, tile.y):
		_begin_harvest(tile.x, tile.y)
		return
	var entry: Dictionary = hotbar[selected_slot]
	var ek: String = str(entry["kind"])
	var var_id: String = str(entry.get("variety", Game.get_active_variety(str(entry["crop"])))) if (ek == "seed" or ek == "seedling") else "reguler"
	var pcfg: Dictionary = Game.planting_config()
	var cost: int = _tool_cost(ek, tile.x, tile.y)
	var cur_energy: int = int(Game.get_var("energy", Game.ENERGY_MAX))
	var preview_ok: bool = farm.preview(Game.inv, ek, entry["crop"], tile.x, tile.y, var_id, pcfg) == "ok"
	if cost > 0 and preview_ok and cur_energy < cost:
		Game.sfx.play("error")
		hud.shake_energy()
		hud.toasts.push_toast("Terlalu lelah. Tidurlah dulu.", "icon_energy")
		return
	var is_treating: bool = farm.plots.has(tile) and not str(farm.plots[tile].get("status", "")).is_empty()
	var wcost: int = (4 if Game.story.is_drought() else 2) if (ek == "can" and not is_treating) else 0
	if wcost > 0 and preview_ok and Game.water_supply() < wcost:
		Game.sfx.play("error")
		hud.toasts.push_toast("Stok air habis! Ambil di sumur desa atau panel Lahan (L).", "icon_can")
		return
	var res: Dictionary = farm.use_tool(Game.inv, ek, entry["crop"], tile.x, tile.y, var_id, pcfg)
	if not bool(res["ok"]):
		var msg: String = str(res["message"])
		if ek == "seed" and msg.begins_with("Benihnya habis"):
			var se_m: Dictionary = Game.seeds.get_entry_for(str(entry["crop"]), var_id)
			if not se_m.is_empty():
				msg = "Benih %s %s habis! Tekan V ganti variasi atau B katalog." % [str(se_m["commodity_name"]), str(se_m["variety_name"])]
		if not msg.is_empty():
			Game.sfx.play("error")
			hud.toasts.push_toast(msg)
		return
	var kind: String = str(res["kind"])
	if kind == "water" and wcost > 0:
		Game.use_water(wcost)
	if kind == "treat":
		Game.sfx.play("pet")
		hud.toasts.push_toast(str(res["message"]), "ui_star")
	elif kind == "loosen":
		Game.sfx.play("till")
		hud.toasts.push_toast(str(res["message"]), "icon_hoe")
	elif kind == "clear_weed":
		Game.sfx.play("till")
		hud.toasts.push_toast(str(res["message"]), "icon_hoe")
	elif kind == "fertilize":
		Game.sfx.play("plant")
		hud.toasts.push_toast(str(res["message"]), "icon_fertilizer")
	elif kind == "lime":
		Game.sfx.play("plant")
		hud.toasts.push_toast(str(res["message"]), "icon_lime")
	elif kind == "mulch":
		Game.sfx.play("plant")
		hud.toasts.push_toast(str(res["message"]), "icon_mulch")
	elif kind == "irrigation":
		Game.sfx.play("water")
		hud.toasts.push_toast(str(res["message"]), "icon_irrigation")
	elif kind == "drainage":
		Game.sfx.play("water")
		hud.toasts.push_toast(str(res["message"]), "icon_drainage")
	elif kind == "transplant":
		Game.sfx.play("plant")
		Game.journal.unlock(["transplant_first"])
		if str(res.get("rotation_kind", "")) == "class":
			Game.journal.unlock(["rotation_class_first"])
		hud.toasts.push_toast(str(res["message"]), "icon_planting")
	else:
		Game.sfx.play(kind)
		if kind == "plant":
			if str(res.get("rotation_kind", "")) == "class":
				Game.journal.unlock(["rotation_class_first"])
			if not str(res.get("message", "")).is_empty():
				hud.toasts.push_toast(str(res["message"]), "ui_star" if bool(res.get("rotated", false)) else "")
	if kind == "till" or kind == "loosen" or kind == "water" or kind == "plant" or kind == "transplant":
		_quest("action", 1, {"kind": "till" if kind == "loosen" else ("plant" if kind == "transplant" else kind)})
	var wp: Vector2 = Iso.grid_to_world(float(tile.x), float(tile.y))
	player.face_toward(wp.x, wp.y)
	player.start_action(str(entry["icon"]) if (kind in ["till", "loosen", "clear_weed", "water"]) else "")
	var pcol: Color = PARTICLE_COLORS.get(kind, Color(0.58, 0.78, 0.34))
	if kind == "lime":
		pcol = Color(0.88, 0.92, 0.96)
	elif kind == "mulch":
		pcol = Color(0.88, 0.72, 0.34)
	elif kind == "irrigation" or kind == "drainage":
		pcol = Color(0.42, 0.78, 0.98)
	elif kind == "clear_weed":
		pcol = Color(0.42, 0.74, 0.28)
	elif kind == "loosen":
		pcol = Color(0.40, 0.26, 0.16)
	elif kind == "treat":
		pcol = Color(0.65, 0.95, 0.55)
	elif kind == "transplant":
		pcol = Color(0.46, 0.88, 0.42)
	world_view.burst(wp.x, wp.y, pcol, 10, 26.0, 0.55, 18.0 if kind != "water" else 6.0)
	if cost > 0:
		Game.set_var("energy", maxi(0, cur_energy - cost))


func _begin_harvest(x: int, y: int) -> void:
	var plot: Dictionary = farm.plots[Vector2i(x, y)]
	var crop: String = str(plot["crop"])
	var blk: Array[Vector2i] = [] if Input.is_action_pressed("run") else farm.find_block(x, y)
	var tiles: Array = [Vector2i(x, y)] if blk.is_empty() else blk
	var is_block: bool = not blk.is_empty()
	var mastered: bool = (
		int(Game.get_var("mastery_" + crop, 0)) >= Game.MASTERY_STREAK
		and str(Game.get_var("mini_mode", "skip")) == "skip"
		and not Input.is_action_pressed("skip_vn")
	)
	if mastered:
		_finish_harvest(tiles, crop, {"stars": 3, "bonus": is_block}, true)
		return
	minigame_overlay.start_minigame(crop, tiles, is_block, _rng.randi_range(0, 65535))


func _on_minigame_completed(delivered: bool, result: Dictionary, tiles: Array, crop: String) -> void:
	if delivered:
		_finish_harvest(tiles, crop, result, false)


func _finish_harvest(tiles: Array, crop: String, res: Dictionary, instant: bool) -> void:
	var cdef: Dictionary = farm.crops[crop]
	var stars: int = int(res.get("stars", 1))
	var bonus: bool = bool(res.get("bonus", false))
	var got: int = 0
	var max_eff_stars: int = stars
	var saw_intercrop: bool = false
	var day_seed: int = int(Game.get_var("world_seed", 20240)) * 97 + Game.clock.day
	for tv in tiles:
		var t: Vector2i = tv
		var roll_s: int = (day_seed * 73856093) ^ (t.x * 19349663) ^ (t.y * 83492791)
		var hr: Dictionary = farm.harvest(t.x, t.y, roll_s)
		if not bool(hr["ok"]):
			continue
		var it_nm: String = str(hr["item"])
		var var_id: String = str(hr.get("variety", "reguler"))
		var qty: int = maxi(1, int(hr.get("yield", 1)))
		var eff_stars: int = Game.seeds.apply_variety_quality(var_id, stars)
		var ic_bonus: int = int(hr.get("intercrop_star_bonus", 0))
		if ic_bonus > 0:
			eff_stars = clampi(eff_stars + ic_bonus, 1, 3)
			saw_intercrop = true
		elif str(hr.get("cropping_kind", "")).begins_with("intercrop"):
			saw_intercrop = true
		if bool(hr.get("afflicted", false)):
			eff_stars = maxi(1, eff_stars - 1)
		if bool(hr.get("stressed", false)):
			eff_stars = maxi(1, eff_stars - 1)
		max_eff_stars = maxi(max_eff_stars, eff_stars)
		Game.inv.add(it_nm, qty, eff_stars)
		got += qty
		var wp: Vector2 = Iso.grid_to_world(float(t.x), float(t.y))
		world_view.burst(wp.x, wp.y, PARTICLE_COLORS["harvest"], 14, 26.0, 0.55, 18.0)
		_floaters.append([wp.x, wp.y - 18.0, "+%d" % qty, "icon_" + it_nm, 0.0, UITheme.GOLD])
	if got == 0:
		return
	if saw_intercrop:
		Game.journal.unlock(["intercrop_first"])
	_quest("harvest", got, {"crop": crop, "stars": max_eff_stars})
	if bonus:
		Game.inv.add(str(cdef["produce"]), 1, max_eff_stars)
		got += 1
	var label_name: String = Game.items.item_name(str(cdef["produce"]))
	if instant:
		Game.sfx.play("harvest")
	hud.toasts.push_toast("+%d  %s  (%d bintang)" % [got, label_name, max_eff_stars], "icon_" + str(cdef["produce"]))
	if saw_intercrop:
		hud.toasts.push_toast("Sinergi tumpang sari!", "ui_star")
	if bonus:
		hud.toasts.push_toast("Bonus panen blok!", "icon_coin")
	player.start_action("")
	if not instant:
		var mkey: String = "mastery_" + crop
		var streak: int = int(Game.get_var(mkey, 0))
		var next_s: int = (streak + 1) if stars == 3 else 0
		Game.set_var(mkey, next_s)
		if stars == 3 and next_s == Game.MASTERY_STREAK:
			hud.toasts.push_toast("Ahli panen %s! Berikutnya otomatis." % label_name, "icon_" + str(cdef["produce"]))
	else:
		hud.toasts.push_toast("Ahli: panen otomatis (tahan Ctrl untuk main)")


func _update_floaters(dt: float) -> void:
	var keep: Array = []
	for f in _floaters:
		f[4] = float(f[4]) + dt
		if float(f[4]) < 1.1:
			keep.append(f)
	_floaters = keep
	_float_draw.queue_redraw()


func _nearest_interactable() -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = Game.INTERACT_RADIUS
	var lvl: int = map_data.height_at(roundi(player.gx), roundi(player.gy))
	for it in interactables:
		if map_data.height_at(roundi(float(it["gx"])), roundi(float(it["gy"]))) != lvl:
			continue
		if it["owner_critter"] != null and (it["owner_critter"] as CritterEntity).hidden:
			continue
		var d: float = Vector2(float(it["gx"]) - player.gx, float(it["gy"]) - player.gy).length()
		if str(it["script"]) == "@pet":
			d += 0.9
		if d < best_d:
			best = it
			best_d = d
	return best


func _interact(it: Dictionary) -> void:
	player.moving = false
	var wp: Vector2 = Iso.grid_to_world(float(it["gx"]), float(it["gy"]))
	player.face_toward(wp.x, wp.y)
	if it["npc"] != null:
		(it["npc"] as NPCEntity).face_toward(player.world_position().x, player.world_position().y)
	_sync_vn_vars()
	var sc: String = str(it["script"])
	if sc == "@nursery":
		var ce_n: Dictionary = hotbar[selected_slot]
		var nc_crop: String = str(ce_n.get("crop", "")) if (str(ce_n.get("kind", "")) in ["seed", "seedling"]) else ""
		var nc_var: String = str(ce_n.get("variety", "")) if (str(ce_n.get("kind", "")) in ["seed", "seedling"]) else ""
		planting_overlay.open(farm, PlantingTechniquesOverlay.TAB_NURSERY, _front_tile(), nc_crop, nc_var)
		return
	if sc == "@sit":
		if map_data.height_at(roundi(float(it["gx"])), roundi(float(it["gy"]))) > 0:
			_quest("sit")
		player.moving = false
		player.facing = "down"
		sit_overlay.open(Game.clock.minutes)
		return
	if sc == "@pet":
		var ce: CritterEntity = it["owner_critter"]
		ce.pet()
		Game.sfx.play("pet")
		world_view.burst(wp.x, wp.y - 12.0, Color(1.0, 0.55, 0.65), 8, 16.0, 0.7, 26.0)
		hud.toasts.push_toast("Si Belang mengibaskan ekor. Dia mau ikut!" if ce.kind == "dog" else "Jahe mendengkur senang.")
		return
	if sc == "@catch":
		var ch_cr: CritterEntity = it["owner_critter"]
		critters.erase(ch_cr)
		interactables.erase(it)
		Game.sfx.play("catch")
		var caught: int = int(Game.add_var("chickens_caught", 1))
		world_view.burst(wp.x, wp.y - 6.0, Color.WHITE, 14, 30.0, 0.6, 26.0)
		hud.toasts.push_toast("Ayam tertangkap! (%d/3)" % mini(caught, 3))
		_focus_it = {}
		return
	if it["npc"] != null:
		var ne: NPCEntity = it["npc"]
		var ov_sc: String = Game.storyline.talk_script(ne.id)
		if not ov_sc.is_empty():
			_active_talk_beat = Game.storyline.current()
			vn_overlay.start_script(ov_sc)
			return
	vn_overlay.start_script(sc)


func _update_prompt_bubble() -> void:
	if _focus_it.is_empty() or not _is_gameplay_active():
		_prompt_panel.visible = false
		return
	var wp: Vector2 = Iso.grid_to_world(float(_focus_it["gx"]), float(_focus_it["gy"]))
	wp.y -= float(_focus_it["lift"]) + map_data.lift_at(float(_focus_it["gx"]), float(_focus_it["gy"]))
	var sp: Vector2 = _world_to_screen(wp)
	_prompt_lbl.text = str(_focus_it["prompt"])
	_prompt_panel.visible = true
	_prompt_panel.reset_size()
	var bob: float = sin(_time * 4.0) * 3.0
	_prompt_panel.position = Vector2(sp.x - _prompt_panel.size.x * 0.5, sp.y - 64.0 + bob)


func _begin_sleep(forced: bool) -> void:
	if not _sleep_state.is_empty():
		return
	Game.sfx.play("sleep")
	_sleep_state = {"phase": "out", "t": 0.0, "forced": forced, "report": ""}
	_sleep_layer.visible = true


func _update_sleep(dt: float) -> void:
	_sleep_state["t"] = float(_sleep_state["t"]) + dt
	var phase: String = _sleep_state["phase"]
	var t: float = float(_sleep_state["t"])
	if phase == "out" and t >= 0.9:
		_end_day()
		_sleep_state["phase"] = "hold"
		_sleep_state["t"] = 0.0
	elif phase == "hold" and t >= 2.4:
		_sleep_state["phase"] = "in"
		_sleep_state["t"] = 0.0
	elif phase == "in" and t >= 0.9:
		_sleep_state = {}
		_sleep_layer.visible = false
		_show_banner("HARI %d" % Game.clock.day_of_season(), Game.clock.full_label())
		if not _visit_report.is_empty():
			_cutscenes.append(_start_visit)
		return

	var a: float = clampf(t / 0.9, 0.0, 1.0) if phase == "out" else (1.0 if phase == "hold" else clampf(1.0 - t / 0.9, 0.0, 1.0))
	_sleep_rect.color = Color(0.03, 0.03, 0.07, a)
	var tf: float = clampf(minf(t / 0.45, (2.4 - t) / 0.45), 0.0, 1.0) if phase == "hold" else 0.0
	_sleep_head.modulate = Color(1, 1, 1, tf)
	_sleep_day.modulate = Color(1, 1, 1, tf)
	_sleep_full.modulate = Color(1, 1, 1, tf)
	_sleep_rep.modulate = Color(1, 1, 1, tf)
	if phase == "hold":
		_sleep_head.text = "Kau tertidur karena kelelahan..." if bool(_sleep_state["forced"]) else "Selamat pagi."
		_sleep_day.text = "HARI %d" % Game.clock.day_of_season()
		_sleep_full.text = Game.clock.full_label()
		_sleep_rep.text = str(_sleep_state["report"])


func _end_day() -> void:
	var day_seed: int = int(Game.get_var("world_seed", 20240)) * 97 + Game.clock.day
	var eff_weather: String = "drought" if Game.story.is_drought() and weather != "rain" else weather
	var grown: int = farm.end_day(day_seed, Game.clock.season(), eff_weather, Game.storage, Game.state)
	var n_rep: Dictionary = Game.nursery.end_day(day_seed, Game.clock.season(), eff_weather, Game.seeds, Game.storage) if Game.nursery != null else {}
	Game.storage.age_day(Game.inv, Game.seeds)
	var rep: Dictionary = farm.last_end_day_report
	var failed_germ: int = int(rep.get("failed_germination", 0))
	var outbreaks: int = int(rep.get("outbreaks", 0))
	var water_def: int = int(rep.get("water_deficit", 0))
	var irr_cnt: int = int(rep.get("irrigated", 0))
	var weeds_new: int = int(rep.get("weeds_sprouted", 0))
	var wlog_cnt: int = int(rep.get("waterlogged", 0))
	var withered_cnt: int = int(rep.get("withered", 0))
	var tr_withered: int = int(rep.get("transplant_withered", 0))
	var oc_withered: int = int(rep.get("overcrowded_withered", 0))
	var depth_fail: int = int(rep.get("depth_failed", 0))
	var n_ready: int = int(n_rep.get("ready_new", 0))
	var n_fail: int = int(n_rep.get("failed_new", 0))
	Game.clock.next_day()
	Game.set_var("energy", Game.FAINT_ENERGY if bool(_sleep_state["forced"]) else Game.ENERGY_MAX)
	player.gx = float(map_data.spawn.x)
	player.gy = float(map_data.spawn.y)
	player.facing = "down"
	_cam_pos = player.world_position()
	camera.position = Vector2(roundf(_cam_pos.x), roundf(_cam_pos.y))
	if Game.clock.day > 1 and ((Game.clock.day - 1) % GameClock.DAYS_PER_SEASON == 0):
		_visit_report = Game.debt.new_season()
		if not _visit_report.is_empty() and bool(_visit_report.get("missed", false)):
			Game.add_var("debt_missed_total", 1)
	_check_act(true)
	_start_day(false)
	# Pemulihan air harian sesuai cuaca hari baru
	if weather == "rain":
		Game.set_var("water_supply", 100)
	elif Game.story.is_drought():
		Game.add_water(10)
	else:
		Game.add_water(25)
	for n in npcs:
		n.snap(Game.clock.minutes)
	for it in interactables:
		if it["npc"] != null:
			var ne: NPCEntity = it["npc"]
			it["gx"] = ne.gx
			it["gy"] = ne.gy
	_update_story(true)
	save_game(true)
	var parts: Array[String] = []
	if grown > 0:
		parts.append("%d tumbuh." % grown)
	elif farm.plots_with_crops() > 0:
		parts.append("Belum tumbuh; siram dulu.")
	if n_ready > 0:
		parts.append("%d bibit siap pindah." % n_ready)
	if n_fail > 0:
		parts.append("%d semai gagal." % n_fail)
	if irr_cnt > 0:
		parts.append("%d petak teririgasi." % irr_cnt)
	if failed_germ > 0:
		parts.append(("%d gagal kecambah (%d salah dalam)." % [failed_germ, depth_fail]) if depth_fail > 0 else ("%d gagal kecambah." % failed_germ))
	if outbreaks > 0:
		parts.append("%d hama/penyakit!" % outbreaks)
	if weeds_new > 0:
		parts.append("%d gulma tumbuh." % weeds_new)
	if wlog_cnt > 0:
		parts.append("%d tergenang!" % wlog_cnt)
	if withered_cnt > 0:
		if tr_withered > 0 or oc_withered > 0:
			parts.append("%d LAYU! (pindah:%d padat:%d)" % [withered_cnt, tr_withered, oc_withered])
		else:
			parts.append("%d LAYU!" % withered_cnt)
	if water_def > 0:
		parts.append("%d kurang air." % water_def)
	_sleep_state["report"] = " ".join(parts)


func _start_visit() -> void:
	var v: Dictionary = _visit_report
	_visit_report = {}
	_sync_vn_vars()
	Game.set_var("col_missed", bool(v.get("missed", false)))
	Game.set_var("col_grace", bool(v.get("grace", false)))
	Game.set_var("t_interest", Game.fmt_num(int(v.get("interest", 0))))
	Game.set_var("t_fee", Game.fmt_num(int(v.get("fee", 0))))
	Game.set_var("t_short", Game.fmt_num(int(v.get("shortfall", 0))))
	vn_overlay.start_script("penagih")


class _FloaterDraw extends Control:
	var play: Node2D

	func _draw() -> void:
		if play == null:
			return
		var f: Font = UITheme.get_font()
		for fl in play._floaters:
			var age: float = float(fl[4])
			var sp: Vector2 = play._world_to_screen(Vector2(float(fl[0]), float(fl[1])))
			var rise: float = WorldView._ease_out_cubic(age / 0.9) * 46.0
			var a: float = clampf((1.1 - age) / 0.4, 0.0, 1.0)
			var tex: Texture2D = Game.sprites.get_tex(str(fl[3]))
			var sz: float = 30.0 * clampf(WorldView._ease_out_back(age / 0.2), 0.2, 1.2)
			draw_texture_rect(tex, Rect2(sp.x - sz - 2.0, sp.y - rise - sz * 0.5, sz, sz), false, Color(1, 1, 1, a))
			var col: Color = fl[5]
			draw_string(f, Vector2(sp.x + 2.0, sp.y - rise + 8.0), str(fl[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.UI, Color(col.r, col.g, col.b, a))


class _ScreenAtmo extends Control:
	var play: Node2D

	func _draw() -> void:
		if play == null:
			return
		var w: float = size.x
		var h: float = size.y
		var t: float = float(play._time)
		var wth: String = str(play.weather)
		var act_num: int = Game.story.act()
		var drought: bool = Game.story.is_drought()
		var night: float = Game.clock.night_factor()
		var night_dim: float = 1.0 - 0.45 * night
		var wind_mul: float = 2.6 if wth == "wind" else 1.0

		if wth == "rain":
			draw_rect(Rect2(0, 0, w, h), Color(0.10, 0.14, 0.24, 0.16))
		if wth == "fog":
			var fa: float = 0.22 if act_num == 0 else 0.20 * clampf((11.5 * 60.0 - Game.clock.minutes) / 150.0, 0.0, 1.0)
			if fa > 0.01:
				draw_rect(Rect2(0, 0, w, h), Color(0.86, 0.90, 0.94, fa))
				for i in range(5):
					var y_band: float = fposmod(float(i * 173) + t * float(6 + i), h + 160.0) - 80.0
					draw_rect(Rect2(0, y_band, w, 70), Color(0.92, 0.95, 0.98, fa * 0.5))
		if drought:
			draw_rect(Rect2(0, 0, w, h), Color(0.96, 0.74, 0.32, 0.09 + 0.02 * sin(t * 0.7)))

		var mode: String = "petal"
		if wth == "rain" or wth == "snow":
			mode = wth
		elif drought:
			mode = "dust"
		elif act_num == StorySystem.EPILOG:
			mode = "confetti"
		else:
			var sn: String = Game.clock.season()
			if sn == "Panas":
				mode = "pollen"
			elif sn == "Gugur":
				mode = "leaf"
			elif sn == "Dingin":
				mode = "flake"

		var count: int = 90 if mode == "rain" else (80 if mode == "snow" else (40 if mode == "confetti" else (34 if mode == "flake" else (26 if mode == "dust" else (22 if mode == "leaf" else 16)))))
		if wth == "wind":
			count = mini(play._motes.size(), count + 18)
		for i in range(mini(count, play._motes.size())):
			var m: Array = play._motes[i]
			var px: float = float(m[0])
			var py: float = float(m[1])
			var ph: float = float(m[2])
			var sp: float = float(m[3])
			if mode == "rain":
				var ry: float = fposmod(py * h + t * 880.0 * sp, h + 40.0) - 20.0
				var rx: float = fposmod(px * (w + 300.0) - t * 240.0 * sp, w + 300.0) - 150.0
				draw_rect(Rect2(rx, ry, 2, 16), Color(0.72, 0.84, 0.98, 0.42))
			elif mode == "snow" or mode == "flake":
				var sy: float = fposmod(py * h + t * 46.0 * sp, h + 20.0) - 10.0
				var sx: float = fposmod(px * w + sin(t * 0.9 + ph) * 26.0 + t * 14.0 * wind_mul, w + 20.0) - 10.0
				var ssz: float = 4.0 if (i % 3 != 0) else 6.0
				draw_rect(Rect2(sx, sy, ssz, ssz), Color(1, 1, 1, 0.82 * night_dim))
			elif mode == "dust":
				var dy: float = h - fposmod(py * h + t * 16.0 * sp, h + 20.0)
				var dx: float = fposmod(px * w + sin(t * 0.5 + ph) * 30.0 + t * 22.0, w + 20.0) - 10.0
				draw_rect(Rect2(dx, dy, 3, 3), Color(0.93, 0.80, 0.50, 0.34))
			elif mode == "pollen":
				var py_m: float = fposmod(py * h + t * 10.0 * sp, h + 30.0) - 15.0
				var px_m: float = fposmod(px * w + sin(t * 1.3 * sp + ph) * 38.0 + t * 30.0 * wind_mul, w + 30.0) - 15.0
				draw_rect(Rect2(px_m, py_m, 3, 3), Color(1.0, 0.96, 0.66, 0.5 * night_dim))
			elif mode == "leaf":
				var ly: float = fposmod(py * h + t * 52.0 * sp, h + 30.0) - 15.0
				var lx: float = fposmod(px * w + sin(t * 1.3 * sp + ph) * 38.0 + t * 30.0 * wind_mul, w + 30.0) - 15.0
				var flip_l: float = absf(sin(t * 2.6 * sp + ph))
				var lc: Color = Color(0.90, 0.52, 0.20) if i % 3 == 0 else (Color(0.82, 0.36, 0.16) if i % 3 == 1 else Color(0.93, 0.72, 0.26))
				draw_rect(Rect2(lx, ly, 7, 2.0 + 4.0 * flip_l), Color(lc.r, lc.g, lc.b, 0.85 * night_dim))
			elif mode == "confetti":
				var cy: float = fposmod(py * h + t * 70.0 * sp, h + 30.0) - 15.0
				var cx: float = fposmod(px * w + sin(t * 1.3 * sp + ph) * 38.0 + t * 30.0 * wind_mul, w + 30.0) - 15.0
				var flip_c: float = absf(sin(t * 2.6 * sp + ph))
				var cc: Color = [Color(1.0, 0.82, 0.30), Color(0.95, 0.42, 0.40), Color(0.50, 0.82, 0.95), Color(0.62, 0.90, 0.50)][i % 4]
				draw_rect(Rect2(cx, cy, 6, 2.0 + 5.0 * flip_c), Color(cc.r, cc.g, cc.b, 0.9))
			else:
				var fy: float = fposmod(py * h + t * 34.0 * sp, h + 30.0) - 15.0
				var fx: float = fposmod(px * w + sin(t * 1.3 * sp + ph) * 38.0 + t * 30.0 * wind_mul, w + 30.0) - 15.0
				var flip: float = absf(sin(t * 2.6 * sp + ph))
				var col := Color(1.0, 0.76, 0.84, 0.75 * night_dim) if (i % 2 == 0) else Color(1.0, 0.90, 0.93, 0.75 * night_dim)
				draw_rect(Rect2(fx, fy, 6, 2.0 + 3.0 * flip), col)
