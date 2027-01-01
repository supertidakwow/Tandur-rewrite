class_name SeedCatalogOverlay
extends CanvasLayer
## Overlay Katalog Bibit, Varietas, Pembelian Langsung (B maupun Pak Darto),
## dan Manajemen Penyimpanan & Stok Bibit (Tab Penyimpanan).

signal closed
signal variety_selected(crop_id: String, variety_id: String)
signal seed_bought(seed_id: String, qty: int)

const TAB_CATALOG: int = 0
const TAB_STORAGE: int = 1

var is_open: bool = false
var shop_mode: bool = false
var current_tab: int = TAB_CATALOG
var selected_class: String = "all"
var selected_crop: String = "turnip"

var _root: Control
var _panel: PanelContainer
var _title_lbl: Label
var _tab_cat_btn: Button
var _tab_sto_btn: Button
var _fert_btn: Button
var _cap_lbl: Label
var _gold_lbl: Label
var _filter_row: HBoxContainer
var _filter_box: HBoxContainer
var _season_lbl: Label
var _catalog_view: HBoxContainer
var _storage_view: VBoxContainer
var _comm_box: VBoxContainer
var _summary_box: VBoxContainer
var _var_grid: GridContainer
var _storage_head: HBoxContainer
var _storage_list: VBoxContainer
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

	_title_lbl = UITheme.make_label("Bibit & Stok", UITheme.BODY, UITheme.INK, false)
	header.add_child(_title_lbl)

	_tab_cat_btn = UITheme.make_button("Katalog & Beli", Game.sprites, UITheme.SMALL, Vector2(148, 36))
	_tab_cat_btn.pressed.connect(func() -> void:
		current_tab = TAB_CATALOG
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_cat_btn)

	_tab_sto_btn = UITheme.make_button("Penyimpanan & Stok", Game.sprites, UITheme.SMALL, Vector2(174, 36))
	_tab_sto_btn.pressed.connect(func() -> void:
		current_tab = TAB_STORAGE
		Game.sfx.play("click")
		_rebuild()
	)
	header.add_child(_tab_sto_btn)

	_fert_btn = UITheme.make_button("+ Pupuk (12)", Game.sprites, UITheme.SMALL, Vector2(126, 36))
	_fert_btn.pressed.connect(func() -> void: _try_buy_fertilizer(1))
	header.add_child(_fert_btn)

	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)

	_cap_lbl = UITheme.make_label("Stok: 0/40", UITheme.SMALL, UITheme.INK_DIM, false)
	_cap_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_cap_lbl)

	var coin_ic := TextureRect.new()
	coin_ic.texture = Game.sprites.get_tex("icon_coin")
	coin_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_ic.custom_minimum_size = Vector2(26, 26)
	coin_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(coin_ic)

	_gold_lbl = UITheme.make_label("0", UITheme.UI, UITheme.INK, false)
	_gold_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_gold_lbl)

	# Filter klasifikasi & musim aktif (Tab Katalog)
	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", 8)
	outer.add_child(_filter_row)

	var flbl: Label = UITheme.make_label("Klasifikasi:", UITheme.SMALL, UITheme.INK_DIM, false)
	flbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_filter_row.add_child(flbl)

	_filter_box = HBoxContainer.new()
	_filter_box.add_theme_constant_override("separation", 6)
	_filter_row.add_child(_filter_box)

	var fsp_r := Control.new()
	fsp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_filter_row.add_child(fsp_r)

	_season_lbl = UITheme.make_label("Musim: Semi", UITheme.SMALL, UITheme.INK, false)
	_season_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_filter_row.add_child(_season_lbl)

	var div_top := ColorRect.new()
	div_top.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.45)
	div_top.custom_minimum_size = Vector2(0, 3)
	outer.add_child(div_top)

	# --- View 1: Tab Katalog & Beli ---
	_catalog_view = HBoxContainer.new()
	_catalog_view.add_theme_constant_override("separation", 12)
	_catalog_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(_catalog_view)

	var left_wrap := VBoxContainer.new()
	left_wrap.custom_minimum_size = Vector2(276, 0)
	left_wrap.add_theme_constant_override("separation", 6)
	_catalog_view.add_child(left_wrap)

	left_wrap.add_child(UITheme.make_label("Komoditas", UITheme.UI, UITheme.INK, false))

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_wrap.add_child(left_scroll)

	_comm_box = VBoxContainer.new()
	_comm_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_comm_box.add_theme_constant_override("separation", 6)
	left_scroll.add_child(_comm_box)

	var vsep := ColorRect.new()
	vsep.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.4)
	vsep.custom_minimum_size = Vector2(3, 0)
	_catalog_view.add_child(vsep)

	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	_catalog_view.add_child(right_col)

	_summary_box = VBoxContainer.new()
	_summary_box.add_theme_constant_override("separation", 2)
	right_col.add_child(_summary_box)

	_var_grid = GridContainer.new()
	_var_grid.columns = 2
	_var_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_var_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_var_grid.add_theme_constant_override("h_separation", 10)
	_var_grid.add_theme_constant_override("v_separation", 8)
	right_col.add_child(_var_grid)

	# --- View 2: Tab Penyimpanan & Stok ---
	_storage_view = VBoxContainer.new()
	_storage_view.add_theme_constant_override("separation", 8)
	_storage_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_storage_view.visible = false
	outer.add_child(_storage_view)

	_storage_head = HBoxContainer.new()
	_storage_head.add_theme_constant_override("separation", 12)
	_storage_view.add_child(_storage_head)

	var sto_scroll := ScrollContainer.new()
	sto_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sto_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_storage_view.add_child(sto_scroll)

	_storage_list = VBoxContainer.new()
	_storage_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_storage_list.add_theme_constant_override("separation", 6)
	sto_scroll.add_child(_storage_list)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	outer.add_child(footer)

	_status_lbl = UITheme.make_label("Tekan B atau Esc untuk menutup  ·  Tekan V untuk ganti varietas cepat", UITheme.SMALL, UITheme.INK_DIM, false)
	_status_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status_lbl)

	var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.UI, Vector2(136, 36))
	btn_close.pressed.connect(func() -> void:
		Game.sfx.play("click")
		close()
	)
	footer.add_child(btn_close)


func _relayout() -> void:
	UITheme.fit_centered_panel(_panel, get_viewport().get_visible_rect().size, 1140.0, 650.0)


func open(is_shop: bool = false, initial_crop: String = "", start_tab: int = TAB_CATALOG) -> void:
	shop_mode = is_shop
	current_tab = start_tab
	selected_class = "all"
	_status_msg = ""
	_status_col = UITheme.INK_DIM
	if not initial_crop.is_empty() and Game.seeds.commodities.has(initial_crop):
		selected_crop = initial_crop
	elif not Game.seeds.commodities.has(selected_crop) and not Game.seeds.commodity_order.is_empty():
		selected_crop = Game.seeds.commodity_order[0]
	_relayout()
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


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _make_bar(rate: float, col: Color, w: float = 76.0, h: float = 10.0) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(w, h)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := ColorRect.new()
	bg.color = UITheme.OUTLINE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(bg)
	var inner := ColorRect.new()
	inner.color = Color(0.18, 0.12, 0.08, 1.0)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 2
	inner.offset_top = 2
	inner.offset_right = -2
	inner.offset_bottom = -2
	holder.add_child(inner)
	var fill := ColorRect.new()
	fill.color = col
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = clampf(rate, 0.0, 1.0)
	inner.add_child(fill)
	return holder


func _suit_color(level: String) -> Color:
	if level == "optimal":
		return UITheme.LEAF
	if level == "kurang":
		return UITheme.BERRY
	return UITheme.GOLD


func _rebuild() -> void:
	var cat: SeedCatalog = Game.seeds
	var sto: SeedStorage = Game.storage
	if cat == null or sto == null:
		return

	var season_now: String = Game.clock.season()
	var used: int = sto.total_stored(Game.inv, cat)
	var cap: int = sto.capacity()
	_title_lbl.text = "Lapak Pak Darto" if shop_mode else "Bibit & Stok"
	_gold_lbl.text = Game.fmt_num(Game.inv.gold())
	_cap_lbl.text = "Stok: %d/%d" % [used, cap]
	_cap_lbl.add_theme_color_override("font_color", Color(0.65, 0.18, 0.15) if used >= cap else UITheme.INK_DIM)
	_fert_btn.text = "+ Pupuk (%d)" % Game.inv.count("fertilizer")
	_season_lbl.text = "Musim: %s" % season_now

	# Highlight tab aktif
	_tab_cat_btn.add_theme_stylebox_override("normal", UITheme.make_stylebox("ui_slot_sel" if current_tab == TAB_CATALOG else "ui_btn", Game.sprites, 8))
	_tab_cat_btn.add_theme_color_override("font_color", UITheme.GOLD if current_tab == TAB_CATALOG else UITheme.CREAM)
	_tab_sto_btn.add_theme_stylebox_override("normal", UITheme.make_stylebox("ui_slot_sel" if current_tab == TAB_STORAGE else "ui_btn", Game.sprites, 8))
	_tab_sto_btn.add_theme_color_override("font_color", UITheme.GOLD if current_tab == TAB_STORAGE else UITheme.CREAM)

	_filter_row.visible = (current_tab == TAB_CATALOG)
	_catalog_view.visible = (current_tab == TAB_CATALOG)
	_storage_view.visible = (current_tab == TAB_STORAGE)

	if _status_msg.is_empty():
		_status_lbl.text = "B / Esc: tutup  |  V: ganti variasi cepat  |  Beli langsung tersedia"
		_status_lbl.add_theme_color_override("font_color", UITheme.INK_DIM)
	else:
		_status_lbl.text = _status_msg
		_status_lbl.add_theme_color_override("font_color", _status_col)

	if current_tab == TAB_CATALOG:
		_rebuild_catalog(cat, sto, season_now)
	else:
		_rebuild_storage(cat, sto, season_now)


func _rebuild_catalog(cat: SeedCatalog, sto: SeedStorage, season_now: String) -> void:
	# 1. Tombol filter klasifikasi
	_clear(_filter_box)
	var filters: Array[Dictionary] = [{"id": "all", "name": "Semua"}]
	for cl in cat.classifications:
		filters.append(cl)
	for flt in filters:
		var fid: String = str(flt["id"])
		var cnt: int = cat.commodities_by_classification(fid).size()
		var btn: Button = UITheme.make_button("%s (%d)" % [str(flt["name"]), cnt], Game.sprites, UITheme.SMALL, Vector2(130, 32))
		if fid == selected_class:
			btn.add_theme_stylebox_override("normal", UITheme.make_stylebox("ui_slot_sel", Game.sprites, 6))
			btn.add_theme_color_override("font_color", UITheme.GOLD)
		btn.pressed.connect(func() -> void:
			selected_class = fid
			var vis_comms: Array[Dictionary] = cat.commodities_by_classification(fid)
			var still_in: bool = false
			for vc in vis_comms:
				if str(vc["id"]) == selected_crop:
					still_in = true
					break
			if not still_in and not vis_comms.is_empty():
				selected_crop = str(vis_comms[0]["id"])
			Game.sfx.play("click")
			_rebuild()
		)
		_filter_box.add_child(btn)

	# 2. Daftar komoditas kiri
	_clear(_comm_box)
	for cdef in cat.commodities_by_classification(selected_class):
		var cid: String = str(cdef["id"])
		var is_sel: bool = (cid == selected_crop)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if is_sel else "ui_btn", Game.sprites, 8))
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
				selected_crop = cid
				Game.sfx.play("click")
				_rebuild()
		)
		_comm_box.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(row)

		var ic := TextureRect.new()
		ic.texture = Game.sprites.get_tex(str(cdef["icon"]))
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(34, 34)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)

		var info_vb := VBoxContainer.new()
		info_vb.add_theme_constant_override("separation", 2)
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info_vb)

		var total_stock: int = 0
		for vid in SeedCatalog.VARIETY_ORDER:
			total_stock += Game.inv.count(SeedCatalog.seed_id_for(cid, vid))
		var act_var: String = Game.get_active_variety(cid)
		var act_vdef: Dictionary = cat.get_variety(act_var)
		var s_suit: Dictionary = cat.season_suitability(cid, season_now)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(top_line)
		var nm_lbl: Label = UITheme.make_label(str(cdef["name"]), UITheme.UI, UITheme.GOLD if is_sel else UITheme.CREAM, true)
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_child(nm_lbl)
		var sp_l := Control.new()
		sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_child(sp_l)
		var su_lbl: Label = UITheme.make_label(str(s_suit["label"]), UITheme.SMALL, _suit_color(str(s_suit["level"])), true)
		su_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_child(su_lbl)

		var cls_lbl: Label = UITheme.make_label(
			"%s (%d hari)" % [cat.classification_name(str(cdef["classification_id"])), int(cdef["cycle_days"])],
			UITheme.SMALL, UITheme.DIM, true
		)
		cls_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(cls_lbl)

		var st_lbl: Label = UITheme.make_label(
			"%s [%s] | Stok: %d" % [str(act_vdef.get("name", act_var)), str(act_vdef.get("grade", "B")), total_stock],
			UITheme.SMALL, UITheme.CREAM, true
		)
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(st_lbl)

	# 3. Ringkasan komoditas kanan
	_clear(_summary_box)
	var cur_c: Dictionary = cat.get_commodity(selected_crop)
	if cur_c.is_empty():
		return
	var rg_txt: String = " / ulang %dh" % int(cur_c["regrow_days"]) if cur_c["regrow_days"] != null else ""
	var ideal_s_txt: String = ", ".join(cur_c["ideal_seasons"])
	var ideal_soil_names: Array[String] = []
	for sid_t in cur_c["ideal_soils"]:
		ideal_soil_names.append(cat.soil_name(str(sid_t)).replace("Lempung ", "").replace("Tanah ", "").replace(" Subur", ""))
	var ideal_soil_txt: String = ", ".join(ideal_soil_names)

	var sum_head := HBoxContainer.new()
	sum_head.add_theme_constant_override("separation", 8)
	_summary_box.add_child(sum_head)
	var c_ic := TextureRect.new()
	c_ic.texture = Game.sprites.get_tex(str(cur_c["icon"]))
	c_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	c_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	c_ic.custom_minimum_size = Vector2(28, 28)
	c_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sum_head.add_child(c_ic)
	sum_head.add_child(UITheme.make_label(
		"%s (%s)" % [str(cur_c["name"]), str(cur_c["scientific"])],
		UITheme.UI, UITheme.INK, false
	))

	var sum_lbl: Label = UITheme.make_label(
		"%s | %d malam%s | Musim: %s | Tanah: %s | Jual: %d" % [
			cat.classification_name(str(cur_c["classification_id"])),
			int(cur_c["cycle_days"]),
			rg_txt,
			ideal_s_txt,
			ideal_soil_txt,
			int(cur_c["base_sell"]),
		],
		UITheme.SMALL, UITheme.INK_DIM, false
	)
	sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sum_lbl.custom_minimum_size = Vector2(360, 0)
	_summary_box.add_child(sum_lbl)

	# 4. Grid 2x2 varietas bibit (Beli 1 & x5 SELALU AKTIF)
	_clear(_var_grid)
	var active_vid: String = Game.get_active_variety(selected_crop)
	for vid in SeedCatalog.VARIETY_ORDER:
		var entry: Dictionary = cat.get_entry_for(selected_crop, vid)
		if entry.is_empty():
			continue
		var sid: String = str(entry["seed_id"])
		var vcol: Color = entry["color"]
		var is_active: bool = (vid == active_vid)
		var stock: int = Game.inv.count(sid)
		var price: int = int(entry["price"])
		var fresh: float = sto.freshness_of(sid)
		var eff_germ: float = cat.effective_germination(selected_crop, vid, season_now, "gembur", fresh)
		var p_res: int = roundi(float(entry["pest_resistance"]) * 100.0)
		var d_res: int = roundi(float(entry["disease_resistance"]) * 100.0)

		var vcard := PanelContainer.new()
		vcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vcard.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vcard.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if is_active else "ui_wood", Game.sprites, 10))
		_var_grid.add_child(vcard)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 3)
		vcard.add_child(vb)

		# Baris atas: ikon + nama + badge Grade
		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		vb.add_child(top_r)

		var sic := TextureRect.new()
		sic.texture = Game.sprites.get_tex(str(entry["icon"]))
		sic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sic.custom_minimum_size = Vector2(24, 24)
		sic.modulate = vcol
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_r.add_child(sic)

		top_r.add_child(UITheme.make_label(str(entry["variety_name"]), UITheme.UI, vcol, true))
		var rsp := Control.new()
		rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(rsp)
		top_r.add_child(UITheme.make_label("Grade %s" % str(entry["grade"]), UITheme.SMALL, vcol, true))

		# Kualitas & mutu
		vb.add_child(UITheme.make_label(
			"Mutu: %s (%d) | %s" % [str(entry["quality_label"]), int(entry["quality_score"]), cat.quality_effect_label(vid)],
			UITheme.SMALL, UITheme.CREAM, true
		))

		# Perkecambahan efektif + bar
		var germ_r := HBoxContainer.new()
		germ_r.add_theme_constant_override("separation", 6)
		vb.add_child(germ_r)
		germ_r.add_child(UITheme.make_label(
			"Kecambah: %d%% (dasar %d%%)" % [roundi(eff_germ * 100.0), roundi(float(entry["germination_rate"]) * 100.0)],
			UITheme.SMALL, UITheme.CREAM, true
		))
		germ_r.add_child(_make_bar(eff_germ, vcol, 64.0, 10.0))

		# Hasil & Air
		vb.add_child(UITheme.make_label(
			"Hasil: %s/petak | Air: %d (%s)" % [cat.yield_label(vid), int(entry["water_need"]), str(entry["water_label"])],
			UITheme.SMALL, UITheme.LEAF if int(entry["yield_max"]) >= 2 else UITheme.CREAM, true
		))

		# Nutrisi & Ketahanan Hama/Penyakit
		vb.add_child(UITheme.make_label(
			"Nutrisi: Lv.%d (min %d%%) | Tahan: H%d%% P%d%%" % [int(entry["nutrient_need"]), int(entry["min_fertility"]), p_res, d_res],
			UITheme.SMALL, UITheme.DIM, true
		))

		# Harga, stok, kesegaran
		vb.add_child(UITheme.make_label(
			"Harga: %d | Stok: %d | Segar: %d%%" % [price, stock, roundi(fresh)],
			UITheme.SMALL, UITheme.GOLD, true
		))

		var bsp := Control.new()
		bsp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(bsp)

		# Tombol aksi (Pilih + Beli 1 + x5 SELALU AKTIF)
		var act_r := HBoxContainer.new()
		act_r.add_theme_constant_override("separation", 6)
		vb.add_child(act_r)

		var b_sel: Button = UITheme.make_button("Aktif" if is_active else "Pilih", Game.sprites, UITheme.SMALL, Vector2(88, 30))
		b_sel.disabled = is_active
		b_sel.pressed.connect(func() -> void:
			Game.set_active_variety(selected_crop, vid)
			Game.sfx.play("click")
			_set_status("Varietas aktif %s: %s (Grade %s)" % [str(entry["commodity_name"]), str(entry["variety_name"]), str(entry["grade"])], Color(0.18, 0.42, 0.14))
			variety_selected.emit(selected_crop, vid)
			_rebuild()
		)
		act_r.add_child(b_sel)

		var b_buy1: Button = UITheme.make_button("Beli 1", Game.sprites, UITheme.SMALL, Vector2(78, 30))
		b_buy1.pressed.connect(func() -> void: _try_buy(sid, selected_crop, vid, 1))
		act_r.add_child(b_buy1)

		var b_buy5: Button = UITheme.make_button("x5", Game.sprites, UITheme.SMALL, Vector2(54, 30))
		b_buy5.pressed.connect(func() -> void: _try_buy(sid, selected_crop, vid, 5))
		act_r.add_child(b_buy5)


func _rebuild_storage(cat: SeedCatalog, sto: SeedStorage, season_now: String) -> void:
	_clear(_storage_head)
	var tinfo: Dictionary = sto.tier_info()
	var next_t: Dictionary = sto.next_tier_info()
	var used: int = sto.total_stored(Game.inv, cat)
	var cap: int = sto.capacity()
	var asset_val: int = sto.total_asset_value(Game.inv, cat)

	var h_panel := PanelContainer.new()
	h_panel.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_wood", Game.sprites, 10))
	h_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_storage_head.add_child(h_panel)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	h_panel.add_child(hb)

	var info_vb := VBoxContainer.new()
	info_vb.add_theme_constant_override("separation", 3)
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(info_vb)
	info_vb.add_child(UITheme.make_label(
		"%s (Lv.%d)  |  Susut kesegaran: -%.1f%%/hari" % [str(tinfo["name"]), int(tinfo["level"]), float(tinfo["decay"])],
		UITheme.UI, UITheme.GOLD, true
	))

	var cap_r := HBoxContainer.new()
	cap_r.add_theme_constant_override("separation", 10)
	info_vb.add_child(cap_r)
	cap_r.add_child(UITheme.make_label("Kapasitas: %d / %d bibit" % [used, cap], UITheme.SMALL, UITheme.CREAM, true))
	var bar_col: Color = UITheme.BERRY if used >= cap else (UITheme.GOLD if float(used) / float(maxi(1, cap)) > 0.75 else UITheme.LEAF)
	cap_r.add_child(_make_bar(float(used) / float(maxi(1, cap)), bar_col, 150.0, 14.0))
	cap_r.add_child(UITheme.make_label("Nilai stok: %s keping" % Game.fmt_num(asset_val), UITheme.SMALL, UITheme.LEAF, true))

	if not next_t.is_empty():
		var up_cost: int = int(tinfo["upgrade_cost"])
		var b_up: Button = UITheme.make_button(
			"Upgrade %s (%d)" % [str(next_t["name"]), up_cost],
			Game.sprites, UITheme.SMALL, Vector2(210, 42)
		)
		b_up.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b_up.pressed.connect(func() -> void:
			var res: Dictionary = sto.upgrade(Game.inv)
			if bool(res["ok"]):
				Game.sfx.play("quest")
				_set_status(str(res["message"]), Color(0.18, 0.42, 0.14))
				Game.toast_requested.emit(str(res["message"]), "ui_star")
			else:
				Game.sfx.play("error")
				_set_status(str(res["message"]), Color(0.65, 0.18, 0.15))
				Game.toast_requested.emit(str(res["message"]), "")
			_rebuild()
		)
		hb.add_child(b_up)
	else:
		var max_lbl: Label = UITheme.make_label("Tier Maksimal", UITheme.UI, UITheme.LEAF, true)
		max_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(max_lbl)

	# Daftar seluruh 12 SKU bibit
	_clear(_storage_list)
	for cid in cat.commodity_order:
		for vid in SeedCatalog.VARIETY_ORDER:
			var entry: Dictionary = cat.get_entry_for(cid, vid)
			if entry.is_empty():
				continue
			var sid: String = str(entry["seed_id"])
			var vcol: Color = entry["color"]
			var stock: int = Game.inv.count(sid)
			var status_s: String = SeedStorage.stock_status(stock)
			var status_c: Color = UITheme.LEAF if status_s == "Aman" else (UITheme.GOLD if status_s == "Menipis" else UITheme.BERRY)
			var fresh: float = sto.freshness_of(sid)
			var eff_g: int = roundi(cat.effective_germination(cid, vid, season_now, "gembur", fresh) * 100.0)
			var is_act: bool = (Game.get_active_variety(cid) == vid)

			var row_p := PanelContainer.new()
			row_p.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if is_act else "ui_wood", Game.sprites, 6))
			row_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_storage_list.add_child(row_p)

			var rhb := HBoxContainer.new()
			rhb.add_theme_constant_override("separation", 10)
			row_p.add_child(rhb)

			var ic := TextureRect.new()
			ic.texture = Game.sprites.get_tex(str(entry["icon"]))
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.custom_minimum_size = Vector2(24, 24)
			ic.modulate = vcol
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			rhb.add_child(ic)

			var nm_l: Label = UITheme.make_label(
				"%s %s [%s]" % [str(entry["commodity_name"]), str(entry["variety_name"]), str(entry["grade"])],
				UITheme.SMALL, vcol, true
			)
			nm_l.custom_minimum_size = Vector2(220, 0)
			rhb.add_child(nm_l)

			var st_l: Label = UITheme.make_label(status_s, UITheme.SMALL, status_c, true)
			st_l.custom_minimum_size = Vector2(76, 0)
			rhb.add_child(st_l)

			var q_l: Label = UITheme.make_label("Stok: %d" % stock, UITheme.SMALL, UITheme.CREAM, true)
			q_l.custom_minimum_size = Vector2(82, 0)
			rhb.add_child(q_l)

			var fr_l: Label = UITheme.make_label("Segar: %d%%" % roundi(fresh), UITheme.SMALL, UITheme.CREAM, true)
			fr_l.custom_minimum_size = Vector2(96, 0)
			rhb.add_child(fr_l)

			var eg_l: Label = UITheme.make_label("Kecambah: %d%%" % eff_g, UITheme.SMALL, UITheme.DIM, true)
			eg_l.custom_minimum_size = Vector2(124, 0)
			rhb.add_child(eg_l)

			var pr_l: Label = UITheme.make_label("%d kpg" % int(entry["price"]), UITheme.SMALL, UITheme.GOLD, true)
			pr_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rhb.add_child(pr_l)

			var b_sel: Button = UITheme.make_button("Aktif" if is_act else "Pilih", Game.sprites, UITheme.SMALL, Vector2(68, 28))
			b_sel.disabled = is_act
			b_sel.pressed.connect(func() -> void:
				Game.set_active_variety(cid, vid)
				Game.sfx.play("click")
				_set_status("Varietas aktif %s: %s" % [str(entry["commodity_name"]), str(entry["variety_name"])], Color(0.18, 0.42, 0.14))
				variety_selected.emit(cid, vid)
				_rebuild()
			)
			rhb.add_child(b_sel)

			var b_p1: Button = UITheme.make_button("+1", Game.sprites, UITheme.SMALL, Vector2(46, 28))
			b_p1.pressed.connect(func() -> void: _try_buy(sid, cid, vid, 1))
			rhb.add_child(b_p1)

			var b_p5: Button = UITheme.make_button("+5", Game.sprites, UITheme.SMALL, Vector2(46, 28))
			b_p5.pressed.connect(func() -> void: _try_buy(sid, cid, vid, 5))
			rhb.add_child(b_p5)


func _try_buy(seed_id: String, crop_id: String, variety_id: String, qty: int) -> void:
	var entry: Dictionary = Game.seeds.get_entry(seed_id)
	if entry.is_empty():
		return
	if not Game.storage.can_store(Game.inv, Game.seeds, qty):
		var msg_cap: String = "Penyimpanan penuh! Sisa %d slot. Upgrade di tab Penyimpanan." % Game.storage.free_space(Game.inv, Game.seeds)
		Game.sfx.play("error")
		_set_status(msg_cap, Color(0.65, 0.18, 0.15))
		Game.toast_requested.emit(msg_cap, "")
		_rebuild()
		return
	var prev_active: String = Game.get_active_variety(crop_id)
	var prev_active_stock: int = Game.inv.count(SeedCatalog.seed_id_for(crop_id, prev_active))
	var prev_sku_stock: int = Game.inv.count(seed_id)
	var ok: bool = Game.inv.buy(seed_id, qty)
	if ok:
		Game.storage.record_added(seed_id, prev_sku_stock, qty)
		Game.sfx.play("coin")
		if prev_active_stock == 0:
			Game.set_active_variety(crop_id, variety_id)
		var msg_ok: String = "Terbeli %dx %s (%d keping)." % [qty, Game.items.item_name(seed_id), int(entry["price"]) * qty]
		_set_status(msg_ok, Color(0.18, 0.42, 0.14))
		seed_bought.emit(seed_id, qty)
	else:
		Game.sfx.play("error")
		var total_cost: int = int(entry.get("price", 0)) * qty
		var msg_err: String = "Keping emas kurang (%d dibutuhkan)." % total_cost
		_set_status(msg_err, Color(0.65, 0.18, 0.15))
		Game.toast_requested.emit(msg_err, "")
	_rebuild()


func _try_buy_fertilizer(qty: int) -> void:
	var f_def: Dictionary = Game.items.get_item("fertilizer")
	var cost: int = int(f_def.get("buy", 12)) * qty
	if Game.inv.buy("fertilizer", qty):
		Game.sfx.play("coin")
		var msg_ok: String = "Terbeli %dx Pupuk Kompos (%d keping)." % [qty, cost]
		_set_status(msg_ok, Color(0.18, 0.42, 0.14))
		seed_bought.emit("fertilizer", qty)
	else:
		Game.sfx.play("error")
		var msg_err: String = "Keping emas kurang (%d dibutuhkan)." % cost
		_set_status(msg_err, Color(0.65, 0.18, 0.15))
		Game.toast_requested.emit(msg_err, "")
	_rebuild()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("seed_catalog"):
		get_viewport().set_input_as_handled()
		close()
