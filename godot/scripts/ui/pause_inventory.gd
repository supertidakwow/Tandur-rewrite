class_name PauseInventory
extends RefCounted
## Kumpulan overlay Jeda dan Tas (dengan rincian kualitas bintang L-03).


class PauseOverlay extends CanvasLayer:
	signal resume_requested
	signal save_requested
	signal quit_to_title_requested

	var is_open: bool = false
	var _root: Control
	var _panel: PanelContainer
	var _btn_mode: Button
	var _btn_sound: Button
	var _btn_screen: Button

	func _mode_label() -> String:
		return "Minigame: selalu main" if str(Game.get_var("mini_mode", "skip")) == "always" else "Minigame: lewati jika ahli"

	func _sound_label() -> String:
		return "Suara: Bisu" if bool(Game.get_var("sound_muted", false)) else "Suara: Nyala"

	func _screen_label() -> String:
		return "Layar: Penuh (F11)" if Game.is_fullscreen() else "Layar: Jendela (F11)"

	func _ready() -> void:
		layer = 25
		visible = false
		_root = Control.new()
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_root)

		var dim := ColorRect.new()
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.03, 0.02, 0.05, 0.52)
		_root.add_child(dim)

		_panel = UITheme.make_panel(Game.sprites, "wood", 26)
		_root.add_child(_panel)
		get_viewport().size_changed.connect(_relayout)
		_relayout()

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 10)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		_panel.add_child(vb)

		var title: Label = UITheme.make_label("Jeda", UITheme.BODY, UITheme.CREAM, true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(title)

		var sep := ColorRect.new()
		sep.color = UITheme.GOLD
		sep.custom_minimum_size = Vector2(140, 3)
		sep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(sep)

		var b_resume: Button = UITheme.make_button("Lanjutkan", Game.sprites, UITheme.UI, Vector2(380, 52))
		b_resume.pressed.connect(func() -> void:
			Game.sfx.play("click")
			close()
			resume_requested.emit()
		)
		vb.add_child(b_resume)

		_btn_mode = UITheme.make_button(_mode_label(), Game.sprites, UITheme.UI, Vector2(380, 52))
		_btn_mode.pressed.connect(func() -> void:
			var cur: String = str(Game.get_var("mini_mode", "skip"))
			Game.set_var("mini_mode", "always" if cur == "skip" else "skip")
			_btn_mode.text = _mode_label()
			Game.sfx.play("click")
		)
		vb.add_child(_btn_mode)

		_btn_sound = UITheme.make_button(_sound_label(), Game.sprites, UITheme.UI, Vector2(360, 48))
		_btn_sound.pressed.connect(func() -> void:
			var nxt_m: bool = not bool(Game.get_var("sound_muted", false))
			Game.set_var("sound_muted", nxt_m)
			Game.sfx.set_muted(nxt_m)
			_btn_sound.text = _sound_label()
			Game.sfx.play("click")
		)
		vb.add_child(_btn_sound)

		_btn_screen = UITheme.make_button(_screen_label(), Game.sprites, UITheme.UI, Vector2(360, 48))
		_btn_screen.pressed.connect(func() -> void:
			Game.toggle_fullscreen()
			_btn_screen.text = _screen_label()
			Game.sfx.play("click")
		)
		vb.add_child(_btn_screen)

		var b_save: Button = UITheme.make_button("Simpan (F5)", Game.sprites, UITheme.UI, Vector2(360, 48))
		b_save.pressed.connect(func() -> void:
			Game.sfx.play("click")
			save_requested.emit()
		)
		vb.add_child(b_save)

		var b_title: Button = UITheme.make_button("Simpan & ke judul", Game.sprites, UITheme.UI, Vector2(360, 48))
		b_title.pressed.connect(func() -> void:
			Game.sfx.play("click")
			quit_to_title_requested.emit()
		)
		vb.add_child(b_title)

		var hint: Label = UITheme.make_label("G: Tas · B: Bibit · L: Lahan · T: Teknik · F5: Simpan", UITheme.SMALL, UITheme.CREAM, true)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(hint)

	func _relayout() -> void:
		UITheme.fit_centered_panel(_panel, get_viewport().get_visible_rect().size, 460.0, 520.0)

	func open() -> void:
		if _btn_mode != null:
			_btn_mode.text = _mode_label()
		if _btn_sound != null:
			_btn_sound.text = _sound_label()
		if _btn_screen != null:
			_btn_screen.text = _screen_label()
		_relayout()
		is_open = true
		visible = true

	func close() -> void:
		is_open = false
		visible = false

	func _unhandled_input(event: InputEvent) -> void:
		if not is_open:
			return
		if event.is_action_pressed("cancel"):
			get_viewport().set_input_as_handled()
			close()
			resume_requested.emit()


class InventoryOverlay extends CanvasLayer:
	signal closed

	const COLS: int = 6
	const ROWS: int = 3
	const CELL: float = 68.0
	const HB_CELL: float = 64.0

	var is_open: bool = false
	var _root: Control
	var _panel: PanelContainer
	var _grid: GridContainer
	var _hotbar_row: HBoxContainer
	var _gold_lbl: Label
	var _status_lbl: Label
	var _btn_equip: Button
	var _btn_unequip: Button
	var _tooltip_panel: PanelContainer
	var _tt_title: Label
	var _tt_body: Label
	var _inv_ref: ItemSystem.Inventory = null
	var _slot_items: Array[Dictionary] = []
	var _hotbar_slot_panels: Array[Dictionary] = []
	var _selected_bag_item: String = ""
	var _selected_hotbar_idx: int = -1
	var _status_msg: String = ""
	var _status_col: Color = UITheme.INK_DIM
	var _category: String = "all"
	var _cat_btns: Array[Button] = []

	func _ready() -> void:
		layer = 25
		visible = false
		_root = Control.new()
		_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_root)

		var dim := ColorRect.new()
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.color = Color(0.03, 0.02, 0.05, 0.54)
		_root.add_child(dim)

		_panel = UITheme.make_panel(Game.sprites, "paper", 18)
		_root.add_child(_panel)
		get_viewport().size_changed.connect(_relayout)
		_relayout()

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 8)
		_panel.add_child(vb)

		var header := HBoxContainer.new()
		vb.add_child(header)
		header.add_child(UITheme.make_label("Tas", UITheme.BODY, UITheme.INK, false))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(spacer)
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

		var cat_row := HBoxContainer.new()
		cat_row.add_theme_constant_override("separation", 8)
		cat_row.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_child(cat_row)
		_cat_btns.clear()
		for cpair in [["all", "Semua"], ["seed", "Benih"], ["seedling", "Bibit Pindah"], ["other", "Hasil & Sarana"]]:
			var cb: Button = UITheme.make_button(str(cpair[1]), Game.sprites, UITheme.SMALL, Vector2(150, 34))
			var cap_cat: String = str(cpair[0])
			cb.pressed.connect(func() -> void:
				_category = cap_cat
				Game.sfx.play("click")
				_rebuild()
			)
			cat_row.add_child(cb)
			_cat_btns.append(cb)

		var div := ColorRect.new()
		div.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.5)
		div.custom_minimum_size = Vector2(0, 2)
		vb.add_child(div)

		var grid_scroll := ScrollContainer.new()
		grid_scroll.custom_minimum_size = Vector2(0, 232)
		grid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		grid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		vb.add_child(grid_scroll)

		var grid_center := CenterContainer.new()
		grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_scroll.add_child(grid_center)

		_grid = GridContainer.new()
		_grid.columns = COLS
		_grid.add_theme_constant_override("h_separation", 8)
		_grid.add_theme_constant_override("v_separation", 8)
		grid_center.add_child(_grid)

		var hb_div := ColorRect.new()
		hb_div.color = Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.35)
		hb_div.custom_minimum_size = Vector2(0, 2)
		vb.add_child(hb_div)

		var hb_title: Label = UITheme.make_label("Hotbar (1–2 tetap, 3–7 bisa diatur)", UITheme.SMALL, UITheme.INK, false)
		hb_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(hb_title)

		_hotbar_row = HBoxContainer.new()
		_hotbar_row.add_theme_constant_override("separation", 6)
		_hotbar_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		vb.add_child(_hotbar_row)

		_status_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.INK_DIM, false)
		_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(_status_lbl)

		var footer := HBoxContainer.new()
		footer.add_theme_constant_override("separation", 10)
		footer.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_child(footer)

		_btn_equip = UITheme.make_button("Pasang", Game.sprites, UITheme.SMALL, Vector2(140, 42))
		_btn_equip.pressed.connect(_on_quick_equip_pressed)
		footer.add_child(_btn_equip)

		_btn_unequip = UITheme.make_button("Lepas", Game.sprites, UITheme.SMALL, Vector2(140, 42))
		_btn_unequip.pressed.connect(_on_unequip_pressed)
		footer.add_child(_btn_unequip)

		var btn_close: Button = UITheme.make_button("Tutup", Game.sprites, UITheme.SMALL, Vector2(130, 42))
		btn_close.pressed.connect(func() -> void: close())
		footer.add_child(btn_close)

		_tooltip_panel = UITheme.make_panel(Game.sprites, "paper", 14)
		_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tooltip_panel.visible = false
		_root.add_child(_tooltip_panel)
		var tvb := VBoxContainer.new()
		tvb.add_theme_constant_override("separation", 6)
		_tooltip_panel.add_child(tvb)
		_tt_title = UITheme.make_label("", UITheme.UI, UITheme.INK, false)
		tvb.add_child(_tt_title)
		_tt_body = UITheme.make_label("", UITheme.SMALL, UITheme.INK_DIM, false)
		_tt_body.custom_minimum_size = Vector2(260, 0)
		_tt_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tvb.add_child(_tt_body)

	func _relayout() -> void:
		UITheme.fit_centered_panel(_panel, get_viewport().get_visible_rect().size, 740.0, 580.0)

	func open(inv: ItemSystem.Inventory) -> void:
		var focused: Control = get_viewport().gui_get_focus_owner()
		if focused != null:
			focused.release_focus()
		_inv_ref = inv
		_selected_bag_item = ""
		_selected_hotbar_idx = -1
		_set_status("Klik item lalu pilih slot 3–7, atau klik kanan untuk pasang cepat.", UITheme.INK_DIM)
		_relayout()
		_rebuild()
		is_open = true
		visible = true

	func close() -> void:
		is_open = false
		visible = false
		_tooltip_panel.visible = false
		closed.emit()

	func _set_status(msg: String, col: Color) -> void:
		_status_msg = msg
		_status_col = col
		if _status_lbl != null:
			_status_lbl.text = msg
			_status_lbl.add_theme_color_override("font_color", col)

	func _on_quick_equip_pressed() -> void:
		if _selected_bag_item.is_empty():
			return
		_do_quick_equip(_selected_bag_item)

	func _do_quick_equip(item_id: String) -> void:
		var r: int = Game.quick_equip_to_hotbar(item_id)
		var nm: String = Game.items.item_name(item_id)
		if r == -2:
			Game.sfx.play("error")
			_set_status("%s tidak bisa dipasang di hotbar." % nm, Color(0.68, 0.22, 0.16))
		elif r == -1:
			Game.sfx.play("error")
			_set_status("Hotbar penuh. Pilih slot 3–7 untuk mengganti atau lepas satu slot.", Color(0.68, 0.22, 0.16))
		else:
			Game.sfx.play("click")
			_set_status("%s dipasang di slot %d." % [nm, r + 3], Color(0.16, 0.45, 0.24))
			_selected_bag_item = ""
			_selected_hotbar_idx = r
			_rebuild()

	func _on_unequip_pressed() -> void:
		if _selected_hotbar_idx < 0:
			return
		var slots: Array[String] = Game.hotbar_slots()
		if slots[_selected_hotbar_idx].is_empty():
			return
		var prev_nm: String = Game.items.item_name(slots[_selected_hotbar_idx])
		Game.clear_hotbar_slot(_selected_hotbar_idx)
		Game.sfx.play("click")
		_set_status("%s dilepas dari slot %d." % [prev_nm, _selected_hotbar_idx + 3], Color(0.16, 0.45, 0.24))
		_rebuild()

	func _on_bag_slot_click(item: Dictionary, button: int) -> void:
		var item_id: String = str(item["id"])
		if not Game.items.is_equippable(item_id):
			Game.sfx.play("error")
			_set_status("Hasil panen tidak bisa dipasang di hotbar — jual ke Pak Darto.", Color(0.68, 0.22, 0.16))
			return
		if button == MOUSE_BUTTON_RIGHT:
			_do_quick_equip(item_id)
			return
		if button == MOUSE_BUTTON_LEFT:
			if _selected_hotbar_idx >= 0:
				Game.set_hotbar_slot(_selected_hotbar_idx, item_id)
				Game.sfx.play("click")
				_set_status("'%s' dipasang ke Hotbar slot %d." % [Game.items.item_name(item_id), _selected_hotbar_idx + 3], Color(0.16, 0.45, 0.24))
				_selected_bag_item = ""
				_selected_hotbar_idx = -1
				_rebuild()
				return
			if _selected_bag_item == item_id:
				_selected_bag_item = ""
				_set_status("Pilihan dibatalkan.", UITheme.INK_DIM)
			else:
				_selected_bag_item = item_id
				Game.sfx.play("click")
				_set_status("Dipilih: %s — pilih slot Hotbar 3–7 (atau tekan tombol 3–7) untuk memasang." % Game.items.item_name(item_id), Color(0.18, 0.36, 0.56))
			_rebuild()

	func _on_hotbar_slot_click(custom_idx: int, button: int) -> void:
		var slots: Array[String] = Game.hotbar_slots()
		if button == MOUSE_BUTTON_RIGHT:
			if not slots[custom_idx].is_empty():
				var prev_nm: String = Game.items.item_name(slots[custom_idx])
				Game.clear_hotbar_slot(custom_idx)
				Game.sfx.play("click")
				_set_status("'%s' dilepas dari Hotbar slot %d." % [prev_nm, custom_idx + 3], Color(0.16, 0.45, 0.24))
				_rebuild()
			return
		if button == MOUSE_BUTTON_LEFT:
			if not _selected_bag_item.is_empty():
				var nm: String = Game.items.item_name(_selected_bag_item)
				Game.set_hotbar_slot(custom_idx, _selected_bag_item)
				Game.sfx.play("click")
				_set_status("'%s' dipasang ke Hotbar slot %d." % [nm, custom_idx + 3], Color(0.16, 0.45, 0.24))
				_selected_bag_item = ""
				_selected_hotbar_idx = -1
				_rebuild()
				return
			if _selected_hotbar_idx >= 0 and _selected_hotbar_idx != custom_idx:
				var a_id: String = slots[_selected_hotbar_idx]
				var b_id: String = slots[custom_idx]
				if not a_id.is_empty():
					Game.set_hotbar_slot(custom_idx, a_id)
				elif not b_id.is_empty():
					Game.set_hotbar_slot(_selected_hotbar_idx, b_id)
				Game.sfx.play("click")
				_set_status("Slot %d dan %d ditukar." % [_selected_hotbar_idx + 3, custom_idx + 3], Color(0.16, 0.45, 0.24))
				_selected_hotbar_idx = -1
				_rebuild()
				return
			_selected_hotbar_idx = -1 if _selected_hotbar_idx == custom_idx else custom_idx
			Game.sfx.play("click")
			if _selected_hotbar_idx >= 0:
				var cur_s: String = slots[_selected_hotbar_idx]
				if cur_s.is_empty():
					_set_status("Slot %d dipilih — klik item di Tas untuk memasang." % (_selected_hotbar_idx + 3), Color(0.18, 0.36, 0.56))
				else:
					_set_status("Slot %d (%s) dipilih — klik item Tas untuk ganti, slot lain untuk tukar, atau Lepas Slot." % [_selected_hotbar_idx + 3, Game.items.item_name(cur_s)], Color(0.18, 0.36, 0.56))
			else:
				_set_status("Pilihan slot dibatalkan.", UITheme.INK_DIM)
			_rebuild()

	func _rebuild() -> void:
		for c in _grid.get_children():
			c.queue_free()
		for c in _hotbar_row.get_children():
			c.queue_free()
		_slot_items.clear()
		_hotbar_slot_panels.clear()
		if _inv_ref == null:
			return
		var cat_keys := ["all", "seed", "seedling", "other"]
		for ci in range(_cat_btns.size()):
			var active_c: bool = (_category == cat_keys[ci])
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.28, 0.54, 0.24) if active_c else Color(0.36, 0.25, 0.16)
			sb.border_color = UITheme.GOLD if active_c else Color(0.56, 0.42, 0.28)
			sb.set_border_width_all(2)
			sb.set_content_margin_all(4)
			sb.set_corner_radius_all(6)
			_cat_btns[ci].add_theme_stylebox_override("normal", sb)
			_cat_btns[ci].add_theme_stylebox_override("hover", sb)
			_cat_btns[ci].add_theme_color_override("font_color", UITheme.GOLD if active_c else UITheme.CREAM)
		_gold_lbl.text = Game.fmt_num(_inv_ref.gold())
		var all_items: Array[Dictionary] = _inv_ref.db.bag_defs_by_category(_category)
		var slot_total: int = maxi(COLS * ROWS, ceili(float(all_items.size()) / float(COLS)) * COLS)
		var equipped_slots: Array[String] = Game.hotbar_slots()
		for idx in range(slot_total):
			var sp := PanelContainer.new()
			sp.custom_minimum_size = Vector2(CELL, CELL)
			var has_item_here: bool = idx < all_items.size()
			var item: Dictionary = all_items[idx] if has_item_here else {}
			var item_id: String = str(item.get("id", ""))
			var is_sel_bag: bool = has_item_here and (item_id == _selected_bag_item)
			sp.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if is_sel_bag else "ui_slot", Game.sprites, 6))
			_grid.add_child(sp)
			if not has_item_here:
				continue
			sp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var cap_item: Dictionary = item
			sp.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed and (ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT):
					_on_bag_slot_click(cap_item, ev.button_index)
			)
			var count: int = _inv_ref.count(item_id)
			var ikind: String = str(item.get("kind", ""))
			var se: Dictionary = Game.seeds.get_entry_for_item(item_id) if ((ikind == "seed" or ikind == "seedling") and Game.seeds != null) else {}
			var vcol: Color = se.get("color", Color.WHITE) if not se.is_empty() else Color.WHITE
			var holder := Control.new()
			holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sp.add_child(holder)

			var ic := TextureRect.new()
			ic.texture = Game.sprites.get_tex(item["icon"])
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.size = Vector2(42, 42)
			ic.position = Vector2(7, 7)
			ic.modulate = vcol if count > 0 else Color(vcol.r, vcol.g, vcol.b, 0.35)
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(ic)

			if not se.is_empty():
				var g_txt: String = ("P" + str(se["grade"])) if ikind == "seedling" else str(se["grade"])
				var glbl: Label = UITheme.make_label(g_txt, UITheme.SMALL, UITheme.LEAF if ikind == "seedling" else vcol, true)
				glbl.position = Vector2(2, -2)
				glbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				holder.add_child(glbl)

			var hb_pos: int = equipped_slots.find(item_id)
			if hb_pos != -1:
				var hblbl: Label = UITheme.make_label("H%d" % (hb_pos + 3), UITheme.SMALL, UITheme.GOLD, true)
				hblbl.position = Vector2(28, -2)
				hblbl.size = Vector2(28, 16)
				hblbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				hblbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				holder.add_child(hblbl)

			if count > 0:
				var clbl: Label = UITheme.make_label(str(count), UITheme.SMALL, UITheme.CREAM, true)
				clbl.position = Vector2(20, 34)
				clbl.size = Vector2(34, 18)
				clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				holder.add_child(clbl)
			_slot_items.append({"panel": sp, "item": item})

		# Build Hotbar Dock (Slots 1-2 tetap, 3-7 bisa diatur)
		var fixed_tools := [
			{"label": "Cangkul", "icon": "icon_hoe", "key": "1"},
			{"label": "Penyiram", "icon": "icon_can", "key": "2"},
		]
		for ft in fixed_tools:
			var fp := PanelContainer.new()
			fp.custom_minimum_size = Vector2(HB_CELL, HB_CELL)
			fp.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot", Game.sprites, 6))
			fp.modulate = Color(0.88, 0.85, 0.80, 0.92)
			_hotbar_row.add_child(fp)
			var fholder := Control.new()
			fholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fp.add_child(fholder)
			var fic := TextureRect.new()
			fic.texture = Game.sprites.get_tex(str(ft["icon"]))
			fic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			fic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fic.size = Vector2(38, 38)
			fic.position = Vector2(7, 7)
			fic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fholder.add_child(fic)
			var fkey: Label = UITheme.make_label(str(ft["key"]), UITheme.SMALL, UITheme.DIM, true)
			fkey.position = Vector2(1, -2)
			fkey.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fholder.add_child(fkey)
			var flbl: Label = UITheme.make_label("T", UITheme.SMALL, UITheme.DIM, true)
			flbl.position = Vector2(34, -2)
			flbl.size = Vector2(18, 16)
			flbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			flbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fholder.add_child(flbl)

		for ci in range(Game.HOTBAR_CUSTOM_COUNT):
			var sid: String = equipped_slots[ci]
			var is_sel_hb: bool = (ci == _selected_hotbar_idx)
			var hp := PanelContainer.new()
			hp.custom_minimum_size = Vector2(HB_CELL, HB_CELL)
			hp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			hp.add_theme_stylebox_override("panel", UITheme.make_stylebox("ui_slot_sel" if is_sel_hb else "ui_slot", Game.sprites, 6))
			var cap_ci: int = ci
			hp.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed and (ev.button_index == MOUSE_BUTTON_LEFT or ev.button_index == MOUSE_BUTTON_RIGHT):
					_on_hotbar_slot_click(cap_ci, ev.button_index)
			)
			_hotbar_row.add_child(hp)

			var hholder := Control.new()
			hholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hp.add_child(hholder)

			var hkey: Label = UITheme.make_label(str(ci + 3), UITheme.SMALL, UITheme.GOLD if is_sel_hb else UITheme.DIM, true)
			hkey.position = Vector2(1, -2)
			hkey.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hholder.add_child(hkey)

			if sid.is_empty():
				var plus_lbl: Label = UITheme.make_label("+", UITheme.UI, Color(0.75, 0.70, 0.62, 0.55), true)
				plus_lbl.position = Vector2(18, 10)
				plus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hholder.add_child(plus_lbl)
			else:
				var hdef: Dictionary = Game.items.get_item(sid)
				var hcnt: int = _inv_ref.count(sid)
				var hkind: String = str(hdef.get("kind", ""))
				var hse: Dictionary = Game.seeds.get_entry_for_item(sid) if ((hkind == "seed" or hkind == "seedling") and Game.seeds != null) else {}
				var hcol: Color = hse.get("color", Color.WHITE) if not hse.is_empty() else Color.WHITE
				var hic := TextureRect.new()
				hic.texture = Game.sprites.get_tex(str(hdef.get("icon", "icon_fertilizer")))
				hic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				hic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				hic.size = Vector2(38, 38)
				hic.position = Vector2(7, 7)
				hic.modulate = hcol if hcnt > 0 else Color(hcol.r, hcol.g, hcol.b, 0.4)
				hic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hholder.add_child(hic)
				if not hse.is_empty():
					var hg_txt: String = ("P" + str(hse["grade"])) if hkind == "seedling" else str(hse["grade"])
					var hglbl: Label = UITheme.make_label(hg_txt, UITheme.SMALL, UITheme.LEAF if hkind == "seedling" else hcol, true)
					hglbl.position = Vector2(24, -2)
					hglbl.size = Vector2(26, 16)
					hglbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
					hglbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
					hholder.add_child(hglbl)
				var hclbl: Label = UITheme.make_label(str(hcnt), UITheme.SMALL, UITheme.CREAM if hcnt > 0 else UITheme.BERRY, true)
				hclbl.position = Vector2(20, 32)
				hclbl.size = Vector2(30, 16)
				hclbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				hclbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				hholder.add_child(hclbl)
			_hotbar_slot_panels.append({"panel": hp, "idx": ci, "id": sid})

		_btn_equip.disabled = _selected_bag_item.is_empty()
		_btn_unequip.disabled = (_selected_hotbar_idx < 0 or equipped_slots[_selected_hotbar_idx].is_empty())
		if not _status_msg.is_empty():
			_status_lbl.text = _status_msg
			_status_lbl.add_theme_color_override("font_color", _status_col)

	func _process(_dt: float) -> void:
		if not is_open or _inv_ref == null:
			return
		var mp: Vector2 = _root.get_local_mouse_position()
		for entry in _slot_items:
			var p: Control = entry["panel"]
			if p.get_global_rect().has_point(mp):
				var item: Dictionary = entry["item"]
				var body: String = str(item["desc"])
				var ek: String = str(item["kind"])
				if ek == "produce":
					var bd: Dictionary = _inv_ref.breakdown(item["id"])
					var star_parts: Array[String] = []
					for s in [1, 2, 3]:
						var n: int = int(bd[s])
						if n > 0:
							star_parts.append("%d* x%d" % [s, n])
					if not star_parts.is_empty():
						body += "\n\nMutu: " + ", ".join(star_parts)
					body += "\nJual dasar: %d keping" % int(item["sell"])
				elif ek == "seedling":
					var se_l: Dictionary = Game.seeds.get_entry_for_item(str(item["id"])) if Game.seeds != null else {}
					if not se_l.is_empty():
						body += "\n\nKlasifikasi: %s\nVariasi: %s (Grade %s)\nMutu: %s (%d) | Hasil: %s/petak\nMulai di Tahap 1 saat ditanam pindah." % [
							str(se_l["classification_name"]),
							str(se_l["variety_name"]),
							str(se_l["grade"]),
							str(se_l["quality_label"]),
							int(se_l["quality_score"]),
							Game.seeds.yield_label(str(se_l["variety_id"])),
						]
				else:
					var se: Dictionary = Game.seeds.get_entry(str(item["id"])) if Game.seeds != null else {}
					if not se.is_empty():
						var fresh: float = Game.storage.freshness_of(str(item["id"])) if Game.storage != null else 100.0
						body += "\n\nKlasifikasi: %s\nVariasi: %s (Grade %s)\nMutu: %s (%d) | %s\nKecambah: %d%% (segar %d%%)\nHasil: %s/petak | Air: %d (%s)\nNutrisi: Lv.%d (min %d%%)\nTahan H:%d%% | P:%d%%\nHarga beli: %d keping" % [
							str(se["classification_name"]),
							str(se["variety_name"]),
							str(se["grade"]),
							str(se["quality_label"]),
							int(se["quality_score"]),
							Game.seeds.quality_effect_label(str(se["variety_id"])),
							roundi(float(se["germination_rate"]) * 100.0),
							roundi(fresh),
							Game.seeds.yield_label(str(se["variety_id"])),
							int(se["water_need"]),
							str(se["water_label"]),
							int(se["nutrient_need"]),
							int(se["min_fertility"]),
							roundi(float(se["pest_resistance"]) * 100.0),
							roundi(float(se["disease_resistance"]) * 100.0),
							int(item["buy"]),
						]
					else:
						body += "\n\nBeli: %d keping" % int(item["buy"])
				_tt_title.text = item["name"]
				_tt_body.text = body
				_tooltip_panel.visible = true
				_tooltip_panel.reset_size()
				var vp: Vector2 = _root.size
				var pos: Vector2 = mp + Vector2(20, 20)
				if pos.x + _tooltip_panel.size.x > vp.x - 10.0:
					pos.x = mp.x - _tooltip_panel.size.x - 12.0
				if pos.y + _tooltip_panel.size.y > vp.y - 10.0:
					pos.y = mp.y - _tooltip_panel.size.y - 12.0
				_tooltip_panel.position = pos
				return
		_tooltip_panel.visible = false

	func _unhandled_input(event: InputEvent) -> void:
		if not is_open:
			return
		if event is InputEventKey and event.pressed and not event.echo and not _selected_bag_item.is_empty():
			if event.keycode >= KEY_3 and event.keycode <= KEY_7:
				get_viewport().set_input_as_handled()
				var ci: int = event.keycode - KEY_3
				var nm: String = Game.items.item_name(_selected_bag_item)
				Game.set_hotbar_slot(ci, _selected_bag_item)
				Game.sfx.play("click")
				_set_status("'%s' dipasang ke Hotbar slot %d." % [nm, ci + 3], Color(0.16, 0.45, 0.24))
				_selected_bag_item = ""
				_selected_hotbar_idx = -1
				_rebuild()
				return
		if event.is_action_pressed("cancel"):
			get_viewport().set_input_as_handled()
			close()
