class_name MarketOverlay
extends CanvasLayer
## Overlay Bursa & Analitik Pasar (tombol P atau lewat Pak Darto):
## Tab 0: Bursa & Transaksi (3 wilayah, 3 komoditas, stok/harga per kualitas 1-3★, Jual/Beli real-time)
## Tab 1: Grafik & Analitik (grafik garis riwayat harga, grafik batang Supply vs Demand, statistik & profit)
## Tab 2: Kontrak Pembelian (2 kontrak aktif + 3 tawaran rotasi Lokal/Regional/Ekspor)
## Tab 3: Berita & Event Pasar (kondisi ekonomi, ongkir, event aktif, buletin harian)

signal closed
signal trade_completed(kind: String, amount_gold: int, cid: String)
signal locate_broker_requested(broker: Dictionary)

const TAB_TRADE: int = 0
const TAB_ANALYTICS: int = 1
const TAB_CONTRACTS: int = 2
const TAB_NEWS: int = 3

var is_open: bool = false
var current_tab: int = TAB_TRADE
var selected_region: String = "lokal"
var selected_commodity: String = "turnip"

var _root: Control
var _panel: PanelContainer
var _tab_btns: Array[Button] = []
var _econ_lbl: Label
var _gold_lbl: Label
var _content_host: VBoxContainer
var _status_lbl: Label
var _status_msg: String = ""
var _status_col: Color = UITheme.INK_DIM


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


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.02, 0.05, 0.62)
	_root.add_child(dim)

	_panel = UITheme.make_panel(Game.sprites, "paper", 14)
	_root.add_child(_panel)
	get_viewport().size_changed.connect(_relayout)
	_relayout()

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 4)
	_panel.add_child(outer)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	outer.add_child(header)

	var ic := TextureRect.new()
	ic.texture = Game.sprites.get_tex("icon_market")
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.custom_minimum_size = Vector2(28, 28)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(ic)

	header.add_child(UITheme.make_label("Bursa & Analitik Pasar", UITheme.BODY, UITheme.INK, false))

	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hsp)

	_econ_lbl = UITheme.make_label("Ekonomi: Stabil", UITheme.SMALL, UITheme.INK_DIM, false)
	_econ_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_econ_lbl)

	var coin_ic := TextureRect.new()
	coin_ic.texture = Game.sprites.get_tex("icon_coin")
	coin_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_ic.custom_minimum_size = Vector2(22, 22)
	coin_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(coin_ic)

	_gold_lbl = UITheme.make_label("0", UITheme.UI, UITheme.INK, false)
	_gold_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_gold_lbl)

	var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.SMALL, Vector2(72, 34))
	btn_close.pressed.connect(close)
	header.add_child(btn_close)

	# Bar 4 Tab
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	outer.add_child(tab_hb)
	_tab_btns.clear()
	var tab_defs: Array[String] = ["Bursa & Transaksi", "Grafik & Analitik", "Tengkulak & Tier", "Berita & Event"]
	for i in range(tab_defs.size()):
		var b: Button = UITheme.make_button(tab_defs[i], Game.sprites, UITheme.SMALL, Vector2(0, 34))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: int = i
		b.pressed.connect(func() -> void:
			current_tab = tid
			Game.sfx.play("click")
			_rebuild()
		)
		tab_hb.add_child(b)
		_tab_btns.append(b)

	var div := ColorRect.new()
	div.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.45)
	div.custom_minimum_size = Vector2(0, 2)
	outer.add_child(div)

	# Content Host
	_content_host = VBoxContainer.new()
	_content_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.add_theme_constant_override("separation", 8)
	outer.add_child(_content_host)

	# Status Bar
	_status_lbl = UITheme.make_label("Tekan P atau Esc untuk menutup · Semua transaksi langsung menggeser stok & harga.", UITheme.SMALL, UITheme.INK_DIM, false)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	outer.add_child(_status_lbl)


func _relayout() -> void:
	if _panel == null:
		return
	UITheme.fit_centered_panel(_panel, get_viewport().get_visible_rect().size, 1180.0, 668.0, 18.0)


func open(initial_tab: int = TAB_TRADE) -> void:
	current_tab = clampi(initial_tab, 0, 3)
	_status_msg = "Tekan P atau Esc untuk menutup · Semua transaksi langsung menggeser stok & harga."
	_status_col = UITheme.INK_DIM
	Game.market.ensure_initialized(Game.clock.day, Game.clock.season())
	is_open = true
	visible = true
	_relayout()
	_rebuild()
	Game.sfx.play("click")


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event.is_action_pressed("market_panel") or event.is_action_pressed("cancel"):
		close()
		get_viewport().set_input_as_handled()


func _set_status(msg: String, col: Color = UITheme.INK_DIM) -> void:
	_status_msg = msg
	_status_col = col
	if _status_lbl != null:
		_status_lbl.text = msg
		_status_lbl.add_theme_color_override("font_color", col)


func _rebuild() -> void:
	if Game.market == null or _content_host == null:
		return
	var mkt: MarketSystem = Game.market
	var tier_d: Dictionary = mkt.farming_tier()
	_econ_lbl.text = "Tier %d (%s) · Ekonomi: %s" % [int(tier_d["level"]), str(tier_d["name"]), mkt.economy_label()]
	_gold_lbl.text = Game.fmt_num(Game.inv.gold())
	_status_lbl.text = _status_msg
	_status_lbl.add_theme_color_override("font_color", _status_col)
	for i in range(_tab_btns.size()):
		_tab_btns[i].disabled = (i == current_tab)

	for c in _content_host.get_children():
		c.queue_free()

	match current_tab:
		TAB_TRADE: _build_trade_tab(mkt)
		TAB_ANALYTICS: _build_analytics_tab(mkt)
		TAB_CONTRACTS: _build_contracts_tab(mkt)
		TAB_NEWS: _build_news_tab(mkt)


func _build_trade_tab(mkt: MarketSystem) -> void:
	var season: String = Game.clock.season()
	# Bar pemilih wilayah
	var reg_hb := HBoxContainer.new()
	reg_hb.add_theme_constant_override("separation", 6)
	_content_host.add_child(reg_hb)
	for rid in MarketSystem.REGION_ORDER:
		var rdef: Dictionary = MarketSystem.REGIONS[rid]
		var fee_pct: int = roundi(mkt.distribution_fee(rid) * 100.0)
		var btxt: String = "%s (%s · Ongkir %d%%)" % [str(rdef["name"]), str(rdef["short"]), fee_pct]
		var rb: Button = UITheme.make_button(btxt, Game.sprites, UITheme.SMALL, Vector2(0, 34))
		rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rb.disabled = (rid == selected_region)
		var cap_r: String = rid
		rb.pressed.connect(func() -> void:
			selected_region = cap_r
			Game.sfx.play("click")
			_rebuild()
		)
		reg_hb.add_child(rb)

	# Banner event aktif singkat
	var evs: Array = mkt.active_events()
	if not evs.is_empty():
		var ev_bar := PanelContainer.new()
		ev_bar.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.90, 0.72), Color(0.76, 0.44, 0.14), 2, 4))
		_content_host.add_child(ev_bar)
		var ev_txt: Array[String] = []
		for ev in evs:
			ev_txt.append("%s (%dh: %s)" % [str(ev["name"]), int(ev["days_left"]), str(ev["impact_text"])])
		var el: Label = UITheme.make_label("Event: " + "  |  ".join(ev_txt), UITheme.SMALL, Color(0.48, 0.24, 0.04), false)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ev_bar.add_child(el)

	# 3 kartu komoditas berdampingan dalam ScrollContainer agar tak pernah memotong status bar
	var tr_scroll := ScrollContainer.new()
	tr_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content_host.add_child(tr_scroll)

	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr_scroll.add_child(grid)

	for cid in MarketSystem.COMMODITIES:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var cond: Dictionary = mkt.market_condition(cid, selected_region)
		card.add_theme_stylebox_override("panel", _make_card_style(Color(0.97, 0.93, 0.82), cond["color"], 2, 8))
		grid.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 8)
		cvb.add_child(top_hb)
		var icon := TextureRect.new()
		icon.texture = Game.sprites.get_tex("icon_" + cid)
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2(36, 36)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top_hb.add_child(icon)

		var title_vb := VBoxContainer.new()
		title_vb.add_theme_constant_override("separation", 1)
		title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_hb.add_child(title_vb)
		title_vb.add_child(UITheme.make_label(mkt.commodity_name(cid), UITheme.UI, UITheme.INK, false))
		var avail: Dictionary = mkt.availability_status(cid, selected_region)
		var tr: Dictionary = mkt.predict_trend(cid, selected_region)
		var sub_l: Label = UITheme.make_label("%s · %s · %s" % [str(avail["label"]), str(cond["label"]), str(tr["label"])], UITheme.SMALL, tr["color"], false)
		title_vb.add_child(sub_l)

		var stk_tot: int = mkt.region_stock_total(selected_region, cid)
		var dem_tot: int = mkt.region_demand(selected_region, cid)
		cvb.add_child(UITheme.make_label("Stok Wilayah: %d  ·  Permintaan: %d  ·  Dasar: %d" % [stk_tot, dem_tot, mkt.base_price(cid)], UITheme.SMALL, UITheme.INK_DIM, false))

		var sep := ColorRect.new()
		sep.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.3)
		sep.custom_minimum_size = Vector2(0, 1)
		cvb.add_child(sep)

		var bag_bd: Dictionary = Game.inv.breakdown(cid)
		var mkt_bd: Dictionary = mkt.region_stock_by_star(selected_region, cid)
		for st_i in [1, 2, 3]:
			var row_card := PanelContainer.new()
			row_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.93, 0.87, 0.74), Color(0.62, 0.50, 0.34), 1, 5, 4))
			cvb.add_child(row_card)
			var rvb := VBoxContainer.new()
			rvb.add_theme_constant_override("separation", 2)
			row_card.add_child(rvb)

			var sell_p: int = mkt.sell_unit_price(cid, st_i, selected_region, season)
			var buy_p: int = mkt.buy_unit_price(cid, st_i, selected_region, season)
			var have_bag: int = int(bag_bd[st_i])
			var have_mkt: int = int(mkt_bd[st_i])

			var star_s: String = "%d★" % st_i
			rvb.add_child(UITheme.make_label("%s  |  Tas: %d  ·  Pasar: %d  |  Jual %d / Beli %d" % [star_s, have_bag, have_mkt, sell_p, buy_p], UITheme.SMALL, UITheme.INK, false))

			var btn_hb := HBoxContainer.new()
			btn_hb.add_theme_constant_override("separation", 4)
			rvb.add_child(btn_hb)

			var b_s1: Button = UITheme.make_button("Jual 1", Game.sprites, UITheme.SMALL, Vector2(0, 26))
			_compact_btn(b_s1)
			b_s1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_s1.disabled = have_bag < 1
			var cap_c: String = cid
			var cap_s: int = st_i
			b_s1.pressed.connect(func() -> void: _do_sell(cap_c, cap_s, 1))
			btn_hb.add_child(b_s1)

			var b_sa: Button = UITheme.make_button("Jual All", Game.sprites, UITheme.SMALL, Vector2(0, 26))
			_compact_btn(b_sa)
			b_sa.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_sa.disabled = have_bag < 1
			b_sa.pressed.connect(func() -> void: _do_sell(cap_c, cap_s, have_bag))
			btn_hb.add_child(b_sa)

			var b_b1: Button = UITheme.make_button("Beli 1", Game.sprites, UITheme.SMALL, Vector2(0, 26))
			_compact_btn(b_b1)
			b_b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_b1.disabled = (have_mkt < 1 or Game.inv.gold() < buy_p)
			b_b1.pressed.connect(func() -> void: _do_buy(cap_c, cap_s, 1))
			btn_hb.add_child(b_b1)

		var rec: Dictionary = mkt.sell_recommendation(cid, season)
		var rec_lbl: Label = UITheme.make_label("Saran: %s" % str(rec["summary"]), UITheme.SMALL, Color(0.18, 0.44, 0.22), false)
		rec_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cvb.add_child(rec_lbl)


func _compact_btn(b: Button) -> void:
	for st_name in ["normal", "hover", "focus", "pressed", "disabled"]:
		var sb: StyleBox = b.get_theme_stylebox(st_name)
		if sb != null:
			var dup: StyleBox = sb.duplicate()
			dup.content_margin_top = 3.0
			dup.content_margin_bottom = 3.0
			dup.content_margin_left = 6.0
			dup.content_margin_right = 6.0
			b.add_theme_stylebox_override(st_name, dup)


func _do_sell(cid: String, star: int, qty: int) -> void:
	var dr_b: float = StorySystem.DROUGHT_PRICE_BONUS if Game.story.is_drought() else 0.0
	var sh_b: float = 0.10 if bool(Game.get_var("shared_water", false)) else 0.0
	var res: Dictionary = Game.market.sell_to_market(Game.inv, cid, star, qty, selected_region, Game.clock.season(), dr_b, sh_b)
	if bool(res["ok"]):
		Game.sfx.play("coin")
		var shift_s: String = ""
		if int(res["new_unit_price"]) != int(res["old_unit_price"]):
			shift_s = " · Harga kini %d→%d" % [int(res["old_unit_price"]), int(res["new_unit_price"])]
		_set_status("Terjual %d %s (%d★) di %s: +%s keping (ongkir %d)%s." % [
			int(res["qty"]), Game.market.commodity_name(cid), int(res["star"]),
			Game.market.region_name(selected_region), Game.fmt_num(int(res["total"])),
			int(res["fee_total"]), shift_s,
		], Color(0.14, 0.48, 0.22))
		trade_completed.emit("sell", int(res["total"]), cid)
	else:
		Game.sfx.play("error")
		_set_status(str(res.get("reason", "Penjualan gagal.")), Color(0.72, 0.18, 0.16))
	_rebuild()


func _do_buy(cid: String, star: int, qty: int) -> void:
	var res: Dictionary = Game.market.buy_from_market(Game.inv, cid, star, qty, selected_region, Game.clock.season())
	if bool(res["ok"]):
		Game.sfx.play("coin")
		_set_status("Dibeli %d %s (%d★) di %s seharga %s keping · Harga beli kini %d." % [
			int(res["qty"]), Game.market.commodity_name(cid), int(res["star"]),
			Game.market.region_name(selected_region), Game.fmt_num(int(res["cost"])),
			int(res["new_unit_price"]),
		], Color(0.14, 0.40, 0.62))
		trade_completed.emit("buy", 0, cid)
	else:
		Game.sfx.play("error")
		_set_status(str(res.get("reason", "Pembelian gagal.")), Color(0.72, 0.18, 0.16))
	_rebuild()


func _build_analytics_tab(mkt: MarketSystem) -> void:
	var season: String = Game.clock.season()
	var pick_hb := HBoxContainer.new()
	pick_hb.add_theme_constant_override("separation", 6)
	_content_host.add_child(pick_hb)
	for cid in MarketSystem.COMMODITIES:
		var cb: Button = UITheme.make_button(mkt.commodity_name(cid), Game.sprites, UITheme.SMALL, Vector2(0, 32))
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.disabled = (cid == selected_commodity)
		var cap_c: String = cid
		cb.pressed.connect(func() -> void:
			selected_commodity = cap_c
			Game.sfx.play("click")
			_rebuild()
		)
		pick_hb.add_child(cb)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 10)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.add_child(split)

	# Kiri: 2 Grafik custom (_MarketChart)
	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_stretch_ratio = 1.45
	left_vb.add_theme_constant_override("separation", 8)
	split.add_child(left_vb)

	var price_card := PanelContainer.new()
	price_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	price_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.95, 0.86), Color(0.55, 0.42, 0.26), 2, 8))
	left_vb.add_child(price_card)
	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 4)
	price_card.add_child(pvb)
	pvb.add_child(UITheme.make_label("Grafik Perubahan Harga · %s (Hijau: Lokal · Biru: Regional · Emas: Ekspor)" % mkt.commodity_name(selected_commodity), UITheme.SMALL, UITheme.INK, false))
	var line_chart := _MarketChart.new()
	line_chart.mode = "price_line"
	line_chart.mkt = mkt
	line_chart.cid = selected_commodity
	line_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line_chart.custom_minimum_size = Vector2(0, 145)
	pvb.add_child(line_chart)

	var sd_card := PanelContainer.new()
	sd_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sd_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.95, 0.86), Color(0.55, 0.42, 0.26), 2, 8))
	left_vb.add_child(sd_card)
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	sd_card.add_child(svb)
	svb.add_child(UITheme.make_label("Grafik Supply vs Demand · %s (Hijau: Stok · Oranye: Permintaan)" % mkt.commodity_name(selected_commodity), UITheme.SMALL, UITheme.INK, false))
	var bar_chart := _MarketChart.new()
	bar_chart.mode = "sd_bar"
	bar_chart.mkt = mkt
	bar_chart.cid = selected_commodity
	bar_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bar_chart.custom_minimum_size = Vector2(0, 145)
	svb.add_child(bar_chart)

	# Kanan: Rekomendasi, Profit, Statistik Produksi & Distribusi Stok
	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_stretch_ratio = 1.0
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(right_scroll)

	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 8)
	right_scroll.add_child(rvb)

	var rec: Dictionary = mkt.sell_recommendation(selected_commodity, season)
	var rec_card := PanelContainer.new()
	rec_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.92, 0.96, 0.88), Color(0.24, 0.56, 0.28), 2, 8))
	rvb.add_child(rec_card)
	var rec_vb := VBoxContainer.new()
	rec_vb.add_theme_constant_override("separation", 3)
	rec_card.add_child(rec_vb)
	rec_vb.add_child(UITheme.make_label("Rekomendasi Waktu Jual", UITheme.UI, Color(0.14, 0.42, 0.20), false))
	var rl: Label = UITheme.make_label(str(rec["summary"]), UITheme.SMALL, UITheme.INK, false)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rec_vb.add_child(rl)
	var tr: Dictionary = rec["trend"]
	rec_vb.add_child(UITheme.make_label("Prediksi Tren: %s — %s" % [str(tr["label"]), str(tr["reason"])], UITheme.SMALL, tr["color"], false))

	var pa: Dictionary = mkt.profit_analysis(selected_commodity, season)
	var prof_card := PanelContainer.new()
	prof_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.97, 0.93, 0.82), Color(0.55, 0.42, 0.26), 2, 8))
	rvb.add_child(prof_card)
	var prof_vb := VBoxContainer.new()
	prof_vb.add_theme_constant_override("separation", 2)
	prof_card.add_child(prof_vb)
	prof_vb.add_child(UITheme.make_label("Analisis Potensi Keuntungan", UITheme.UI, UITheme.INK, false))
	prof_vb.add_child(UITheme.make_label("Biaya benih reguler: %d keping" % int(pa["seed_cost"]), UITheme.SMALL, UITheme.INK_DIM, false))
	prof_vb.add_child(UITheme.make_label("Laba Lokal (1★ / 3★): %+d / %+d" % [int(pa["net_lokal_1"]), int(pa["net_lokal_3"])], UITheme.SMALL, UITheme.INK, false))
	prof_vb.add_child(UITheme.make_label("Laba Regional (2★): %+d keping" % int(pa["net_regional_2"]), UITheme.SMALL, UITheme.INK, false))
	prof_vb.add_child(UITheme.make_label("Laba Ekspor (3★): %+d keping" % int(pa["net_ekspor_3"]), UITheme.SMALL, Color(0.18, 0.48, 0.24), false))

	var st: Dictionary = mkt.stats()
	var stat_card := PanelContainer.new()
	stat_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.97, 0.93, 0.82), Color(0.55, 0.42, 0.26), 2, 8))
	rvb.add_child(stat_card)
	var stat_vb := VBoxContainer.new()
	stat_vb.add_theme_constant_override("separation", 2)
	stat_card.add_child(stat_vb)
	stat_vb.add_child(UITheme.make_label("Statistik Produksi & Distribusi Stok", UITheme.UI, UITheme.INK, false))
	var ph: int = int(st.get("player_harvest", {}).get(selected_commodity, 0))
	var ps: int = int(st.get("player_sold", {}).get(selected_commodity, 0))
	var np: int = int(st.get("npc_produced", {}).get(selected_commodity, 0))
	stat_vb.add_child(UITheme.make_label("Pemain: Panen %d · Jual %d · Omzet %s" % [ph, ps, Game.fmt_num(int(st.get("player_revenue", 0)))], UITheme.SMALL, UITheme.INK, false))
	stat_vb.add_child(UITheme.make_label("NPC total produksi: %d unit" % np, UITheme.SMALL, UITheme.INK_DIM, false))
	for rid in MarketSystem.REGION_ORDER:
		var bd: Dictionary = mkt.region_stock_by_star(rid, selected_commodity)
		stat_vb.add_child(UITheme.make_label("%s: %d (1★:%d  2★:%d  3★:%d)" % [
			str(MarketSystem.REGIONS[rid]["short"]), mkt.region_stock_total(rid, selected_commodity),
			int(bd[1]), int(bd[2]), int(bd[3]),
		], UITheme.SMALL, UITheme.INK, false))


func _build_contracts_tab(mkt: MarketSystem) -> void:
	# Banner atas: Tier & Reputasi Pertanian (5 Tier)
	var td: Dictionary = mkt.farming_tier()
	var rep_card := PanelContainer.new()
	rep_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.94, 0.80), Color(0.76, 0.56, 0.16), 2, 8))
	_content_host.add_child(rep_card)
	var r_vb := VBoxContainer.new()
	r_vb.add_theme_constant_override("separation", 4)
	rep_card.add_child(r_vb)
	var r_top := HBoxContainer.new()
	r_top.add_theme_constant_override("separation", 12)
	r_vb.add_child(r_top)
	var tier_title: String = "Tier %d · %s" % [int(td["level"]), str(td["name"])]
	var rep_txt: String = ("%d / %d Rep" % [int(td["rep"]), int(td["next_rep"])]) if int(td["level"]) < 5 else ("%d Rep (MAKS)" % int(td["rep"]))
	r_top.add_child(UITheme.make_label(tier_title, UITheme.UI, Color(0.46, 0.28, 0.04), false))
	r_top.add_child(UITheme.make_label(rep_txt, UITheme.SMALL, UITheme.INK, false))
	var r_sp := Control.new()
	r_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_top.add_child(r_sp)
	r_top.add_child(UITheme.make_label("Tuntas: %d  ·  Gagal: %d" % [int(Game.state.get("market", {}).get("deals_completed", 0)), int(Game.state.get("market", {}).get("deals_failed", 0))], UITheme.SMALL, UITheme.INK_DIM, false))
	var pb := ProgressBar.new()
	pb.min_value = float(td["min_rep"])
	pb.max_value = float(maxi(int(td["min_rep"]) + 1, int(td["next_rep"])))
	pb.value = float(pb.max_value) if int(td["level"]) >= 5 else float(td["rep"])
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 10)
	r_vb.add_child(pb)
	r_vb.add_child(UITheme.make_label("Bonus Harga +%d%%  ·  Peluang Tawar %d%%  ·  Maks Janji %d  ·  Akses: %s" % [
		roundi(float(td["price_bonus"]) * 100.0),
		roundi(float(td["bargain_chance"]) * 100.0),
		int(td["max_deals"]),
		", ".join(td["unlocked"]).capitalize(),
	], UITheme.SMALL, Color(0.20, 0.44, 0.22), false))

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 10)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.add_child(split)

	# Kiri: Kesepakatan Aktif
	var left_card := PanelContainer.new()
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.90, 0.78), Color(0.50, 0.36, 0.22), 2, 8))
	split.add_child(left_card)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 6)
	left_card.add_child(lvb)
	var max_d: int = int(td["max_deals"])
	lvb.add_child(UITheme.make_label("Kesepakatan Aktif (%d/%d)" % [mkt.active_contracts().size(), max_d], UITheme.UI, UITheme.INK, false))

	var l_scroll := ScrollContainer.new()
	l_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lvb.add_child(l_scroll)
	var l_list := VBoxContainer.new()
	l_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_list.add_theme_constant_override("separation", 6)
	l_scroll.add_child(l_list)

	if mkt.active_contracts().is_empty():
		var el: Label = UITheme.make_label("Belum ada kesepakatan. Temui Tengkulak yang datang di Pasar Besar Pusat Kota (timur Desa Sekar) atau tepi kebun untuk bernegosiasi tatap muka.", UITheme.SMALL, UITheme.INK_DIM, false)
		el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l_list.add_child(el)
	else:
		for c in mkt.active_contracts():
			var cc := PanelContainer.new()
			cc.add_theme_stylebox_override("panel", _make_card_style(Color(0.99, 0.96, 0.89), Color(0.24, 0.56, 0.28), 2, 8))
			l_list.add_child(cc)
			var cvb := VBoxContainer.new()
			cvb.add_theme_constant_override("separation", 3)
			cc.add_child(cvb)
			var dleft: int = maxi(0, int(c["deadline_day"]) - Game.clock.day)
			cvb.add_child(UITheme.make_label("%s · %s" % [str(c["buyer"]), str(c["region_name"])], UITheme.SMALL, UITheme.INK, false))
			cvb.add_child(UITheme.make_label("Target: %d/%d %s (%d★+) · Harga kunci %d/unit" % [
				int(c["delivered"]), int(c["qty"]), mkt.commodity_name(str(c["commodity"])), int(c["min_star"]), int(c["unit_price"]),
			], UITheme.SMALL, Color(0.16, 0.44, 0.22), false))
			cvb.add_child(UITheme.make_label("Sisa: %d hari · Denda: %d keping (-20 Rep)" % [dleft, int(c["penalty"])], UITheme.SMALL, UITheme.INK_DIM, false))
			var cid_ct: String = str(c["id"])
			var dbtn: Button = UITheme.make_button("Kirim Panen dari Tas", Game.sprites, UITheme.SMALL, Vector2(0, 28))
			_compact_btn(dbtn)
			dbtn.pressed.connect(func() -> void:
				var r: Dictionary = mkt.deliver_contract(Game.inv, cid_ct)
				if bool(r["ok"]):
					Game.sfx.play("quest" if bool(r["completed"]) else "coin")
					var extra_s: String = (" · TUNTAS! +%d Rep" % int(r["rep_gain"])) if bool(r["completed"]) else ""
					if bool(r.get("tier_up", false)):
						extra_s += " · NAIK KE %s!" % str(r["new_tier_name"])
					_set_status("Terkirim %d unit ke %s: +%s keping%s." % [
						int(r["sent"]), str(r["buyer"]), Game.fmt_num(int(r["payout"])), extra_s,
					], Color(0.14, 0.48, 0.22))
					trade_completed.emit("contract", int(r["payout"]), str(c["commodity"]))
				else:
					Game.sfx.play("error")
					_set_status(str(r.get("reason", "Gagal kirim.")), Color(0.72, 0.18, 0.16))
				_rebuild()
			)
			cvb.add_child(dbtn)

	# Kanan: Tengkulak Datang Hari Ini (BUKAN papan kontrak; klik Temui untuk pasang Pin)
	var right_card := PanelContainer.new()
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.90, 0.78), Color(0.50, 0.36, 0.22), 2, 8))
	split.add_child(right_card)
	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 6)
	right_card.add_child(rvb)
	rvb.add_child(UITheme.make_label("Tengkulak Datang Hari Ini (%d)" % mkt.visiting_brokers().size(), UITheme.UI, UITheme.INK, false))

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rvb.add_child(r_scroll)
	var r_list := VBoxContainer.new()
	r_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_list.add_theme_constant_override("separation", 6)
	r_scroll.add_child(r_list)

	for br in mkt.visiting_brokers():
		var oc := PanelContainer.new()
		var br_col: Color = Color(0.76, 0.56, 0.14) if str(br["region"]) == "internasional" else (Color(0.24, 0.48, 0.76) if str(br["region"]) == "regional" else Color(0.58, 0.44, 0.26))
		oc.add_theme_stylebox_override("panel", _make_card_style(Color(0.99, 0.96, 0.89), br_col, 2, 8))
		r_list.add_child(oc)
		var ovb := VBoxContainer.new()
		ovb.add_theme_constant_override("separation", 3)
		oc.add_child(ovb)
		var status_b: String = " [Sudah Sepakat]" if bool(br.get("accepted", false)) else ""
		ovb.add_child(UITheme.make_label("%s · %s%s" % [str(br["name"]), str(br["region_name"]), status_b], UITheme.SMALL, UITheme.INK, false))
		ovb.add_child(UITheme.make_label("Mencari: %d %s (%d★+) · ~%d/unit" % [
			int(br["qty"]), mkt.commodity_name(str(br["commodity"])), int(br["min_star"]), int(br["unit_price"]),
		], UITheme.SMALL, Color(0.18, 0.44, 0.24), false))
		ovb.add_child(UITheme.make_label("Lokasi: %s" % str(br.get("location_label", "Pusat Kota (Pasar Besar)")), UITheme.SMALL, UITheme.INK_DIM, false))
		var br_copy: Dictionary = (br as Dictionary).duplicate(true)
		var fbtn: Button = UITheme.make_button("Cari di Peta (Pin)", Game.sprites, UITheme.SMALL, Vector2(0, 28))
		_compact_btn(fbtn)
		fbtn.pressed.connect(func() -> void:
			locate_broker_requested.emit(br_copy)
			close()
		)
		ovb.add_child(fbtn)


func _build_news_tab(mkt: MarketSystem) -> void:
	var eco_card := PanelContainer.new()
	eco_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.95, 0.90, 0.78), Color(0.50, 0.36, 0.22), 2, 10))
	_content_host.add_child(eco_card)
	var ehb := HBoxContainer.new()
	ehb.add_theme_constant_override("separation", 18)
	eco_card.add_child(ehb)
	ehb.add_child(UITheme.make_label("Indeks Ekonomi: %.2f× (%s)" % [mkt.economy_index(), mkt.economy_label()], UITheme.UI, UITheme.INK, false))
	ehb.add_child(UITheme.make_label("Ongkir Regional: %d%%" % roundi(mkt.distribution_fee("regional") * 100.0), UITheme.SMALL, UITheme.INK_DIM, false))
	ehb.add_child(UITheme.make_label("Ongkir Ekspor: %d%%" % roundi(mkt.distribution_fee("internasional") * 100.0), UITheme.SMALL, UITheme.INK_DIM, false))

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_host.add_child(split)

	# Kiri: Event Aktif
	var ev_card := PanelContainer.new()
	ev_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ev_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.94, 0.84), Color(0.74, 0.44, 0.16), 2, 10))
	split.add_child(ev_card)
	var ev_vb := VBoxContainer.new()
	ev_vb.add_theme_constant_override("separation", 6)
	ev_card.add_child(ev_vb)
	ev_vb.add_child(UITheme.make_label("Event Pasar Aktif (%d)" % mkt.active_events().size(), UITheme.UI, UITheme.INK, false))
	if mkt.active_events().is_empty():
		var en: Label = UITheme.make_label("Kondisi pasar sedang tenang tanpa gejolak besar hari ini. Event baru dipicu oleh cuaca, kemarau, surplus/defisit ekstrem, atau pergerakan ekonomi.", UITheme.SMALL, UITheme.INK_DIM, false)
		en.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ev_vb.add_child(en)
	else:
		for ev in mkt.active_events():
			var item := PanelContainer.new()
			item.add_theme_stylebox_override("panel", _make_card_style(Color(0.99, 0.91, 0.74), Color(0.78, 0.44, 0.14), 1, 8))
			ev_vb.add_child(item)
			var ivb := VBoxContainer.new()
			ivb.add_theme_constant_override("separation", 2)
			item.add_child(ivb)
			ivb.add_child(UITheme.make_label("%s  [%s · %d hari]" % [str(ev["name"]), str(ev.get("category", "Pasar")), int(ev["days_left"])], UITheme.SMALL, Color(0.52, 0.22, 0.04), false))
			var dl: Label = UITheme.make_label(str(ev["desc"]), UITheme.SMALL, UITheme.INK, false)
			dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ivb.add_child(dl)
			ivb.add_child(UITheme.make_label("Dampak: " + str(ev["impact_text"]), UITheme.SMALL, Color(0.18, 0.42, 0.20), false))

	# Kanan: Buletin Pasar
	var log_card := PanelContainer.new()
	log_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.96, 0.92, 0.80), Color(0.52, 0.38, 0.24), 2, 10))
	split.add_child(log_card)
	var l_outer := VBoxContainer.new()
	l_outer.add_theme_constant_override("separation", 6)
	log_card.add_child(l_outer)
	l_outer.add_child(UITheme.make_label("Buletin Berita Pasar", UITheme.UI, UITheme.INK, false))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	l_outer.add_child(sc)
	var l_vb := VBoxContainer.new()
	l_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_vb.add_theme_constant_override("separation", 5)
	sc.add_child(l_vb)
	for entry in mkt.news_log():
		var nl: Label = UITheme.make_label("· " + str(entry), UITheme.SMALL, UITheme.INK, false)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l_vb.add_child(nl)


class _MarketChart extends Control:
	var mode: String = "price_line"
	var mkt: MarketSystem
	var cid: String = "turnip"

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.99, 0.97, 0.92))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.70, 0.60, 0.44), false, 1.0)
		if mkt == null or size.x < 60 or size.y < 60:
			return
		var font: Font = UITheme.get_font()
		var pad_l: float = 36.0
		var pad_r: float = 16.0
		var pad_t: float = 14.0
		var pad_b: float = 24.0
		var pw: float = size.x - pad_l - pad_r
		var ph: float = size.y - pad_t - pad_b

		if mode == "price_line":
			var hist: Array = mkt.history_for(cid)
			if hist.is_empty():
				return
			var max_v: float = 10.0
			var min_v: float = 9999.0
			for e in hist:
				for rk in MarketSystem.REGION_ORDER:
					var v: float = float(e.get(rk, 0))
					max_v = maxf(max_v, v)
					min_v = minf(min_v, v)
			min_v = maxf(0.0, floor(min_v - 4.0))
			max_v = ceil(max_v + 6.0)
			var span_v: float = maxf(10.0, max_v - min_v)
			for g in range(4):
				var frac: float = float(g) / 3.0
				var gy: float = pad_t + ph * (1.0 - frac)
				draw_line(Vector2(pad_l, gy), Vector2(pad_l + pw, gy), Color(0.84, 0.78, 0.66), 1.0)
				draw_string(font, Vector2(4, gy + 4), "%d" % roundi(min_v + span_v * frac), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.34, 0.24))

			var colors: Dictionary = {
				"lokal": Color(0.18, 0.58, 0.28),
				"regional": Color(0.18, 0.46, 0.78),
				"internasional": Color(0.84, 0.54, 0.10),
			}
			var n: int = hist.size()
			for rk in MarketSystem.REGION_ORDER:
				var pts := PackedVector2Array()
				for i in range(n):
					var x: float = pad_l + (pw * 0.5 if n == 1 else float(i) / float(n - 1) * pw)
					var y: float = pad_t + ph * (1.0 - (float(hist[i].get(rk, min_v)) - min_v) / span_v)
					pts.append(Vector2(x, y))
				if pts.size() >= 2:
					draw_polyline(pts, colors[rk], 2.5)
				for pt in pts:
					draw_circle(pt, 3.0, colors[rk])
			for i in range(n):
				if n <= 7 or i == 0 or i == n - 1 or i % 2 == 0:
					var xl: float = pad_l + (pw * 0.5 if n == 1 else float(i) / float(n - 1) * pw)
					draw_string(font, Vector2(xl - 8, size.y - 6), "H%d" % int(hist[i]["day"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.42, 0.34, 0.24))
		else:
			var max_sd: float = 10.0
			var groups: Array[Dictionary] = []
			for rid in MarketSystem.REGION_ORDER:
				var s_v: int = mkt.region_stock_total(rid, cid)
				var d_v: int = mkt.region_demand(rid, cid)
				max_sd = maxf(max_sd, float(maxi(s_v, d_v)))
				groups.append({"label": str(MarketSystem.REGIONS[rid]["short"]), "s": s_v, "d": d_v})
			var s_tot: int = mkt.total_supply(cid)
			var d_tot: int = mkt.total_demand(cid)
			max_sd = maxf(max_sd, float(maxi(s_tot, d_tot))) * 1.15
			groups.append({"label": "Total", "s": s_tot, "d": d_tot})

			for g in range(3):
				var fr: float = float(g) / 2.0
				var gy2: float = pad_t + ph * (1.0 - fr)
				draw_line(Vector2(pad_l, gy2), Vector2(pad_l + pw, gy2), Color(0.84, 0.78, 0.66), 1.0)
				draw_string(font, Vector2(4, gy2 + 4), "%d" % roundi(max_sd * fr), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.42, 0.34, 0.24))

			var gw: float = pw / float(groups.size())
			var bw: float = minf(26.0, gw * 0.30)
			for i in range(groups.size()):
				var gr: Dictionary = groups[i]
				var cx: float = pad_l + gw * (float(i) + 0.5)
				var sh: float = float(gr["s"]) / max_sd * ph
				var dh: float = float(gr["d"]) / max_sd * ph
				draw_rect(Rect2(cx - bw - 2.0, pad_t + ph - sh, bw, sh), Color(0.24, 0.64, 0.32))
				draw_rect(Rect2(cx + 2.0, pad_t + ph - dh, bw, dh), Color(0.88, 0.50, 0.16))
				draw_string(font, Vector2(cx - bw - 1.0, pad_t + ph - sh - 3.0), str(gr["s"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.16, 0.44, 0.22))
				draw_string(font, Vector2(cx + 3.0, pad_t + ph - dh - 3.0), str(gr["d"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.58, 0.28, 0.06))
				draw_string(font, Vector2(cx - 20.0, size.y - 6), str(gr["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.28, 0.22, 0.16))
