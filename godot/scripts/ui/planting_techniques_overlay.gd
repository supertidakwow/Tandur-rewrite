class_name PlantingTechniquesOverlay
extends CanvasLayer
## Overlay Teknik Penanaman (tombol T atau interaksi Bedengan Semai di kebun):
## Tab 0: Persemaian & Tanam Pindah (3 tingkat baki, siram, panen bibit, pasang ke Hotbar).
## Tab 1: Atur Teknik & Rekomendasi (jarak, kedalaman, jumlah benih, pola, evaluasi varietas & lahan).
## Tab 2: Pola, Tumpang Sari, Monokultur & Rotasi (peta interaktif 10x6 & riwayat 3 siklus).

signal closed
signal nursery_changed
signal config_changed
signal equip_seedling_requested(item_id: String)

const TAB_NURSERY: int = 0
const TAB_TECHNIQUE: int = 1
const TAB_ANALYSIS: int = 2
const FARM_X0: int = 14
const FARM_Y0: int = 24
const FARM_W: int = 10
const FARM_H: int = 6

var is_open: bool = false
var current_tab: int = TAB_NURSERY
var selected_tile: Vector2i = Vector2i(FARM_X0, FARM_Y0)
var ref_crop: String = "turnip"
var ref_variety: String = "reguler"
var map_filter: String = "system"  # "system" | "pattern" | "rotation"

var _farm: FarmField = null
var _root: Control
var _tab_btns: Array[Button] = []
var _water_lbl: Label
var _gold_lbl: Label
var _status_lbl: Label
var _status_msg: String = ""
var _status_col: Color = UITheme.INK_DIM
var _views: Array[VBoxContainer] = []

# Tab 0 refs
var _nursery_info_lbl: Label
var _btn_upgrade_nursery: Button
var _nursery_grid: GridContainer
var _sow_box: VBoxContainer
var _seedling_box: VBoxContainer

# Tab 1 refs
var _cfg_left_box: VBoxContainer
var _cfg_right_box: VBoxContainer

# Tab 2 refs
var _analysis_kpi_box: HBoxContainer
var _filter_btns: Array[Button] = []
var _analysis_grid: GridContainer
var _analysis_insp_box: VBoxContainer


func _ready() -> void:
	layer = 26
	visible = false
	_build()


func _make_card_style(bg: Color, border: Color, border_w: int = 2, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_content_margin_all(pad)
	sb.set_corner_radius_all(6)
	return sb


func _style_toggle_btn(btn: Button, active: bool) -> void:
	var bg: Color = Color(0.28, 0.54, 0.24) if active else Color(0.36, 0.25, 0.16)
	var bd: Color = UITheme.GOLD if active else Color(0.56, 0.42, 0.28)
	var sb := _make_card_style(bg, bd, 2, 6)
	var sbh := _make_card_style(bg.lightened(0.08), UITheme.GOLD, 2, 6)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sbh)
	btn.add_theme_stylebox_override("focus", sbh)
	btn.add_theme_stylebox_override("pressed", sbh)
	btn.add_theme_color_override("font_color", UITheme.GOLD if active else UITheme.CREAM)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.02, 0.05, 0.58)
	_root.add_child(dim)

	var panel: PanelContainer = UITheme.make_panel(Game.sprites, "paper", 16)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -580
	panel.offset_right = 580
	panel.offset_top = -330
	panel.offset_bottom = 330
	_root.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	outer.add_child(header)

	header.add_child(UITheme.make_label("Teknik Penanaman", UITheme.BODY, UITheme.INK, false))

	var tab_titles := ["Persemaian", "Atur Teknik", "Pola & Rotasi"]
	_tab_btns.clear()
	for i in range(tab_titles.size()):
		var tb: Button = UITheme.make_button(tab_titles[i], Game.sprites, UITheme.SMALL, Vector2(150, 36))
		var cap_i: int = i
		tb.pressed.connect(func() -> void:
			current_tab = cap_i
			Game.sfx.play("click")
			_rebuild()
		)
		header.add_child(tb)
		_tab_btns.append(tb)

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

	_views.clear()
	# ===== TAB 0: Persemaian & Tanam Pindah =====
	var v0 := VBoxContainer.new()
	v0.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v0.add_theme_constant_override("separation", 8)
	outer.add_child(v0)
	_views.append(v0)

	var n_top := HBoxContainer.new()
	n_top.add_theme_constant_override("separation", 8)
	v0.add_child(n_top)

	var info_panel := PanelContainer.new()
	info_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.95), Color(0.54, 0.42, 0.28), 2, 8))
	n_top.add_child(info_panel)
	_nursery_info_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.INK, false)
	_nursery_info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_panel.add_child(_nursery_info_lbl)

	var btn_water_all: Button = UITheme.make_button("Siram Semua", Game.sprites, UITheme.SMALL, Vector2(142, 38))
	btn_water_all.pressed.connect(func() -> void:
		var r: Dictionary = Game.nursery.water_all(Game.state)
		if bool(r["ok"]):
			Game.sfx.play("water")
			_set_status(str(r["message"]), Color(0.16, 0.45, 0.24))
			nursery_changed.emit()
		else:
			Game.sfx.play("error")
			_set_status(str(r["message"]), Color(0.68, 0.22, 0.16))
		_rebuild()
	)
	n_top.add_child(btn_water_all)

	var btn_collect_all: Button = UITheme.make_button("Panen Siap", Game.sprites, UITheme.SMALL, Vector2(132, 38))
	btn_collect_all.pressed.connect(func() -> void:
		var r: Dictionary = Game.nursery.collect_all_ready(Game.inv)
		if bool(r["ok"]):
			Game.sfx.play("harvest")
			Game.journal.unlock(["nursery_first"])
			_set_status(str(r["message"]), Color(0.16, 0.45, 0.24))
			nursery_changed.emit()
		else:
			Game.sfx.play("error")
			_set_status(str(r["message"]), Color(0.68, 0.22, 0.16))
		_rebuild()
	)
	n_top.add_child(btn_collect_all)

	_btn_upgrade_nursery = UITheme.make_button("Upgrade", Game.sprites, UITheme.SMALL, Vector2(166, 38))
	_btn_upgrade_nursery.pressed.connect(func() -> void:
		var r: Dictionary = Game.nursery.upgrade(Game.inv)
		if bool(r["ok"]):
			Game.sfx.play("quest")
			_set_status(str(r["message"]), Color(0.16, 0.45, 0.24))
			nursery_changed.emit()
		else:
			Game.sfx.play("error")
			_set_status(str(r["message"]), Color(0.68, 0.22, 0.16))
		_rebuild()
	)
	n_top.add_child(_btn_upgrade_nursery)

	var n_body := HBoxContainer.new()
	n_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n_body.add_theme_constant_override("separation", 12)
	v0.add_child(n_body)

	var n_left_p := PanelContainer.new()
	n_left_p.custom_minimum_size = Vector2(640, 0)
	n_left_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n_left_p.add_theme_stylebox_override("panel", _make_card_style(Color(0.24, 0.18, 0.13, 0.92), Color(0.45, 0.33, 0.20), 2, 10))
	n_body.add_child(n_left_p)

	var n_left_sc := ScrollContainer.new()
	n_left_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	n_left_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	n_left_p.add_child(n_left_sc)

	_nursery_grid = GridContainer.new()
	_nursery_grid.columns = 3
	_nursery_grid.add_theme_constant_override("h_separation", 8)
	_nursery_grid.add_theme_constant_override("v_separation", 8)
	_nursery_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_left_sc.add_child(_nursery_grid)

	var n_right_p := PanelContainer.new()
	n_right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_right_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n_right_p.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.95), Color(0.54, 0.42, 0.28), 2, 10))
	n_body.add_child(n_right_p)

	var n_rvb := VBoxContainer.new()
	n_rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_rvb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n_rvb.add_theme_constant_override("separation", 6)
	n_right_p.add_child(n_rvb)

	n_rvb.add_child(UITheme.make_label("Semai Benih Baru (bonus +15% kecambah)", UITheme.SMALL, UITheme.INK, false))
	var sow_sc := ScrollContainer.new()
	sow_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sow_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sow_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sow_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	n_rvb.add_child(sow_sc)
	_sow_box = VBoxContainer.new()
	_sow_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sow_box.add_theme_constant_override("separation", 5)
	sow_sc.add_child(_sow_box)

	var sdiv := ColorRect.new()
	sdiv.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.35)
	sdiv.custom_minimum_size = Vector2(0, 2)
	n_rvb.add_child(sdiv)

	n_rvb.add_child(UITheme.make_label("Bibit Siap Pindah di Tas (Pasang ke Hotbar)", UITheme.SMALL, UITheme.INK, false))
	var sl_sc := ScrollContainer.new()
	sl_sc.custom_minimum_size = Vector2(0, 165)
	sl_sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sl_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	n_rvb.add_child(sl_sc)
	_seedling_box = VBoxContainer.new()
	_seedling_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seedling_box.add_theme_constant_override("separation", 5)
	sl_sc.add_child(_seedling_box)

	# ===== TAB 1: Atur Teknik & Rekomendasi =====
	var v1 := VBoxContainer.new()
	v1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v1.add_theme_constant_override("separation", 8)
	outer.add_child(v1)
	_views.append(v1)

	var t_body := HBoxContainer.new()
	t_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_body.add_theme_constant_override("separation", 12)
	v1.add_child(t_body)

	var t_left_p := PanelContainer.new()
	t_left_p.custom_minimum_size = Vector2(540, 0)
	t_left_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_left_p.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.95), Color(0.54, 0.42, 0.28), 2, 10))
	t_body.add_child(t_left_p)

	var t_left_sc := ScrollContainer.new()
	t_left_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	t_left_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	t_left_p.add_child(t_left_sc)

	_cfg_left_box = VBoxContainer.new()
	_cfg_left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cfg_left_box.add_theme_constant_override("separation", 5)
	t_left_sc.add_child(_cfg_left_box)

	var t_right_p := PanelContainer.new()
	t_right_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_right_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t_right_p.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.95), Color(0.54, 0.42, 0.28), 2, 10))
	t_body.add_child(t_right_p)

	var t_right_sc := ScrollContainer.new()
	t_right_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	t_right_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	t_right_p.add_child(t_right_sc)

	_cfg_right_box = VBoxContainer.new()
	_cfg_right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cfg_right_box.add_theme_constant_override("separation", 8)
	t_right_sc.add_child(_cfg_right_box)

	# ===== TAB 2: Pola, Tumpang Sari, Monokultur & Rotasi =====
	var v2 := VBoxContainer.new()
	v2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v2.add_theme_constant_override("separation", 8)
	outer.add_child(v2)
	_views.append(v2)

	var a_top := HBoxContainer.new()
	a_top.add_theme_constant_override("separation", 8)
	v2.add_child(a_top)

	_analysis_kpi_box = HBoxContainer.new()
	_analysis_kpi_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_analysis_kpi_box.add_theme_constant_override("separation", 8)
	a_top.add_child(_analysis_kpi_box)

	_filter_btns.clear()
	for pair in [["system", "Sistem"], ["pattern", "Pola"], ["rotation", "Rotasi"]]:
		var fb: Button = UITheme.make_button(str(pair[1]), Game.sprites, UITheme.SMALL, Vector2(92, 36))
		var cap_m: String = str(pair[0])
		fb.pressed.connect(func() -> void:
			map_filter = cap_m
			Game.sfx.play("click")
			_rebuild()
		)
		a_top.add_child(fb)
		_filter_btns.append(fb)

	var a_body := HBoxContainer.new()
	a_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	a_body.add_theme_constant_override("separation", 12)
	v2.add_child(a_body)

	var a_left_vb := VBoxContainer.new()
	a_left_vb.add_theme_constant_override("separation", 6)
	a_body.add_child(a_left_vb)

	a_left_vb.add_child(UITheme.make_label("Peta Teknik Kebun (10×6) — klik petak untuk detail", UITheme.SMALL, UITheme.INK, false))

	var g_panel := PanelContainer.new()
	g_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.24, 0.19, 0.14, 0.92), Color(0.42, 0.31, 0.20), 2, 8))
	a_left_vb.add_child(g_panel)

	_analysis_grid = GridContainer.new()
	_analysis_grid.columns = FARM_W
	_analysis_grid.add_theme_constant_override("h_separation", 4)
	_analysis_grid.add_theme_constant_override("v_separation", 4)
	g_panel.add_child(_analysis_grid)

	var leg: Label = UITheme.make_label(
		"Kode: TS+=Tumpang Sari Beda Klasifikasi  TS=Beda Jenis  MN=Monokultur  ST=Stres  ✓=Sesuai Pola\nFilter Pola menampilkan zona panduan; Filter Rotasi menandai petak siap gilir klasifikasi (+8 NPK).",
		UITheme.SMALL, UITheme.INK_DIM, false
	)
	leg.custom_minimum_size = Vector2(560, 0)
	leg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	a_left_vb.add_child(leg)

	var a_insp_p := PanelContainer.new()
	a_insp_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_insp_p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	a_insp_p.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.91, 0.80, 0.95), Color(0.54, 0.42, 0.28), 2, 10))
	a_body.add_child(a_insp_p)

	var a_insp_sc := ScrollContainer.new()
	a_insp_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	a_insp_sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	a_insp_p.add_child(a_insp_sc)

	_analysis_insp_box = VBoxContainer.new()
	_analysis_insp_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_analysis_insp_box.add_theme_constant_override("separation", 6)
	a_insp_sc.add_child(_analysis_insp_box)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	outer.add_child(footer)

	_status_lbl = UITheme.make_label("T / Esc tutup • Bedengan Semai di utara pagar kebun (15, 22)", UITheme.SMALL, UITheme.INK_DIM, false)
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status_lbl)

	var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.SMALL, Vector2(140, 38))
	btn_close.pressed.connect(close)
	footer.add_child(btn_close)


func open(farm_ref: FarmField, start_tab: int = TAB_NURSERY, focus_tile: Vector2i = Vector2i(-1, -1), focus_crop: String = "", focus_variety: String = "") -> void:
	_farm = farm_ref
	current_tab = clampi(start_tab, 0, 2)
	if focus_tile.x >= FARM_X0 and focus_tile.x < FARM_X0 + FARM_W and focus_tile.y >= FARM_Y0 and focus_tile.y < FARM_Y0 + FARM_H:
		selected_tile = focus_tile
	if not focus_crop.is_empty() and focus_crop in ["turnip", "carrot", "tomato"]:
		ref_crop = focus_crop
	if not focus_variety.is_empty() and focus_variety in SeedCatalog.VARIETY_ORDER:
		ref_variety = focus_variety
	_status_msg = ""
	_rebuild()
	is_open = true
	visible = true


func close() -> void:
	is_open = false
	visible = false
	closed.emit()


func _set_status(msg: String, col: Color) -> void:
	_status_msg = msg
	_status_col = col
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


func _clear_children(node: Node) -> void:
	for c in node.get_children():
		c.queue_free()


func _rebuild() -> void:
	for i in range(_views.size()):
		_views[i].visible = (i == current_tab)
		_style_toggle_btn(_tab_btns[i], i == current_tab)
	_water_lbl.text = "Air: %d/100" % Game.water_supply()
	_gold_lbl.text = Game.fmt_num(Game.inv.gold())
	if _status_msg.is_empty():
		_status_lbl.text = "T / Esc tutup • Bedengan Semai di utara pagar kebun (15, 22)"
		_status_lbl.add_theme_color_override("font_color", UITheme.INK_DIM)
	else:
		_status_lbl.text = _status_msg
		_status_lbl.add_theme_color_override("font_color", _status_col)

	if current_tab == TAB_NURSERY:
		_rebuild_nursery_tab()
	elif current_tab == TAB_TECHNIQUE:
		_rebuild_technique_tab()
	else:
		_rebuild_analysis_tab()


func _rebuild_nursery_tab() -> void:
	_clear_children(_nursery_grid)
	_clear_children(_sow_box)
	_clear_children(_seedling_box)

	var ns: NurserySystem = Game.nursery
	var sum: Dictionary = ns.summary()
	_nursery_info_lbl.text = "Lv.%d %s  •  Terisi: %d/%d  •  Siap: %d  •  Tumbuh: %d  •  Belum siram: %d  •  Bonus kecambah +15%%" % [
		int(sum["level"]), str(sum["name"]), int(sum["used"]), int(sum["capacity"]),
		int(sum["ready"]), int(sum["growing"]), int(sum["unwatered"]),
	]
	var nxt: Dictionary = ns.next_tier_info()
	if nxt.is_empty():
		_btn_upgrade_nursery.text = "Baki Maksimal"
		_btn_upgrade_nursery.disabled = true
	else:
		var cost: int = int(ns.tier_info()["upgrade_cost"])
		_btn_upgrade_nursery.text = "Upgrade %d (%dg)" % [int(nxt["capacity"]), cost]
		_btn_upgrade_nursery.disabled = Game.inv.gold() < cost

	var slot_arr: Array = ns.slots()
	for i in range(slot_arr.size()):
		var sl_v: Variant = slot_arr[i]
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(194, 108)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if ns.is_slot_empty(sl_v):
			card.add_theme_stylebox_override("panel", _make_card_style(Color(0.30, 0.23, 0.17, 0.85), Color(0.48, 0.36, 0.24), 2, 8))
			var evb := VBoxContainer.new()
			evb.alignment = BoxContainer.ALIGNMENT_CENTER
			card.add_child(evb)
			var el: Label = UITheme.make_label("Slot #%d\n(Kosong)" % (i + 1), UITheme.SMALL, UITheme.DIM, true)
			el.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			evb.add_child(el)
			_nursery_grid.add_child(card)
			continue

		var sl: Dictionary = sl_v
		var cid: String = str(sl["crop"])
		var vid: String = str(sl.get("variety", "reguler"))
		var se: Dictionary = Game.seeds.get_entry_for(cid, vid)
		var vcol: Color = se.get("color", UITheme.CREAM)
		var is_ready: bool = bool(sl.get("ready", false))
		var is_failed: bool = bool(sl.get("failed", false))
		var watered: bool = bool(sl.get("watered", false))
		var days: int = int(sl.get("days", 0))
		var need: int = int(sl.get("need_days", 1))

		var c_bg: Color = Color(0.18, 0.34, 0.20, 0.96) if is_ready else (Color(0.38, 0.18, 0.16, 0.96) if is_failed else Color(0.33, 0.25, 0.18, 0.96))
		var c_bd: Color = Color(0.54, 0.90, 0.44) if is_ready else (UITheme.BERRY if is_failed else (UITheme.SKY if watered else UITheme.GOLD))
		card.add_theme_stylebox_override("panel", _make_card_style(c_bg, c_bd, 2, 7))

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		cvb.add_child(top)
		var ic := TextureRect.new()
		ic.texture = Game.sprites.get_tex("icon_%s_seedling" % cid)
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(28, 28)
		ic.modulate = vcol if not is_failed else Color(0.6, 0.5, 0.5)
		top.add_child(ic)
		var title_s: String = "%s (%s)" % [str(se.get("commodity_name", cid)), str(se.get("grade", "B"))]
		var tl: Label = UITheme.make_label(title_s, UITheme.SMALL, vcol if not is_failed else UITheme.BERRY, true)
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(tl)

		var st_txt: String = "SIAP PINDAH" if is_ready else ("GAGAL TUMBUH" if is_failed else ("%d/%d malam • %s" % [days, need, "Basah" if watered else "Kering"]))
		cvb.add_child(UITheme.make_label(st_txt, UITheme.SMALL, UITheme.LEAF if is_ready else (UITheme.BERRY if is_failed else (UITheme.SKY if watered else UITheme.CREAM)), true))

		var cap_idx: int = i
		if is_ready:
			var ba: Button = UITheme.make_button("Ambil Bibit", Game.sprites, UITheme.SMALL, Vector2(0, 28))
			ba.pressed.connect(func() -> void:
				var r: Dictionary = Game.nursery.collect_slot(cap_idx, Game.inv)
				if bool(r["ok"]):
					Game.sfx.play("harvest")
					Game.journal.unlock(["nursery_first"])
					_set_status(str(r["message"]), Color(0.16, 0.45, 0.24))
					nursery_changed.emit()
				_rebuild()
			)
			cvb.add_child(ba)
		elif is_failed:
			var bc: Button = UITheme.make_button("Bersihkan", Game.sprites, UITheme.SMALL, Vector2(0, 28))
			bc.pressed.connect(func() -> void:
				Game.nursery.clear_slot(cap_idx)
				Game.sfx.play("click")
				_set_status("Slot semai #%d dibersihkan." % (cap_idx + 1), UITheme.INK_DIM)
				nursery_changed.emit()
				_rebuild()
			)
			cvb.add_child(bc)
		else:
			var bw: Button = UITheme.make_button("Tersiram" if watered else "Siram (-1)", Game.sprites, UITheme.SMALL, Vector2(0, 28))
			bw.disabled = watered or Game.water_supply() < 1
			bw.pressed.connect(func() -> void:
				var r: Dictionary = Game.nursery.water_slot(cap_idx, Game.state)
				if bool(r["ok"]):
					Game.sfx.play("water")
					_set_status(str(r["message"]), Color(0.16, 0.45, 0.24))
					nursery_changed.emit()
				else:
					Game.sfx.play("error")
					_set_status(str(r["message"]), Color(0.68, 0.22, 0.16))
				_rebuild()
			)
			cvb.add_child(bw)
		_nursery_grid.add_child(card)

	# Daftar benih dimiliki untuk disemai
	var any_seed: bool = false
	for cid_s in ["tomato", "turnip", "carrot"]:
		for vid_s in SeedCatalog.VARIETY_ORDER:
			var sid: String = SeedCatalog.seed_id_for(cid_s, vid_s)
			var cnt: int = Game.inv.count(sid)
			if cnt <= 0:
				continue
			any_seed = true
			var se_s: Dictionary = Game.seeds.get_entry(sid)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var s_ic := TextureRect.new()
			s_ic.texture = Game.sprites.get_tex(str(se_s["icon"]))
			s_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			s_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			s_ic.custom_minimum_size = Vector2(22, 22)
			s_ic.modulate = se_s["color"]
			row.add_child(s_ic)
			var lbl_s: Label = UITheme.make_label("%s %s (%d) • %dh" % [str(se_s["commodity_name"]), str(se_s["grade"]), cnt, NurserySystem.need_days_for(cid_s)], UITheme.SMALL, UITheme.INK, false)
			lbl_s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl_s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.add_child(lbl_s)
			var cap_c: String = cid_s
			var cap_v: String = vid_s
			var b1: Button = UITheme.make_button("Semai 1", Game.sprites, UITheme.SMALL, Vector2(84, 30))
			b1.pressed.connect(func() -> void:
				var r: Dictionary = Game.nursery.sow(Game.inv, cap_c, cap_v)
				if bool(r["ok"]):
					Game.sfx.play("plant")
					Game.journal.unlock(["nursery_first"])
					_set_status(str(r["message"]), Color(0.16, 0.45, 0.24))
					nursery_changed.emit()
				else:
					Game.sfx.play("error")
					_set_status(str(r["message"]), Color(0.68, 0.22, 0.16))
				_rebuild()
			)
			row.add_child(b1)
			var b3: Button = UITheme.make_button("x3", Game.sprites, UITheme.SMALL, Vector2(48, 30))
			b3.disabled = cnt < 3
			b3.pressed.connect(func() -> void:
				var ok_n: int = 0
				var last_msg: String = ""
				for _k in range(3):
					var r: Dictionary = Game.nursery.sow(Game.inv, cap_c, cap_v)
					last_msg = str(r["message"])
					if bool(r["ok"]):
						ok_n += 1
					else:
						break
				if ok_n > 0:
					Game.sfx.play("plant")
					Game.journal.unlock(["nursery_first"])
					_set_status("%d benih disemai ke baki." % ok_n, Color(0.16, 0.45, 0.24))
					nursery_changed.emit()
				else:
					Game.sfx.play("error")
					_set_status(last_msg, Color(0.68, 0.22, 0.16))
				_rebuild()
			)
			row.add_child(b3)
			_sow_box.add_child(row)
	if not any_seed:
		var none_s: Label = UITheme.make_label("Tidak ada benih di Tas. Beli dulu di Katalog Bibit (B).", UITheme.SMALL, UITheme.INK_DIM, false)
		none_s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_sow_box.add_child(none_s)

	# Daftar bibit siap pindah di Tas + tombol Pasang Hotbar
	var any_sl: bool = false
	for cid_p in ["tomato", "turnip", "carrot"]:
		for vid_p in SeedCatalog.VARIETY_ORDER:
			var sl_id: String = SeedCatalog.seedling_id_for(cid_p, vid_p)
			var cnt_sl: int = Game.inv.count(sl_id)
			if cnt_sl <= 0:
				continue
			any_sl = true
			var idef: Dictionary = Game.items.get_item(sl_id)
			var se_p: Dictionary = Game.seeds.get_entry_for(cid_p, vid_p)
			var row_p := HBoxContainer.new()
			row_p.add_theme_constant_override("separation", 6)
			var p_ic := TextureRect.new()
			p_ic.texture = Game.sprites.get_tex(str(idef.get("icon", "icon_%s_seedling" % cid_p)))
			p_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			p_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p_ic.custom_minimum_size = Vector2(22, 22)
			p_ic.modulate = se_p.get("color", Color.WHITE)
			row_p.add_child(p_ic)
			var lbl_p: Label = UITheme.make_label("%s (x%d)" % [str(idef.get("name", sl_id)), cnt_sl], UITheme.SMALL, UITheme.INK, false)
			lbl_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row_p.add_child(lbl_p)
			var on_hb: int = Game.find_hotbar_slot(sl_id)
			var b_eq: Button = UITheme.make_button(("Di H%d" % (on_hb + 3)) if on_hb != -1 else "Pasang Hotbar", Game.sprites, UITheme.SMALL, Vector2(138, 30))
			var cap_slid: String = sl_id
			b_eq.pressed.connect(func() -> void:
				equip_seedling_requested.emit(cap_slid)
				var slot_now: int = Game.find_hotbar_slot(cap_slid)
				if slot_now != -1:
					_set_status("'%s' siap di Hotbar slot %d." % [Game.items.item_name(cap_slid), slot_now + 3], Color(0.16, 0.45, 0.24))
				else:
					_set_status("Hotbar penuh! Kosongkan slot 3–7 di Tas (G).", Color(0.68, 0.22, 0.16))
				_rebuild()
			)
			row_p.add_child(b_eq)
			_seedling_box.add_child(row_p)
	if not any_sl:
		var none_p: Label = UITheme.make_label("Belum ada bibit siap pindah di Tas. Semai benih di atas & tunggu 1–2 malam.", UITheme.SMALL, UITheme.INK_DIM, false)
		none_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_seedling_box.add_child(none_p)


func _rebuild_technique_tab() -> void:
	_clear_children(_cfg_left_box)
	_clear_children(_cfg_right_box)
	var cfg: Dictionary = Game.planting_config()

	# Jarak Tanam
	_cfg_left_box.add_child(UITheme.make_label("1. Jarak Tanam", UITheme.SMALL, Color(0.28, 0.16, 0.08), false))
	var sp_hb := HBoxContainer.new()
	sp_hb.add_theme_constant_override("separation", 6)
	_cfg_left_box.add_child(sp_hb)
	for sp in PlantingTechniques.SPACINGS:
		var btn: Button = UITheme.make_button(PlantingTechniques.spacing_label(sp), Game.sprites, UITheme.SMALL, Vector2(140, 32))
		_style_toggle_btn(btn, str(cfg["spacing"]) == sp)
		var cap_sp: String = sp
		btn.pressed.connect(func() -> void:
			Game.set_planting_config({"spacing": cap_sp})
			Game.sfx.play("click")
			config_changed.emit()
			_rebuild()
		)
		sp_hb.add_child(btn)
	var sp_desc: Label = UITheme.make_label(str((PlantingTechniques.SPACING_INFO[cfg["spacing"]] as Dictionary)["desc"]), UITheme.SMALL, UITheme.INK_DIM, false)
	sp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_left_box.add_child(sp_desc)

	# Kedalaman Tanam
	_cfg_left_box.add_child(UITheme.make_label("2. Kedalaman Tanam", UITheme.SMALL, Color(0.28, 0.16, 0.08), false))
	var dp_hb := HBoxContainer.new()
	dp_hb.add_theme_constant_override("separation", 6)
	_cfg_left_box.add_child(dp_hb)
	for dp in PlantingTechniques.DEPTHS:
		var btn_d: Button = UITheme.make_button(PlantingTechniques.depth_label(dp), Game.sprites, UITheme.SMALL, Vector2(140, 32))
		_style_toggle_btn(btn_d, str(cfg["depth"]) == dp)
		var cap_dp: String = dp
		btn_d.pressed.connect(func() -> void:
			Game.set_planting_config({"depth": cap_dp})
			Game.sfx.play("click")
			config_changed.emit()
			_rebuild()
		)
		dp_hb.add_child(btn_d)
	var dp_desc: Label = UITheme.make_label(str((PlantingTechniques.DEPTH_INFO[cfg["depth"]] as Dictionary)["desc"]), UITheme.SMALL, UITheme.INK_DIM, false)
	dp_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_left_box.add_child(dp_desc)

	# Jumlah Benih / Lubang
	_cfg_left_box.add_child(UITheme.make_label("3. Jumlah Benih per Lubang", UITheme.SMALL, Color(0.28, 0.16, 0.08), false))
	var sc_hb := HBoxContainer.new()
	sc_hb.add_theme_constant_override("separation", 6)
	_cfg_left_box.add_child(sc_hb)
	for scn in PlantingTechniques.SEED_COUNTS:
		var btn_s: Button = UITheme.make_button("%d Benih" % scn, Game.sprites, UITheme.SMALL, Vector2(140, 32))
		_style_toggle_btn(btn_s, int(cfg["seed_count"]) == scn)
		var cap_sc: int = scn
		btn_s.pressed.connect(func() -> void:
			Game.set_planting_config({"seed_count": cap_sc})
			Game.sfx.play("click")
			config_changed.emit()
			_rebuild()
		)
		sc_hb.add_child(btn_s)
	var sc_note: Label = UITheme.make_label("1b: hemat. 2b: +12% kecambah & peluang +1. 3b: +20%, tapi Rapat & subur <45% → stres/layu!", UITheme.SMALL, UITheme.INK_DIM, false)
	sc_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_left_box.add_child(sc_note)

	# Pola Penanaman
	_cfg_left_box.add_child(UITheme.make_label("4. Pola Penanaman & Panduan Kebun", UITheme.SMALL, Color(0.28, 0.16, 0.08), false))
	var pat_hb := HBoxContainer.new()
	pat_hb.add_theme_constant_override("separation", 6)
	_cfg_left_box.add_child(pat_hb)
	for pat in PlantingTechniques.PATTERNS:
		var btn_p: Button = UITheme.make_button(PlantingTechniques.pattern_label(pat), Game.sprites, UITheme.SMALL, Vector2(106, 32))
		_style_toggle_btn(btn_p, str(cfg["pattern"]) == pat)
		var cap_pat: String = pat
		btn_p.pressed.connect(func() -> void:
			Game.set_planting_config({"pattern": cap_pat})
			Game.sfx.play("click")
			config_changed.emit()
			_rebuild()
		)
		pat_hb.add_child(btn_p)
	var pat_desc: Label = UITheme.make_label(str((PlantingTechniques.PATTERN_INFO[cfg["pattern"]] as Dictionary)["desc"]), UITheme.SMALL, UITheme.INK_DIM, false)
	pat_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_left_box.add_child(pat_desc)

	var guide_on: bool = bool(cfg["show_guide"])
	var btn_guide: Button = UITheme.make_button("Panduan Pola di Kebun: %s" % ("NYALA" if guide_on else "MATI"), Game.sprites, UITheme.SMALL, Vector2(280, 32))
	_style_toggle_btn(btn_guide, guide_on)
	btn_guide.pressed.connect(func() -> void:
		Game.set_planting_config({"show_guide": not guide_on})
		Game.sfx.play("click")
		config_changed.emit()
		_rebuild()
	)
	_cfg_left_box.add_child(btn_guide)

	# Kanan: Rekomendasi Berdasarkan Varietas & Kondisi Lahan
	_cfg_right_box.add_child(UITheme.make_label("Penyesuaian Varietas & Kondisi Lahan", UITheme.UI, UITheme.INK, false))

	var cr_hb := HBoxContainer.new()
	cr_hb.add_theme_constant_override("separation", 6)
	_cfg_right_box.add_child(cr_hb)
	for cid in ["turnip", "carrot", "tomato"]:
		var cname: String = str(Game.seeds.get_commodity(cid).get("name", cid))
		var bc: Button = UITheme.make_button(cname, Game.sprites, UITheme.SMALL, Vector2(120, 32))
		_style_toggle_btn(bc, ref_crop == cid)
		var cap_cid: String = cid
		bc.pressed.connect(func() -> void:
			ref_crop = cap_cid
			Game.sfx.play("click")
			_rebuild()
		)
		cr_hb.add_child(bc)

	var vr_hb := HBoxContainer.new()
	vr_hb.add_theme_constant_override("separation", 6)
	_cfg_right_box.add_child(vr_hb)
	for vid in SeedCatalog.VARIETY_ORDER:
		var vdef: Dictionary = Game.seeds.get_variety(vid)
		var bv: Button = UITheme.make_button("%s (%s)" % [str(vdef["name"]), str(vdef["grade"])], Game.sprites, UITheme.SMALL, Vector2(122, 30))
		_style_toggle_btn(bv, ref_variety == vid)
		var cap_vid: String = vid
		bv.pressed.connect(func() -> void:
			ref_variety = cap_vid
			Game.sfx.play("click")
			_rebuild()
		)
		vr_hb.add_child(bv)

	var plot_d: Dictionary = _farm.plots.get(selected_tile, {}) if _farm != null else {}
	var rec: Dictionary = PlantingTechniques.recommend(ref_crop, ref_variety, plot_d, selected_tile, Game.clock.season(), Game.story.is_drought(), Game.seeds)
	var fit: Dictionary = PlantingTechniques.evaluate_fit(cfg, str(rec["method"]), ref_crop, ref_variety, plot_d, selected_tile, Game.clock.season(), Game.story.is_drought(), Game.seeds)

	var ref_info: Label = UITheme.make_label(
		"Petak acuan (%d,%d) • %s • Lv.%d • Lembap %d%% • Subur %d%% • Musim %s" % [
			selected_tile.x, selected_tile.y, str(rec["soil_name"]), int(rec["till_stage"]),
			int(rec["moisture"]), int(rec["soil_fertility"]), Game.clock.season(),
		],
		UITheme.SMALL, UITheme.INK_DIM, false
	)
	ref_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cfg_right_box.add_child(ref_info)

	var score_n: int = int(fit["score"])
	var sc_col: Color = Color(0.16, 0.48, 0.22) if score_n >= 80 else (Color(0.68, 0.42, 0.08) if score_n >= 55 else Color(0.72, 0.18, 0.16))
	var sc_card := PanelContainer.new()
	sc_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.95, 0.87), sc_col, 2, 8))
	_cfg_right_box.add_child(sc_card)
	var sc_vb := VBoxContainer.new()
	sc_vb.add_theme_constant_override("separation", 3)
	sc_card.add_child(sc_vb)
	sc_vb.add_child(UITheme.make_label("Kecocokan: %s (%d/100)  •  Perkiraan Kecambah: %d%%" % [str(fit["label"]), score_n, int(fit["germ_preview_pct"])], UITheme.SMALL, sc_col, false))
	var rec_lbl: Label = UITheme.make_label("Saran ideal: %s • Jarak %s • Dalam %s • %d benih" % [
		"Tanam Pindah (Persemaian)" if str(rec["method"]) == "transplant" else "Tanam Langsung",
		PlantingTechniques.spacing_label(str(rec["spacing"])),
		PlantingTechniques.depth_label(str(rec["depth"])),
		int(rec["seed_count"]),
	], UITheme.SMALL, UITheme.INK, false)
	rec_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sc_vb.add_child(rec_lbl)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 8)
	_cfg_right_box.add_child(act_hb)
	var btn_apply: Button = UITheme.make_button("Sesuaikan Otomatis", Game.sprites, UITheme.SMALL, Vector2(210, 36))
	btn_apply.pressed.connect(func() -> void:
		Game.set_planting_config({
			"spacing": str(rec["spacing"]),
			"depth": str(rec["depth"]),
			"seed_count": int(rec["seed_count"]),
		})
		Game.sfx.play("quest")
		var cname_id: String = PlantingTechniques.crop_name_id(ref_crop, Game.seeds)
		_set_status("Teknik disesuaikan otomatis untuk %s %s di %s." % [cname_id, ref_variety.capitalize(), str(rec["soil_name"])], Color(0.16, 0.45, 0.24))
		config_changed.emit()
		_rebuild()
	)
	act_hb.add_child(btn_apply)

	if str(rec["method"]) == "transplant":
		var btn_go_n: Button = UITheme.make_button("Buka Persemaian", Game.sprites, UITheme.SMALL, Vector2(170, 36))
		btn_go_n.pressed.connect(func() -> void:
			current_tab = TAB_NURSERY
			Game.sfx.play("click")
			_rebuild()
		)
		act_hb.add_child(btn_go_n)

	_cfg_right_box.add_child(UITheme.make_label("Alasan Agronomi:", UITheme.SMALL, UITheme.INK, false))
	for rtxt in (rec["reasons"] as Array):
		var rl: Label = UITheme.make_label("• " + str(rtxt), UITheme.SMALL, UITheme.INK_DIM, false)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_cfg_right_box.add_child(rl)

	var warns: Array = fit["warnings"]
	if not warns.is_empty():
		_cfg_right_box.add_child(UITheme.make_label("Peringatan Risiko Ketat:", UITheme.SMALL, Color(0.72, 0.18, 0.16), false))
		for wt in warns:
			var wl: Label = UITheme.make_label("! " + str(wt), UITheme.SMALL, Color(0.72, 0.18, 0.16), false)
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_cfg_right_box.add_child(wl)

	var bons: Array = fit["bonuses"]
	if not bons.is_empty():
		_cfg_right_box.add_child(UITheme.make_label("Efek Aktif:", UITheme.SMALL, Color(0.16, 0.45, 0.24), false))
		for bt in bons:
			var bl: Label = UITheme.make_label("+ " + str(bt), UITheme.SMALL, Color(0.16, 0.45, 0.24), false)
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_cfg_right_box.add_child(bl)


func _rebuild_analysis_tab() -> void:
	_clear_children(_analysis_kpi_box)
	_clear_children(_analysis_grid)
	_clear_children(_analysis_insp_box)

	var cfg: Dictionary = Game.planting_config()
	var active_pat: String = str(cfg["pattern"])
	var filter_names := ["system", "pattern", "rotation"]
	for i in range(_filter_btns.size()):
		_style_toggle_btn(_filter_btns[i], map_filter == filter_names[i])

	var psum: Dictionary = _farm.planting_summary(active_pat) if _farm != null else {}
	var kpis := [
		["Tumpang Sari", "%d (+%d)" % [int(psum.get("intercrop_class", 0)) + int(psum.get("intercrop_crop", 0)), int(psum.get("intercrop_class", 0))], Color(0.18, 0.50, 0.26)],
		["Monokultur", str(int(psum.get("monoculture", 0))), Color(0.72, 0.34, 0.14)],
		["Sesuai Pola", str(int(psum.get("pattern_matched", 0))), Color(0.18, 0.38, 0.62)],
		["Stres / Siap Rotasi", "%d / %d" % [int(psum.get("stressed", 0)), int(psum.get("rotation_ready", 0))], Color(0.55, 0.30, 0.58)],
	]
	for kd in kpis:
		var kc := PanelContainer.new()
		kc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kc.add_theme_stylebox_override("panel", _make_card_style(Color(0.96, 0.92, 0.83), kd[2], 2, 5))
		var kv := VBoxContainer.new()
		kv.add_theme_constant_override("separation", 1)
		kc.add_child(kv)
		kv.add_child(UITheme.make_label(str(kd[0]), UITheme.SMALL, UITheme.INK_DIM, false))
		kv.add_child(UITheme.make_label(str(kd[1]), UITheme.SMALL, kd[2], false))
		_analysis_kpi_box.add_child(kc)

	# Peta 10x6
	for dy in range(FARM_H):
		for dx in range(FARM_W):
			var tx: int = FARM_X0 + dx
			var ty: int = FARM_Y0 + dy
			var tpos := Vector2i(tx, ty)
			var has_p: bool = _farm != null and _farm.plots.has(tpos)
			var p: Dictionary = _farm.plots[tpos] if has_p else {}
			var bg: Color = Color(0.38, 0.29, 0.21)
			var code: String = "·"
			if has_p:
				var csys: Dictionary = _farm.cropping_system_at(tpos, active_pat)
				var ck: String = str(csys["kind"])
				if map_filter == "pattern":
					var z: int = PlantingTechniques.pattern_zone(tx, ty, active_pat)
					bg = Color(0.56, 0.46, 0.22) if (active_pat != "bebas" and z == 0) else (Color(0.22, 0.46, 0.34) if active_pat != "bebas" else Color(0.42, 0.34, 0.26))
					if bool((csys["pattern_match"] as Dictionary).get("matched", false)):
						code = "✓"
					elif p.get("crop", null) != null:
						code = str(p["crop"]).substr(0, 1).to_upper()
				elif map_filter == "rotation":
					var hist: Array = p.get("crop_history", [])
					if int(p.get("repeat_count", 0)) >= 2:
						bg = Color(0.68, 0.28, 0.22)
						code = "MN"
					elif not hist.is_empty() and p.get("crop", null) == null:
						bg = Color(0.46, 0.32, 0.62)
						code = "R+"
					elif not hist.is_empty():
						bg = Color(0.32, 0.48, 0.34)
						code = str(hist.size())
					else:
						bg = Color(0.44, 0.35, 0.25)
						code = "-"
				else:
					if int(p.get("stress_days", 0)) > 0 or bool(p.get("transplant_shock", false)) or bool(p.get("forked_root", false)):
						bg = Color(0.78, 0.40, 0.16)
						code = "ST"
					elif ck == "intercrop_class":
						bg = Color(0.22, 0.56, 0.28)
						code = "TS+"
					elif ck == "intercrop_crop":
						bg = Color(0.32, 0.62, 0.44)
						code = "TS"
					elif ck == "monoculture":
						bg = Color(0.68, 0.32, 0.22)
						code = "MN"
					elif p.get("crop", null) != null:
						bg = Color(0.34, 0.48, 0.30)
						code = str(p["crop"]).substr(0, 1).to_upper()
					else:
						bg = Color(0.48, 0.38, 0.28)
						code = "L%d" % int(p.get("till_stage", 1))
			elif map_filter == "pattern" and active_pat != "bebas":
				var zp: int = PlantingTechniques.pattern_zone(tx, ty, active_pat)
				bg = Color(0.46, 0.38, 0.20, 0.85) if zp == 0 else Color(0.20, 0.36, 0.28, 0.85)

			var cell := PanelContainer.new()
			cell.custom_minimum_size = Vector2(52, 44)
			cell.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var is_sel: bool = (tpos == selected_tile)
			cell.add_theme_stylebox_override("panel", _make_card_style(bg, UITheme.GOLD if is_sel else Color(0.18, 0.13, 0.09), 3 if is_sel else 1, 2))
			var cap_t: Vector2i = tpos
			cell.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					selected_tile = cap_t
					Game.sfx.play("click")
					_rebuild()
			)
			var cl: Label = UITheme.make_label(code, UITheme.SMALL, UITheme.GOLD if is_sel else UITheme.CREAM, true)
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(cl)
			_analysis_grid.add_child(cell)

	# Inspektor Petak
	var s_type: String = FarmField.soil_type_at(selected_tile.x, selected_tile.y)
	_analysis_insp_box.add_child(UITheme.make_label("Petak (%d, %d) — %s" % [selected_tile.x, selected_tile.y, Game.seeds.soil_name(s_type)], UITheme.UI, UITheme.INK, false))
	if _farm != null and _farm.plots.has(selected_tile):
		var sp: Dictionary = _farm.plots[selected_tile]
		var csys_s: Dictionary = _farm.cropping_system_at(selected_tile, active_pat)
		if sp.get("crop", null) != null:
			var cid_sp: String = str(sp["crop"])
			var vid_sp: String = str(sp.get("variety", "reguler"))
			var m_lbl: String = "Tanam Pindah" if str(sp.get("method", "direct")) == "transplant" else "Tanam Langsung"
			var info_c: Label = UITheme.make_label(
				"Tanaman: %s (%s) • %s\nJarak: %s | Dalam: %s | Benih: %d\nTahap: %d | Stres: %d/2h%s%s" % [
					str(Game.seeds.get_commodity(cid_sp).get("name", cid_sp)),
					vid_sp.capitalize(),
					m_lbl,
					PlantingTechniques.spacing_label(str(sp.get("spacing", "sedang"))),
					PlantingTechniques.depth_label(str(sp.get("depth", "sedang"))),
					int(sp.get("seed_count", 1)),
					int(sp.get("stage", 0)),
					int(sp.get("stress_days", 0)),
					" • Stres Pindah!" if bool(sp.get("transplant_shock", false)) else "",
					" • Umbi Bercabang!" if bool(sp.get("forked_root", false)) else "",
				],
				UITheme.SMALL, UITheme.INK, false
			)
			info_c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_analysis_insp_box.add_child(info_c)
			var sys_lbl: Label = UITheme.make_label(
				"Sistem Tanam: %s\nUbah Hama: %+d%% | Faktor NPK: x%.2f | Bonus Mutu: +%d★\nPola (%s): %s" % [
					str(csys_s["label"]),
					roundi(float(csys_s["pest_mod"]) * 100.0),
					float(csys_s["npk_mult"]),
					int(csys_s["star_bonus"]),
					PlantingTechniques.pattern_label(active_pat),
					str((csys_s["pattern_match"] as Dictionary).get("label", "-")),
				],
				UITheme.SMALL, Color(0.16, 0.45, 0.24) if str(csys_s["kind"]).begins_with("intercrop") else (Color(0.72, 0.24, 0.16) if str(csys_s["kind"]) == "monoculture" else UITheme.INK_DIM), false
			)
			sys_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_analysis_insp_box.add_child(sys_lbl)
		else:
			_analysis_insp_box.add_child(UITheme.make_label("Status: Tercangkul Lv.%d (kosong, siap ditanami)" % int(sp.get("till_stage", 1)), UITheme.SMALL, UITheme.INK_DIM, false))
	else:
		_analysis_insp_box.add_child(UITheme.make_label("Status: Belum dicangkul.", UITheme.SMALL, UITheme.INK_DIM, false))

	var rec_rot: Dictionary = _farm.recommended_next_crop(selected_tile) if _farm != null else {}
	var hist_arr: Array = rec_rot.get("history", [])
	var hist_names: Array[String] = []
	for h in hist_arr:
		hist_names.append(str(Game.seeds.get_commodity(str(h)).get("name", str(h))))
	var rot_lbl: Label = UITheme.make_label(
		"Riwayat 3 Siklus: %s\nSaran Rotasi: %s" % [
			" → ".join(hist_names) if not hist_names.is_empty() else "Belum ada riwayat",
			str(rec_rot.get("reason", "-")),
		],
		UITheme.SMALL, Color(0.32, 0.22, 0.56), false
	)
	rot_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_analysis_insp_box.add_child(rot_lbl)

	var btn_cfg: Button = UITheme.make_button("Atur Teknik untuk Petak Ini", Game.sprites, UITheme.SMALL, Vector2(250, 36))
	btn_cfg.pressed.connect(func() -> void:
		current_tab = TAB_TECHNIQUE
		Game.sfx.play("click")
		_rebuild()
	)
	_analysis_insp_box.add_child(btn_cfg)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("planting_panel"):
		get_viewport().set_input_as_handled()
		close()
