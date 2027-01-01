class_name TrackerCompass
extends CanvasLayer
## Plakat kiri-atas (beat cerita aktif, misi aktif, pengingat cicilan, pin aktif),
## Mini-Map interaktif berkabut (Fog of War), dan kompas penunjuk arah 8-arah.

signal minimap_clicked()

const MINIMAP_SIZE: float = 124.0
const MINIMAP_RADIUS: int = 16
const MINIMAP_REDRAW_INTERVAL: float = 0.12
const PIN_COLOR: Color = Color(1.0, 0.42, 0.32, 1.0)
const STORY_COLOR: Color = Color(1.0, 0.84, 0.30, 1.0)

var _root: Control
var _top_left_vb: VBoxContainer
var _tracker_panel: PanelContainer
var _tracker_vb: VBoxContainer
var _minimap_panel: PanelContainer
var _minimap_draw: _MiniMapDraw
var _minimap_footer: Label
var _marker_rect: TextureRect
var _marker_tag: PanelContainer
var _marker_tag_lbl: Label
var _arrow_rect: TextureRect
var _dir_pill: PanelContainer
var _dist_lbl: Label
var _time: float = 0.0
var _mm_timer: float = 99.0
var _last_key: String = ""
var _map_ctx: Dictionary = {}


func _ready() -> void:
	layer = 12
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_top_left_vb = VBoxContainer.new()
	_top_left_vb.position = Vector2(20, 18)
	_top_left_vb.add_theme_constant_override("separation", 8)
	_top_left_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_top_left_vb)

	_tracker_panel = UITheme.make_panel(Game.sprites, "wood", 12)
	_tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.visible = false
	_top_left_vb.add_child(_tracker_panel)

	_tracker_vb = VBoxContainer.new()
	_tracker_vb.add_theme_constant_override("separation", 4)
	_tracker_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.add_child(_tracker_vb)

	# Mini-Map berkabut di bawah plakat tracker
	_minimap_panel = UITheme.make_panel(Game.sprites, "wood", 6)
	_minimap_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_minimap_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_minimap_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_minimap_panel.visible = false
	_minimap_panel.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			_minimap_panel.accept_event()
			minimap_clicked.emit()
	)
	_top_left_vb.add_child(_minimap_panel)

	var mm_vb := VBoxContainer.new()
	mm_vb.add_theme_constant_override("separation", 3)
	mm_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_panel.add_child(mm_vb)

	_minimap_draw = _MiniMapDraw.new()
	_minimap_draw.compass = self
	_minimap_draw.custom_minimum_size = Vector2(MINIMAP_SIZE, MINIMAP_SIZE)
	_minimap_draw.clip_contents = true
	_minimap_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_vb.add_child(_minimap_draw)

	_minimap_footer = UITheme.make_label("[M] Peta", UITheme.SMALL, UITheme.GOLD, true)
	_minimap_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_minimap_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_vb.add_child(_minimap_footer)

	_marker_rect = TextureRect.new()
	_marker_rect.texture = Game.sprites.get_tex("ui_marker")
	_marker_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_marker_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_marker_rect.size = Vector2(30, 36)
	_marker_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_rect.visible = false
	_root.add_child(_marker_rect)

	_marker_tag = PanelContainer.new()
	_marker_tag.add_theme_stylebox_override("panel", _make_pill_style())
	_marker_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_tag.visible = false
	_root.add_child(_marker_tag)
	_marker_tag_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.GOLD, true)
	_marker_tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_marker_tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_tag.add_child(_marker_tag_lbl)

	_arrow_rect = TextureRect.new()
	_arrow_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arrow_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arrow_rect.size = Vector2(36, 36)
	_arrow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_rect.visible = false
	_root.add_child(_arrow_rect)

	_dir_pill = PanelContainer.new()
	_dir_pill.add_theme_stylebox_override("panel", _make_pill_style())
	_dir_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dir_pill.visible = false
	_root.add_child(_dir_pill)

	_dist_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.GOLD, true)
	_dist_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dist_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dir_pill.add_child(_dist_lbl)


func _make_pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.06, 0.04, 0.78)
	sb.border_color = Color(0.66, 0.50, 0.28, 0.65)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	return sb


func is_mouse_over_ui(screen_pos: Vector2) -> bool:
	if _minimap_panel != null and _minimap_panel.visible and _minimap_panel.get_global_rect().has_point(screen_pos):
		return true
	return false


func refresh(
	dt: float,
	show_ui: bool,
	target_screen: Vector2,
	has_target: bool,
	steps: int,
	target_label: String = "",
	cardinal: String = "",
	is_pin: bool = false,
	map_ctx: Dictionary = {}
) -> void:
	_time += dt
	_map_ctx = map_ctx
	if not show_ui:
		_tracker_panel.visible = false
		_minimap_panel.visible = false
		_marker_rect.visible = false
		_marker_tag.visible = false
		_arrow_rect.visible = false
		_dir_pill.visible = false
		return

	_update_tracker_lines(steps, cardinal)

	var has_mm: bool = map_ctx.has("map_data") and map_ctx.has("player") and Game.exploration != null
	_minimap_panel.visible = has_mm
	if has_mm:
		_mm_timer += dt
		if _mm_timer >= MINIMAP_REDRAW_INTERVAL:
			_mm_timer = 0.0
			_minimap_draw.queue_redraw()
		var short_dir: String = ""
		if has_target and not cardinal.is_empty():
			var md: MapData = map_ctx["map_data"]
			var pl: PlayerEntity = map_ctx["player"]
			var tgt_t: Variant = map_ctx.get("target_tile", null)
			if tgt_t is Vector2i:
				short_dir = MapExploration.cardinal_short(Vector2(pl.gx, pl.gy), Vector2(float(tgt_t.x), float(tgt_t.y)))
			var r_short: String = "[M] Peta"
			if not short_dir.is_empty():
				r_short = "%s · %d lkg · [M]" % [short_dir, steps]
			elif md is ChunkWorld:
				var ch_cur: Dictionary = (md as ChunkWorld).chunk_at(roundi(pl.gx), roundi(pl.gy))
				if not ch_cur.is_empty():
					r_short = "%s · [M]" % str(ch_cur.get("name", "Peta"))
			_minimap_footer.text = r_short
		else:
			_minimap_footer.text = "[M] Peta"

	if not has_target:
		_marker_rect.visible = false
		_marker_tag.visible = false
		_arrow_rect.visible = false
		_dir_pill.visible = false
		return

	var accent: Color = PIN_COLOR if is_pin else UITheme.GOLD
	var vp: Vector2 = _root.size
	if vp.x < 10.0:
		vp = Vector2(1280, 720)
	if target_screen.x > 60.0 and target_screen.x < vp.x - 60.0 and target_screen.y > 96.0 and target_screen.y < vp.y - 140.0:
		var bob: float = absf(sin(_time * 3.2)) * 10.0
		_marker_rect.modulate = PIN_COLOR if is_pin else Color.WHITE
		_marker_rect.position = Vector2(target_screen.x - 15.0, target_screen.y - 42.0 - bob)
		_marker_rect.visible = true
		_arrow_rect.visible = false
		_dir_pill.visible = false
		if not target_label.is_empty():
			_marker_tag_lbl.text = target_label
			_marker_tag_lbl.add_theme_color_override("font_color", accent)
			_marker_tag.visible = true
			_marker_tag.reset_size()
			var tx_p: float = clampf(target_screen.x - _marker_tag.size.x * 0.5, 10.0, vp.x - _marker_tag.size.x - 10.0)
			var ty_p: float = clampf(_marker_rect.position.y - _marker_tag.size.y - 4.0, 10.0, vp.y - _marker_tag.size.y - 10.0)
			_marker_tag.position = Vector2(tx_p, ty_p)
		else:
			_marker_tag.visible = false
	else:
		_marker_rect.visible = false
		_marker_tag.visible = false
		var center: Vector2 = vp * 0.5
		var d: Vector2 = target_screen - center
		var kx: float = (center.x - 74.0) / maxf(absf(d.x), 0.001)
		var ky: float = (center.y - 150.0) / maxf(absf(d.y), 0.001)
		var k: float = minf(kx, ky)
		var edge: Vector2 = center + d * k
		var idx: int = posmod(roundi(rad_to_deg(atan2(d.y, d.x)) / 45.0), 8)
		var pulse: float = 36.0 + 3.0 * sin(_time * 5.0)
		_arrow_rect.texture = Game.sprites.get_tex("ui_arrow_%d" % idx)
		_arrow_rect.modulate = PIN_COLOR if is_pin else Color.WHITE
		_arrow_rect.size = Vector2(pulse, pulse)
		_arrow_rect.position = edge - _arrow_rect.size * 0.5
		_arrow_rect.visible = true

		if not target_label.is_empty() and not cardinal.is_empty():
			_dist_lbl.text = "%s\n%s · %d langkah" % [target_label, cardinal, steps]
		elif not cardinal.is_empty():
			_dist_lbl.text = "%s · %d langkah" % [cardinal, steps]
		else:
			_dist_lbl.text = "%d langkah" % steps
		_dist_lbl.add_theme_color_override("font_color", accent)
		_dir_pill.visible = true
		_dir_pill.reset_size()
		var pw: float = _dir_pill.size.x
		var ph: float = _dir_pill.size.y
		var px_p: float = clampf(edge.x - pw * 0.5, 12.0, vp.x - pw - 12.0)
		var py_p: float = clampf(edge.y + 22.0, 12.0, vp.y - ph - 12.0)
		if edge.y > vp.y - 180.0:
			py_p = clampf(edge.y - ph - 24.0, 12.0, vp.y - ph - 12.0)
		_dir_pill.position = Vector2(px_p, py_p)


func _update_tracker_lines(pin_steps: int = 0, pin_cardinal: String = "") -> void:
	var lines: Array = []   # [text, Color, star_icon]
	var wp: Dictionary = Game.get_waypoint()
	if not wp.is_empty():
		var w_lbl: String = str(wp.get("label", "Pin"))
		var w_info: String = ("Pin: %s (%s · %d lkg)" % [w_lbl, pin_cardinal, pin_steps]) if not pin_cardinal.is_empty() else ("Pin: %s" % w_lbl)
		lines.append([w_info, Color(1.0, 0.68, 0.60), false])
	var beat: Dictionary = Game.storyline.current()
	if not beat.is_empty():
		lines.append([str(beat["text"]), UITheme.GOLD, true])
	var active_q: Array[Dictionary] = Game.quests.active()
	if not active_q.is_empty():
		var best: Dictionary = active_q[0]["def"]
		for item in active_q:
			if int(item["def"]["chapter"]) < int(best["chapter"]):
				best = item["def"]
		var objs: Array = best["objectives"]
		var pick_i: int = 0
		for k in range(objs.size()):
			var pr_k: Vector2i = Game.quests.progress(best, k)
			if pr_k.x < pr_k.y:
				pick_i = k
				break
		var pr: Vector2i = Game.quests.progress(best, pick_i)
		lines.append(["[Q] %s   %s/%s" % [str(best["title"]), Game.fmt_num(pr.x), Game.fmt_num(pr.y)], UITheme.CREAM, false])
	var days_v: int = DebtSystem.days_until_visit(Game.clock.day)
	if not Game.debt.is_free() and Game.debt.season_left() > 0 and days_v <= 3:
		lines.append(["Cicilan kurang %s | penagih %d hari lagi" % [Game.fmt_num(Game.debt.season_left()), days_v], UITheme.BERRY, false])

	var key: String = str(lines)
	if key == _last_key:
		return
	_last_key = key
	for c in _tracker_vb.get_children():
		c.queue_free()
	_tracker_panel.visible = not lines.is_empty()
	var vp_x: float = _root.size.x if _root.size.x > 100.0 else 1280.0
	var max_w: float = clampf(vp_x - 420.0, 220.0, 420.0)
	for entry in lines:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if bool(entry[2]):
			var st := TextureRect.new()
			st.texture = Game.sprites.get_tex("ui_star")
			st.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st.custom_minimum_size = Vector2(22, 22)
			st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(st)
		var lbl: Label = UITheme.make_label(str(entry[0]), UITheme.SMALL, entry[1], true)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(minf(max_w, 280.0), 0)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lbl)
		_tracker_vb.add_child(hb)
	_tracker_panel.custom_minimum_size = Vector2(0, 0)
	_tracker_panel.reset_size()
	if _tracker_panel.size.x > max_w:
		_tracker_panel.size.x = max_w


class _MiniMapDraw extends Control:
	var compass: TrackerCompass

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.11, 0.11, 0.14, 1.0))
		if compass == null or Game.exploration == null:
			return
		var ctx: Dictionary = compass._map_ctx
		var md: MapData = ctx.get("map_data", null)
		var pl: PlayerEntity = ctx.get("player", null)
		if md == null or pl == null:
			return
		var farm: FarmField = ctx.get("farm", null)
		var npcs_arr: Array = ctx.get("npcs", [])
		var dry_w: bool = bool(ctx.get("dry", false))

		var px_c: int = roundi(pl.gx)
		var py_c: int = roundi(pl.gy)
		var span: float = float(MINIMAP_RADIUS * 2 + 1)
		var cell_px: float = size.x / span

		# 1. Fog of War ketat: hanya gambar ubin yang sudah dijelajahi
		for dy in range(-MINIMAP_RADIUS, MINIMAP_RADIUS + 1):
			var ty: int = py_c + dy
			for dx in range(-MINIMAP_RADIUS, MINIMAP_RADIUS + 1):
				var tx: int = px_c + dx
				if not Game.exploration.is_tile_explored(tx, ty, md):
					continue
				var k: String = md.kind_at(tx, ty)
				if k.is_empty():
					continue
				var col: Color = Color(0.28, 0.56, 0.26)
				match k:
					"path": col = Color(0.73, 0.58, 0.37)
					"sand": col = Color(0.84, 0.76, 0.52)
					"water": col = Color(0.60, 0.50, 0.34) if dry_w else Color(0.24, 0.52, 0.78)
					"farmland": col = Color(0.45, 0.31, 0.19)
					"planks": col = Color(0.58, 0.40, 0.24)
					"stone": col = Color(0.60, 0.61, 0.62)
					"paddy": col = Color(0.32, 0.55, 0.52)
				if farm != null and farm.plots.has(Vector2i(tx, ty)):
					var fp: Dictionary = farm.plots[Vector2i(tx, ty)]
					if fp.get("crop", null) != null:
						col = Color(0.95, 0.80, 0.24) if int(fp.get("stage", 0)) >= 3 else Color(0.40, 0.76, 0.28)
					elif int(fp.get("till_stage", 1)) >= 1:
						col = Color(0.34, 0.22, 0.12)
				var r := Rect2(Vector2(float(dx + MINIMAP_RADIUS) * cell_px, float(dy + MINIMAP_RADIUS) * cell_px), Vector2(cell_px + 0.4, cell_px + 0.4))
				draw_rect(r, col)

		var mid: Vector2 = size * 0.5

		# 1b. Atap bangunan ringan di area region terjelajahi
		var mm_objs: Array = []
		if md is ChunkWorld:
			for ch in (md as ChunkWorld).chunks.values():
				if str(ch.get("state", "hidden")) != "hidden":
					mm_objs.append(ch["objects"])
		else:
			mm_objs.append(md.objects)
		for lst in mm_objs:
			for o in lst:
				var def: Dictionary = o["def"]
				if str(def.get("category", "")) != "building":
					continue
				var ox_i: int = int(o["x"])
				var oy_i: int = int(o["y"])
				if not Game.exploration.is_tile_explored(ox_i, oy_i, md):
					continue
				var dx_b: float = float(ox_i) - pl.gx
				var dy_b: float = float(oy_i) - pl.gy
				if absf(dx_b) > MINIMAP_RADIUS or absf(dy_b) > MINIMAP_RADIUS:
					continue
				var sp_b: String = str(def.get("sprite", ""))
				var bc := Color(0.72, 0.30, 0.24)
				if sp_b.contains("house_blue"):
					bc = Color(0.30, 0.46, 0.74)
				elif sp_b.contains("house_green"):
					bc = Color(0.32, 0.58, 0.34)
				elif sp_b.contains("windmill"):
					bc = Color(0.84, 0.76, 0.58)
				var bp: Vector2 = mid + Vector2(dx_b * cell_px, dy_b * cell_px)
				draw_rect(Rect2(bp, Vector2(float(def["fw"]) * cell_px, float(def["fh"]) * cell_px)), bc)

		# 2. Titik landmark yang sudah ditemukan
		for lm in Game.exploration.discovered_landmarks(md):
			if not Game.exploration.is_tile_explored(int(lm["x"]), int(lm["y"]), md):
				continue
			var dxl: float = float(lm["x"]) - pl.gx
			var dyl: float = float(lm["y"]) - pl.gy
			if absf(dxl) > MINIMAP_RADIUS or absf(dyl) > MINIMAP_RADIUS:
				continue
			draw_circle(mid + Vector2(dxl * cell_px, dyl * cell_px), 2.0, Color(0.98, 0.94, 0.78))

		# 3. Warga hanya di area terjelajahi
		for n in npcs_arr:
			if not Game.exploration.is_tile_explored(roundi(n.gx), roundi(n.gy), md):
				continue
			var dxn: float = n.gx - pl.gx
			var dyn: float = n.gy - pl.gy
			if absf(dxn) > MINIMAP_RADIUS or absf(dyn) > MINIMAP_RADIUS:
				continue
			draw_circle(mid + Vector2(dxn * cell_px, dyn * cell_px), 2.1, Color(0.96, 0.48, 0.54))

		# 4. Target aktif (Pin prioritas, selain itu Tujuan Cerita)
		var tgt_tile: Variant = ctx.get("target_tile", null)
		var is_pin_t: bool = bool(ctx.get("is_pin", false))
		if tgt_tile is Vector2i:
			var tcol: Color = PIN_COLOR if is_pin_t else STORY_COLOR
			var dv := Vector2((float(tgt_tile.x) - pl.gx) * cell_px, (float(tgt_tile.y) - pl.gy) * cell_px)
			var lim: float = size.x * 0.5 - 6.0
			if absf(dv.x) <= lim and absf(dv.y) <= lim:
				draw_circle(mid + dv, 3.6, Color(0.08, 0.08, 0.10))
				draw_circle(mid + dv, 2.5, tcol)
			else:
				var kk: float = minf(lim / maxf(absf(dv.x), 0.001), lim / maxf(absf(dv.y), 0.001))
				var ep: Vector2 = mid + dv * kk
				var dn: Vector2 = dv.normalized()
				var perp := Vector2(-dn.y, dn.x)
				draw_colored_polygon(PackedVector2Array([ep + dn * 4.5, ep - dn * 3.5 + perp * 3.5, ep - dn * 3.5 - perp * 3.5]), tcol)

		# 5. Pemain di tengah
		draw_circle(mid, 3.5, Color(0.10, 0.08, 0.06))
		draw_circle(mid, 2.4, Color.WHITE)

		# 6. Penanda Utara "U" di puncak mini-map
		var font: Font = UITheme.get_font()
		draw_rect(Rect2(mid.x - 8.0, 2.0, 16.0, 13.0), Color(0.08, 0.06, 0.04, 0.72))
		draw_string(font, Vector2(mid.x - 4.0, 12.0), "U", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.86, 0.50))
