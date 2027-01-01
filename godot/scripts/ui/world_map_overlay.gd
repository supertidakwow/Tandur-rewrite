class_name WorldMapOverlay
extends CanvasLayer
## Overlay Peta Wilayah & Penunjuk Arah (tombol M atau klik Mini-Map):
## - Peta per region (per desa/wilayah) dengan ilustrasi pixel-art asli (sprite bangunan, pohon, jalan, air).
## - Desa Sekar terbuka penuh sejak awal; region/desa lain disembunyikan hingga dieksplorasi.
## - Kontrol sudut mengambang bergaya peta petualangan (?, ◎ Pusat, + / - Zoom, Kompas U/T/S/B).

signal closed
signal waypoint_updated(wp: Dictionary)

const TAB_LANDMARKS: int = 0
const TAB_NPCS: int = 1
const BASE_TILE_PX: float = 16.0
const MIN_ZOOM: float = 0.70
const MAX_ZOOM: float = 2.60

const FOG_BG: Color = Color(0.11, 0.13, 0.15, 1.0)
const FOG_CLOUD: Color = Color(0.16, 0.19, 0.22, 0.65)
const PIN_COLOR: Color = Color(0.95, 0.28, 0.22, 1.0)
const STORY_COLOR: Color = Color(1.0, 0.84, 0.28, 1.0)

const MAP_DECOR_SPRITES: Array[String] = [
	"well", "scarecrow", "noticeboard", "sign", "seedbed", "campfire",
	"lantern_off", "lantern_on", "menhir", "ruin", "shrine", "tent",
	"haystack", "beehive", "cart", "bench", "hay_bale", "log",
]

var is_open: bool = false
var current_tab: int = TAB_LANDMARKS
var selected_region_id: String = MapExploration.HOME_REGION
var map_data: MapData = null
var farm: FarmField = null
var player: PlayerEntity = null
var npcs: Array[NPCEntity] = []
var story_info: Dictionary = {}   # {tile: Vector2i, label: String, has_target: bool}
var zoom: float = 1.0
var center_grid: Vector2 = Vector2(23.0, 19.0)
var dry_world: bool = false
var show_legend: bool = false

var _root: Control
var _panel: PanelContainer
var _count_lbl: Label
var _region_bar: HBoxContainer
var _canvas: _MapCanvas
var _legend_card: PanelContainer
var _hover_lbl: Label
var _goal_box: VBoxContainer
var _list_title_lbl: Label
var _tab_loc_btn: Button
var _tab_npc_btn: Button
var _list_vb: VBoxContainer
var _pulse_t: float = 0.0
var _neighbor_rects: Array[Dictionary] = []   # [{rect: Rect2, id: String}]


func _ready() -> void:
	layer = 26
	visible = false
	_build()


func _make_card_style(bg: Color, border: Color, border_w: int = 2, pad: int = 10, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_content_margin_all(pad)
	sb.set_corner_radius_all(radius)
	return sb


func _make_corner_btn(text_s: String, bg: Color, fg: Color, min_sz: Vector2, font_sz: int = 20) -> Button:
	var b := Button.new()
	b.text = text_s
	b.custom_minimum_size = min_sz
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UITheme.get_font())
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_stylebox_override("normal", _make_card_style(bg, Color(0.95, 0.90, 0.80), 2, 2, 8))
	b.add_theme_stylebox_override("hover", _make_card_style(bg.lightened(0.14), Color(1.0, 0.96, 0.86), 2, 2, 8))
	b.add_theme_stylebox_override("pressed", _make_card_style(bg.darkened(0.14), Color(0.90, 0.84, 0.72), 2, 2, 8))
	return b


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.02, 0.05, 0.64)
	_root.add_child(dim)

	_panel = UITheme.make_panel(Game.sprites, "paper", 14)
	_root.add_child(_panel)
	get_viewport().size_changed.connect(_relayout)
	_relayout()

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_panel.add_child(outer)

	# 1. Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)

	var ic_map := TextureRect.new()
	ic_map.texture = Game.sprites.get_tex("icon_map")
	ic_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic_map.custom_minimum_size = Vector2(28, 28)
	ic_map.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(ic_map)

	header.add_child(UITheme.make_label("Peta Wilayah & Penunjuk Arah", UITheme.BODY, UITheme.INK, false))

	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)

	_count_lbl = UITheme.make_label("Wilayah Terbuka: 1", UITheme.SMALL, Color(0.18, 0.46, 0.24), false)
	_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_count_lbl)

	var btn_close_top: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.SMALL, Vector2(78, 34))
	btn_close_top.pressed.connect(close)
	header.add_child(btn_close_top)

	# 2. Bar Pemilih Region (Per Desa / Wilayah)
	var reg_scroll := ScrollContainer.new()
	reg_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	reg_scroll.custom_minimum_size = Vector2(0, 38)
	outer.add_child(reg_scroll)

	_region_bar = HBoxContainer.new()
	_region_bar.add_theme_constant_override("separation", 6)
	reg_scroll.add_child(_region_bar)

	var div := ColorRect.new()
	div.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.45)
	div.custom_minimum_size = Vector2(0, 2)
	outer.add_child(div)

	# 3. Split kiri (70% kanvas peta) / kanan (30% penunjuk arah)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 10)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(split)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_stretch_ratio = 2.35
	left_vb.add_theme_constant_override("separation", 5)
	split.add_child(left_vb)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", _make_card_style(FOG_BG, Color(0.64, 0.46, 0.30), 4, 2, 8))
	left_vb.add_child(map_frame)

	var map_holder := Control.new()
	map_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_child(map_holder)

	_canvas = _MapCanvas.new()
	_canvas.overlay = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas.clip_contents = true
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	map_holder.add_child(_canvas)

	# Kontrol mengambang di 4 sudut kanvas (gaya peta petualangan)
	var btn_help: Button = _make_corner_btn("?", Color(0.84, 0.62, 0.40), Color(0.24, 0.14, 0.06), Vector2(36, 36), 20)
	btn_help.anchor_left = 0.0
	btn_help.anchor_top = 0.0
	btn_help.offset_left = 10
	btn_help.offset_top = 10
	btn_help.offset_right = 46
	btn_help.offset_bottom = 46
	btn_help.pressed.connect(func() -> void:
		show_legend = not show_legend
		_legend_card.visible = show_legend
		Game.sfx.play("click")
	)
	map_holder.add_child(btn_help)

	_legend_card = PanelContainer.new()
	_legend_card.visible = false
	_legend_card.position = Vector2(54, 10)
	_legend_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.97, 0.93, 0.82, 0.96), Color(0.55, 0.40, 0.24), 2, 8, 6))
	map_holder.add_child(_legend_card)
	var lg_vb := VBoxContainer.new()
	lg_vb.add_theme_constant_override("separation", 3)
	_legend_card.add_child(lg_vb)
	for entry in [
		[Color(1.0, 1.0, 1.0), "Posisi Pemain"],
		[PIN_COLOR, "Pin Penunjuk Arah"],
		[STORY_COLOR, "Tujuan Cerita"],
		[Color(0.96, 0.48, 0.54), "Warga Desa"],
		[Color(0.80, 0.66, 0.42), "Jalan Desa"],
		[Color(0.20, 0.54, 0.78), "Air / Sungai"],
		[FOG_BG, "Wilayah Lain (Terkunci)"],
	]:
		var lh := HBoxContainer.new()
		lh.add_theme_constant_override("separation", 6)
		var sw := ColorRect.new()
		sw.color = entry[0]
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lh.add_child(sw)
		lh.add_child(UITheme.make_label(str(entry[1]), UITheme.SMALL, UITheme.INK, false))
		lg_vb.add_child(lh)

	var btn_ctr: Button = _make_corner_btn("◎", Color(0.86, 0.30, 0.24), Color.WHITE, Vector2(40, 40), 22)
	btn_ctr.anchor_left = 0.0
	btn_ctr.anchor_top = 1.0
	btn_ctr.anchor_bottom = 1.0
	btn_ctr.offset_left = 10
	btn_ctr.offset_top = -50
	btn_ctr.offset_right = 50
	btn_ctr.offset_bottom = -10
	btn_ctr.pressed.connect(func() -> void:
		_center_on_active()
		Game.sfx.play("click")
	)
	map_holder.add_child(btn_ctr)

	var zoom_hb := HBoxContainer.new()
	zoom_hb.add_theme_constant_override("separation", 6)
	zoom_hb.anchor_left = 1.0
	zoom_hb.anchor_right = 1.0
	zoom_hb.anchor_top = 1.0
	zoom_hb.anchor_bottom = 1.0
	zoom_hb.offset_left = -94
	zoom_hb.offset_right = -10
	zoom_hb.offset_top = -48
	zoom_hb.offset_bottom = -10
	map_holder.add_child(zoom_hb)

	var btn_zi: Button = _make_corner_btn("+", Color(0.32, 0.72, 0.30), Color.WHITE, Vector2(38, 36), 22)
	btn_zi.pressed.connect(func() -> void: _set_zoom(zoom + 0.22))
	zoom_hb.add_child(btn_zi)

	var btn_zo: Button = _make_corner_btn("-", Color(0.84, 0.32, 0.26), Color.WHITE, Vector2(38, 36), 22)
	btn_zo.pressed.connect(func() -> void: _set_zoom(zoom - 0.22))
	zoom_hb.add_child(btn_zo)

	_hover_lbl = UITheme.make_label("Klik lokasi di peta untuk pasang Pin · Klik kanan hapus Pin · Seret untuk geser", UITheme.SMALL, UITheme.INK_DIM, false)
	_hover_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(_hover_lbl)

	# Kanan: Penunjuk Arah & Daftar Lokasi Region
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.0
	right_vb.add_theme_constant_override("separation", 8)
	split.add_child(right_vb)

	var goal_card := PanelContainer.new()
	goal_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.96, 0.91, 0.79), Color(0.55, 0.40, 0.24), 2, 10))
	right_vb.add_child(goal_card)
	_goal_box = VBoxContainer.new()
	_goal_box.add_theme_constant_override("separation", 5)
	goal_card.add_child(_goal_box)

	var list_card := PanelContainer.new()
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.96, 0.91, 0.79), Color(0.55, 0.40, 0.24), 2, 10))
	right_vb.add_child(list_card)

	var list_outer := VBoxContainer.new()
	list_outer.add_theme_constant_override("separation", 6)
	list_outer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_card.add_child(list_outer)

	_list_title_lbl = UITheme.make_label("Lokasi Desa Sekar", UITheme.UI, UITheme.INK, false)
	list_outer.add_child(_list_title_lbl)

	var tabs_hb := HBoxContainer.new()
	tabs_hb.add_theme_constant_override("separation", 5)
	list_outer.add_child(tabs_hb)

	_tab_loc_btn = UITheme.make_button("Lokasi", Game.sprites, UITheme.SMALL, Vector2(0, 32))
	_tab_loc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_loc_btn.pressed.connect(func() -> void:
		current_tab = TAB_LANDMARKS
		Game.sfx.play("click")
		_rebuild_side()
	)
	tabs_hb.add_child(_tab_loc_btn)

	_tab_npc_btn = UITheme.make_button("Warga", Game.sprites, UITheme.SMALL, Vector2(0, 32))
	_tab_npc_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_npc_btn.pressed.connect(func() -> void:
		current_tab = TAB_NPCS
		Game.sfx.play("click")
		_rebuild_side()
	)
	tabs_hb.add_child(_tab_npc_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_outer.add_child(scroll)

	_list_vb = VBoxContainer.new()
	_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vb.add_theme_constant_override("separation", 5)
	scroll.add_child(_list_vb)


func _relayout() -> void:
	if _panel == null:
		return
	UITheme.fit_centered_panel(_panel, get_viewport().get_visible_rect().size, 1180.0, 668.0, 18.0)


func open(p_map: MapData, p_farm: FarmField, p_player: PlayerEntity, p_npcs: Array[NPCEntity], p_story_info: Dictionary = {}, p_dry: bool = false, force_region: String = "") -> void:
	map_data = p_map
	farm = p_farm
	player = p_player
	npcs = p_npcs
	story_info = p_story_info
	dry_world = p_dry
	show_legend = false
	if _legend_card != null:
		_legend_card.visible = false
	if not force_region.is_empty() and Game.exploration != null and Game.exploration.is_region_discovered(force_region, map_data):
		selected_region_id = force_region
	elif player != null:
		var pr: String = MapExploration.region_id_for_tile(roundi(player.gx), roundi(player.gy))
		selected_region_id = pr if (Game.exploration != null and Game.exploration.is_region_discovered(pr, map_data)) else MapExploration.HOME_REGION
	else:
		selected_region_id = MapExploration.HOME_REGION
	is_open = true
	visible = true
	_relayout()
	_fit_selected_region()
	call_deferred("_fit_selected_region")
	_rebuild_region_bar()
	_rebuild_side()
	_canvas.queue_redraw()
	Game.sfx.play("click")


func select_region(region_id: String) -> void:
	if Game.exploration == null or not Game.exploration.is_region_discovered(region_id, map_data):
		Game.sfx.play("error")
		_set_status("Wilayah itu belum dieksplorasi — berjalanlah melewati batas Desa Sekar untuk membukanya.", Color(0.66, 0.22, 0.16))
		return
	selected_region_id = region_id
	_fit_selected_region()
	_rebuild_region_bar()
	_rebuild_side()
	_canvas.queue_redraw()
	Game.sfx.play("click")


func _fit_selected_region() -> void:
	var b: Rect2i = MapExploration.region_bounds(selected_region_id)
	center_grid = Vector2(float(b.position.x) + float(b.size.x) * 0.5, float(b.position.y) + float(b.size.y) * 0.5)
	if _canvas != null and _canvas.size.x > 40.0 and _canvas.size.y > 40.0:
		var zx: float = (_canvas.size.x - 42.0) / (float(b.size.x) * BASE_TILE_PX)
		var zy: float = (_canvas.size.y - 42.0) / (float(b.size.y) * BASE_TILE_PX)
		zoom = clampf(minf(zx, zy), MIN_ZOOM, MAX_ZOOM)
	else:
		zoom = 0.92 if selected_region_id == MapExploration.HOME_REGION else (0.82 if selected_region_id == MapExploration.CITY_REGION else 1.85)
	if _canvas != null:
		_canvas.queue_redraw()


func _center_on_active() -> void:
	if player != null and MapExploration.region_id_for_tile(roundi(player.gx), roundi(player.gy)) == selected_region_id:
		center_grid = Vector2(player.gx, player.gy)
		zoom = maxf(zoom, 1.05 if (selected_region_id == MapExploration.HOME_REGION or selected_region_id == MapExploration.CITY_REGION) else 1.85)
		_canvas.queue_redraw()
	else:
		_fit_selected_region()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit()


func _process(dt: float) -> void:
	if not is_open:
		return
	_pulse_t += dt
	if _canvas != null:
		_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("world_map") or event.is_action_pressed("cancel"):
		close()
		get_viewport().set_input_as_handled()


func _set_zoom(val: float) -> void:
	zoom = clampf(val, MIN_ZOOM, MAX_ZOOM)
	if _canvas != null:
		_canvas.queue_redraw()


func _set_status(msg: String, col: Color = UITheme.INK_DIM) -> void:
	if _hover_lbl != null:
		_hover_lbl.text = msg
		_hover_lbl.add_theme_color_override("font_color", col)


func _region_name(rid: String) -> String:
	if rid == MapExploration.HOME_REGION:
		return "Desa Sekar"
	if rid == MapExploration.CITY_REGION:
		return "Pusat Kota · Kota Lembah"
	if map_data is ChunkWorld:
		var ch: Dictionary = (map_data as ChunkWorld).chunks.get(MapExploration.parse_outer_region(rid), {})
		if not ch.is_empty():
			return str(ch.get("name", "Wilayah"))
	return "Wilayah"


func _rebuild_region_bar() -> void:
	if _region_bar == null or Game.exploration == null:
		return
	for c in _region_bar.get_children():
		c.queue_free()
	var regs: Array[Dictionary] = Game.exploration.discovered_regions(map_data)
	if _count_lbl != null:
		_count_lbl.text = "Wilayah Terbuka: %d" % regs.size()
	for rg in regs:
		var rid: String = str(rg["id"])
		var btn: Button = UITheme.make_button(str(rg["display_name"]), Game.sprites, UITheme.SMALL, Vector2(0, 32))
		btn.disabled = (rid == selected_region_id)
		btn.pressed.connect(func() -> void: select_region(rid))
		_region_bar.add_child(btn)
	var lock_btn: Button = UITheme.make_button("? Wilayah Lain (Eksplorasi dulu)", Game.sprites, UITheme.SMALL, Vector2(0, 32))
	lock_btn.pressed.connect(func() -> void:
		Game.sfx.play("error")
		_set_status("Jelajahi luar batas Desa Sekar untuk membuka peta desa & wilayah lain.", Color(0.66, 0.22, 0.16))
	)
	_region_bar.add_child(lock_btn)


func _rebuild_side() -> void:
	if _goal_box == null or _list_vb == null or Game.exploration == null:
		return
	_tab_loc_btn.disabled = (current_tab == TAB_LANDMARKS)
	_tab_npc_btn.disabled = (current_tab == TAB_NPCS)
	var r_nm: String = _region_name(selected_region_id)
	_list_title_lbl.text = "Lokasi · %s" % r_nm

	for c in _goal_box.get_children():
		c.queue_free()
	_goal_box.add_child(UITheme.make_label("Tujuan Kompas Aktif", UITheme.UI, UITheme.INK, false))
	var ppos: Vector2 = Vector2(player.gx, player.gy) if player != null else Vector2.ZERO
	var wp: Dictionary = Game.get_waypoint()
	if not wp.is_empty():
		var wt := Vector2(float(wp["x"]), float(wp["y"]))
		var wlbl: Label = UITheme.make_label("Pin: %s" % str(wp.get("label", "Pin")), UITheme.SMALL, Color(0.72, 0.18, 0.14), false)
		wlbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_goal_box.add_child(wlbl)
		_goal_box.add_child(UITheme.make_label("Arah: %s · %d langkah" % [MapExploration.cardinal_dir(ppos, wt), MapExploration.grid_steps(ppos, wt)], UITheme.SMALL, UITheme.INK_DIM, false))
		var rm_btn: Button = UITheme.make_button("Hapus Pin", Game.sprites, UITheme.SMALL, Vector2(0, 30))
		rm_btn.pressed.connect(func() -> void:
			Game.clear_waypoint()
			waypoint_updated.emit({})
			Game.sfx.play("click")
			_set_status("Pin penunjuk arah dihapus.")
			_rebuild_side()
			_canvas.queue_redraw()
		)
		_goal_box.add_child(rm_btn)
	else:
		_goal_box.add_child(UITheme.make_label("Pin: Belum dipasang", UITheme.SMALL, UITheme.INK_DIM, false))

	if bool(story_info.get("has_target", false)):
		var st_tile: Vector2i = story_info["tile"]
		var st_pos := Vector2(float(st_tile.x), float(st_tile.y))
		var s_exp: bool = Game.exploration.is_tile_explored(st_tile.x, st_tile.y, map_data)
		var st_name: String = str(story_info.get("label", "Tujuan Cerita")) if s_exp else "Wilayah tersembunyi"
		var slbl: Label = UITheme.make_label("Cerita: %s" % st_name, UITheme.SMALL, Color(0.58, 0.36, 0.04), false)
		slbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_goal_box.add_child(slbl)
		_goal_box.add_child(UITheme.make_label("Arah: %s · %d langkah" % [MapExploration.cardinal_dir(ppos, st_pos), MapExploration.grid_steps(ppos, st_pos)], UITheme.SMALL, UITheme.INK_DIM, false))
	else:
		_goal_box.add_child(UITheme.make_label("Cerita: Tidak ada target lokasi", UITheme.SMALL, UITheme.INK_DIM, false))

	for c in _list_vb.get_children():
		c.queue_free()

	if current_tab == TAB_LANDMARKS:
		var lms: Array[Dictionary] = Game.exploration.region_landmarks(selected_region_id, map_data)
		if lms.is_empty():
			var el: Label = UITheme.make_label("Belum ada penanda khusus di wilayah ini.", UITheme.SMALL, UITheme.INK_DIM, false)
			el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_list_vb.add_child(el)
		else:
			for lm in lms:
				var lp := Vector2(float(lm["x"]), float(lm["y"]))
				_add_list_entry(str(lm["name"]), "%s · %d langkah" % [MapExploration.cardinal_dir(ppos, lp), MapExploration.grid_steps(ppos, lp)], int(lm["x"]), int(lm["y"]), "landmark")
	else:
		var shown: int = 0
		for n in npcs:
			if MapExploration.region_id_for_tile(roundi(n.gx), roundi(n.gy)) != selected_region_id:
				continue
			shown += 1
			var np_v := Vector2(n.gx, n.gy)
			var disp_n: String = ("[Tengkulak] " + n.display_name) if n.role == "tengkulak" else n.display_name
			_add_list_entry(disp_n, "%s · %d langkah" % [MapExploration.cardinal_dir(ppos, np_v), MapExploration.grid_steps(ppos, np_v)], roundi(n.gx), roundi(n.gy), "npc")
		if shown == 0:
			var en: Label = UITheme.make_label("Tidak ada warga di wilayah ini sekarang.", UITheme.SMALL, UITheme.INK_DIM, false)
			en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_list_vb.add_child(en)


func _add_list_entry(title_s: String, sub_s: String, tx: int, ty: int, kind_s: String) -> void:
	var btn: Button = UITheme.make_button("%s\n%s" % [title_s, sub_s], Game.sprites, UITheme.SMALL, Vector2(0, 46))
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func() -> void:
		center_grid = Vector2(float(tx) + 0.5, float(ty) + 0.5)
		Game.set_waypoint(tx, ty, title_s, kind_s)
		waypoint_updated.emit(Game.get_waypoint())
		Game.sfx.play("click")
		_set_status("Pin dipasang ke %s." % title_s, Color(0.72, 0.18, 0.14))
		_rebuild_side()
		_canvas.queue_redraw()
	)
	_list_vb.add_child(btn)


func _handle_tile_click(tx: int, ty: int) -> void:
	var b: Rect2i = MapExploration.region_bounds(selected_region_id)
	if not b.has_point(Vector2i(tx, ty)):
		Game.sfx.play("error")
		_set_status("Area di luar %s belum dibuka — pilih wilayah terbuka di atas atau eksplorasi langsung." % _region_name(selected_region_id), Color(0.66, 0.22, 0.16))
		return
	var lbl: String = "%s (%d, %d)" % [_region_name(selected_region_id), tx, ty]
	var kind_s: String = "pin"
	if Game.exploration != null:
		for lm in Game.exploration.region_landmarks(selected_region_id, map_data):
			if Vector2i(int(lm["x"]), int(lm["y"])).distance_to(Vector2i(tx, ty)) <= 2.2:
				lbl = str(lm["name"])
				kind_s = "landmark"
				break
	if kind_s == "pin":
		for n in npcs:
			if MapExploration.region_id_for_tile(roundi(n.gx), roundi(n.gy)) == selected_region_id:
				if Vector2i(roundi(n.gx), roundi(n.gy)).distance_to(Vector2i(tx, ty)) <= 1.6:
					lbl = n.display_name
					kind_s = "npc"
					break
	Game.set_waypoint(tx, ty, lbl, kind_s)
	waypoint_updated.emit(Game.get_waypoint())
	Game.sfx.play("click")
	_set_status("Pin dipasang ke %s." % lbl, Color(0.72, 0.18, 0.14))
	_rebuild_side()
	_canvas.queue_redraw()


func _handle_tile_hover(tx: int, ty: int) -> void:
	if player == null:
		return
	var b: Rect2i = MapExploration.region_bounds(selected_region_id)
	if not b.has_point(Vector2i(tx, ty)):
		_set_status("Wilayah lain (belum dipilih atau belum dieksplorasi).", UITheme.INK_DIM)
		return
	var ppos := Vector2(player.gx, player.gy)
	var tpos := Vector2(float(tx), float(ty))
	var name_s: String = _region_name(selected_region_id)
	if Game.exploration != null:
		for lm in Game.exploration.region_landmarks(selected_region_id, map_data):
			if Vector2i(int(lm["x"]), int(lm["y"])).distance_to(Vector2i(tx, ty)) <= 1.8:
				name_s = str(lm["name"])
				break
	for n in npcs:
		if Vector2i(roundi(n.gx), roundi(n.gy)).distance_to(Vector2i(tx, ty)) <= 1.2:
			name_s = n.display_name
			break
	_set_status("%s (%d, %d) — %s · %d langkah" % [name_s, tx, ty, MapExploration.cardinal_dir(ppos, tpos), MapExploration.grid_steps(ppos, tpos)], UITheme.INK)


class _MapCanvas extends Control:
	var overlay: WorldMapOverlay
	var _dragging: bool = false
	var _drag_moved: bool = false
	var _drag_start: Vector2 = Vector2.ZERO
	var _center_start: Vector2 = Vector2.ZERO

	func _tile_px() -> float:
		return BASE_TILE_PX * overlay.zoom

	func _grid_to_px(gx: float, gy: float) -> Vector2:
		return size * 0.5 + (Vector2(gx, gy) - overlay.center_grid) * _tile_px()

	func _px_to_grid(p: Vector2) -> Vector2:
		return overlay.center_grid + (p - size * 0.5) / _tile_px()

	func _gui_input(event: InputEvent) -> void:
		if overlay == null or not overlay.is_open:
			return
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
				overlay._set_zoom(overlay.zoom + 0.18)
				accept_event()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
				overlay._set_zoom(overlay.zoom - 0.18)
				accept_event()
			elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				if not Game.get_waypoint().is_empty():
					Game.clear_waypoint()
					overlay.waypoint_updated.emit({})
					Game.sfx.play("click")
					overlay._set_status("Pin penunjuk arah dihapus.")
					overlay._rebuild_side()
					queue_redraw()
				accept_event()
			elif event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_MIDDLE:
				if event.pressed:
					_dragging = true
					_drag_moved = false
					_drag_start = event.position
					_center_start = overlay.center_grid
				else:
					if _dragging and not _drag_moved and event.button_index == MOUSE_BUTTON_LEFT:
						for nb in overlay._neighbor_rects:
							if (nb["rect"] as Rect2).has_point(event.position):
								overlay.select_region(str(nb["id"]))
								_dragging = false
								accept_event()
								return
						var g: Vector2 = _px_to_grid(event.position)
						overlay._handle_tile_click(floori(g.x), floori(g.y))
					_dragging = false
				accept_event()
		elif event is InputEventMouseMotion:
			if _dragging:
				var delta: Vector2 = event.position - _drag_start
				if delta.length() > 6.0:
					_drag_moved = true
				if _drag_moved:
					overlay.center_grid = _center_start - delta / _tile_px()
					queue_redraw()
			else:
				var gh: Vector2 = _px_to_grid(event.position)
				overlay._handle_tile_hover(floori(gh.x), floori(gh.y))

	func _draw_pin(tip: Vector2, col: Color) -> void:
		draw_circle(tip + Vector2(0, 1.5), 4.0, Color(0.08, 0.06, 0.04, 0.35))
		var poly := PackedVector2Array([
			tip,
			tip + Vector2(-7, -11),
			tip + Vector2(-8, -16),
			tip + Vector2(-5, -21),
			tip + Vector2(0, -23),
			tip + Vector2(5, -21),
			tip + Vector2(8, -16),
			tip + Vector2(7, -11),
		])
		draw_colored_polygon(poly, col)
		draw_polyline(PackedVector2Array([poly[0], poly[1], poly[2], poly[3], poly[4], poly[5], poly[6], poly[7], poly[0]]), Color.WHITE, 1.8)
		draw_circle(tip + Vector2(0, -15), 3.6, Color.WHITE)
		draw_circle(tip + Vector2(0, -15), 1.6, Color(0.22, 0.16, 0.14))

	func _draw() -> void:
		if overlay == null or overlay.map_data == null or Game.exploration == null:
			return
		var md: MapData = overlay.map_data
		var b: Rect2i = MapExploration.region_bounds(overlay.selected_region_id)
		var tpx: float = _tile_px()

		# 1. Latar kabut luar region
		draw_rect(Rect2(Vector2.ZERO, size), FOG_BG)
		var fog_step: float = maxf(24.0, tpx * 2.5)
		var fy: float = 0.0
		while fy < size.y:
			var fx: float = 0.0
			while fx < size.x:
				if (int(fx / fog_step) + int(fy / fog_step)) % 2 == 0:
					draw_rect(Rect2(fx, fy, fog_step, fog_step), FOG_CLOUD)
				fx += fog_step
			fy += fog_step

		# Bingkai region aktif
		var reg_tl: Vector2 = _grid_to_px(float(b.position.x), float(b.position.y))
		var reg_sz := Vector2(float(b.size.x) * tpx, float(b.size.y) * tpx)
		draw_rect(Rect2(reg_tl - Vector2(3, 3), reg_sz + Vector2(6, 6)), Color(0.24, 0.18, 0.12, 0.95))

		# 2. Medan pixel-art kaya detail di dalam region aktif saja
		for ty in range(b.position.y, b.end.y):
			for tx in range(b.position.x, b.end.x):
				var k: String = md.kind_at(tx, ty)
				if k.is_empty():
					continue
				var elev: int = md.height_at(tx, ty)
				var r := Rect2(_grid_to_px(float(tx), float(ty)), Vector2(tpx + 0.5, tpx + 0.5))
				var h_val: int = absi((tx * 73856093) ^ (ty * 19349663)) % 17
				var shade: float = 1.0 + 0.08 * float(elev)
				var col := Color(0.32, 0.62, 0.27)
				match k:
					"grass":
						col = Color(0.34, 0.65, 0.28) if (h_val % 3 == 0) else (Color(0.29, 0.59, 0.25) if (h_val % 3 == 1) else Color(0.31, 0.62, 0.26))
					"path":
						col = Color(0.82, 0.67, 0.41) if (h_val % 2 == 0) else Color(0.77, 0.62, 0.37)
					"sand":
						col = Color(0.88, 0.79, 0.53)
					"water":
						col = Color(0.58, 0.46, 0.30) if overlay.dry_world else (Color(0.18, 0.52, 0.78) if (h_val % 3 == 0) else Color(0.22, 0.56, 0.82))
					"farmland":
						col = Color(0.49, 0.34, 0.20)
					"planks":
						col = Color(0.60, 0.42, 0.25)
					"stone":
						col = Color(0.62, 0.62, 0.60) if (h_val % 2 == 0) else Color(0.56, 0.57, 0.56)
					"paddy":
						col = Color(0.32, 0.56, 0.50)
				col = Color(minf(1.0, col.r * shade), minf(1.0, col.g * shade), minf(1.0, col.b * shade))

				if overlay.farm != null and overlay.farm.plots.has(Vector2i(tx, ty)):
					var fp: Dictionary = overlay.farm.plots[Vector2i(tx, ty)]
					if fp.get("crop", null) != null:
						col = Color(0.95, 0.80, 0.26) if int(fp.get("stage", 0)) >= 3 else Color(0.40, 0.74, 0.28)
					elif int(fp.get("till_stage", 1)) >= 1:
						col = Color(0.34, 0.22, 0.13)

				draw_rect(r, col)

				# Detil pixel-art kecil per jenis tanah
				if k == "path":
					var edge_c := Color(0.54, 0.38, 0.22, 0.75)
					if md.kind_at(tx, ty - 1) == "grass":
						draw_rect(Rect2(r.position, Vector2(r.size.x, maxf(1.5, tpx * 0.12))), edge_c)
					if md.kind_at(tx, ty + 1) == "grass":
						draw_rect(Rect2(r.position.x, r.end.y - maxf(1.5, tpx * 0.12), r.size.x, maxf(1.5, tpx * 0.12)), edge_c)
					if md.kind_at(tx - 1, ty) == "grass":
						draw_rect(Rect2(r.position, Vector2(maxf(1.5, tpx * 0.12), r.size.y)), edge_c)
					if md.kind_at(tx + 1, ty) == "grass":
						draw_rect(Rect2(r.end.x - maxf(1.5, tpx * 0.12), r.position.y, maxf(1.5, tpx * 0.12), r.size.y), edge_c)
				elif k == "water" and not overlay.dry_world:
					var bank_c := Color(0.76, 0.68, 0.48, 0.8)
					if md.kind_at(tx, ty - 1) != "water" and md.kind_at(tx, ty - 1) != "":
						draw_rect(Rect2(r.position, Vector2(r.size.x, maxf(1.5, tpx * 0.14))), bank_c)
					if h_val == 2 or h_val == 9:
						draw_line(r.position + Vector2(tpx * 0.2, tpx * 0.55), r.position + Vector2(tpx * 0.72, tpx * 0.55), Color(0.68, 0.90, 1.0, 0.55), 1.2)
				elif k == "planks":
					draw_line(r.position + Vector2(0, r.size.y * 0.5), Vector2(r.end.x, r.position.y + r.size.y * 0.5), Color(0.36, 0.23, 0.12, 0.7), 1.0)
				elif k == "grass" and h_val == 0:
					draw_rect(Rect2(r.position + Vector2(tpx * 0.35, tpx * 0.4), Vector2(2.0, 2.0)), Color(0.95, 0.88, 0.45, 0.65))
				elif k == "grass" and h_val == 11:
					draw_rect(Rect2(r.position + Vector2(tpx * 0.55, tpx * 0.3), Vector2(2.0, 2.0)), Color(0.98, 0.96, 0.90, 0.6))

				# Tebing selatan / air terjun untuk elevasi > 0
				if elev > 0 and ty + 1 < b.end.y and md.height_at(tx, ty + 1) < elev:
					var cliff_h: float = maxf(3.0, tpx * 0.28)
					var cliff_col: Color = Color(0.58, 0.84, 0.98) if (k == "water" and not overlay.dry_world) else Color(0.42, 0.33, 0.25)
					draw_rect(Rect2(r.position.x, r.end.y - cliff_h, r.size.x, cliff_h), cliff_col)

		# 3. Sprite objek pixel-art asli (diurutkan atas -> bawah)
		var draw_objs: Array[Dictionary] = []
		var obj_lists: Array = []
		if md is ChunkWorld:
			for ch in (md as ChunkWorld).chunks.values():
				if str(ch.get("state", "hidden")) != "hidden":
					obj_lists.append(ch["objects"])
		else:
			obj_lists.append(md.objects)
		for lst in obj_lists:
			for o in lst:
				var ox_i: int = int(o["x"])
				var oy_i: int = int(o["y"])
				if not b.has_point(Vector2i(ox_i, oy_i)):
					continue
				var def: Dictionary = o["def"]
				var cat: String = str(def.get("category", ""))
				var sp_nm: String = str(def.get("sprite", ""))
				if cat in ["building", "tree", "bush", "rock", "water", "fence"] or (cat == "decor" and sp_nm in MAP_DECOR_SPRITES):
					draw_objs.append(o)
		draw_objs.sort_custom(func(a: Dictionary, b_o: Dictionary) -> bool: return float(a["cy"]) < float(b_o["cy"]))

		for o in draw_objs:
			var def: Dictionary = o["def"]
			var sp_n: String = str(def.get("sprite", ""))
			if int(def.get("frames", 1)) > 1:
				sp_n = "%s_0" % sp_n
			var tex: Texture2D = Game.sprites.get_tex(sp_n)
			var anc: Vector2 = Game.sprites.get_anchor(sp_n)
			var sz_t: Vector2 = tex.get_size()
			var cat_s: String = str(def.get("category", ""))
			var sc: float = tpx / 28.0
			if sp_n.begins_with("windmill"):
				sc = tpx / 44.0
			elif cat_s == "tree":
				sc = tpx / 32.0
			elif cat_s == "building":
				sc = tpx / 25.0
			var pos_c: Vector2 = _grid_to_px(float(o["cx"]) + 0.5, float(o["cy"]) + 0.5)
			var dst := Rect2(pos_c.x - anc.x * sc, pos_c.y - anc.y * sc, sz_t.x * sc, sz_t.y * sc)
			draw_texture_rect(tex, dst, false)

		var font: Font = UITheme.get_font()

		# 4. Warga (NPC) & Tengkulak (berlian emas) di region ini
		for n in overlay.npcs:
			if n.hidden:
				continue
			var ni := Vector2i(roundi(n.gx), roundi(n.gy))
			if not b.has_point(ni):
				continue
			var np_pos: Vector2 = _grid_to_px(n.gx + 0.5, n.gy + 0.5)
			if n.role == "tengkulak":
				var dia := PackedVector2Array([
					np_pos + Vector2(0, -7), np_pos + Vector2(6, 0), np_pos + Vector2(0, 7), np_pos + Vector2(-6, 0),
				])
				draw_colored_polygon(dia, Color(1.0, 0.84, 0.22))
				draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(0.24, 0.14, 0.04), 1.4)
			else:
				draw_circle(np_pos, 4.4, Color(0.12, 0.08, 0.06))
				draw_circle(np_pos, 2.8, Color(0.98, 0.72, 0.36) if n.role == "merchant" else Color(0.96, 0.48, 0.54))

		# 5. Badge nama lokasi mengambang (anti-tumpang tindih & hindari Pin aktif)
		var wp_chk: Dictionary = Game.get_waypoint()
		var pin_box := Rect2()
		if not wp_chk.is_empty():
			var wti_c := Vector2i(int(wp_chk["x"]), int(wp_chk["y"]))
			if b.has_point(wti_c):
				var p_tip: Vector2 = _grid_to_px(float(wti_c.x) + 0.5, float(wti_c.y) + 0.5)
				pin_box = Rect2(p_tip.x - 12.0, p_tip.y - 26.0, 24.0, 28.0)

		if overlay.zoom >= 0.72:
			var lms: Array[Dictionary] = Game.exploration.region_landmarks(overlay.selected_region_id, md)
			lms.sort_custom(func(a: Dictionary, b_l: Dictionary) -> bool: return int(a.get("priority", 2)) < int(b_l.get("priority", 2)))
			var placed_rects: Array[Rect2] = []
			for lm in lms:
				var prio: int = int(lm.get("priority", 2))
				if overlay.zoom < 1.15 and prio > 2:
					continue
				var lp: Vector2 = _grid_to_px(float(lm["x"]) + 0.5, float(lm["y"]) + 0.5)
				if lp.x < 10 or lp.x > size.x - 10 or lp.y < 10 or lp.y > size.y - 10:
					continue
				var txt: String = str(lm["name"])
				var tw: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 12.0
				var lh: float = 20.0
				var px_l: float = clampf(lp.x - tw * 0.5, 10.0, size.x - tw - 10.0)
				var py_l: float = clampf(lp.y - 26.0, 40.0, size.y - lh - 12.0)
				var pill_r := Rect2(px_l, py_l, tw, lh)
				if pill_r.intersects(Rect2(0.0, 0.0, 56.0, 56.0)):
					pill_r.position.x = minf(60.0, size.x - tw - 10.0)
				if pin_box.has_area() and pill_r.intersects(pin_box):
					pill_r.position.y = minf(pin_box.end.y + 6.0, size.y - lh - 12.0)
				var clash: bool = false
				for pr in placed_rects:
					if pill_r.intersects(pr.grow(3.0)):
						clash = true
						break
				if clash:
					continue
				placed_rects.append(pill_r)
				draw_rect(pill_r, Color(0.98, 0.96, 0.90, 0.90))
				draw_rect(pill_r, Color(0.42, 0.34, 0.24, 0.85), false, 1.2)
				draw_string(font, pill_r.position + Vector2(6, 15), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.20, 0.14, 0.08))

		# 6. Tujuan Cerita
		if bool(overlay.story_info.get("has_target", false)):
			var st: Vector2i = overlay.story_info["tile"]
			var st_in_reg: bool = b.has_point(st)
			var st_exp: bool = Game.exploration.is_tile_explored(st.x, st.y, md)
			var sp_s: Vector2 = _grid_to_px(float(st.x) + 0.5, float(st.y) + 0.5)
			if st_in_reg and sp_s.x > 16 and sp_s.x < size.x - 16 and sp_s.y > 16 and sp_s.y < size.y - 16:
				var pulse_s: float = 6.5 + 1.5 * sin(overlay._pulse_t * 4.5)
				draw_circle(sp_s, pulse_s + 2.0, Color(0.10, 0.08, 0.04, 0.9))
				draw_circle(sp_s, pulse_s, STORY_COLOR)
			else:
				var ctr: Vector2 = size * 0.5
				var dv: Vector2 = sp_s - ctr
				var ke: float = minf((ctr.x - 36.0) / maxf(absf(dv.x), 0.001), (ctr.y - 42.0) / maxf(absf(dv.y), 0.001))
				var ep: Vector2 = ctr + dv * ke
				var dn: Vector2 = dv.normalized() if dv.length_squared() > 0.01 else Vector2.UP
				var perp := Vector2(-dn.y, dn.x)
				draw_colored_polygon(PackedVector2Array([ep + dn * 10.0, ep - dn * 6.0 + perp * 7.0, ep - dn * 6.0 - perp * 7.0]), STORY_COLOR)
				if not st_exp:
					draw_string(font, ep + Vector2(-4, -12), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, STORY_COLOR)

		# 7. Pemain & Pin Tetesan Merah
		var player_in_reg: bool = (overlay.player != null and b.has_point(Vector2i(roundi(overlay.player.gx), roundi(overlay.player.gy))))
		var wp: Dictionary = Game.get_waypoint()
		if not wp.is_empty():
			var wti := Vector2i(int(wp["x"]), int(wp["y"]))
			if b.has_point(wti):
				var tile_r := Rect2(_grid_to_px(float(wti.x), float(wti.y)), Vector2(tpx, tpx))
				draw_rect(tile_r, Color(1.0, 0.90, 0.25, 0.28))
				draw_rect(tile_r, Color(1.0, 0.88, 0.22, 0.95), false, 2.0)
				var w_tip: Vector2 = tile_r.position + tile_r.size * 0.5
				if player_in_reg:
					var p_sc: Vector2 = _grid_to_px(overlay.player.gx + 0.5, overlay.player.gy + 0.5)
					draw_dashed_line(p_sc, w_tip, Color(1.0, 0.36, 0.28, 0.82), 2.2, 6.0)
				_draw_pin(w_tip, PIN_COLOR)

		if player_in_reg:
			var pp: Vector2 = _grid_to_px(overlay.player.gx + 0.5, overlay.player.gy + 0.5)
			var pr: float = 5.5 + 1.2 * sin(overlay._pulse_t * 4.0)
			draw_circle(pp, pr + 2.2, Color(0.10, 0.08, 0.06, 0.9))
			draw_circle(pp, pr, Color.WHITE)
			var fv := Vector2.DOWN
			match overlay.player.facing:
				"up": fv = Vector2.UP
				"left": fv = Vector2.LEFT
				"right": fv = Vector2.RIGHT
			draw_circle(pp + fv * (pr + 3.0), 2.5, PIN_COLOR)

		# 8. Badge arah tetangga HANYA untuk wilayah yang sudah dieksplorasi
		overlay._neighbor_rects.clear()
		var cur_ctr := Vector2(float(b.position.x) + float(b.size.x) * 0.5, float(b.position.y) + float(b.size.y) * 0.5)
		var dirs_used: Dictionary = {}
		for rg in Game.exploration.discovered_regions(md):
			var rid: String = str(rg["id"])
			if rid == overlay.selected_region_id:
				continue
			var rc := Vector2(float(rg["x"]), float(rg["y"]))
			var diff: Vector2 = rc - cur_ctr
			var side: String = ""
			if absf(diff.x) >= absf(diff.y):
				side = "T" if diff.x > 0.0 else "B"
			else:
				side = "S" if diff.y > 0.0 else "U"
			if dirs_used.has(side):
				continue
			dirs_used[side] = true
			var arrow_s: String = "← " if side == "B" else ("→ " if side == "T" else ("↑ " if side == "U" else "↓ "))
			var btxt: String = arrow_s + str(rg["name"])
			var bw: float = font.get_string_size(btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16.0
			var bp := Vector2(12.0, size.y * 0.5 - 12.0)
			if side == "T":
				bp = Vector2(size.x - bw - 12.0, size.y * 0.5 - 12.0)
			elif side == "U":
				bp = Vector2(size.x * 0.5 - bw * 0.5, 10.0)
			elif side == "S":
				bp = Vector2(size.x * 0.5 - bw * 0.5, size.y - 34.0)
			var br := Rect2(bp, Vector2(bw, 24.0))
			draw_rect(br, Color(0.22, 0.16, 0.10, 0.90))
			draw_rect(br, Color(0.95, 0.84, 0.52, 0.90), false, 1.5)
			draw_string(font, br.position + Vector2(8, 17), btxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.92, 0.68))
			overlay._neighbor_rects.append({"rect": br, "id": rid})

		# 9. Kompas Mata Angin (U / T / S / B) di pojok kanan-atas
		var cc := Vector2(size.x - 42.0, 42.0)
		draw_circle(cc, 28.0, Color(0.14, 0.10, 0.07, 0.86))
		draw_arc(cc, 28.0, 0.0, TAU, 24, Color(0.86, 0.72, 0.44, 0.92), 2.0)
		draw_line(cc + Vector2(0, -14), cc + Vector2(0, 14), Color(0.95, 0.88, 0.72, 0.65), 1.5)
		draw_line(cc + Vector2(-14, 0), cc + Vector2(14, 0), Color(0.95, 0.88, 0.72, 0.65), 1.5)
		draw_colored_polygon(PackedVector2Array([cc + Vector2(0, -17), cc + Vector2(-4, -8), cc + Vector2(4, -8)]), PIN_COLOR)
		draw_string(font, cc + Vector2(-4, -18), "U", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, STORY_COLOR)
		draw_string(font, cc + Vector2(-4, 27), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.82, 0.72))
		draw_string(font, cc + Vector2(16, 4), "T", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.82, 0.72))
		draw_string(font, cc + Vector2(-24, 4), "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.82, 0.72))
