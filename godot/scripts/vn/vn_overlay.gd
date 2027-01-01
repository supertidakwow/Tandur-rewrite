class_name VNOverlay
extends CanvasLayer
## Presenter overlay Visual Novel berbasis node Control native Godot.

signal finished(script_name: String)

const CPS: float = 48.0
const PORTRAIT_SCALE: float = 4.0
const SLOT_X: Dictionary = {"left": 0.2, "center": 0.5, "right": 0.8}

var rt: VNRuntime = null
var active: bool = false

var _root: Control
var _dim: ColorRect
var _bg_rect: TextureRect
var _stage: Control
var _box: PanelContainer
var _name_panel: PanelContainer
var _name_dot: ColorRect
var _name_lbl: Label
var _body_lbl: Label
var _next_icon: TextureRect
var _hint_lbl: Label
var _choice_scroll: ScrollContainer
var _choice_box: VBoxContainer
var _choice_btns: Array[Button] = []
var _choice_idx: int = 0
var _portrait_nodes: Dictionary = {}   # char_id -> {node: TextureRect, alpha: float, slot: String, expr: String, target: float}

var _script_name: String = ""
var _shown_chars: float = 0.0
var _last_line_id: int = -1
var _pause_t: float = 0.0
var _skip_t: float = 0.0
var _anim_t: float = 0.0
var _bg_name: String = ""
var _speaker_override: String = ""


func _ready() -> void:
	layer = 30
	visible = false
	_build_ui()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_root_gui_input)
	add_child(_root)

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.02, 0.03, 0.07, 0.45)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dim)

	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_rect.visible = false
	_root.add_child(_bg_rect)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stage)

	_choice_scroll = ScrollContainer.new()
	_choice_scroll.anchor_left = 0.5
	_choice_scroll.anchor_right = 0.5
	_choice_scroll.anchor_top = 0.0
	_choice_scroll.anchor_bottom = 1.0
	_choice_scroll.offset_left = -360
	_choice_scroll.offset_right = 360
	_choice_scroll.offset_top = 34
	_choice_scroll.offset_bottom = -242
	_choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choice_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_choice_scroll.follow_focus = true
	_choice_scroll.visible = false
	_root.add_child(_choice_scroll)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 10)
	_choice_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_choice_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_choice_scroll.add_child(_choice_box)

	# Kotak dialog bawah
	_box = UITheme.make_panel(Game.sprites, "paper", 26)
	_box.anchor_left = 0.5
	_box.anchor_right = 0.5
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_left = -560
	_box.offset_right = 560
	_box.offset_top = -202
	_box.offset_bottom = -26
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_box)

	_body_lbl = UITheme.make_label("", UITheme.BODY, UITheme.INK, false)
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_body_lbl)

	# Nameplate di atas kiri kotak dialog
	_name_panel = UITheme.make_panel(Game.sprites, "wood", 10)
	_name_panel.anchor_left = 0.5
	_name_panel.anchor_top = 1.0
	_name_panel.anchor_right = 0.5
	_name_panel.anchor_bottom = 1.0
	_name_panel.offset_left = -530
	_name_panel.offset_top = -236
	_name_panel.offset_right = -260
	_name_panel.offset_bottom = -182
	_name_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_panel.visible = false
	_root.add_child(_name_panel)

	var nhb := HBoxContainer.new()
	nhb.add_theme_constant_override("separation", 10)
	nhb.alignment = BoxContainer.ALIGNMENT_CENTER
	nhb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_panel.add_child(nhb)

	_name_dot = ColorRect.new()
	_name_dot.custom_minimum_size = Vector2(12, 12)
	_name_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nhb.add_child(_name_dot)

	_name_lbl = UITheme.make_label("", UITheme.UI, UITheme.CREAM, true)
	_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nhb.add_child(_name_lbl)

	_hint_lbl = UITheme.make_label("Klik atau Spasi untuk lanjut  ·  Tahan Ctrl untuk percepat", UITheme.SMALL, UITheme.CREAM, true)
	_hint_lbl.anchor_left = 0.5
	_hint_lbl.anchor_right = 0.5
	_hint_lbl.anchor_top = 1.0
	_hint_lbl.anchor_bottom = 1.0
	_hint_lbl.offset_left = 180
	_hint_lbl.offset_right = 550
	_hint_lbl.offset_top = -230
	_hint_lbl.offset_bottom = -204
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hint_lbl)

	_next_icon = TextureRect.new()
	_next_icon.texture = Game.sprites.get_tex("ui_next")
	_next_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_next_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_next_icon.custom_minimum_size = Vector2(24, 24)
	_next_icon.anchor_left = 0.5
	_next_icon.anchor_right = 0.5
	_next_icon.anchor_top = 1.0
	_next_icon.anchor_bottom = 1.0
	_next_icon.offset_left = 500
	_next_icon.offset_right = 532
	_next_icon.offset_top = -76
	_next_icon.offset_bottom = -44
	_next_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_next_icon.visible = false
	_root.add_child(_next_icon)

	get_viewport().size_changed.connect(_relayout)
	_relayout()


func _relayout() -> void:
	if _box == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)
	var box_w: float = minf(1120.0, maxf(360.0, vp.x - 48.0))
	_box.offset_left = -box_w * 0.5
	_box.offset_right = box_w * 0.5
	_box.offset_top = -196.0
	_box.offset_bottom = -22.0

	if _name_panel != null:
		var est_w: float = maxf(180.0, _name_lbl.text.length() * 14.0 + 70.0) if _name_lbl != null else 220.0
		_name_panel.offset_left = -box_w * 0.5 + 24.0
		_name_panel.offset_right = _name_panel.offset_left + minf(est_w, box_w * 0.6)
		_name_panel.offset_top = -232.0
		_name_panel.offset_bottom = -178.0

	if _next_icon != null:
		_next_icon.offset_left = box_w * 0.5 - 52.0
		_next_icon.offset_right = box_w * 0.5 - 20.0

	if _hint_lbl != null:
		_hint_lbl.offset_right = box_w * 0.5 - 12.0
		_hint_lbl.offset_left = _hint_lbl.offset_right - minf(520.0, box_w * 0.65)
		_hint_lbl.offset_top = -226.0
		_hint_lbl.offset_bottom = -200.0

	if _choice_scroll != null:
		var single_center: bool = (rt != null and rt.mode == "choice" and rt.actors.size() == 1 and str(rt.actors.values()[0]["slot"]) == "center")
		var max_ch_h: float = minf(420.0, vp.y * 0.52)
		_choice_scroll.anchor_top = 0.0
		_choice_scroll.anchor_bottom = 1.0
		_choice_scroll.offset_bottom = -236.0
		_choice_scroll.offset_top = maxf(32.0, vp.y - 236.0 - max_ch_h)
		if single_center and vp.x >= 900.0:
			_choice_scroll.anchor_left = 0.36
			_choice_scroll.anchor_right = 0.94
			_choice_scroll.offset_left = 0.0
			_choice_scroll.offset_right = 0.0
		else:
			var ch_w: float = minf(720.0, maxf(320.0, vp.x - 64.0))
			_choice_scroll.anchor_left = 0.5
			_choice_scroll.anchor_right = 0.5
			_choice_scroll.offset_left = -ch_w * 0.5
			_choice_scroll.offset_right = ch_w * 0.5


func start_script(script_name: String, label: String = "start") -> void:
	var sc: VNScript = Game.vn_lib.load_script(script_name)
	if not sc.ok:
		push_error(sc.error)
		return
	_speaker_override = ""
	_begin_parsed(sc, script_name, label)


func start_inline(script_text: String, tag: String = "inline", label: String = "start", speaker_override: String = "") -> void:
	var sc: VNScript = VNScript.parse_text(script_text, tag)
	if not sc.ok:
		push_error(sc.error)
		return
	_speaker_override = speaker_override
	_begin_parsed(sc, tag, label)


func _begin_parsed(sc: VNScript, script_name: String, label: String) -> void:
	_script_name = script_name
	_shown_chars = 0.0
	_last_line_id = -1
	_pause_t = 0.0
	_skip_t = 0.0
	_bg_name = ""
	_bg_rect.visible = false
	for k in _portrait_nodes.keys():
		(_portrait_nodes[k]["node"] as Control).queue_free()
	_portrait_nodes.clear()
	_clear_choices()

	rt = VNRuntime.new(
		sc,
		Game.state,
		Callable(Game.vn_lib, "load_script"),
		func(ev_name: String, ev_args: Array) -> void: Game.vn_event.emit(ev_name, ev_args)
	)
	rt.start(label)
	active = true
	visible = true
	_relayout()
	_sync_display(0.016)


func _clear_choices() -> void:
	for b in _choice_btns:
		b.queue_free()
	_choice_btns.clear()
	_choice_scroll.scroll_vertical = 0
	_choice_scroll.visible = false


func _rebuild_choices() -> void:
	_clear_choices()
	if rt == null or rt.choices.is_empty():
		return
	_choice_idx = 0
	for i in range(rt.choices.size()):
		var c: Dictionary = rt.choices[i]
		var btn: Button = UITheme.make_button(c["text"], Game.sprites, UITheme.UI, Vector2(0, 50))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx: int = i
		btn.pressed.connect(func() -> void: _pick_choice(idx))
		_choice_box.add_child(btn)
		_choice_btns.append(btn)
	_choice_scroll.scroll_vertical = 0
	_choice_scroll.visible = true
	_highlight_choice()


func _highlight_choice() -> void:
	if _choice_idx >= 0 and _choice_idx < _choice_btns.size():
		_choice_btns[_choice_idx].grab_focus()


func _pick_choice(idx: int) -> void:
	if rt == null or rt.mode != "choice":
		return
	Game.sfx.play("click")
	_clear_choices()
	rt.choose(idx)
	_sync_display(0.016)


func _close() -> void:
	active = false
	visible = false
	rt = null
	_speaker_override = ""
	_clear_choices()
	finished.emit(_script_name)


func handle_click() -> bool:
	if not active or rt == null:
		return false
	if rt.mode == "say":
		if int(_shown_chars) < rt.text.length():
			_shown_chars = float(rt.text.length())
		else:
			Game.sfx.play("click", -6.0)
			rt.advance()
		_sync_display(0.016)
		return true
	if rt.mode == "wait":
		rt.skip_wait()
		_sync_display(0.016)
		return true
	return false


func _on_root_gui_input(event: InputEvent) -> void:
	if not active or rt == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		handle_click()
		_root.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not active or rt == null:
		return
	if rt.mode == "say":
		if event.is_action_pressed("confirm"):
			get_viewport().set_input_as_handled()
			handle_click()
	elif rt.mode == "choice":
		if event.is_action_pressed("move_up"):
			get_viewport().set_input_as_handled()
			_choice_idx = (_choice_idx - 1 + _choice_btns.size()) % maxi(1, _choice_btns.size())
			_highlight_choice()
		elif event.is_action_pressed("move_down"):
			get_viewport().set_input_as_handled()
			_choice_idx = (_choice_idx + 1) % maxi(1, _choice_btns.size())
			_highlight_choice()
		elif event.is_action_pressed("confirm"):
			get_viewport().set_input_as_handled()
			_pick_choice(_choice_idx)


func _process(dt: float) -> void:
	if not active or rt == null:
		return
	_anim_t += dt
	rt.update(dt)
	if rt.is_finished():
		if not rt.runtime_error.is_empty():
			push_error(rt.runtime_error)
		_close()
		return

	if rt.mode == "say":
		var total: int = rt.text.length()
		var fast: bool = Input.is_action_pressed("skip_vn")
		if _shown_chars < total:
			if _pause_t > 0.0 and not fast:
				_pause_t -= dt
			else:
				var before: int = int(_shown_chars)
				_shown_chars = minf(float(total), _shown_chars + CPS * (8.0 if fast else 1.0) * dt)
				var after: int = int(_shown_chars)
				if after > before and after <= total and not fast:
					var ch: String = rt.text[after - 1]
					if ch != " " and ch != "\n" and (after % 3 == 0):
						Game.sfx.play("blip", -12.0)
					if ch in ".!?":
						_pause_t = 0.24
					elif ch in ",;:":
						_pause_t = 0.11
		elif fast:
			_skip_t += dt
			if _skip_t > 0.07:
				_skip_t = 0.0
				rt.advance()
	_sync_display(dt)


func _sync_display(dt: float) -> void:
	if rt == null:
		return
	if rt.is_finished():
		return

	# Backdrop
	if rt.bg != _bg_name:
		_bg_name = rt.bg
		if _bg_name.is_empty():
			_bg_rect.visible = false
		else:
			_bg_rect.texture = Game.sprites.get_tex("bg_" + _bg_name)
			_bg_rect.visible = true

	# Garis dialog baru
	if rt.line_id != _last_line_id:
		_last_line_id = rt.line_id
		_shown_chars = 0.0
		_pause_t = 0.0

	# Pembicara & isi
	if rt.speaker.is_empty():
		_name_panel.visible = false
	else:
		var cdef: Dictionary = Game.vn_lib.get_char(rt.speaker)
		_name_lbl.text = _speaker_override if not _speaker_override.is_empty() else str(cdef.get("name", rt.speaker))
		_name_dot.color = cdef.get("color", UITheme.GOLD)
		_name_panel.visible = true
		var est_w: float = maxf(180.0, _name_lbl.text.length() * 14.0 + 70.0)
		_name_panel.offset_right = _name_panel.offset_left + est_w

	_body_lbl.text = rt.text.substr(0, int(_shown_chars))
	var typing: bool = rt.mode == "say" and int(_shown_chars) < rt.text.length()
	_next_icon.visible = rt.mode == "say" and not typing
	if _next_icon.visible:
		var bob: float = sin(_anim_t * 5.0) * 4.0
		_next_icon.offset_top = -76.0 + bob
		_next_icon.offset_bottom = -44.0 + bob

	if rt.mode == "choice" and _choice_btns.is_empty():
		_rebuild_choices()
	elif rt.mode != "choice" and not _choice_btns.is_empty():
		_clear_choices()

	if rt.mode == "say":
		_hint_lbl.text = "Klik atau Spasi untuk lanjut  ·  Tahan Ctrl untuk percepat"
		_hint_lbl.visible = true
	elif rt.mode == "choice":
		_hint_lbl.text = "W / S + Enter atau klik untuk memilih"
		_hint_lbl.visible = true
	else:
		_hint_lbl.visible = false

	# Pastikan teks terakhir tetap tampil saat menu pilihan terbuka
	if rt.mode == "choice" and not rt.text.is_empty():
		_shown_chars = float(rt.text.length())
		_body_lbl.text = rt.text

	# Geser posisi choice scroll ke kanan bila ada 1 karakter di tengah agar wajahnya tidak tertutup
	var single_center: bool = (rt.mode == "choice" and rt.actors.size() == 1 and str(rt.actors.values()[0]["slot"]) == "center")
	_relayout()

	# Update panggung potret
	for cid in rt.actors.keys():
		var act_d: Dictionary = rt.actors[cid]
		if not _portrait_nodes.has(cid):
			var tr := TextureRect.new()
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_stage.add_child(tr)
			_portrait_nodes[cid] = {"node": tr, "alpha": 0.0, "slot": act_d["slot"], "expr": act_d["expr"], "target": 1.0}
		var v: Dictionary = _portrait_nodes[cid]
		v["slot"] = act_d["slot"]
		v["expr"] = act_d["expr"]
		v["target"] = 1.0
	for cid in _portrait_nodes.keys():
		if not rt.actors.has(cid):
			_portrait_nodes[cid]["target"] = 0.0

	var vp_size: Vector2 = _root.size
	if vp_size.x <= 1.0:
		vp_size = Vector2(1280, 720)
	var box_top: float = vp_size.y - 202.0

	for cid in _portrait_nodes.keys().duplicate():
		var v: Dictionary = _portrait_nodes[cid]
		v["alpha"] = lerpf(float(v["alpha"]), float(v["target"]), minf(1.0, dt * 10.0))
		var tr: TextureRect = v["node"]
		if float(v["target"]) == 0.0 and float(v["alpha"]) < 0.02:
			tr.queue_free()
			_portrait_nodes.erase(cid)
			continue
		var pname: String = Game.vn_lib.portrait_name(cid, v["expr"], Game.sprites)
		if pname.is_empty():
			tr.visible = false
			continue
		var tex: Texture2D = Game.sprites.get_tex(pname)
		var anc: Vector2 = Game.sprites.get_anchor(pname)
		tr.visible = true
		tr.texture = tex
		var sz: Vector2 = tex.get_size() * PORTRAIT_SCALE
		tr.size = sz
		var slot_frac: float = 0.22 if single_center else float(SLOT_X.get(v["slot"], 0.5))
		var speaking: bool = rt.speaker.is_empty() or rt.speaker == cid
		var tone: float = 1.0 if speaking else 0.55
		var lift: float = 0.0 if speaking else 10.0
		var phase: float = float(cid.hash() % 7)
		var bob: float = roundf(sin(_anim_t * 2.0 + phase)) * 3.0
		var talk: float = -3.0 if (speaking and typing and int(_anim_t * 9.0) % 2 == 1) else 0.0
		tr.position = Vector2(vp_size.x * slot_frac - anc.x * PORTRAIT_SCALE, box_top + 24.0 + lift + bob + talk - anc.y * PORTRAIT_SCALE)
		tr.modulate = Color(tone, tone, minf(1.0, tone + 0.06), float(v["alpha"]))
