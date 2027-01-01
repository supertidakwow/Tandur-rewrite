class_name LandManagementOverlay
extends CanvasLayer
## Overlay Manajemen Lahan & Tanah (tombol L):
## Tab 0: Ringkasan & Petak (dashboard agronomi, stok air + Ambil Air harian, peta 10x6 interaktif, inspektor & rekomendasi).
## Tab 1: Toko Sarana Lahan (Pupuk Kompos, Kapur Dolomit, Mulsa Organik, Unit Irigasi, Unit Drainase).

signal closed
signal supply_bought(item_id: String, qty: int)

const TAB_OVERVIEW: int = 0
const TAB_SHOP: int = 1
const FARM_X0: int = 14
const FARM_Y0: int = 24
const FARM_W: int = 10
const FARM_H: int = 6
const SUPPLY_IDS: Array[String] = ["fertilizer", "lime", "mulch", "irrigation", "drainage"]
const SLOT_HINTS: Dictionary = {
	"fertilizer": "Tas (G) -> Hotbar",
	"lime": "Tas (G) -> Hotbar",
	"mulch": "Tas (G) -> Hotbar",
	"irrigation": "Tech Lv.2 (Segera)",
	"drainage": "Tech Lv.2 (Segera)",
}

var is_open: bool = false
var current_tab: int = TAB_OVERVIEW
var selected_tile: Vector2i = Vector2i(FARM_X0, FARM_Y0)

var _farm: FarmField = null
var _root: Control
var _panel: PanelContainer
var _tab_ov_btn: Button
var _tab_shop_btn: Button
var _gold_lbl: Label
var _water_lbl: Label
var _refill_btn: Button
var _overview_view: VBoxContainer
var _shop_view: VBoxContainer
var _summary_box: HBoxContainer
var _plot_grid: GridContainer
var _inspector_box: VBoxContainer
var _shop_grid: GridContainer
var _status_lbl: Label
var _status_msg: String = ""
var _status_col: Color = UITheme.INK_DIM


func _ready() -> void:
	layer = 26
	visible = false
	_build()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.02, 0.05, 0.58)
	_root.add_child(dim)

	_panel = UITheme.make_panel(Game.sprites, "paper", 16)
	_root.add_child(_panel)
	get_viewport().size_changed.connect(_relayout)
	_relayout()

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	_panel.add_child(outer)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)

	header.add_child(UITheme.make_label("Manajemen Lahan", UITheme.BODY, UITheme.INK, false))

	_tab_ov_btn = UITheme.make_button("Ringkasan & Petak", Game.sprites, UITheme.SMALL, Vector2(180, 36))
	_tab_ov_btn.pressed.connect(func() -> void:
		current_tab = TAB_OVERVIEW
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_ov_btn)

	_tab_shop_btn = UITheme.make_button("Toko Sarana Lahan", Game.sprites, UITheme.SMALL, Vector2(180, 36))
	_tab_shop_btn.pressed.connect(func() -> void:
		current_tab = TAB_SHOP
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_shop_btn)

	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)

	_water_lbl = UITheme.make_label("Air: 100/100", UITheme.SMALL, Color(0.14, 0.36, 0.62), false)
	_water_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_water_lbl)

	var coin_ic := TextureRect.new()
	coin_ic.texture = Game.sprites.get_tex("icon_coin")
	coin_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_ic.custom_minimum_size = Vector2(24, 24)
	coin_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(coin_ic)

	_gold_lbl = UITheme.make_label("0", UITheme.UI, UITheme.INK, false)
	_gold_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_gold_lbl)

	var div := ColorRect.new()
	div.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.45)
	div.custom_minimum_size = Vector2(0, 2)
	outer.add_child(div)

	# TAB 0: Ringkasan & Petak
	_overview_view = VBoxContainer.new()
	_overview_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_overview_view.add_theme_constant_override("separation", 10)
	outer.add_child(_overview_view)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	_overview_view.add_child(top_bar)

	_summary_box = HBoxContainer.new()
	_summary_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_box.add_theme_constant_override("separation", 8)
	top_bar.add_child(_summary_box)

	_refill_btn = UITheme.make_button("Ambil Air (+40)", Game.sprites, UITheme.SMALL, Vector2(166, 40))
	_refill_btn.pressed.connect(_try_daily_refill)
	top_bar.add_child(_refill_btn)

	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 14)
	_overview_view.add_child(body_hb)

	# Kiri: Peta petak sawah 10x6
	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 6)
	body_hb.add_child(left_vb)

	left_vb.add_child(UITheme.make_label("Peta Kebun — klik petak untuk melihat detail", UITheme.SMALL, UITheme.INK, false))

	var grid_panel := PanelContainer.new()
	var g_sb := StyleBoxFlat.new()
	g_sb.bg_color = Color(0.24, 0.19, 0.14, 0.92)
	g_sb.border_color = Color(0.42, 0.31, 0.20, 1.0)
	g_sb.set_border_width_all(2)
	g_sb.set_content_margin_all(8)
	g_sb.set_corner_radius_all(6)
	grid_panel.add_theme_stylebox_override("panel", g_sb)
	left_vb.add_child(grid_panel)

	_plot_grid = GridContainer.new()
	_plot_grid.columns = FARM_W
	_plot_grid.add_theme_constant_override("h_separation", 4)
	_plot_grid.add_theme_constant_override("v_separation", 4)
	grid_panel.add_child(_plot_grid)

	var legend_lbl: Label = UITheme.make_label(
		"Warna: Coklat belum diolah · Hijau sehat · Biru tergenang · Oranye gulma · Ungu pH\nTanda: 2 gembur · M mulsa · G gulma · ! hama/sakit",
		UITheme.SMALL, UITheme.INK_DIM, false
	)
	legend_lbl.custom_minimum_size = Vector2(460, 0)
	legend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(legend_lbl)

	# Kanan: Inspektor petak
	var insp_panel := PanelContainer.new()
	insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var i_sb := StyleBoxFlat.new()
	i_sb.bg_color = Color(0.95, 0.91, 0.80, 0.95)
	i_sb.border_color = Color(0.54, 0.42, 0.28, 0.9)
	i_sb.set_border_width_all(2)
	i_sb.set_content_margin_all(12)
	i_sb.set_corner_radius_all(6)
	insp_panel.add_theme_stylebox_override("panel", i_sb)
	body_hb.add_child(insp_panel)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	insp_panel.add_child(insp_scroll)

	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 6)
	insp_scroll.add_child(_inspector_box)

	# TAB 1: Toko Sarana Lahan
	_shop_view = VBoxContainer.new()
	_shop_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shop_view.add_theme_constant_override("separation", 10)
	outer.add_child(_shop_view)

	var shop_intro: Label = UITheme.make_label(
		"Sarana perawatan tanah. Setelah dibeli, pasang ke slot 3–7 lewat Tas (G).",
		UITheme.SMALL, UITheme.INK_DIM, false
	)
	shop_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_shop_view.add_child(shop_intro)

	var shop_scroll := ScrollContainer.new()
	shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shop_view.add_child(shop_scroll)

	_shop_grid = GridContainer.new()
	_shop_grid.columns = 3
	_shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_grid.add_theme_constant_override("h_separation", 10)
	_shop_grid.add_theme_constant_override("v_separation", 10)
	shop_scroll.add_child(_shop_grid)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	outer.add_child(footer)

	_status_lbl = UITheme.make_label("Tekan L atau Esc untuk menutup  ·  Sumur desa mengisi +50 air", UITheme.SMALL, UITheme.INK_DIM, false)
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status_lbl)

	var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.SMALL, Vector2(140, 38))
	btn_close.pressed.connect(close)
	footer.add_child(btn_close)


func _relayout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	UITheme.fit_centered_panel(_panel, vp, 1140.0, 650.0)
	if _shop_grid != null:
		_shop_grid.columns = 2 if vp.x < 1100.0 else 3


func open(farm_ref: FarmField, start_tab: int = TAB_OVERVIEW, focus_tile: Vector2i = Vector2i(-1, -1)) -> void:
	_farm = farm_ref
	current_tab = start_tab
	if focus_tile.x >= FARM_X0 and focus_tile.x < FARM_X0 + FARM_W and focus_tile.y >= FARM_Y0 and focus_tile.y < FARM_Y0 + FARM_H:
		selected_tile = focus_tile
	_status_msg = ""
	_relayout()
	_rebuild()
	is_open = true
	visible = true


func close() -> void:
	is_open = false
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("land_panel"):
		get_viewport().set_input_as_handled()
		close()


func _set_status(msg: String, col: Color) -> void:
	_status_msg = msg
	_status_col = col
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


func _try_daily_refill() -> void:
	var today: int = Game.clock.day
	if int(Game.get_var("water_refill_day", 0)) == today:
		Game.sfx.play("error")
		_set_status("Sudah ambil air hari ini! Kunjungi sumur desa atau tunggu besok.", Color(0.68, 0.22, 0.16))
		return
	Game.set_var("water_refill_day", today)
	var after: int = Game.add_water(40)
	Game.sfx.play("water")
	_set_status("Stok air diisi +40 (sekarang %d/100)." % after, Color(0.16, 0.45, 0.24))
	_rebuild()


func _try_buy_supply(item_id: String, qty: int) -> void:
	if not Game.inv.buy(item_id, qty):
		Game.sfx.play("error")
		_set_status("Koin tidak cukup untuk membeli %d %s." % [qty, Game.items.item_name(item_id)], Color(0.68, 0.22, 0.16))
		return
	Game.sfx.play("coin")
	_set_status("Berhasil membeli +%d %s!" % [qty, Game.items.item_name(item_id)], Color(0.16, 0.45, 0.24))
	supply_bought.emit(item_id, qty)
	_rebuild()


func _make_stat_chip(label_s: String, val_s: String, accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.91, 0.80, 0.96)
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_content_margin_all(5)
	sb.set_corner_radius_all(4)
	p.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	p.add_child(vb)
	vb.add_child(UITheme.make_label(label_s, UITheme.SMALL, UITheme.INK_DIM, false))
	vb.add_child(UITheme.make_label(val_s, UITheme.SMALL, UITheme.INK, false))
	return p


func _plot_tile_color(pos: Vector2i) -> Color:
	if _farm == null or not _farm.plots.has(pos):
		return Color(0.56, 0.45, 0.33, 1.0)
	var p: Dictionary = _farm.plots[pos]
	var st_s: String = str(p.get("status", ""))
	if not st_s.is_empty():
		return Color(0.82, 0.32, 0.26, 1.0)
	var moisture: int = int(p.get("moisture", 45))
	var drained: bool = _farm.is_drained_tile(pos)
	if moisture > 85 and not drained:
		return Color(0.24, 0.48, 0.78, 1.0)
	if int(p.get("weed_level", 0)) > 0:
		return Color(0.76, 0.56, 0.20, 1.0)
	var ph: float = float(p.get("soil_ph", 6.5))
	if ph < 5.5 or ph > 7.6:
		return Color(0.62, 0.36, 0.66, 1.0)
	if int(p.get("soil_fertility", 75)) < 45:
		return Color(0.50, 0.34, 0.20, 1.0)
	if p["crop"] != null:
		return Color(0.26, 0.62, 0.32, 1.0)
	return Color(0.38, 0.54, 0.30, 1.0)


func _plot_badge_text(pos: Vector2i) -> String:
	if _farm == null or not _farm.plots.has(pos):
		return "·"
	var p: Dictionary = _farm.plots[pos]
	var tags: PackedStringArray = PackedStringArray()
	if bool(p.get("has_irrigation", false)):
		tags.append("I")
	elif _farm.is_irrigated_tile(pos):
		tags.append("+")
	if bool(p.get("has_drainage", false)):
		tags.append("D")
	if int(p.get("till_stage", 1)) >= 2:
		tags.append("2")
	if int(p.get("mulch_days", 0)) > 0:
		tags.append("M")
	if int(p.get("weed_level", 0)) > 0:
		tags.append("G")
	if not str(p.get("status", "")).is_empty():
		tags.append("!")
	return "".join(tags) if not tags.is_empty() else "1"


func _rebuild() -> void:
	_gold_lbl.text = Game.fmt_num(Game.inv.gold())
	var ws: int = Game.water_supply()
	_water_lbl.text = "Air: %d/100" % ws
	var can_refill: bool = int(Game.get_var("water_refill_day", 0)) != Game.clock.day
	_refill_btn.disabled = not can_refill
	_refill_btn.text = "Ambil Air (+40)" if can_refill else "Sudah Diambil"

	_tab_ov_btn.disabled = (current_tab == TAB_OVERVIEW)
	_tab_shop_btn.disabled = (current_tab == TAB_SHOP)
	_overview_view.visible = (current_tab == TAB_OVERVIEW)
	_shop_view.visible = (current_tab == TAB_SHOP)

	if not _status_msg.is_empty():
		_status_lbl.text = _status_msg
		_status_lbl.add_theme_color_override("font_color", _status_col)
	else:
		_status_lbl.text = "Tekan L atau Esc untuk menutup  ·  Sumur desa mengisi +50 air"
		_status_lbl.add_theme_color_override("font_color", UITheme.INK_DIM)

	if current_tab == TAB_OVERVIEW:
		_rebuild_overview()
	else:
		_rebuild_shop()


func _rebuild_overview() -> void:
	for c in _summary_box.get_children():
		c.queue_free()
	for c in _plot_grid.get_children():
		c.queue_free()

	var sum: Dictionary = _farm.land_summary() if _farm != null else {}
	var tilled: int = int(sum.get("tilled", 0))
	var weeds_n: int = int(sum.get("weeds", 0))
	var wlog_n: int = int(sum.get("waterlogged", 0))
	var avg_ph: float = float(sum.get("avg_ph", 6.5))
	_summary_box.add_child(_make_stat_chip("Petak Diolah", "%d / 60" % tilled, Color(0.45, 0.34, 0.22)))
	_summary_box.add_child(_make_stat_chip("Kesuburan", "%d%%" % int(sum.get("avg_fertility", 0)), Color(0.24, 0.56, 0.28)))
	_summary_box.add_child(_make_stat_chip("Kelembapan", "%d%%" % int(sum.get("avg_moisture", 0)), Color(0.22, 0.48, 0.72)))
	_summary_box.add_child(_make_stat_chip("pH Tanah", "%.1f · %s" % [avg_ph, FarmField.ph_status(avg_ph)], Color(0.56, 0.36, 0.62)))
	var care_txt: String = "Semua aman" if (weeds_n == 0 and wlog_n == 0) else ("%d gulma · %d genang" % [weeds_n, wlog_n])
	_summary_box.add_child(_make_stat_chip("Perawatan", care_txt, Color(0.76, 0.44, 0.16) if (weeds_n + wlog_n) > 0 else Color(0.24, 0.56, 0.28)))

	for dy in range(FARM_H):
		for dx in range(FARM_W):
			var pos := Vector2i(FARM_X0 + dx, FARM_Y0 + dy)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(52, 46)
			btn.text = _plot_badge_text(pos)
			btn.add_theme_font_override("font", UITheme.get_font())
			btn.add_theme_font_size_override("font_size", UITheme.SMALL)
			var base_col: Color = _plot_tile_color(pos)
			var sb := StyleBoxFlat.new()
			sb.bg_color = base_col
			sb.set_corner_radius_all(4)
			if pos == selected_tile:
				sb.border_color = UITheme.GOLD
				sb.set_border_width_all(3)
			else:
				sb.border_color = Color(0.14, 0.10, 0.06, 0.75)
				sb.set_border_width_all(1)
			btn.add_theme_stylebox_override("normal", sb)
			var sb_h: StyleBoxFlat = sb.duplicate()
			sb_h.bg_color = base_col.lightened(0.14)
			btn.add_theme_stylebox_override("hover", sb_h)
			btn.add_theme_stylebox_override("pressed", sb_h)
			btn.add_theme_color_override("font_color", UITheme.CREAM)
			var captured := pos
			btn.pressed.connect(func() -> void:
				selected_tile = captured
				Game.sfx.play("click")
				_rebuild_overview()
			)
			_plot_grid.add_child(btn)

	_rebuild_inspector()


func _rebuild_inspector() -> void:
	for c in _inspector_box.get_children():
		c.queue_free()
	var s_type: String = FarmField.soil_type_at(selected_tile.x, selected_tile.y)
	var s_name: String = Game.seeds.soil_name(s_type)
	_inspector_box.add_child(UITheme.make_label("Petak (%d, %d) — %s" % [selected_tile.x, selected_tile.y, s_name], UITheme.UI, UITheme.INK, false))

	if _farm == null or not _farm.plots.has(selected_tile):
		_inspector_box.add_child(UITheme.make_label("Status: Belum dicangkul.", UITheme.SMALL, UITheme.INK_DIM, false))
		_inspector_box.add_child(UITheme.make_label("Kesuburan dasar: %d%% | Kelembapan dasar: %d%% | pH dasar: %.1f" % [
			Game.seeds.soil_base_fertility(s_type),
			FarmField.default_moisture_for(s_type),
			FarmField.default_ph_for(s_type),
		], UITheme.SMALL, UITheme.INK_DIM, false))
		var rec0: Label = UITheme.make_label("Rekomendasi:\n• Gunakan Cangkul (Slot 1) di petak ini untuk membuka lahan (Tahap 1).\n• Cangkul sekali lagi sebelum tanam untuk menggemburkan (Tahap 2, +5% kecambah).", UITheme.SMALL, Color(0.18, 0.42, 0.22), false)
		rec0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(rec0)
		return

	var p: Dictionary = _farm.plots[selected_tile]
	var till_st: int = int(p.get("till_stage", 1))
	var moist: int = int(p.get("moisture", 45))
	var ph: float = float(p.get("soil_ph", 6.5))
	var n_v: int = int(p.get("nut_n", p.get("soil_fertility", 75)))
	var p_v: int = int(p.get("nut_p", p.get("soil_fertility", 75)))
	var k_v: int = int(p.get("nut_k", p.get("soil_fertility", 75)))
	var fert: int = int(p.get("soil_fertility", 75))
	var irr_cov: bool = _farm.is_irrigated_tile(selected_tile)
	var dr_cov: bool = _farm.is_drained_tile(selected_tile)
	var mulch_d: int = int(p.get("mulch_days", 0))
	var weed_l: int = int(p.get("weed_level", 0))
	var weed_d: int = int(p.get("weed_days", 0))
	var wlog_d: int = int(p.get("waterlog_days", 0))
	var last_c: String = str(p.get("last_crop", ""))
	var rep_c: int = int(p.get("repeat_count", 0))

	_inspector_box.add_child(UITheme.make_label("Pengolahan: %s" % ("Gembur (Tahap 2)" if till_st >= 2 else "Dicangkul (Tahap 1)"), UITheme.SMALL, UITheme.INK, false))
	_inspector_box.add_child(UITheme.make_label("Kesuburan: %d%%  ·  N %d · P %d · K %d" % [fert, n_v, p_v, k_v], UITheme.SMALL, UITheme.INK, false))
	_inspector_box.add_child(UITheme.make_label("Kelembapan: %d%%  ·  pH %.1f (%s)" % [moist, ph, FarmField.ph_status(ph)], UITheme.SMALL, UITheme.INK, false))
	if bool(p.get("has_irrigation", false)) or bool(p.get("has_drainage", false)) or irr_cov or dr_cov:
		_inspector_box.add_child(UITheme.make_label("Irigasi: %s  ·  Drainase: %s" % [
			"Aktif" if irr_cov else "Tech Lv.2",
			"Aktif" if dr_cov else "Tech Lv.2",
		], UITheme.SMALL, UITheme.INK, false))
	else:
		_inspector_box.add_child(UITheme.make_label("Irigasi & Drainase: segera hadir di Tech Lv.2", UITheme.SMALL, UITheme.INK_DIM, false))
	_inspector_box.add_child(UITheme.make_label("Mulsa: %s  ·  Gulma: %d/3 hari  ·  Genang: %d/3 hari" % [
		("%d hari" % mulch_d) if mulch_d > 0 else "Tidak ada",
		weed_d if weed_l > 0 else 0, wlog_d,
	], UITheme.SMALL, UITheme.INK, false))

	if p["crop"] != null:
		var cid: String = str(p["crop"])
		var vid: String = str(p.get("variety", "reguler"))
		var se: Dictionary = Game.seeds.get_entry_for(cid, vid)
		var wl: int = int(p.get("water_level", 1 if bool(p["watered"]) else 0))
		var wn: int = _farm.water_need_for(p)
		_inspector_box.add_child(UITheme.make_label("Tanaman: %s (%s) • Air hari ini: %d/%d • Tahap %d" % [
			str(se.get("commodity_name", cid)), str(se.get("variety_name", vid)), wl, wn, int(p["stage"]),
		], UITheme.SMALL, Color(0.16, 0.42, 0.22), false))
	elif not last_c.is_empty():
		_inspector_box.add_child(UITheme.make_label("Riwayat tanam: %s (berulang %dx)" % [last_c.capitalize(), rep_c + 1], UITheme.SMALL, UITheme.INK_DIM, false))

	var recs: Array[String] = []
	if not str(p.get("status", "")).is_empty():
		recs.append("Terserang %s! Gunakan Cangkul atau Penyiram untuk mengobati." % ("Hama" if str(p["status"]) == "pest" else "Penyakit"))
	if weed_l > 0:
		recs.append("Bersihkan gulma dengan Cangkul (Slot 1). Jika dibiarkan 3 hari, tanaman layu!")
	if moist > 85 and not dr_cov:
		recs.append("Tanah tergenang! Kurangi penyiraman / tunggu menguap (Unit Drainase hadir di Tech Lv.2).")
	if p["crop"] == null and weed_l == 0 and till_st < 2:
		recs.append("Cangkul lagi untuk menggemburkan tanah ke Tahap 2 (+5% kecambah).")
	if ph < 6.0:
		recs.append("Tanah masam! Tabur Kapur Dolomit (pasang lewat Tas G) untuk menaikkan pH.")
	elif ph > 7.5:
		recs.append("Tanah basa! Gunakan Mulsa Organik (pasang lewat Tas G) untuk menstabilkan pH ke 6.5.")
	if fert < 55:
		recs.append("Nutrisi rendah! Beri Pupuk Kompos (pasang lewat Tas G) atau istirahatkan petak.")
	if rep_c >= 1:
		recs.append("Risiko monokultur! Rotasi ke komoditas berbeda untuk bonus +5 N/P/K.")
	if recs.is_empty():
		recs.append("Kondisi petak prima! Siap menghasilkan panen terbaik.")

	var rec_lbl: Label = UITheme.make_label("Rekomendasi:\n• " + "\n• ".join(recs), UITheme.SMALL, Color(0.16, 0.34, 0.20), false)
	rec_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_box.add_child(rec_lbl)


func _rebuild_shop() -> void:
	for c in _shop_grid.get_children():
		c.queue_free()
	for sid in SUPPLY_IDS:
		var item: Dictionary = Game.items.get_item(sid)
		if item.is_empty():
			continue
		var coming_soon: bool = bool(item.get("coming_soon", false))
		var price: int = int(item.get("buy", 10))
		var stock: int = Game.inv.count(sid)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.86, 0.84, 0.78, 0.92) if coming_soon else Color(0.95, 0.91, 0.80, 0.96)
		csb.border_color = Color(0.50, 0.48, 0.44, 0.85) if coming_soon else Color(0.54, 0.42, 0.28, 0.9)
		csb.set_border_width_all(2)
		csb.set_content_margin_all(12)
		csb.set_corner_radius_all(6)
		card.add_theme_stylebox_override("panel", csb)
		_shop_grid.add_child(card)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 10)
		vb.add_child(top_r)

		var ic := TextureRect.new()
		ic.texture = Game.sprites.get_tex(str(item.get("icon", "icon_fertilizer")))
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(44, 44)
		if coming_soon:
			ic.modulate = Color(0.62, 0.62, 0.62, 0.65)
		top_r.add_child(ic)

		var t_vb := VBoxContainer.new()
		t_vb.add_theme_constant_override("separation", 2)
		t_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(t_vb)
		t_vb.add_child(UITheme.make_label(str(item["name"]), UITheme.UI, UITheme.INK_DIM if coming_soon else UITheme.INK, false))
		if coming_soon:
			t_vb.add_child(UITheme.make_label("Segera hadir di Tech Lv.2", UITheme.SMALL, Color(0.45, 0.36, 0.24), false))
		else:
			t_vb.add_child(UITheme.make_label("Stok: %d  ·  %d keping" % [stock, price], UITheme.SMALL, UITheme.INK_DIM, false))

		var d_lbl: Label = UITheme.make_label(str(item.get("desc", "")), UITheme.SMALL, UITheme.INK_DIM if coming_soon else UITheme.INK, false)
		d_lbl.custom_minimum_size = Vector2(240, 54)
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(d_lbl)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 8)
		vb.add_child(btn_row)

		if coming_soon:
			var b_lock: Button = UITheme.make_button("Segera Hadir · Tech Lv.2", Game.sprites, UITheme.SMALL, Vector2(240, 38))
			b_lock.disabled = true
			btn_row.add_child(b_lock)
		else:
			var b1: Button = UITheme.make_button("Beli 1 (%d)" % price, Game.sprites, UITheme.SMALL, Vector2(150, 38))
			b1.disabled = Game.inv.gold() < price
			var cap_id: String = sid
			b1.pressed.connect(func() -> void: _try_buy_supply(cap_id, 1))
			btn_row.add_child(b1)

			var b5: Button = UITheme.make_button("x5 (%d)" % (price * 5), Game.sprites, UITheme.SMALL, Vector2(120, 38))
			b5.disabled = Game.inv.gold() < price * 5
			b5.pressed.connect(func() -> void: _try_buy_supply(cap_id, 5))
			btn_row.add_child(b5)
