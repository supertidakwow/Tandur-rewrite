class_name QuestJournal
extends RefCounted
## Overlay Misi & Utang (fix M-04 & L-04) serta Catatan Tani (fix L-02).


class QuestOverlay extends CanvasLayer:
	signal closed

	var is_open: bool = false
	var _root: Control
	var _left_box: VBoxContainer
	var _right_box: VBoxContainer
	var _count_lbl: Label

	func _ready() -> void:
		layer = 25
		visible = false
		_root = Control.new()
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_root)

		var dim := ColorRect.new()
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.03, 0.02, 0.05, 0.55)
		_root.add_child(dim)

		var panel: PanelContainer = UITheme.make_panel(Game.sprites, "paper", 28)
		panel.anchor_left = 0.5
		panel.anchor_right = 0.5
		panel.anchor_top = 0.5
		panel.anchor_bottom = 0.5
		panel.offset_left = -520
		panel.offset_right = 520
		panel.offset_top = -300
		panel.offset_bottom = 300
		_root.add_child(panel)

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 12)
		panel.add_child(outer)

		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", 28)
		cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
		outer.add_child(cols)

		_left_box = VBoxContainer.new()
		_left_box.custom_minimum_size = Vector2(390, 0)
		_left_box.add_theme_constant_override("separation", 8)
		cols.add_child(_left_box)

		var sep := ColorRect.new()
		sep.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.4)
		sep.custom_minimum_size = Vector2(3, 0)
		cols.add_child(sep)

		var right_col := VBoxContainer.new()
		right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		right_col.add_theme_constant_override("separation", 10)
		cols.add_child(right_col)

		var r_head := HBoxContainer.new()
		right_col.add_child(r_head)
		r_head.add_child(UITheme.make_label("Misi Aktif", UITheme.BODY, UITheme.INK, false))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r_head.add_child(sp)
		_count_lbl = UITheme.make_label("0 / 0 selesai", UITheme.SMALL, UITheme.INK_DIM, false)
		_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		r_head.add_child(_count_lbl)

		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right_col.add_child(scroll)

		_right_box = VBoxContainer.new()
		_right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_right_box.add_theme_constant_override("separation", 10)
		scroll.add_child(_right_box)

		var footer := HBoxContainer.new()
		outer.add_child(footer)
		footer.add_child(UITheme.make_label("Q / Esc: tutup", UITheme.SMALL, UITheme.INK_DIM, false))
		var fsp := Control.new()
		fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(fsp)
		var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.UI, Vector2(180, 48))
		btn_close.pressed.connect(func() -> void: close())
		footer.add_child(btn_close)

	func open() -> void:
		_rebuild()
		is_open = true
		visible = true

	func close() -> void:
		is_open = false
		visible = false
		closed.emit()

	func _make_bar(frac: float, col: Color) -> Control:
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(200, 18)
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bg := ColorRect.new()
		bg.color = UITheme.OUTLINE
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.add_child(bg)
		var inner := ColorRect.new()
		inner.color = Color(0.20, 0.14, 0.10, 1.0)
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 3
		inner.offset_top = 3
		inner.offset_right = -3
		inner.offset_bottom = -3
		holder.add_child(inner)
		var fill := ColorRect.new()
		fill.color = col
		fill.anchor_left = 0.0
		fill.anchor_top = 0.0
		fill.anchor_bottom = 1.0
		fill.anchor_right = clampf(frac, 0.0, 1.0)
		inner.add_child(fill)
		return holder

	func _rebuild() -> void:
		for c in _left_box.get_children():
			c.queue_free()
		for c in _right_box.get_children():
			c.queue_free()

		var d: DebtSystem = Game.debt
		var st: StorySystem = Game.story
		_left_box.add_child(UITheme.make_label(st.title(), UITheme.SMALL, Color(0.55, 0.36, 0.12), false))
		_left_box.add_child(UITheme.make_label("Utang Warisan", UITheme.BODY, UITheme.INK, false))

		if d.is_free():
			_left_box.add_child(UITheme.make_label("LUNAS!", UITheme.TITLE, Color(0.30, 0.55, 0.22), false))
			_left_box.add_child(UITheme.make_label("Kamu bebas dari utang.", UITheme.UI, UITheme.INK, false))
		else:
			var rem_hb := HBoxContainer.new()
			rem_hb.add_theme_constant_override("separation", 10)
			_left_box.add_child(rem_hb)
			rem_hb.add_child(UITheme.make_label(Game.fmt_num(d.remaining()), UITheme.TITLE, Color(0.62, 0.20, 0.18), false))
			var k_lbl: Label = UITheme.make_label("keping", UITheme.UI, UITheme.INK_DIM, false)
			k_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			rem_hb.add_child(k_lbl)
			_left_box.add_child(_make_bar(d.paid_fraction(), UITheme.LEAF))
			var start_d: int = int(Game.get_var("debt_start", DebtSystem.START_DEBT))
			_left_box.add_child(UITheme.make_label("Terbayar %s dari %s" % [Game.fmt_num(int(Game.get_var("debt_paid", 0))), Game.fmt_num(start_d)], UITheme.SMALL, UITheme.INK_DIM, false))
			_left_box.add_child(UITheme.make_label("Bunga: %d%% per musim" % roundi(d.rate() * 100.0), UITheme.UI, UITheme.INK, false))
			var c_col: Color = Color(0.30, 0.50, 0.22) if d.season_left() == 0 else UITheme.INK
			_left_box.add_child(UITheme.make_label("Cicilan musim ini: %s / %s" % [Game.fmt_num(d.season_paid()), Game.fmt_num(d.minimum())], UITheme.UI, c_col, false))
			_left_box.add_child(UITheme.make_label("Penagih datang: %d hari lagi" % DebtSystem.days_until_visit(Game.clock.day), UITheme.UI, UITheme.INK, false))

		var l_sp := Control.new()
		l_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_left_box.add_child(l_sp)

		var lesson_panel: PanelContainer = UITheme.make_panel(Game.sprites, "wood", 14)
		_left_box.add_child(lesson_panel)
		var lvb := VBoxContainer.new()
		lvb.add_theme_constant_override("separation", 6)
		lesson_panel.add_child(lvb)
		var lesson: Variant = Game.get_var("last_lesson", [])
		if typeof(lesson) == TYPE_ARRAY and (lesson as Array).size() >= 2:
			lvb.add_child(UITheme.make_label("Pelajaran: %s" % str(lesson[0]), UITheme.SMALL, UITheme.GOLD, true))
			var l_body: Label = UITheme.make_label(str(lesson[1]), UITheme.SMALL, UITheme.CREAM, false)
			l_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lvb.add_child(l_body)
		else:
			# Perbaikan L-04: teks fallback memakai autowrap agar tidak meluap.
			var fb: Label = UITheme.make_label("Selesaikan misi untuk membuka pelajaran bertani dan keuangan.", UITheme.SMALL, UITheme.CREAM, false)
			fb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lvb.add_child(fb)

		# Kanan: daftar misi aktif
		var qs: QuestSystem = Game.quests
		_count_lbl.text = "%d / %d selesai" % [qs.done().size(), qs.defs.size()]
		var act_list: Array[Dictionary] = qs.active()
		if act_list.is_empty():
			_right_box.add_child(UITheme.make_label("Semua misi tersedia sudah selesai.", UITheme.UI, UITheme.INK_DIM, false))
			return

		var shown_count: int = mini(act_list.size(), 4)
		for idx in range(shown_count):
			var q: Dictionary = act_list[idx]["def"]
			var card: PanelContainer = UITheme.make_panel(Game.sprites, "wood", 14)
			_right_box.add_child(card)
			var cvb := VBoxContainer.new()
			cvb.add_theme_constant_override("separation", 6)
			card.add_child(cvb)

			var top_hb := HBoxContainer.new()
			cvb.add_child(top_hb)
			top_hb.add_child(UITheme.make_label(str(q["title"]), UITheme.UI, UITheme.GOLD, true))
			var tsp := Control.new()
			tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			top_hb.add_child(tsp)
			top_hb.add_child(UITheme.make_label(str(q["giver"]), UITheme.SMALL, UITheme.DIM, true))

			var desc_lbl: Label = UITheme.make_label(str(q["desc"]), UITheme.SMALL, UITheme.CREAM, false)
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cvb.add_child(desc_lbl)

			# Perbaikan M-04: VBoxContainer memastikan objektif ganda tersusun vertikal, tidak bertumpuk.
			var objs: Array = q["objectives"]
			for j in range(objs.size()):
				var obj: Dictionary = objs[j]
				var pr: Vector2i = qs.progress(q, j)
				var ohb := HBoxContainer.new()
				ohb.add_theme_constant_override("separation", 10)
				cvb.add_child(ohb)
				var b_ctrl: Control = _make_bar(float(pr.x) / float(maxi(1, pr.y)), UITheme.LEAF)
				ohb.add_child(b_ctrl)
				ohb.add_child(UITheme.make_label("%s/%s %s" % [Game.fmt_num(pr.x), Game.fmt_num(pr.y), str(obj["label"])], UITheme.SMALL, UITheme.CREAM, true))

			var rw: Dictionary = q["reward"]
			var r_parts: Array[String] = []
			if int(rw.get("gold", 0)) > 0:
				r_parts.append("%s keping" % Game.fmt_num(int(rw["gold"])))
			if int(rw.get("rings", 0)) > 0:
				r_parts.append("wilayah baru")
			if rw.has("items") and not (rw["items"] as Dictionary).is_empty():
				r_parts.append("benih")
			if not r_parts.is_empty():
				cvb.add_child(UITheme.make_label("Hadiah: " + ", ".join(r_parts), UITheme.SMALL, UITheme.LEAF, true))

	func _unhandled_input(event: InputEvent) -> void:
		if not is_open:
			return
		if event.is_action_pressed("cancel") or event.is_action_pressed("quests"):
			get_viewport().set_input_as_handled()
			close()


class JournalOverlay extends CanvasLayer:
	signal closed

	var is_open: bool = false
	var _root: Control
	var _list_box: VBoxContainer
	var _count_lbl: Label
	var _detail_title: Label
	var _detail_body: Label
	var _facts: Array[Dictionary] = []
	var _btns: Array[Button] = []
	var _sel: int = 0

	func _ready() -> void:
		layer = 25
		visible = false
		_root = Control.new()
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_root)

		var dim := ColorRect.new()
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.03, 0.02, 0.05, 0.55)
		_root.add_child(dim)

		var panel: PanelContainer = UITheme.make_panel(Game.sprites, "paper", 26)
		panel.anchor_left = 0.5
		panel.anchor_right = 0.5
		panel.anchor_top = 0.5
		panel.anchor_bottom = 0.5
		panel.offset_left = -450
		panel.offset_right = 450
		panel.offset_top = -260
		panel.offset_bottom = 260
		_root.add_child(panel)

		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 12)
		panel.add_child(outer)

		var head := HBoxContainer.new()
		outer.add_child(head)
		head.add_child(UITheme.make_label("Catatan Tani", UITheme.BODY, UITheme.INK, false))
		var hsp := Control.new()
		hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(hsp)
		_count_lbl = UITheme.make_label("0 / 0 terbuka", UITheme.UI, UITheme.INK_DIM, false)
		head.add_child(_count_lbl)

		var div := ColorRect.new()
		div.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.5)
		div.custom_minimum_size = Vector2(0, 3)
		outer.add_child(div)

		var body_hb := HBoxContainer.new()
		body_hb.add_theme_constant_override("separation", 24)
		body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		outer.add_child(body_hb)

		# Perbaikan L-02: ScrollContainer agar aman bila fakta > 7.
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(320, 0)
		body_hb.add_child(scroll)

		_list_box = VBoxContainer.new()
		_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list_box.add_theme_constant_override("separation", 5)
		scroll.add_child(_list_box)

		var detail := VBoxContainer.new()
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.add_theme_constant_override("separation", 12)
		body_hb.add_child(detail)
		_detail_title = UITheme.make_label("", UITheme.BODY, UITheme.INK, false)
		_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(_detail_title)
		_detail_body = UITheme.make_label("", UITheme.UI, UITheme.INK, false)
		_detail_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(_detail_body)

		var footer := HBoxContainer.new()
		outer.add_child(footer)
		footer.add_child(UITheme.make_label("C / Esc: tutup", UITheme.SMALL, UITheme.INK_DIM, false))
		var fsp := Control.new()
		fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(fsp)
		var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.UI, Vector2(180, 48))
		btn_close.pressed.connect(func() -> void: close())
		footer.add_child(btn_close)

	func open() -> void:
		_rebuild()
		is_open = true
		visible = true

	func close() -> void:
		is_open = false
		visible = false
		closed.emit()

	func _rebuild() -> void:
		for c in _list_box.get_children():
			c.queue_free()
		_btns.clear()
		_facts = Game.journal.all_facts()
		var unlocked: Array[String] = Game.journal.unlocked_ids()
		_count_lbl.text = "%d / %d terbuka" % [unlocked.size(), _facts.size()]
		if _facts.is_empty():
			_detail_title.text = "Belum ada catatan"
			_detail_body.text = "Daftar catatan kosong."
			return
		_sel = clampi(_sel, 0, _facts.size() - 1)
		for i in range(_facts.size()):
			var f: Dictionary = _facts[i]
			var open_f: bool = str(f["id"]) in unlocked
			var b: Button = UITheme.make_button(str(f["title"]) if open_f else "???", Game.sprites, UITheme.UI, Vector2(290, 40))
			b.modulate = Color.WHITE if open_f else Color(1, 1, 1, 0.65)
			var idx: int = i
			b.pressed.connect(func() -> void:
				_sel = idx
				_update_detail()
			)
			_list_box.add_child(b)
			_btns.append(b)
		_update_detail()

	func _update_detail() -> void:
		if _facts.is_empty():
			return
		var f: Dictionary = _facts[_sel]
		var open_f: bool = Game.journal.is_unlocked(str(f["id"]))
		if open_f:
			_detail_title.text = str(f["title"])
			_detail_title.add_theme_color_override("font_color", UITheme.INK)
			_detail_body.text = str(f["text"])
			_detail_body.add_theme_color_override("font_color", UITheme.INK)
		else:
			_detail_title.text = "Catatan terkunci"
			_detail_title.add_theme_color_override("font_color", UITheme.INK_DIM)
			_detail_body.text = "Mainkan minigame panen dengan baik untuk membuka catatan ini."
			_detail_body.add_theme_color_override("font_color", UITheme.INK_DIM)
		if _sel >= 0 and _sel < _btns.size():
			_btns[_sel].grab_focus()

	func _unhandled_input(event: InputEvent) -> void:
		if not is_open:
			return
		# Perbaikan L-02: tombol C juga menutup JournalOverlay; jaga array kosong.
		if event.is_action_pressed("cancel") or event.is_action_pressed("journal"):
			get_viewport().set_input_as_handled()
			close()
		elif not _facts.is_empty():
			if event.is_action_pressed("move_up"):
				get_viewport().set_input_as_handled()
				_sel = (_sel - 1 + _facts.size()) % _facts.size()
				_update_detail()
			elif event.is_action_pressed("move_down"):
				get_viewport().set_input_as_handled()
				_sel = (_sel + 1) % _facts.size()
				_update_detail()
