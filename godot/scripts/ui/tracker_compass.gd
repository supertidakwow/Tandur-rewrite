class_name TrackerCompass
extends CanvasLayer
## Plakat kiri-atas (beat cerita aktif, misi aktif, pengingat cicilan) dan kompas cerita.

var _root: Control
var _tracker_panel: PanelContainer
var _tracker_vb: VBoxContainer
var _marker_rect: TextureRect
var _arrow_rect: TextureRect
var _dist_lbl: Label
var _time: float = 0.0
var _last_key: String = ""


func _ready() -> void:
	layer = 12
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_tracker_panel = UITheme.make_panel(Game.sprites, "wood", 12)
	_tracker_panel.position = Vector2(20, 18)
	_tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.visible = false
	_root.add_child(_tracker_panel)

	_tracker_vb = VBoxContainer.new()
	_tracker_vb.add_theme_constant_override("separation", 4)
	_tracker_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tracker_panel.add_child(_tracker_vb)

	_marker_rect = TextureRect.new()
	_marker_rect.texture = Game.sprites.get_tex("ui_marker")
	_marker_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_marker_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_marker_rect.size = Vector2(30, 36)
	_marker_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker_rect.visible = false
	_root.add_child(_marker_rect)

	_arrow_rect = TextureRect.new()
	_arrow_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arrow_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_arrow_rect.size = Vector2(36, 36)
	_arrow_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow_rect.visible = false
	_root.add_child(_arrow_rect)

	_dist_lbl = UITheme.make_label("", UITheme.SMALL, UITheme.GOLD, true)
	_dist_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dist_lbl.visible = false
	_root.add_child(_dist_lbl)


func refresh(dt: float, show_ui: bool, target_screen: Vector2, has_target: bool, steps: int) -> void:
	_time += dt
	if not show_ui:
		_tracker_panel.visible = false
		_marker_rect.visible = false
		_arrow_rect.visible = false
		_dist_lbl.visible = false
		return

	_update_tracker_lines()
	if not has_target:
		_marker_rect.visible = false
		_arrow_rect.visible = false
		_dist_lbl.visible = false
		return

	var vp: Vector2 = _root.size
	if vp.x < 10.0:
		vp = Vector2(1280, 720)
	if target_screen.x > 60.0 and target_screen.x < vp.x - 60.0 and target_screen.y > 96.0 and target_screen.y < vp.y - 140.0:
		var bob: float = absf(sin(_time * 3.2)) * 10.0
		_marker_rect.position = Vector2(target_screen.x - 15.0, target_screen.y - 42.0 - bob)
		_marker_rect.visible = true
		_arrow_rect.visible = false
		_dist_lbl.visible = false
	else:
		_marker_rect.visible = false
		var center: Vector2 = vp * 0.5
		var d: Vector2 = target_screen - center
		var kx: float = (center.x - 70.0) / maxf(absf(d.x), 0.001)
		var ky: float = (center.y - 150.0) / maxf(absf(d.y), 0.001)
		var k: float = minf(kx, ky)
		var edge: Vector2 = center + d * k
		var idx: int = posmod(roundi(rad_to_deg(atan2(d.y, d.x)) / 45.0), 8)
		var pulse: float = 36.0 + 3.0 * sin(_time * 5.0)
		_arrow_rect.texture = Game.sprites.get_tex("ui_arrow_%d" % idx)
		_arrow_rect.size = Vector2(pulse, pulse)
		_arrow_rect.position = edge - _arrow_rect.size * 0.5
		_arrow_rect.visible = true
		_dist_lbl.text = "%d langkah" % steps
		_dist_lbl.position = Vector2(edge.x - 40.0, edge.y + 22.0)
		_dist_lbl.visible = true


func _update_tracker_lines() -> void:
	var lines: Array = []   # [text, Color, star_icon]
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
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lbl)
		_tracker_vb.add_child(hb)
	_tracker_panel.reset_size()
