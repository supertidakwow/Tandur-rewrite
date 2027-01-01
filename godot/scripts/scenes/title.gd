extends Control
## Layar judul TANDUR: latar fajar, kunang-kunang, papan kayu gantung, tombol Lanjutkan/Mulai/Keluar.

var _t: float = 0.0
var _starting: bool = false
var _fade_out: float = 0.0
var _save_info: Dictionary = {}
var _confirm_new: bool = false
var _btns: Array[Button] = []
var _motes: Array = []
var _center_col: VBoxContainer
var _sign_wrap: Control
var _sign: PanelContainer
var _wipe_top: ColorRect
var _wipe_bot: ColorRect
var _fireflies: _FireflyCanvas
var _btn_new: Button = null


func _ready() -> void:
	_save_info = Game.saves.info()
	_build_ui()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for _i in range(34):
		_motes.append([rng.randf(), rng.randf(), rng.randf_range(0.02, 0.06), rng.randf_range(0.0, TAU), 3.0 if rng.randf() < 0.66 else 6.0])


func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.texture = Game.sprites.get_tex("bg_dawn")
	bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.12)
	add_child(dim)

	_fireflies = _FireflyCanvas.new()
	_fireflies.title_node = self
	_fireflies.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fireflies.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fireflies)

	# Kontainer tengah tunggal agar responsif di layar penuh, jendela, maupun half-screen
	_center_col = VBoxContainer.new()
	_center_col.add_theme_constant_override("separation", 22)
	_center_col.alignment = BoxContainer.ALIGNMENT_CENTER
	_center_col.anchor_left = 0.5
	_center_col.anchor_right = 0.5
	_center_col.anchor_top = 0.5
	_center_col.anchor_bottom = 0.5
	add_child(_center_col)

	_sign_wrap = Control.new()
	_sign_wrap.custom_minimum_size = Vector2(580, 268)
	_sign_wrap.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_center_col.add_child(_sign_wrap)

	# Papan kayu gantung
	_sign = UITheme.make_panel(Game.sprites, "wood", 26)
	_sign.position = Vector2(0, 0)
	_sign.custom_minimum_size = Vector2(580, 260)
	_sign.size = Vector2(580, 260)
	_sign_wrap.add_child(_sign)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 6)
	svb.alignment = BoxContainer.ALIGNMENT_CENTER
	_sign.add_child(svb)

	var l_top: Label = UITheme.make_label("Musim pertama menantimu", UITheme.UI, UITheme.GOLD, true)
	l_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(l_top)

	var l_title: Label = UITheme.make_label("TANDUR", UITheme.TITLE, UITheme.CREAM, true)
	l_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(l_title)

	var line := ColorRect.new()
	line.color = UITheme.GOLD
	line.custom_minimum_size = Vector2(300, 3)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	svb.add_child(line)

	var l_sub: Label = UITheme.make_label("Where the Seasons Begin", UITheme.BODY, UITheme.CREAM, true)
	l_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(l_sub)

	var l_tag: Label = UITheme.make_label("Cangkul, tanam, siram, panen.", UITheme.UI, UITheme.LEAF, true)
	l_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	svb.add_child(l_tag)

	# Menu tombol
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 12)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_center_col.add_child(menu)

	if not _save_info.is_empty():
		var b_cont: Button = UITheme.make_button("Lanjutkan", Game.sprites, UITheme.UI, Vector2(360, 60))
		b_cont.pressed.connect(_on_continue)
		menu.add_child(b_cont)
		_btns.append(b_cont)

		_btn_new = UITheme.make_button("Mulai Baru", Game.sprites, UITheme.UI, Vector2(360, 60))
		_btn_new.pressed.connect(_on_new_with_confirm)
		menu.add_child(_btn_new)
		_btns.append(_btn_new)
	else:
		var b_start: Button = UITheme.make_button("Mulai Bertani", Game.sprites, UITheme.UI, Vector2(360, 60))
		b_start.pressed.connect(_on_new_direct)
		menu.add_child(b_start)
		_btns.append(b_start)

	var b_quit: Button = UITheme.make_button("Keluar", Game.sprites, UITheme.UI, Vector2(360, 60))
	b_quit.pressed.connect(func() -> void: get_tree().quit())
	menu.add_child(b_quit)
	_btns.append(b_quit)

	if not _btns.is_empty():
		_btns[0].grab_focus()

	if not _save_info.is_empty():
		var summary: String = "Hari %d · Musim %s  ·  %s keping  ·  Utang %s" % [
			int(_save_info["day"]),
			str(_save_info["season"]),
			Game.fmt_num(int(_save_info["gold"])),
			Game.fmt_num(int(_save_info["debt"])),
		]
		var sum_panel := PanelContainer.new()
		var ssb := StyleBoxFlat.new()
		ssb.bg_color = Color(0.10, 0.06, 0.04, 0.58)
		ssb.set_corner_radius_all(6)
		ssb.content_margin_left = 14
		ssb.content_margin_right = 14
		ssb.content_margin_top = 6
		ssb.content_margin_bottom = 6
		sum_panel.add_theme_stylebox_override("panel", ssb)
		sum_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var l_sum: Label = UITheme.make_label(summary, UITheme.SMALL, UITheme.GOLD, true)
		l_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sum_panel.add_child(l_sum)
		_center_col.add_child(sum_panel)

	get_viewport().size_changed.connect(_relayout)
	_relayout()

	var hint: Label = UITheme.make_label("W / S + Enter atau klik  ·  F11 layar penuh", UITheme.SMALL, UITheme.CREAM, true)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 22
	hint.offset_right = 460
	hint.offset_top = -34
	hint.offset_bottom = -10
	hint.modulate = Color(1, 1, 1, 0.82)
	add_child(hint)

	_wipe_top = ColorRect.new()
	_wipe_top.color = Color(0.04, 0.03, 0.02, 1.0)
	_wipe_top.anchor_right = 1.0
	_wipe_top.anchor_bottom = 0.0
	_wipe_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wipe_top)

	_wipe_bot = ColorRect.new()
	_wipe_bot.color = Color(0.04, 0.03, 0.02, 1.0)
	_wipe_bot.anchor_top = 1.0
	_wipe_bot.anchor_right = 1.0
	_wipe_bot.anchor_bottom = 1.0
	_wipe_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_wipe_bot)


func _on_continue() -> void:
	if _starting:
		return
	Game.sfx.play("click")
	if not Game.load_game():
		Game.new_game()
	_starting = true


func _on_new_direct() -> void:
	if _starting:
		return
	Game.sfx.play("click")
	Game.new_game()
	_starting = true


func _on_new_with_confirm() -> void:
	if _starting:
		return
	Game.sfx.play("click")
	if not _confirm_new:
		_confirm_new = true
		if _btn_new != null:
			_btn_new.text = "Yakin? Save lama diganti"
		return
	Game.new_game()
	_starting = true


func _relayout() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if _sign_wrap != null and _sign != null:
		var sw: float = minf(580.0, maxf(320.0, vp.x - 48.0))
		_sign_wrap.custom_minimum_size = Vector2(sw, 268.0)
		_sign.custom_minimum_size = Vector2(sw, 260.0)
		_sign.size = Vector2(sw, 260.0)
	if _center_col != null:
		var cw: float = minf(640.0, maxf(320.0, vp.x - 32.0))
		var ch: float = minf(580.0, maxf(360.0, vp.y - 80.0))
		_center_col.offset_left = -cw * 0.5
		_center_col.offset_right = cw * 0.5
		_center_col.offset_top = -ch * 0.5 - 12.0
		_center_col.offset_bottom = ch * 0.5 - 12.0


func _process(dt: float) -> void:
	_t += dt
	var sway: float = roundf(sin(_t * 1.3) * 1.2) * 3.0
	if _sign != null:
		_sign.position.y = sway
	_fireflies.queue_redraw()
	if _starting:
		_fade_out += dt / 0.55
		var k: float = 1.0 - pow(1.0 - clampf(_fade_out, 0.0, 1.0), 3.0)
		var h: float = size.y * 0.5 * k
		_wipe_top.offset_bottom = h
		_wipe_bot.offset_top = -h
		if _fade_out >= 1.0:
			get_tree().change_scene_to_file("res://scenes/play.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if _starting:
		return
	if event.is_action_pressed("cancel"):
		get_tree().quit()


class _FireflyCanvas extends Control:
	var title_node: Control

	func _draw() -> void:
		if title_node == null:
			return
		var w: float = size.x
		var h: float = size.y
		var t: float = float(title_node._t)
		var fade_in: float = minf(1.0, t / 0.8)
		for m in title_node._motes:
			var x: float = (float(m[0]) + sin(t * 0.3 + float(m[3])) * 0.03) * w
			var y: float = fposmod(float(m[1]) - t * float(m[2]), 1.0) * h
			var a: float = (0.35 + 0.65 * (0.5 + 0.5 * sin(t * 2.2 + float(m[3])))) * fade_in
			var sz: float = float(m[4])
			draw_rect(Rect2(roundf(x), roundf(y), sz, sz), Color(1.0, 0.92, 0.55, a * 0.9))
