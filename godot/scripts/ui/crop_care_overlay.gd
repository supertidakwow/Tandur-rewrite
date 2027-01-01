class_name CropCareOverlay
extends CanvasLayer
## Overlay Pertumbuhan & Perawatan Tanaman (tombol K):
## Tab 0: Pantau & Kesehatan (KPI, peta kesehatan 10x6, stepper 4 fase, bar kesehatan, produktivitas lingkungan, rekomendasi).
## Tab 1: Toko Pupuk & Obat (Organik: Kompos & Cair; Anorganik: Urea & NPK; Pengendalian: Pestisida Nabati & Fungisida).

signal closed
signal care_item_bought(item_id: String, qty: int)

const TAB_MONITOR: int = 0
const TAB_SHOP: int = 1
const TAB_GUIDE: int = 2
const FARM_X0: int = 14
const FARM_Y0: int = 24
const FARM_W: int = 10
const FARM_H: int = 6

var is_open: bool = false
var current_tab: int = TAB_MONITOR
var selected_tile: Vector2i = Vector2i(FARM_X0, FARM_Y0)

var _farm: FarmField = null
var _root: Control
var _panel: PanelContainer
var _tab_mon_btn: Button
var _tab_shop_btn: Button
var _tab_guide_btn: Button
var _gold_lbl: Label
var _weather_lbl: Label
var _mon_view: VBoxContainer
var _shop_view: VBoxContainer
var _guide_view: VBoxContainer
var _kpi_box: HBoxContainer
var _plot_grid: GridContainer
var _inspector_box: VBoxContainer
var _shop_grid: GridContainer
var _guide_box: VBoxContainer
var _diag_msg: String = ""
var _diag_col: Color = UITheme.INK_DIM
var _status_lbl: Label
var _status_msg: String = ""
var _status_col: Color = UITheme.INK_DIM
var _weather_name: String = "clear"


func _ready() -> void:
	layer = 26
	visible = false
	_build()


func _make_card_style(bg: Color, border: Color, border_w: int = 2, pad: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_content_margin_all(pad)
	sb.set_corner_radius_all(6)
	return sb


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

	header.add_child(UITheme.make_label("Perawatan Tanaman", UITheme.BODY, UITheme.INK, false))

	_tab_mon_btn = UITheme.make_button("Pantau & Diagnosis", Game.sprites, UITheme.SMALL, Vector2(166, 36))
	_tab_mon_btn.pressed.connect(func() -> void:
		current_tab = TAB_MONITOR
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_mon_btn)

	_tab_shop_btn = UITheme.make_button("Toko Obat & Pupuk", Game.sprites, UITheme.SMALL, Vector2(166, 36))
	_tab_shop_btn.pressed.connect(func() -> void:
		current_tab = TAB_SHOP
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_shop_btn)

	_tab_guide_btn = UITheme.make_button("Panduan Hama", Game.sprites, UITheme.SMALL, Vector2(142, 36))
	_tab_guide_btn.pressed.connect(func() -> void:
		current_tab = TAB_GUIDE
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_guide_btn)

	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)

	_weather_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.INK_DIM, false)
	_weather_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_weather_lbl)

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

	# TAB 0: Pantau & Kesehatan
	_mon_view = VBoxContainer.new()
	_mon_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mon_view.add_theme_constant_override("separation", 10)
	outer.add_child(_mon_view)

	_kpi_box = HBoxContainer.new()
	_kpi_box.add_theme_constant_override("separation", 8)
	_mon_view.add_child(_kpi_box)

	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 14)
	_mon_view.add_child(body_hb)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 6)
	body_hb.add_child(left_vb)

	left_vb.add_child(UITheme.make_label("Peta Kesehatan Tanaman — klik petak untuk detail", UITheme.SMALL, UITheme.INK, false))

	var grid_panel := PanelContainer.new()
	grid_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.24, 0.19, 0.14, 0.92), Color(0.42, 0.31, 0.20), 2, 8))
	left_vb.add_child(grid_panel)

	_plot_grid = GridContainer.new()
	_plot_grid.columns = FARM_W
	_plot_grid.add_theme_constant_override("h_separation", 4)
	_plot_grid.add_theme_constant_override("v_separation", 4)
	grid_panel.add_child(_plot_grid)

	var legend_lbl: Label = UITheme.make_label(
		"Badge: P0–P3 fase · ? gejala belum didiagnosis · W Wereng · T Tikus · B Blas · V Tungro",
		UITheme.SMALL, UITheme.INK_DIM, false
	)
	legend_lbl.custom_minimum_size = Vector2(460, 0)
	legend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_vb.add_child(legend_lbl)

	var insp_panel := PanelContainer.new()
	insp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	insp_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.95), Color(0.54, 0.42, 0.28), 2, 12))
	body_hb.add_child(insp_panel)

	var insp_scroll := ScrollContainer.new()
	insp_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	insp_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	insp_panel.add_child(insp_scroll)

	_inspector_box = VBoxContainer.new()
	_inspector_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_box.add_theme_constant_override("separation", 6)
	insp_scroll.add_child(_inspector_box)

	# TAB 1: Toko Pupuk & Obat
	_shop_view = VBoxContainer.new()
	_shop_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shop_view.add_theme_constant_override("separation", 10)
	outer.add_child(_shop_view)

	var shop_intro: Label = UITheme.make_label(
		"Pilih pupuk organik (aman pH), anorganik (kerja cepat per fase), atau obat pengendali hama & penyakit. Pasang ke slot 3–7 lewat Tas (G).",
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

	# TAB 2: Panduan Hama & Penyakit (Wereng, Tikus, Blas, Tungro)
	_guide_view = VBoxContainer.new()
	_guide_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_guide_view.add_theme_constant_override("separation", 8)
	outer.add_child(_guide_view)

	var guide_scroll := ScrollContainer.new()
	guide_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	guide_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_guide_view.add_child(guide_scroll)

	_guide_box = VBoxContainer.new()
	_guide_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_box.add_theme_constant_override("separation", 10)
	guide_scroll.add_child(_guide_box)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	outer.add_child(footer)

	_status_lbl = UITheme.make_label("Tekan K atau Esc untuk menutup", UITheme.SMALL, UITheme.INK_DIM, false)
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


func open(farm_ref: FarmField, start_tab: int = TAB_MONITOR, focus_tile: Vector2i = Vector2i(-1, -1), weather_s: String = "clear") -> void:
	_farm = farm_ref
	current_tab = start_tab
	_weather_name = weather_s
	if focus_tile.x >= FARM_X0 and focus_tile.x < FARM_X0 + FARM_W and focus_tile.y >= FARM_Y0 and focus_tile.y < FARM_Y0 + FARM_H:
		selected_tile = focus_tile
	_status_msg = ""
	_diag_msg = ""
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
	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		close()


func _set_status(msg: String, col: Color) -> void:
	_status_msg = msg
	_status_col = col
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


func _try_buy(item_id: String, qty: int) -> void:
	if not Game.inv.buy(item_id, qty):
		Game.sfx.play("error")
		_set_status("Keping emas tidak cukup untuk membeli %d %s." % [qty, Game.items.item_name(item_id)], Color(0.68, 0.22, 0.16))
		return
	Game.sfx.play("coin")
	_set_status("Berhasil membeli +%d %s." % [qty, Game.items.item_name(item_id)], Color(0.16, 0.45, 0.24))
	care_item_bought.emit(item_id, qty)
	_rebuild()


func _make_stat_chip(label_s: String, val_s: String, accent: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.96), accent, 2, 6))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	p.add_child(vb)
	vb.add_child(UITheme.make_label(label_s, UITheme.SMALL, UITheme.INK_DIM, false))
	vb.add_child(UITheme.make_label(val_s, UITheme.SMALL, UITheme.INK, false))
	return p


func _make_bar(frac: float, col: Color, h: float = 14.0) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(180, h)
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := ColorRect.new()
	bg.color = Color(0.24, 0.17, 0.12, 0.9)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(bg)
	var fill := ColorRect.new()
	fill.color = col
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(frac, 0.0, 1.0)
	fill.offset_left = 2
	fill.offset_top = 2
	fill.offset_right = -2
	fill.offset_bottom = -2
	holder.add_child(fill)
	return holder


func _tile_color(pos: Vector2i) -> Color:
	if _farm == null or not _farm.plots.has(pos):
		return Color(0.48, 0.39, 0.29, 1.0)
	var p: Dictionary = _farm.plots[pos]
	if p["crop"] == null:
		return Color(0.58, 0.48, 0.36, 1.0)
	if not str(p.get("status", "")).is_empty():
		if bool(p.get("threat_diagnosed", false)):
			var td: Dictionary = CropCare.threat_def(CropCare.effective_threat_id(p))
			return td.get("color", Color(0.84, 0.28, 0.24, 1.0))
		return Color(0.84, 0.28, 0.24, 1.0)
	var tier: Dictionary = CropCare.health_tier(int(p.get("health", 100)))
	return tier["color"]


func _tile_badge(pos: Vector2i) -> String:
	if _farm == null or not _farm.plots.has(pos):
		return "·"
	var p: Dictionary = _farm.plots[pos]
	if p["crop"] == null:
		return "—"
	if not str(p.get("status", "")).is_empty():
		if bool(p.get("threat_diagnosed", false)):
			var td: Dictionary = CropCare.threat_def(CropCare.effective_threat_id(p))
			return str(td.get("badge", "!"))
		return "?"
	return "P%d" % clampi(int(p.get("stage", 0)), 0, 3)


func _rebuild() -> void:
	_gold_lbl.text = Game.fmt_num(Game.inv.gold())
	var w_lbl: String = str(GameClock.WEATHER_NAMES.get(_weather_name, "Cerah"))
	_weather_lbl.text = "%s · %s" % [Game.clock.season(), w_lbl]
	_tab_mon_btn.disabled = (current_tab == TAB_MONITOR)
	_tab_shop_btn.disabled = (current_tab == TAB_SHOP)
	_tab_guide_btn.disabled = (current_tab == TAB_GUIDE)
	_mon_view.visible = (current_tab == TAB_MONITOR)
	_shop_view.visible = (current_tab == TAB_SHOP)
	_guide_view.visible = (current_tab == TAB_GUIDE)
	if not _status_msg.is_empty():
		_status_lbl.text = _status_msg
		_status_lbl.add_theme_color_override("font_color", _status_col)
	else:
		_status_lbl.text = "Tekan K atau Esc untuk menutup"
		_status_lbl.add_theme_color_override("font_color", UITheme.INK_DIM)
	if current_tab == TAB_MONITOR:
		_rebuild_monitor()
	elif current_tab == TAB_SHOP:
		_rebuild_shop()
	else:
		_rebuild_guide()


func _rebuild_monitor() -> void:
	for c in _kpi_box.get_children():
		c.queue_free()
	for c in _plot_grid.get_children():
		c.queue_free()

	var is_dr: bool = Game.story.is_drought()
	var sum: Dictionary = _farm.care_summary(Game.clock.season(), _weather_name, is_dr) if _farm != null else {}
	var planted: int = int(sum.get("planted", 0))
	var avg_h: int = int(sum.get("avg_health", 100))
	var avg_e: int = int(sum.get("avg_env", 0))
	var need_c: int = int(sum.get("need_care", 0))
	var ripe_n: int = int(sum.get("ripe", 0))
	_kpi_box.add_child(_make_stat_chip("Tanaman Aktif", "%d petak" % planted, Color(0.28, 0.56, 0.30)))
	_kpi_box.add_child(_make_stat_chip("Kesehatan", ("%d%% · %s" % [avg_h, str(CropCare.health_tier(avg_h)["label"])]) if planted > 0 else "—", CropCare.health_tier(avg_h)["color"]))
	_kpi_box.add_child(_make_stat_chip("Produktivitas", ("%d%%" % avg_e) if planted > 0 else "—", Color(0.24, 0.48, 0.72)))
	_kpi_box.add_child(_make_stat_chip("Perlu Rawat", "%d petak" % need_c, Color(0.80, 0.44, 0.16) if need_c > 0 else Color(0.28, 0.56, 0.30)))
	_kpi_box.add_child(_make_stat_chip("Siap Panen", "%d petak" % ripe_n, Color(0.86, 0.66, 0.18)))

	for dy in range(FARM_H):
		for dx in range(FARM_W):
			var pos := Vector2i(FARM_X0 + dx, FARM_Y0 + dy)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(52, 46)
			btn.text = _tile_badge(pos)
			btn.add_theme_font_override("font", UITheme.get_font())
			btn.add_theme_font_size_override("font_size", UITheme.SMALL)
			var base_col: Color = _tile_color(pos)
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
			var sbh: StyleBoxFlat = sb.duplicate()
			sbh.bg_color = base_col.lightened(0.14)
			btn.add_theme_stylebox_override("hover", sbh)
			btn.add_theme_stylebox_override("pressed", sbh)
			btn.add_theme_color_override("font_color", UITheme.CREAM)
			var cap_pos := pos
			btn.pressed.connect(func() -> void:
				selected_tile = cap_pos
				_diag_msg = ""
				Game.sfx.play("click")
				_rebuild_monitor()
			)
			_plot_grid.add_child(btn)

	_rebuild_inspector()


func _rebuild_inspector() -> void:
	for c in _inspector_box.get_children():
		c.queue_free()

	if _farm == null or not _farm.plots.has(selected_tile):
		_inspector_box.add_child(UITheme.make_label("Petak (%d, %d) — Belum Diolah" % [selected_tile.x, selected_tile.y], UITheme.UI, UITheme.INK, false))
		var l0: Label = UITheme.make_label("Cangkul tanah ini lalu tanam benih atau bibit untuk memantau fase tumbuh, kesehatan, dan produktivitasnya.", UITheme.SMALL, UITheme.INK_DIM, false)
		l0.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(l0)
		return

	var p: Dictionary = _farm.plots[selected_tile]
	var is_dr: bool = Game.story.is_drought()
	if p["crop"] == null:
		_inspector_box.add_child(UITheme.make_label("Petak (%d, %d) — Kosong" % [selected_tile.x, selected_tile.y], UITheme.UI, UITheme.INK, false))
		var fert_e: int = int(p.get("soil_fertility", 75))
		var chem_e: int = int(p.get("chem_load", 0))
		_inspector_box.add_child(UITheme.make_label("Kesuburan: %d%%  ·  pH %.1f  ·  Beban kimia: %d" % [fert_e, float(p.get("soil_ph", 6.5)), chem_e], UITheme.SMALL, UITheme.INK_DIM, false))
		var le: Label = UITheme.make_label("Tanam benih atau bibit pindah untuk mulai memantau pertumbuhan. Istirahat bera membantu menurunkan beban kimia.", UITheme.SMALL, UITheme.INK_DIM, false)
		le.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_box.add_child(le)
		return

	var cid: String = str(p["crop"])
	var vid: String = str(p.get("variety", "reguler"))
	var se: Dictionary = Game.seeds.get_entry_for(cid, vid)
	var st: int = clampi(int(p.get("stage", 0)), 0, 3)
	var age_d: int = int(p.get("age_days", 0))
	var health: int = clampi(int(p.get("health", 100)), 0, 100)
	var htier: Dictionary = CropCare.health_tier(health)
	var env: Dictionary = CropCare.evaluate_environment(p, selected_tile, Game.clock.season(), _weather_name, is_dr, Game.seeds, _farm)

	_inspector_box.add_child(UITheme.make_label("%s %s · Petak (%d, %d)" % [
		str(se.get("commodity_name", cid)), str(se.get("variety_name", vid)), selected_tile.x, selected_tile.y
	], UITheme.UI, UITheme.INK, false))

	# Stepper 4 fase pertumbuhan
	var step_hb := HBoxContainer.new()
	step_hb.add_theme_constant_override("separation", 4)
	_inspector_box.add_child(step_hb)
	for i in range(CropCare.PHASES.size()):
		var pi: Dictionary = CropCare.PHASES[i]
		var sp := PanelContainer.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var active_p: bool = (i == st)
		var done_p: bool = (i < st)
		var bg_c: Color = Color(0.24, 0.56, 0.28) if active_p else (Color(0.68, 0.78, 0.62) if done_p else Color(0.86, 0.82, 0.72))
		var bd_c: Color = UITheme.GOLD if active_p else Color(0.48, 0.38, 0.28, 0.7)
		sp.add_theme_stylebox_override("panel", _make_card_style(bg_c, bd_c, 2 if active_p else 1, 4))
		var slbl: Label = UITheme.make_label("%d. %s" % [i + 1, str(pi["short"])], UITheme.SMALL, UITheme.CREAM if active_p else UITheme.INK, active_p)
		slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sp.add_child(slbl)
		step_hb.add_child(sp)

	var pinfo: Dictionary = CropCare.phase_info(st)
	var day_pct: int = roundi(float(p.get("day_growth_pct", 0.0)))
	_inspector_box.add_child(UITheme.make_label("Fase %s · Umur %d hari · Progres siang %d%%" % [str(pinfo["name"]), age_d, day_pct], UITheme.SMALL, UITheme.INK_DIM, false))
	_inspector_box.add_child(_make_bar(float(day_pct) / 100.0, Color(0.28, 0.62, 0.32), 10.0))

	# Bar Kesehatan Tanaman
	var h_row := HBoxContainer.new()
	h_row.add_theme_constant_override("separation", 8)
	_inspector_box.add_child(h_row)
	h_row.add_child(UITheme.make_label("Kesehatan: %d%% (%s)" % [health, str(htier["label"])], UITheme.SMALL, UITheme.INK, false))
	h_row.add_child(_make_bar(float(health) / 100.0, htier["color"], 14.0))

	# Bar Produktivitas Lingkungan
	var e_score: int = int(env["score"])
	var e_col: Color = Color(0.24, 0.64, 0.30) if e_score >= 85 else (Color(0.28, 0.56, 0.78) if e_score >= 60 else (Color(0.84, 0.54, 0.18) if e_score >= 35 else Color(0.84, 0.28, 0.24)))
	var e_row := HBoxContainer.new()
	e_row.add_theme_constant_override("separation", 8)
	_inspector_box.add_child(e_row)
	e_row.add_child(UITheme.make_label("Produktivitas: %d%% (%s)" % [e_score, str(env["tier"])], UITheme.SMALL, UITheme.INK, false))
	e_row.add_child(_make_bar(float(e_score) / 100.0, e_col, 14.0))

	# Perisai & Beban Kimia
	var ps_d: int = int(p.get("pest_shield_days", 0))
	var ds_d: int = int(p.get("disease_shield_days", 0))
	var rt_d: int = int(p.get("rodent_trap_days", 0))
	var chem_l: int = int(p.get("chem_load", 0))
	var org_d: int = int(p.get("organic_boost_days", 0))
	var shield_lbl: Label = UITheme.make_label("Perisai: W %dh · B %dh · T %dh · Org %dh · Kimia %d" % [ps_d, ds_d, rt_d, org_d, chem_l], UITheme.SMALL, UITheme.INK_DIM, false)
	shield_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_box.add_child(shield_lbl)

	# Kartu Observasi & Diagnosis Hama / Penyakit bila petak sedang terserang
	if not str(p.get("status", "")).is_empty():
		var eff_tid: String = CropCare.effective_threat_id(p)
		var td_info: Dictionary = CropCare.threat_def(eff_tid)
		var diag_ok: bool = bool(p.get("threat_diagnosed", false))
		var d_card := PanelContainer.new()
		var d_col: Color = td_info.get("color", Color(0.76, 0.24, 0.20)) if diag_ok else Color(0.78, 0.28, 0.20)
		d_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.99, 0.94, 0.88), d_col, 2, 8))
		_inspector_box.add_child(d_card)
		var d_vb := VBoxContainer.new()
		d_vb.add_theme_constant_override("separation", 4)
		d_card.add_child(d_vb)
		if diag_ok and not td_info.is_empty():
			d_vb.add_child(UITheme.make_label("TERDIAGNOSIS: %s (%s) · %d malam" % [str(td_info["name"]), str(td_info["type_label"]), int(p.get("threat_days", 0))], UITheme.SMALL, d_col, false))
			var sl_t: Label = UITheme.make_label("Penanganan: " + str(td_info["solution_desc"]), UITheme.SMALL, UITheme.INK, false)
			sl_t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_vb.add_child(sl_t)
			var pv_t: Label = UITheme.make_label("Cegah: " + str(td_info["prevention_desc"]), UITheme.SMALL, Color(0.16, 0.42, 0.22), false)
			pv_t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_vb.add_child(pv_t)
		else:
			d_vb.add_child(UITheme.make_label("OBSERVASI GEJALA LAPANGAN (%d malam)" % int(p.get("threat_days", 0)), UITheme.SMALL, d_col, false))
			var sym_l: Label = UITheme.make_label(str(td_info.get("symptom_detail", "Gejala tidak biasa.")), UITheme.SMALL, UITheme.INK, false)
			sym_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_vb.add_child(sym_l)
			d_vb.add_child(UITheme.make_label("Pilih diagnosis yang tepat:", UITheme.SMALL, UITheme.INK_DIM, false))
			var g_row := HBoxContainer.new()
			g_row.add_theme_constant_override("separation", 5)
			d_vb.add_child(g_row)
			for gid in CropCare.THREAT_ORDER:
				var gdef: Dictionary = CropCare.THREATS[gid]
				var gbtn: Button = UITheme.make_button(str(gdef["name"]), Game.sprites, UITheme.SMALL, Vector2(0, 30))
				gbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var cap_g: String = gid
				gbtn.pressed.connect(func() -> void:
					var res_d: Dictionary = _farm.diagnose_plot(selected_tile.x, selected_tile.y, cap_g)
					_diag_msg = str(res_d.get("message", ""))
					if bool(res_d.get("ok", false)):
						Game.sfx.play("quest")
						_diag_col = Color(0.14, 0.48, 0.22)
						if cap_g in ["wereng", "tungro"]:
							Game.journal.unlock(["threat_wereng_tungro"])
						else:
							Game.journal.unlock(["threat_tikus_blas"])
					else:
						Game.sfx.play("error")
						_diag_col = Color(0.72, 0.20, 0.16)
					_rebuild_monitor()
				)
				g_row.add_child(gbtn)
		if not _diag_msg.is_empty():
			var dm_l: Label = UITheme.make_label(_diag_msg, UITheme.SMALL, _diag_col, false)
			dm_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			d_vb.add_child(dm_l)

	var f_lbl: Label = UITheme.make_label("Faktor lingkungan:\n· " + "\n· ".join(env["factors"]), UITheme.SMALL, UITheme.INK, false)
	f_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_box.add_child(f_lbl)

	var recs: Array[String] = CropCare.care_recommendations(p, selected_tile, Game.clock.season(), _weather_name, is_dr, Game.seeds, _farm)
	var r_lbl: Label = UITheme.make_label("Saran perawatan:\n· " + "\n· ".join(recs), UITheme.SMALL, Color(0.16, 0.36, 0.20), false)
	r_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inspector_box.add_child(r_lbl)


func _rebuild_shop() -> void:
	for c in _shop_grid.get_children():
		c.queue_free()
	for sid in CropCare.CARE_SHOP_IDS:
		var item: Dictionary = Game.items.get_item(sid)
		if item.is_empty():
			continue
		var price: int = int(item.get("buy", 10))
		var stock: int = Game.inv.count(sid)
		var badge: Dictionary = CropCare.care_category_badge(sid)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.96), badge["color"], 2, 12))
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
		top_r.add_child(ic)

		var t_vb := VBoxContainer.new()
		t_vb.add_theme_constant_override("separation", 2)
		t_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(t_vb)
		t_vb.add_child(UITheme.make_label(str(item["name"]), UITheme.SMALL, UITheme.INK, false))
		t_vb.add_child(UITheme.make_label("%s · Stok %d · %d keping" % [str(badge["label"]), stock, price], UITheme.SMALL, badge["color"], false))

		var d_lbl: Label = UITheme.make_label(str(item.get("desc", "")), UITheme.SMALL, UITheme.INK_DIM, false)
		d_lbl.custom_minimum_size = Vector2(230, 62)
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(d_lbl)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 8)
		vb.add_child(btn_row)

		var b1: Button = UITheme.make_button("Beli 1 (%d)" % price, Game.sprites, UITheme.SMALL, Vector2(138, 38))
		b1.disabled = Game.inv.gold() < price
		var cap_id: String = sid
		b1.pressed.connect(func() -> void: _try_buy(cap_id, 1))
		btn_row.add_child(b1)

		var b5: Button = UITheme.make_button("x5 (%d)" % (price * 5), Game.sprites, UITheme.SMALL, Vector2(114, 38))
		b5.disabled = Game.inv.gold() < price * 5
		b5.pressed.connect(func() -> void: _try_buy(cap_id, 5))
		btn_row.add_child(b5)


func _rebuild_guide() -> void:
	for c in _guide_box.get_children():
		c.queue_free()

	var risk: Dictionary = CropCare.seasonal_risk_summary(Game.clock.season(), _weather_name)
	var ban := PanelContainer.new()
	ban.add_theme_stylebox_override("panel", _make_card_style(Color(0.99, 0.93, 0.78), Color(0.80, 0.44, 0.14), 2, 10))
	_guide_box.add_child(ban)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 3)
	ban.add_child(bvb)
	bvb.add_child(UITheme.make_label(str(risk["headline"]), UITheme.UI, Color(0.56, 0.24, 0.04), false))
	var tip_l: Label = UITheme.make_label(str(risk["tip"]), UITheme.SMALL, UITheme.INK, false)
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bvb.add_child(tip_l)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	_guide_box.add_child(grid)

	for tid in CropCare.THREAT_ORDER:
		var td: Dictionary = CropCare.THREATS[tid]
		var tc: Color = td["color"]
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.97, 0.93, 0.84), tc, 2, 10))
		grid.add_child(card)
		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)
		cvb.add_child(UITheme.make_label("[%s] %s · %s" % [str(td["badge"]), str(td["name"]), str(td["type_label"])], UITheme.UI, tc, false))
		for row in [
			["Pemicu: ", str(td["trigger_desc"])],
			["Sebaran: ", str(td["spread_desc"])],
			["Gejala: ", str(td["symptom_short"])],
			["Atasi: ", str(td["solution_desc"])],
			["Cegah: ", str(td["prevention_desc"])],
		]:
			var rl: Label = UITheme.make_label(row[0] + row[1], UITheme.SMALL, UITheme.INK, false)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cvb.add_child(rl)
