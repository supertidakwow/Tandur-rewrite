class_name HudLayer
extends CanvasLayer
## HUD gameplay: jam langit + koin (kanan-atas), tabung energi (kanan-bawah), hotbar (bawah-tengah),
## pengingat kontrol 30 detik & ToastQueue (kiri-bawah).

signal slot_selected(index: int)
signal quick_action_requested(action_name: String)

const HINT_SECONDS: float = 30.0
const SLOT_SIZE: float = 48.0
const QUICK_SLOT_SIZE: float = 48.0
const SUPPLY_KINDS: Array[String] = ["fertilizer", "liquid_compost", "urea", "npk_chemical", "pesticide_bio", "fungicide", "lime", "mulch"]

var weather_label: String = "Cerah"
var toasts: ToastQueue
var hotbar_entries: Array[Dictionary] = []
var selected_slot: int = 0

var _root: Control
var _clock_lbl: Label
var _day_lbl: Label
var _season_lbl: Label
var _season_icon: TextureRect
var _orb_rect: TextureRect
var _gold_lbl: Label
var _gold_delta_lbl: Label
var _gold_delta_age: float = 99.0
var _gold_shown: float = 150.0
var _gold_target: int = 150
var _energy_fill: ColorRect
var _energy_trail: ColorRect
var _energy_panel: PanelContainer
var _energy_frac_trail: float = 1.0
var _energy_shake: float = 0.0
var _energy_bolt: TextureRect
var _slot_panels: Array[PanelContainer] = []
var _slot_icons: Array[TextureRect] = []
var _slot_counts: Array[Label] = []
var _slot_badges: Array[Label] = []
var _bottom_dock: HBoxContainer
var _hotbar_panel: PanelContainer
var _quick_panel: PanelContainer
var _quick_buttons: Array[Dictionary] = []
var _tool_tag: PanelContainer
var _tool_tag_lbl: Label
var _tech_bar: PanelContainer
var _tech_bar_lbl: Label
var _tag_timer: float = 99.0
var _hint_panel: PanelContainer
var _hint_box: VBoxContainer
var _tooltip_panel: PanelContainer
var _tooltip_title: Label
var _tooltip_body: Label
var _plot_panel: PanelContainer
var _plot_title: Label
var _plot_body: Label
var _time: float = 0.0
var _mouse_seen: bool = false


func _ready() -> void:
	layer = 10
	_build()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_seen = true


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# 1. Jam langit (kanan-atas)
	var clk_panel: PanelContainer = UITheme.make_panel(Game.sprites, "wood", 14)
	clk_panel.anchor_left = 1.0
	clk_panel.anchor_right = 1.0
	clk_panel.offset_left = -336
	clk_panel.offset_right = -20
	clk_panel.offset_top = 16
	clk_panel.offset_bottom = 124
	clk_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(clk_panel)

	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 12)
	clk_panel.add_child(chb)

	var dial_box := Control.new()
	dial_box.custom_minimum_size = Vector2(138, 75)
	chb.add_child(dial_box)

	var dial_bg := TextureRect.new()
	dial_bg.texture = Game.sprites.get_tex("ui_dial")
	dial_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dial_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dial_bg.size = Vector2(138, 75)
	dial_box.add_child(dial_bg)

	_orb_rect = TextureRect.new()
	_orb_rect.texture = Game.sprites.get_tex("ui_sun")
	_orb_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_orb_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_orb_rect.size = Vector2(24, 24)
	dial_box.add_child(_orb_rect)

	var dial_fg := TextureRect.new()
	dial_fg.texture = Game.sprites.get_tex("ui_dial_front")
	dial_fg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dial_fg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dial_fg.size = Vector2(138, 75)
	dial_box.add_child(dial_fg)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 2)
	cvb.alignment = BoxContainer.ALIGNMENT_CENTER
	chb.add_child(cvb)

	_clock_lbl = UITheme.make_label("06:00", UITheme.UI, UITheme.CREAM, true)
	cvb.add_child(_clock_lbl)
	_day_lbl = UITheme.make_label("Hari 1/10", UITheme.SMALL, UITheme.GOLD, true)
	cvb.add_child(_day_lbl)

	var shb := HBoxContainer.new()
	shb.add_theme_constant_override("separation", 6)
	cvb.add_child(shb)
	_season_icon = TextureRect.new()
	_season_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_season_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_season_icon.custom_minimum_size = Vector2(20, 20)
	shb.add_child(_season_icon)
	_season_lbl = UITheme.make_label("Semi", UITheme.SMALL, UITheme.DIM, true)
	shb.add_child(_season_lbl)

	# 2. Pelat koin di bawah jam
	var gold_panel: PanelContainer = UITheme.make_panel(Game.sprites, "wood", 10)
	gold_panel.anchor_left = 1.0
	gold_panel.anchor_right = 1.0
	gold_panel.offset_left = -196
	gold_panel.offset_right = -20
	gold_panel.offset_top = 128
	gold_panel.offset_bottom = 180
	gold_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(gold_panel)

	var ghb := HBoxContainer.new()
	ghb.add_theme_constant_override("separation", 10)
	ghb.alignment = BoxContainer.ALIGNMENT_CENTER
	gold_panel.add_child(ghb)
	var coin_ic := TextureRect.new()
	coin_ic.texture = Game.sprites.get_tex("icon_coin")
	coin_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin_ic.custom_minimum_size = Vector2(28, 28)
	ghb.add_child(coin_ic)
	_gold_lbl = UITheme.make_label("150", UITheme.UI, UITheme.CREAM, true)
	ghb.add_child(_gold_lbl)

	# Perbaikan L-05: popup delta koin ditempatkan di sebelah kiri pelat koin agar tak terpotong tepi kanan.
	_gold_delta_lbl = UITheme.make_label("", UITheme.UI, UITheme.LEAF, true)
	_gold_delta_lbl.anchor_left = 1.0
	_gold_delta_lbl.anchor_right = 1.0
	_gold_delta_lbl.offset_left = -330
	_gold_delta_lbl.offset_right = -206
	_gold_delta_lbl.offset_top = 140
	_gold_delta_lbl.offset_bottom = 172
	_gold_delta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_gold_delta_lbl.visible = false
	_root.add_child(_gold_delta_lbl)

	# 3. Tabung energi (kanan-bawah)
	_energy_bolt = TextureRect.new()
	_energy_bolt.texture = Game.sprites.get_tex("icon_energy")
	_energy_bolt.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_energy_bolt.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_energy_bolt.anchor_left = 1.0
	_energy_bolt.anchor_right = 1.0
	_energy_bolt.anchor_top = 1.0
	_energy_bolt.anchor_bottom = 1.0
	_energy_bolt.offset_left = -64
	_energy_bolt.offset_right = -22
	_energy_bolt.offset_top = -226
	_energy_bolt.offset_bottom = -182
	_root.add_child(_energy_bolt)

	_energy_panel = UITheme.make_panel(Game.sprites, "wood", 10)
	_energy_panel.anchor_left = 1.0
	_energy_panel.anchor_right = 1.0
	_energy_panel.anchor_top = 1.0
	_energy_panel.anchor_bottom = 1.0
	_energy_panel.offset_left = -74
	_energy_panel.offset_right = -18
	_energy_panel.offset_top = -176
	_energy_panel.offset_bottom = -20
	_energy_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_energy_panel)

	var bar_bg := ColorRect.new()
	bar_bg.color = Color(0.14, 0.09, 0.06, 1.0)
	bar_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy_panel.add_child(bar_bg)

	_energy_trail = ColorRect.new()
	_energy_trail.color = Color(0.95, 0.88, 0.80, 0.85)
	_energy_trail.anchor_left = 0.0
	_energy_trail.anchor_right = 1.0
	_energy_trail.anchor_bottom = 1.0
	_energy_trail.anchor_top = 0.0
	_energy_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_energy_trail)

	_energy_fill = ColorRect.new()
	_energy_fill.color = UITheme.LEAF
	_energy_fill.anchor_left = 0.0
	_energy_fill.anchor_right = 1.0
	_energy_fill.anchor_bottom = 1.0
	_energy_fill.anchor_top = 0.0
	_energy_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bg.add_child(_energy_fill)

	# 4. Dock bawah-tengah tunggal: Hotbar + Quick Menu Bar sejajar simetris
	_bottom_dock = HBoxContainer.new()
	_bottom_dock.add_theme_constant_override("separation", 10)
	_bottom_dock.alignment = BoxContainer.ALIGNMENT_CENTER
	_bottom_dock.anchor_left = 0.5
	_bottom_dock.anchor_right = 0.5
	_bottom_dock.anchor_top = 1.0
	_bottom_dock.anchor_bottom = 1.0
	_bottom_dock.offset_top = -84
	_bottom_dock.offset_bottom = -14
	_bottom_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_bottom_dock)

	_hotbar_panel = UITheme.make_panel(Game.sprites, "wood", 10)
	_hotbar_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hotbar_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_bottom_dock.add_child(_hotbar_panel)

	# 4b. Quick Menu Bar (Tas, Bibit, Lahan, Teknik, Rawat, Peta) di kanan hotbar
	_quick_panel = UITheme.make_panel(Game.sprites, "wood", 10)
	_quick_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_quick_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_bottom_dock.add_child(_quick_panel)

	var qhb := HBoxContainer.new()
	qhb.add_theme_constant_override("separation", 4)
	_quick_panel.add_child(qhb)
	_quick_buttons.clear()
	var quick_defs := [
		{
			"action": "inventory",
			"icon": "icon_bag",
			"key": "G",
			"title": "Tas & Hotbar (G)",
			"desc": "Lihat stok item dan atur slot hotbar 3–7.",
		},
		{
			"action": "seed_catalog",
			"icon": "icon_seed_catalog",
			"key": "B",
			"title": "Katalog Bibit (B)",
			"desc": "Beli varietas bibit dan kelola penyimpanan stok.",
		},
		{
			"action": "land_panel",
			"icon": "icon_land",
			"key": "L",
			"title": "Kelola Lahan (L)",
			"desc": "Pantau petak kebun, NPK, pH, air, dan sarana tanah.",
		},
		{
			"action": "planting_panel",
			"icon": "icon_planting",
			"key": "T",
			"title": "Teknik Tanam (T)",
			"desc": "Atur persemaian, jarak, kedalaman, pola, dan rotasi.",
		},
		{
			"action": "crop_care_panel",
			"icon": "icon_crop_care",
			"key": "K",
			"title": "Perawatan Tanaman (K)",
			"desc": "Pantau fase tumbuh, kesehatan, produktivitas, pupuk, dan obat.",
		},
		{
			"action": "world_map",
			"icon": "icon_map",
			"key": "M",
			"title": "Peta & Arah (M)",
			"desc": "Buka peta wilayah terjelajahi dan pasang penunjuk arah.",
		},
		{
			"action": "market_panel",
			"icon": "icon_market",
			"key": "P",
			"title": "Bursa & Pasar (P)",
			"desc": "Pantau harga dinamis, supply-demand, analitik, kontrak, dan event pasar.",
		},
	]
	for qd in quick_defs:
		var qp := PanelContainer.new()
		qp.custom_minimum_size = Vector2(QUICK_SLOT_SIZE, QUICK_SLOT_SIZE)
		qp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		qp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		qp.focus_mode = Control.FOCUS_NONE
		qp.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot", Game.sprites, 5))
		var cap_act: String = str(qd["action"])
		qp.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
				qp.accept_event()
				quick_action_requested.emit(cap_act)
		)
		qhb.add_child(qp)
		var qholder := Control.new()
		qholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		qp.add_child(qholder)
		var qic := TextureRect.new()
		qic.texture = Game.sprites.get_tex(str(qd["icon"]))
		qic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		qic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		qic.size = Vector2(30, 30)
		qic.position = Vector2(4, 4)
		qic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		qholder.add_child(qic)
		var qkey: Label = UITheme.make_label(str(qd["key"]), UITheme.SMALL, UITheme.GOLD, true)
		qkey.position = Vector2(1, -4)
		qkey.mouse_filter = Control.MOUSE_FILTER_IGNORE
		qholder.add_child(qkey)
		_quick_buttons.append({
			"panel": qp,
			"title": str(qd["title"]),
			"desc": str(qd["desc"]),
		})

	# 4c. Pill ringkas Teknik Penanaman Aktif (klik untuk buka tab Atur Teknik)
	_tech_bar = UITheme.make_panel(Game.sprites, "wood", 6)
	_tech_bar.anchor_left = 0.5
	_tech_bar.anchor_right = 0.5
	_tech_bar.anchor_top = 1.0
	_tech_bar.anchor_bottom = 1.0
	_tech_bar.offset_left = -268
	_tech_bar.offset_right = 216
	_tech_bar.offset_top = -152
	_tech_bar.offset_bottom = -112
	_tech_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_tech_bar.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tech_bar.visible = false
	_tech_bar.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			_tech_bar.accept_event()
			quick_action_requested.emit("planting_config")
	)
	_root.add_child(_tech_bar)
	_tech_bar_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.GOLD, true)
	_tech_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tech_bar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tech_bar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tech_bar.add_child(_tech_bar_lbl)

	_tool_tag = UITheme.make_panel(Game.sprites, "wood", 8)
	_tool_tag.anchor_left = 0.5
	_tool_tag.anchor_right = 0.5
	_tool_tag.anchor_top = 1.0
	_tool_tag.anchor_bottom = 1.0
	_tool_tag.offset_left = -136
	_tool_tag.offset_right = 84
	_tool_tag.offset_top = -200
	_tool_tag.offset_bottom = -156
	_tool_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tool_tag.visible = false
	_root.add_child(_tool_tag)
	_tool_tag_lbl = UITheme.make_label("", UITheme.UI, UITheme.GOLD, true)
	_tool_tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tool_tag.add_child(_tool_tag_lbl)

	# 5. Pengingat kontrol (kiri-bawah dalam pill gelap halus agar mudah dibaca) & ToastQueue di atasnya
	_hint_panel = PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.10, 0.06, 0.04, 0.62)
	hsb.border_color = Color(0.45, 0.32, 0.20, 0.45)
	hsb.set_border_width_all(1)
	hsb.set_corner_radius_all(6)
	hsb.content_margin_left = 10
	hsb.content_margin_right = 10
	hsb.content_margin_top = 6
	hsb.content_margin_bottom = 6
	_hint_panel.add_theme_stylebox_override("panel", hsb)
	_hint_panel.anchor_top = 1.0
	_hint_panel.anchor_bottom = 1.0
	_hint_panel.offset_left = 18
	_hint_panel.offset_right = 340
	_hint_panel.offset_top = -196
	_hint_panel.offset_bottom = -114
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_panel)

	_hint_box = VBoxContainer.new()
	_hint_box.add_theme_constant_override("separation", 2)
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.add_child(_hint_box)
	for line in [
		"Klik / WASD: jalan  ·  Shift: lari",
		"1–7: alat  ·  E: interaksi",
		"G:Tas · B:Bibit · L:Lahan · T:Teknik · K:Rawat · M:Peta · P:Pasar",
	]:
		_hint_box.add_child(UITheme.make_label(line, UITheme.SMALL, UITheme.CREAM, true))

	toasts = ToastQueue.new()
	toasts.anchor_top = 1.0
	toasts.anchor_bottom = 1.0
	toasts.offset_left = 18
	toasts.offset_right = 540
	toasts.offset_top = -470
	toasts.offset_bottom = -208
	_root.add_child(toasts)

	# 6. Tooltip perkamen
	_tooltip_panel = UITheme.make_panel(Game.sprites, "paper", 14)
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.visible = false
	_root.add_child(_tooltip_panel)
	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 6)
	_tooltip_panel.add_child(tvb)
	_tooltip_title = UITheme.make_label("", UITheme.UI, UITheme.INK, false)
	tvb.add_child(_tooltip_title)
	_tooltip_body = UITheme.make_label("", UITheme.SMALL, UITheme.INK_DIM, false)
	_tooltip_body.custom_minimum_size = Vector2(260, 0)
	_tooltip_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tvb.add_child(_tooltip_body)

	# 7. Info petak kebun (tinggi dinamis mengikuti isi teks, di bawah pelat koin)
	_plot_panel = UITheme.make_panel(Game.sprites, "wood", 10)
	_plot_panel.anchor_left = 1.0
	_plot_panel.anchor_right = 1.0
	_plot_panel.anchor_top = 0.0
	_plot_panel.anchor_bottom = 0.0
	_plot_panel.custom_minimum_size = Vector2(316, 0)
	_plot_panel.offset_left = -336
	_plot_panel.offset_right = -20
	_plot_panel.offset_top = 186
	_plot_panel.offset_bottom = 186
	_plot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plot_panel.visible = false
	_root.add_child(_plot_panel)
	var pvb := VBoxContainer.new()
	pvb.add_theme_constant_override("separation", 3)
	_plot_panel.add_child(pvb)
	_plot_title = UITheme.make_label("", UITheme.SMALL, UITheme.GOLD, true)
	pvb.add_child(_plot_title)
	_plot_body = UITheme.make_label("", UITheme.SMALL, UITheme.CREAM, true)
	_plot_body.custom_minimum_size = Vector2(292, 0)
	_plot_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pvb.add_child(_plot_body)

	get_viewport().size_changed.connect(_relayout)
	_relayout()


func _relayout() -> void:
	if _bottom_dock == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	var hb_n: int = maxi(1, hotbar_entries.size())
	var hb_w: float = hb_n * SLOT_SIZE + maxi(0, hb_n - 1) * 4.0 + 20.0
	var qb_n: int = maxi(1, _quick_buttons.size())
	var qb_w: float = qb_n * QUICK_SLOT_SIZE + maxi(0, qb_n - 1) * 4.0 + 20.0
	var dock_w: float = hb_w + qb_w + 8.0
	_bottom_dock.offset_left = -dock_w * 0.5
	_bottom_dock.offset_right = dock_w * 0.5
	_bottom_dock.offset_top = -82.0
	_bottom_dock.offset_bottom = -14.0

	var tech_w: float = 0.0
	if _tech_bar != null:
		tech_w = minf(500.0, maxf(280.0, vp.x - 160.0))
		_tech_bar.offset_left = -tech_w * 0.5
		_tech_bar.offset_right = tech_w * 0.5
		_tech_bar.offset_top = -130.0
		_tech_bar.offset_bottom = -92.0

	if _tool_tag != null:
		_tool_tag.offset_left = -124.0
		_tool_tag.offset_right = 124.0
		_tool_tag.offset_top = -176.0
		_tool_tag.offset_bottom = -136.0

	var left_clear: float = (vp.x - dock_w) * 0.5 - 28.0
	var hint_w: float = minf(482.0, maxf(240.0, vp.x * 0.52))
	var tech_left: float = (vp.x - tech_w) * 0.5
	if _hint_panel != null:
		_hint_panel.offset_left = 18.0
		_hint_panel.offset_right = 18.0 + hint_w
		if left_clear >= hint_w + 12.0:
			_hint_panel.offset_bottom = -16.0
			_hint_panel.offset_top = -98.0
		elif (18.0 + hint_w) > (tech_left - 8.0):
			_hint_panel.offset_bottom = -140.0
			_hint_panel.offset_top = -222.0
		else:
			_hint_panel.offset_bottom = -98.0
			_hint_panel.offset_top = -180.0

	if toasts != null and _hint_panel != null:
		var toast_w: float = minf(520.0, maxf(280.0, vp.x * 0.48))
		toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
		toasts.offset_left = 18.0
		toasts.offset_right = 18.0 + toast_w
		toasts.offset_bottom = _hint_panel.offset_top - 10.0
		toasts.offset_top = toasts.offset_bottom - 200.0


func setup_hotbar(entries: Array[Dictionary]) -> void:
	hotbar_entries = entries
	for c in _hotbar_panel.get_children():
		c.queue_free()
	_slot_panels.clear()
	_slot_icons.clear()
	_slot_counts.clear()
	_slot_badges.clear()

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	_hotbar_panel.add_child(hb)
	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		var sp := PanelContainer.new()
		sp.custom_minimum_size = Vector2(SLOT_SIZE, SLOT_SIZE)
		sp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx: int = i
		var is_empty_slot: bool = str(e.get("kind", "")) == "empty"
		sp.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed:
				if ev.button_index == MOUSE_BUTTON_LEFT:
					if is_empty_slot:
						sp.accept_event()
						quick_action_requested.emit("inventory")
					else:
						slot_selected.emit(idx)
				elif ev.button_index == MOUSE_BUTTON_RIGHT and idx >= 2:
					sp.accept_event()
					quick_action_requested.emit("inventory")
		)
		sp.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if i == selected_slot else "ui_slot", Game.sprites, 5))
		hb.add_child(sp)
		_slot_panels.append(sp)

		var holder := Control.new()
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sp.add_child(holder)

		var ic := TextureRect.new()
		var ic_name: String = str(e.get("icon", ""))
		ic.texture = null if ic_name.is_empty() else Game.sprites.get_tex(ic_name)
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.size = Vector2(30, 30)
		ic.position = Vector2(4, 4)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(ic)
		_slot_icons.append(ic)

		if is_empty_slot:
			var plus_lbl: Label = UITheme.make_label("+", UITheme.UI, Color(0.82, 0.76, 0.64, 0.65), true)
			plus_lbl.position = Vector2(14, 7)
			plus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(plus_lbl)

		var num_lbl: Label = UITheme.make_label(str(i + 1), UITheme.SMALL, UITheme.GOLD if i == selected_slot else UITheme.DIM, true)
		num_lbl.position = Vector2(1, -4)
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(num_lbl)

		var cnt_lbl: Label = UITheme.make_label("", UITheme.SMALL, UITheme.CREAM, true)
		cnt_lbl.position = Vector2(11, 22)
		cnt_lbl.size = Vector2(28, 18)
		cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(cnt_lbl)
		_slot_counts.append(cnt_lbl)

		var badge_lbl: Label = UITheme.make_label("", UITheme.SMALL, UITheme.GOLD, true)
		badge_lbl.position = Vector2(17, -4)
		badge_lbl.size = Vector2(22, 18)
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(badge_lbl)
		_slot_badges.append(badge_lbl)

	_relayout()


func set_selected(idx: int) -> void:
	if idx == selected_slot:
		return
	selected_slot = idx
	_tag_timer = 0.0
	for i in range(_slot_panels.size()):
		_slot_panels[i].add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if i == idx else "ui_slot", Game.sprites, 5))
	if idx >= 0 and idx < hotbar_entries.size():
		_tool_tag_lbl.text = hotbar_entries[idx]["label"]
		_tool_tag.visible = true


func set_tech_summary(text_s: String, show_it: bool) -> void:
	if _tech_bar == null:
		return
	_tech_bar.visible = show_it
	if show_it:
		_tech_bar_lbl.text = text_s


func shake_energy() -> void:
	_energy_shake = 0.35


func set_plot_info(title_s: String, body_s: String, show_it: bool) -> void:
	if _plot_panel == null:
		return
	_plot_panel.visible = show_it
	if show_it:
		_plot_title.text = title_s
		_plot_body.text = body_s
		_plot_panel.reset_size()


func is_mouse_over_ui(screen_pos: Vector2) -> bool:
	if _hotbar_panel.get_global_rect().has_point(screen_pos):
		return true
	if _quick_panel != null and _quick_panel.get_global_rect().has_point(screen_pos):
		return true
	if _tech_bar != null and _tech_bar.visible and _tech_bar.get_global_rect().has_point(screen_pos):
		return true
	if _energy_panel.get_global_rect().has_point(screen_pos):
		return true
	return false


func refresh(dt: float, clock: GameClock, gold: int, energy: int, energy_max: int, inv: ItemSystem.Inventory, active_input: bool) -> void:
	_time += dt
	_clock_lbl.text = clock.clock_label()
	_clock_lbl.add_theme_color_override("font_color", UITheme.BERRY if (clock.minutes > 22.0 * 60.0 and sin(_time * 6.0) > 0.0) else UITheme.CREAM)
	_day_lbl.text = "Hari %d/%d" % [clock.day_of_season(), GameClock.DAYS_PER_SEASON]
	var season_name: String = clock.season()
	_season_icon.texture = Game.sprites.get_tex("icon_season_" + season_name.to_lower())
	_season_lbl.text = "%s | %s" % [season_name, weather_label]

	var t_day: float = clampf((clock.minutes - GameClock.DAY_START) / (GameClock.DAY_END - GameClock.DAY_START), 0.0, 1.0)
	var ang: float = PI * t_day
	var sx: float = (22.5 - 15.0 * cos(ang)) * 3.0
	var sy: float = (23.5 - 15.0 * sin(ang)) * 3.0
	_orb_rect.texture = Game.sprites.get_tex("ui_sun" if t_day < 0.72 else "ui_moon")
	_orb_rect.position = Vector2(sx - 12.0, sy - 12.0)

	if gold != _gold_target:
		var delta_g: int = gold - _gold_target
		_gold_target = gold
		_gold_delta_lbl.text = ("+%s" if delta_g > 0 else "%s") % Game.fmt_num(delta_g)
		_gold_delta_lbl.add_theme_color_override("font_color", UITheme.LEAF if delta_g > 0 else UITheme.BERRY)
		_gold_delta_age = 0.0
	_gold_delta_age += dt
	if _gold_delta_age < 1.4:
		var da: float = clampf(1.4 - _gold_delta_age, 0.0, 1.0)
		_gold_delta_lbl.modulate = Color(1, 1, 1, da)
		_gold_delta_lbl.offset_top = 140.0 - minf(_gold_delta_age, 0.4) * 28.0
		_gold_delta_lbl.visible = true
	else:
		_gold_delta_lbl.visible = false
	var diff: float = float(_gold_target) - _gold_shown
	_gold_shown += diff * minf(1.0, dt * 7.0) if absf(diff) > 0.5 else diff
	_gold_lbl.text = Game.fmt_num(roundi(_gold_shown))

	var frac: float = clampf(float(energy) / float(maxi(1, energy_max)), 0.0, 1.0)
	if frac >= _energy_frac_trail:
		_energy_frac_trail = frac
	else:
		_energy_frac_trail = maxf(frac, _energy_frac_trail - dt * 0.35)
	_energy_fill.anchor_top = 1.0 - frac
	_energy_trail.anchor_top = 1.0 - _energy_frac_trail
	_energy_fill.color = UITheme.LEAF if frac > 0.5 else (Color(0.95, 0.78, 0.25) if frac > 0.25 else Color(0.90, 0.30, 0.25))
	if _energy_shake > 0.0:
		_energy_shake = maxf(0.0, _energy_shake - dt)
		var off: float = sin(_time * 60.0) * 6.0 * (_energy_shake / 0.35)
		_energy_panel.offset_left = -74.0 + off
		_energy_panel.offset_right = -18.0 + off
	else:
		_energy_panel.offset_left = -74.0
		_energy_panel.offset_right = -18.0

	for i in range(hotbar_entries.size()):
		var he: Dictionary = hotbar_entries[i]
		var hk: String = str(he.get("kind", ""))
		if hk == "seed" or hk == "seedling":
			var crop_id: String = str(he.get("crop", ""))
			var var_id_h: String = str(he.get("variety", Game.get_active_variety(crop_id)))
			var item_id: String = str(he.get("item", ""))
			if item_id.is_empty():
				item_id = SeedCatalog.seedling_id_for(crop_id, var_id_h) if hk == "seedling" else SeedCatalog.seed_id_for(crop_id, var_id_h)
			var entry_s: Dictionary = Game.seeds.get_entry_for_item(item_id)
			var vcol: Color = entry_s.get("color", Color.WHITE) if not entry_s.is_empty() else Color.WHITE
			var c: int = inv.count(item_id)
			_slot_counts[i].text = str(c)
			_slot_counts[i].add_theme_color_override("font_color", UITheme.CREAM if c > 0 else UITheme.BERRY)
			_slot_icons[i].modulate = vcol if c > 0 else Color(vcol.r, vcol.g, vcol.b, 0.4)
			var g_txt: String = str(entry_s.get("grade", ""))
			_slot_badges[i].text = ("P" + g_txt) if hk == "seedling" else g_txt
			_slot_badges[i].add_theme_color_override("font_color", UITheme.LEAF if hk == "seedling" else vcol)
		elif hk in SUPPLY_KINDS:
			var cf: int = inv.count(hk)
			_slot_counts[i].text = str(cf)
			_slot_counts[i].add_theme_color_override("font_color", UITheme.CREAM if cf > 0 else UITheme.BERRY)
			_slot_icons[i].modulate = Color.WHITE if cf > 0 else Color(1, 1, 1, 0.4)
			_slot_badges[i].text = ""
		elif hk == "empty":
			_slot_counts[i].text = ""
			_slot_icons[i].texture = null
			_slot_badges[i].text = ""
		else:
			_slot_counts[i].text = ""
			_slot_icons[i].modulate = Color.WHITE
			_slot_badges[i].text = ""

	if active_input and selected_slot >= 0 and selected_slot < hotbar_entries.size():
		var cur_he: Dictionary = hotbar_entries[selected_slot]
		var cur_hk: String = str(cur_he.get("kind", ""))
		if cur_hk == "seed" or cur_hk == "seedling":
			var m_s: String = "transplant" if cur_hk == "seedling" else "direct"
			set_tech_summary("Teknik [T]: " + PlantingTechniques.short_summary(Game.planting_config(), m_s), true)
		else:
			set_tech_summary("", false)
	else:
		set_tech_summary("", false)

	_tag_timer += dt
	if _tag_timer < 1.6:
		var a_tag: float = clampf(minf(_tag_timer / 0.12, (1.6 - _tag_timer) / 0.4), 0.0, 1.0)
		_tool_tag.modulate = Color(1, 1, 1, a_tag)
		_tool_tag.visible = true
	else:
		_tool_tag.visible = false

	var hint_a: float = clampf((HINT_SECONDS - _time) / 3.0, 0.0, 1.0) * clampf(_time, 0.0, 1.0) * (1.0 if active_input else 0.0)
	if _hint_panel != null:
		_hint_panel.modulate = Color(1, 1, 1, hint_a)
		_hint_panel.visible = hint_a > 0.01

	# Tooltip hover (hanya bila mouse benar-benar bergerak di jendela)
	if not active_input or not _mouse_seen:
		_tooltip_panel.visible = false
		return
	var mp: Vector2 = _root.get_local_mouse_position()
	var shown: bool = false
	for i in range(_slot_panels.size()):
		if _slot_panels[i].get_global_rect().has_point(mp):
			var e: Dictionary = hotbar_entries[i]
			var tt_title_s: String = str(e["label"])
			var body: String = str(e["desc"])
			var ek: String = str(e.get("kind", ""))
			if ek == "seed":
				var crop_id: String = str(e.get("crop", ""))
				var seed_id: String = str(e.get("item", ""))
				var var_id: String = str(e.get("variety", Game.get_active_variety(crop_id)))
				if seed_id.is_empty():
					seed_id = SeedCatalog.seed_id_for(crop_id, var_id)
				var se: Dictionary = Game.seeds.get_entry(seed_id)
				if not se.is_empty():
					var fresh: float = Game.storage.freshness_of(seed_id) if Game.storage != null else 100.0
					tt_title_s = "%s — %s (%s)" % [str(e["label"]), str(se["variety_name"]), str(se["grade"])]
					body = "Klasifikasi: %s\nMutu: %s (%d) | %s\nKecambah: %d%% (segar %d%%)\nHasil: %s/petak | Air: %d (%s)\nNutrisi: Lv.%d | Tahan H:%d%% P:%d%%\nDimiliki: %d\n\nG: hotbar | B: katalog | V: variasi | T: teknik" % [
						str(se["classification_name"]),
						str(se["quality_label"]),
						int(se["quality_score"]),
						Game.seeds.quality_effect_label(var_id),
						roundi(Game.seeds.effective_germination(crop_id, var_id, clock.season(), "gembur", fresh) * 100.0),
						roundi(fresh),
						Game.seeds.yield_label(var_id),
						int(se["water_need"]),
						str(se["water_label"]),
						int(se["nutrient_need"]),
						roundi(float(se["pest_resistance"]) * 100.0),
						roundi(float(se["disease_resistance"]) * 100.0),
						inv.count(seed_id),
					]
				else:
					body += "\n\nDimiliki: %d" % inv.count(seed_id)
			elif ek == "seedling":
				var crop_sl: String = str(e.get("crop", ""))
				var var_sl: String = str(e.get("variety", Game.get_active_variety(crop_sl)))
				var sl_id: String = str(e.get("item", ""))
				if sl_id.is_empty():
					sl_id = SeedCatalog.seedling_id_for(crop_sl, var_sl)
				var se_sl: Dictionary = Game.seeds.get_entry_for_item(sl_id)
				if not se_sl.is_empty():
					tt_title_s = "%s — %s (%s)" % [str(e["label"]), str(se_sl["variety_name"]), str(se_sl["grade"])]
					body = "Bibit Siap Pindah (mulai Tahap 1)\nKlasifikasi: %s\nMutu: %s | Hasil: %s/petak\nWajib disiram malam pertama!\nDimiliki: %d\n\nT: persemaian/teknik | V: variasi" % [
						str(se_sl["classification_name"]),
						str(se_sl["quality_label"]),
						Game.seeds.yield_label(var_sl),
						inv.count(sl_id),
					]
			elif ek in SUPPLY_KINDS:
				var sid_t: String = ek
				var where_s: String = "Rawat Tanaman (K)" if CropCare.is_care_item(sid_t) else "panel Lahan (L)"
				body += "\n\nDimiliki: %d\nBeli di %s · Atur di Tas (G)." % [inv.count(sid_t), where_s]
			elif ek == "empty":
				tt_title_s = "Slot Kosong"
				body = "Klik untuk membuka Tas dan memasang bibit atau sarana."
			_show_tooltip(mp, tt_title_s, body)
			shown = true
			break
	if not shown:
		for qb in _quick_buttons:
			var qpanel: Control = qb["panel"]
			if qpanel.get_global_rect().has_point(mp):
				_show_tooltip(mp, str(qb["title"]), str(qb["desc"]))
				shown = true
				break
	if not shown and _tech_bar != null and _tech_bar.visible and _tech_bar.get_global_rect().has_point(mp):
		_show_tooltip(mp, "Teknik Penanaman Aktif", "Klik untuk membuka panel Atur Teknik (T): jarak, kedalaman, jumlah benih, pola & rekomendasi lahan.")
		shown = true
	if not shown and _energy_panel.get_global_rect().has_point(mp):
		_show_tooltip(mp, "Energi", "%d / %d\nCangkul, siram, dan menanam menguras tenaga. Tidur memulihkannya." % [energy, energy_max])
		shown = true
	if not shown:
		_tooltip_panel.visible = false


func _show_tooltip(mp: Vector2, title: String, body: String) -> void:
	_tooltip_title.text = title
	_tooltip_body.text = body
	_tooltip_panel.visible = true
	_tooltip_panel.reset_size()
	var vp: Vector2 = _root.size
	var pos: Vector2 = mp + Vector2(22, -_tooltip_panel.size.y - 12)
	if pos.x + _tooltip_panel.size.x > vp.x - 10.0:
		pos.x = mp.x - _tooltip_panel.size.x - 12.0
	if pos.y < 10.0:
		pos.y = mp.y + 24.0
	_tooltip_panel.position = pos
