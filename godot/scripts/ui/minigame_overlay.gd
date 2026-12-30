class_name MinigameOverlay
extends CanvasLayer
## Overlay minigame panen (TurnipPull, CarrotRhythm, TomatoPick) + kartu hasil 3 bintang.
## Perbaikan M-01: menekan Esc di fase 'result' menerapkan hasil panen (tidak bisa di-cancel setelah fakta terbuka).

signal completed(delivered: bool, result: Dictionary, tiles: Array, crop: String)

const PW: float = 820.0
const PH: float = 500.0
const START_DELAY: float = 0.55

var active: bool = false
var _logic: HarvestMinigames.BaseGame = null
var _crop: String = ""
var _tiles: Array = []
var _block: bool = false
var _phase: String = "play"
var _t: float = 0.0
var _rt: float = 0.0
var _sel: int = 0
var _shake: float = 0.0
var _flash: Array = []        # [text, Color, age]
var _fx: Array = []           # [[x, y, text, Color, age], ...]
var _new_facts: Array[Dictionary] = []
var _mouse_active: bool = false
var _last_mouse := Vector2.ZERO
var _mouse_down: bool = false

var _canvas: _MiniCanvas
var _root: Control


func _ready() -> void:
	layer = 28
	visible = false
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_canvas = _MiniCanvas.new()
	_canvas.owner_ov = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_canvas)


func start_minigame(crop: String, tiles: Array, is_block: bool, seed_val: int) -> void:
	_crop = crop
	_tiles = tiles.duplicate()
	_block = is_block
	_logic = HarvestMinigames.create(crop, is_block, seed_val)
	_phase = "play"
	_t = 0.0
	_rt = 0.0
	_sel = 0
	_shake = 0.0
	_flash = []
	_fx.clear()
	_new_facts.clear()
	_mouse_down = false
	active = true
	visible = true
	_canvas.queue_redraw()


func _close(deliver: bool) -> void:
	if not active:
		return
	var res: Dictionary = _logic.result if _logic != null else {}
	active = false
	visible = false
	_logic = null
	completed.emit(deliver, res, _tiles, _crop)


func _panel_origin() -> Vector2:
	var vp: Vector2 = _root.size
	if vp.x < 10.0:
		vp = Vector2(1280, 720)
	return Vector2((vp.x - PW) * 0.5, (vp.y - PH) * 0.5)


func _tomato_cols() -> int:
	var tp := _logic as HarvestMinigames.TomatoPick
	return 5 if (tp != null and tp.kinds.size() > 8) else 4


func _tomato_pos(i: int) -> Vector2:
	var org: Vector2 = _panel_origin()
	var cols: int = _tomato_cols()
	var cw: float = (PW - 120.0) / float(cols)
	return Vector2(org.x + 60.0 + (float(i % cols) + 0.5) * cw, org.y + 190.0 + float(i / cols) * 130.0)


func _tomato_at(mp: Vector2) -> int:
	var tp := _logic as HarvestMinigames.TomatoPick
	if tp == null:
		return -1
	for i in range(tp.kinds.size()):
		var p: Vector2 = _tomato_pos(i)
		if absf(mp.x - p.x) <= 44.0 and absf(mp.y - p.y) <= 48.0:
			return i
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if not active or _logic == null:
		return
	if event is InputEventMouseMotion:
		_last_mouse = event.position
		_mouse_active = true
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_down = event.pressed
		if event.pressed:
			_last_mouse = event.position
			_mouse_active = true

	if event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		# Perbaikan M-01: di fase result, Esc menerapkan hasil (tidak membatalkan setelah fakta dibuka).
		_close(_phase == "result")
		return

	if _phase == "result":
		var clicked: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
		if _rt > 0.9 and (event.is_action_pressed("confirm") or event.is_action_pressed("use_tool") or clicked):
			get_viewport().set_input_as_handled()
			_close(true)
		return

	if _t < START_DELAY:
		return

	var press_ev: bool = event.is_action_pressed("use_tool") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
	if _logic is HarvestMinigames.CarrotRhythm and press_ev:
		get_viewport().set_input_as_handled()
		var cr := _logic as HarvestMinigames.CarrotRhythm
		var before_n: int = cr.results.size()
		cr.press()
		if cr.results.size() > before_n:
			var k: String = cr.results[cr.results.size() - 1]
			Game.sfx.play("coin" if k == "perfect" else ("click" if k == "good" else "error"))
			var lbl_s: String = "Pas!" if k == "perfect" else ("Bagus" if k == "good" else "Meleset")
			var col: Color = UITheme.GOLD if k == "perfect" else (UITheme.LEAF if k == "good" else UITheme.BERRY)
			_flash = [lbl_s, col, 0.0]
	elif _logic is HarvestMinigames.TomatoPick:
		var tp := _logic as HarvestMinigames.TomatoPick
		var cols: int = _tomato_cols()
		var n: int = tp.kinds.size()
		if event.is_action_pressed("move_left"):
			_sel = (_sel - 1 + n) % n
		elif event.is_action_pressed("move_right"):
			_sel = (_sel + 1) % n
		elif event.is_action_pressed("move_up"):
			_sel = (_sel - cols + n) % n
		elif event.is_action_pressed("move_down"):
			_sel = (_sel + cols) % n
		var target: int = -1
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			target = _tomato_at(event.position)
		elif event.is_action_pressed("use_tool") or event.is_action_pressed("interact"):
			target = _sel
		if target >= 0:
			var before_ev: Array = tp.last_event.duplicate()
			tp.pick(target)
			if tp.last_event != before_ev and not tp.last_event.is_empty():
				var pos: Vector2 = _tomato_pos(int(tp.last_event[1]))
				var ok_p: bool = str(tp.last_event[0]) == "good"
				Game.sfx.play("click" if ok_p else "error")
				_fx.append([pos.x, pos.y, "+1" if ok_p else "Belum matang!", UITheme.LEAF if ok_p else UITheme.BERRY, 0.0])


func _process(dt: float) -> void:
	if not active or _logic == null:
		return
	_t += dt
	_shake = maxf(0.0, _shake - dt)
	if not _flash.is_empty():
		_flash[2] = float(_flash[2]) + dt
		if float(_flash[2]) > 0.9:
			_flash = []
	var keep_fx: Array = []
	for f in _fx:
		f[4] = float(f[4]) + dt
		if float(f[4]) < 0.9:
			keep_fx.append(f)
	_fx = keep_fx

	if _phase == "play":
		if _t >= START_DELAY:
			if _logic is HarvestMinigames.TurnipPull:
				var tn := _logic as HarvestMinigames.TurnipPull
				var steer: float = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
				if absf(steer) < 0.01 and _mouse_active:
					steer = clampf((_last_mouse.x - _root.size.x * 0.5) / 180.0, -1.0, 1.0)
				var was_snaps: int = tn.snaps
				tn.step_game(dt, Input.is_action_pressed("use_tool") or _mouse_down, steer)
				if tn.snaps > was_snaps:
					Game.sfx.play("error")
					_shake = 0.35
					_flash = ["Krek! Akar tegang", UITheme.BERRY, 0.0]
			elif _logic is HarvestMinigames.CarrotRhythm:
				(_logic as HarvestMinigames.CarrotRhythm).step_game(dt)
			elif _logic is HarvestMinigames.TomatoPick:
				var tp := _logic as HarvestMinigames.TomatoPick
				if _mouse_active:
					var hov: int = _tomato_at(_last_mouse)
					if hov >= 0:
						_sel = hov
				tp.step_game(dt)
			if _logic.done:
				_phase = "result"
				_rt = 0.0
				_new_facts = Game.journal.unlock(_logic.result["facts"])
				Game.sfx.play("harvest" if int(_logic.result.get("stars", 1)) >= 2 else "click")
	else:
		_rt += dt
	_canvas.queue_redraw()


class _MiniCanvas extends Control:
	var owner_ov: MinigameOverlay

	func _draw() -> void:
		if owner_ov == null or owner_ov._logic == null:
			return
		var f: Font = UITheme.get_font()
		var org: Vector2 = owner_ov._panel_origin()
		var px: float = org.x
		var py: float = org.y
		var gl: HarvestMinigames.BaseGame = owner_ov._logic

		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.55))
		var paper_sb: StyleBoxTexture = UITheme.make_stylebox("ui_paper", Game.sprites, 18)
		draw_style_box(paper_sb, Rect2(px, py, PW, PH))

		var tag: String = "  (blok 2x2)" if owner_ov._block else ""
		draw_string(f, Vector2(px + 48, py + 62), gl.title + tag, HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.BODY, UITheme.INK)

		if owner_ov._phase == "play":
			draw_multiline_string(f, Vector2(px + 48, py + 96), gl.hint, HORIZONTAL_ALIGNMENT_LEFT, PW - 96, UITheme.SMALL, -1, UITheme.INK_DIM)
			draw_rect(Rect2(px + 48, py + 124, PW - 96, 3), Color(UITheme.INK_DIM.r, UITheme.INK_DIM.g, UITheme.INK_DIM.b, 0.45))
			if gl is HarvestMinigames.TurnipPull:
				_draw_turnip(f, px, py, gl as HarvestMinigames.TurnipPull)
			elif gl is HarvestMinigames.CarrotRhythm:
				_draw_carrot(f, px, py, gl as HarvestMinigames.CarrotRhythm)
			else:
				_draw_tomato(f, px, py, gl as HarvestMinigames.TomatoPick)
			if owner_ov._t < START_DELAY:
				var a: float = 1.0 - owner_ov._t / START_DELAY
				draw_string(f, Vector2(px, py + 270), "Siap...", HORIZONTAL_ALIGNMENT_CENTER, PW, UITheme.TITLE, Color(UITheme.CREAM.r, UITheme.CREAM.g, UITheme.CREAM.b, a))
			if not owner_ov._flash.is_empty():
				var fc: Color = owner_ov._flash[1]
				var fa: float = clampf((0.9 - float(owner_ov._flash[2])) / 0.3, 0.0, 1.0)
				draw_string(f, Vector2(px, py + 150), str(owner_ov._flash[0]), HORIZONTAL_ALIGNMENT_CENTER, PW, UITheme.UI, Color(fc.r, fc.g, fc.b, fa))
			draw_string(f, Vector2(px + 48, py + PH - 24), "Esc: batal", HORIZONTAL_ALIGNMENT_RIGHT, PW - 96, UITheme.SMALL, UITheme.INK_DIM)
		else:
			_draw_result(f, px, py, gl)

	func _draw_crop_ground(px: float, py: float, rise: float, shake: float = 0.0) -> void:
		var cx: float = px + 190.0
		var ground_y: float = py + 360.0
		var sp_nm: String = "crop_%s_3" % owner_ov._crop
		var tex: Texture2D = Game.sprites.get_tex(sp_nm)
		var anc: Vector2 = Game.sprites.get_anchor(sp_nm)
		var sz: Vector2 = tex.get_size() * 6.0
		draw_texture_rect(tex, Rect2(Vector2(cx + shake - anc.x * 6.0, ground_y + 6.0 - rise - anc.y * 6.0), sz), false)
		draw_rect(Rect2(px + 70, ground_y, 240, 70), Color(0.36, 0.24, 0.14))
		draw_rect(Rect2(px + 70, ground_y, 240, 6), Color(0.47, 0.32, 0.19))

	func _draw_turnip(f: Font, px: float, py: float, gl: HarvestMinigames.TurnipPull) -> void:
		var shake: float = sin(owner_ov._t * 70.0) * (3.0 if gl.pulling else 0.0) * (1.0 + owner_ov._shake * 3.0)
		_draw_crop_ground(px, py, gl.progress * 78.0, shake)
		var gx: float = px + 340.0
		var gw: float = 440.0
		var gy: float = py + 190.0
		var gh: float = 46.0
		draw_rect(Rect2(gx - 4, gy - 4, gw + 8, gh + 8), UITheme.OUTLINE)
		draw_rect(Rect2(gx, gy, gw, gh), Color(0.85, 0.35, 0.28))
		draw_rect(Rect2(gx + gw * 0.09, gy, gw * 0.82, gh), Color(0.95, 0.78, 0.30))
		var zw: float = gw * gl.zone
		draw_rect(Rect2(gx + gw * 0.5 - zw * 0.5, gy, zw, gh), Color(0.45, 0.78, 0.36))
		var nx: float = gx + (gl.needle + 1.0) * 0.5 * gw
		draw_rect(Rect2(nx - 6, gy - 12, 12, gh + 24), UITheme.OUTLINE)
		draw_rect(Rect2(nx - 3, gy - 9, 6, gh + 18), Color(1.0, 0.97, 0.88))
		draw_string(f, Vector2(gx, gy - 14), "Tegangan akar", HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.UI, UITheme.INK)
		var ty: float = py + 300.0
		draw_string(f, Vector2(gx, ty - 10), "Terangkat", HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.UI, UITheme.INK)
		draw_rect(Rect2(gx, ty, gw, 44), UITheme.OUTLINE)
		draw_rect(Rect2(gx + 6, ty + 6, gw - 12, 32), Color(0.2, 0.14, 0.1))
		draw_rect(Rect2(gx + 6, ty + 6, (gw - 12) * clampf(gl.progress, 0.0, 1.0), 32), Color(0.50, 0.80, 0.38))
		draw_string(f, Vector2(gx, ty + 80), "TARIK!" if gl.pulling else "tahan Spasi / klik", HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.UI, UITheme.LEAF if gl.pulling else UITheme.INK_DIM)

	func _draw_carrot(f: Font, px: float, py: float, gl: HarvestMinigames.CarrotRhythm) -> void:
		var hits: int = 0
		for r in gl.results:
			if r != "miss":
				hits += 1
		_draw_crop_ground(px, py, float(hits) * 26.0)
		var gx: float = px + 340.0
		var gw: float = 440.0
		var gy: float = py + 200.0
		var gh: float = 50.0
		draw_rect(Rect2(gx - 4, gy - 4, gw + 8, gh + 8), UITheme.OUTLINE)
		draw_rect(Rect2(gx, gy, gw, gh), Color(0.78, 0.45, 0.30))
		draw_rect(Rect2(gx + gw * (0.5 - gl.good), gy, gw * gl.good * 2.0, gh), Color(0.95, 0.78, 0.30))
		draw_rect(Rect2(gx + gw * (0.5 - gl.perfect), gy, gw * gl.perfect * 2.0, gh), Color(0.45, 0.78, 0.36))
		var mx: float = gx + gl.marker() * gw
		draw_rect(Rect2(mx - 7, gy - 12, 14, gh + 24), UITheme.OUTLINE)
		draw_rect(Rect2(mx - 4, gy - 9, 8, gh + 18), Color(1.0, 0.97, 0.88))
		draw_string(f, Vector2(gx, gy - 18), "Tarikan %d / 3" % mini(gl.round_idx + 1, 3), HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.UI, UITheme.INK)
		for i in range(3):
			var bx: float = gx + float(i) * 80.0
			draw_rect(Rect2(bx, py + 300, 64, 44), UITheme.OUTLINE)
			var res: String = gl.results[i] if i < gl.results.size() else ""
			var col: Color = Color(0.82, 0.72, 0.52)
			if res == "perfect":
				col = UITheme.GOLD
			elif res == "good":
				col = UITheme.LEAF
			elif res == "miss":
				col = UITheme.BERRY
			draw_rect(Rect2(bx + 4, py + 304, 56, 36), col)
			if not res.is_empty():
				var lbl_r: String = "Pas" if res == "perfect" else ("Ok" if res == "good" else "X")
				draw_string(f, Vector2(bx, py + 328), lbl_r, HORIZONTAL_ALIGNMENT_CENTER, 64, UITheme.SMALL, UITheme.CREAM)

	func _draw_tomato(f: Font, px: float, py: float, gl: HarvestMinigames.TomatoPick) -> void:
		var left: float = maxf(0.0, gl.time_limit - gl.t)
		var tx: float = px + 400.0
		var tw: float = 260.0
		var ty: float = py + PH - 60.0
		draw_string(f, Vector2(tx - 64, ty + 24), "Waktu", HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.SMALL, UITheme.INK_DIM)
		draw_rect(Rect2(tx, ty, tw, 30), UITheme.OUTLINE)
		draw_rect(Rect2(tx + 5, ty + 5, tw - 10, 20), Color(0.2, 0.14, 0.1))
		draw_rect(Rect2(tx + 5, ty + 5, (tw - 10) * clampf(left / gl.time_limit, 0.0, 1.0), 20), UITheme.LEAF if left > 5.0 else UITheme.BERRY)
		var cols: int = owner_ov._tomato_cols()
		var rows: int = (gl.kinds.size() + cols - 1) / cols
		for r in range(rows):
			draw_rect(Rect2(px + 56, py + 190 + float(r) * 130 - 58, PW - 112, 8), Color(0.30, 0.52, 0.24))
		for i in range(gl.kinds.size()):
			if gl.picked[i]:
				continue
			var pos: Vector2 = owner_ov._tomato_pos(i)
			var c_str: String = gl.color_at(i)
			var sway: float = sin(owner_ov._t * 2.0 + float(i)) * 3.0
			draw_rect(Rect2(pos.x - 2, pos.y - 66, 4, 22), Color(0.30, 0.52, 0.24))
			var tex: Texture2D = Game.sprites.get_tex("mini_tomato_" + c_str)
			draw_texture_rect(tex, Rect2(pos.x - 35 + sway, pos.y - 40, 70, 70), false)
			if i == owner_ov._sel:
				draw_rect(Rect2(pos.x - 44, pos.y - 50, 88, 96), UITheme.GOLD, false, 4.0)
		for fx in owner_ov._fx:
			var fc: Color = fx[3]
			var fa: float = clampf((0.9 - float(fx[4])) / 0.3, 0.0, 1.0)
			draw_string(f, Vector2(float(fx[0]) - 60, float(fx[1]) - 30 - float(fx[4]) * 40.0), str(fx[2]), HORIZONTAL_ALIGNMENT_CENTER, 120, UITheme.UI, Color(fc.r, fc.g, fc.b, fa))
		draw_string(f, Vector2(px + 48, py + PH - 36), "Matang dipetik: %d / %d" % [gl.good, gl.targets], HORIZONTAL_ALIGNMENT_LEFT, -1, UITheme.SMALL, UITheme.INK)

	func _draw_result(f: Font, px: float, py: float, gl: HarvestMinigames.BaseGame) -> void:
		var res: Dictionary = gl.result
		var stars: int = int(res.get("stars", 1))
		var cx: float = px + PW * 0.5
		var star_on: Texture2D = Game.sprites.get_tex("ui_star")
		var star_off: Texture2D = Game.sprites.get_tex("ui_star_off")
		for i in range(3):
			var sx: float = cx + float(i - 1) * 84.0
			draw_texture_rect(star_off, Rect2(sx - 26, py + 98, 52, 52), false)
			if i < stars:
				var p: float = clampf((owner_ov._rt - (0.2 + 0.25 * float(i))) / 0.25, 0.0, 1.0)
				if p > 0.01:
					var sz: float = 64.0 * p
					draw_texture_rect(star_on, Rect2(sx - sz * 0.5, py + 124 - sz * 0.5, sz, sz), false)
		draw_multiline_string(f, Vector2(px + 60, py + 195), str(res.get("message", "")), HORIZONTAL_ALIGNMENT_CENTER, PW - 120, UITheme.UI, -1, UITheme.INK)
		if bool(res.get("bonus", false)):
			draw_string(f, Vector2(px, py + 260), "Bonus panen blok: +1 hasil!", HORIZONTAL_ALIGNMENT_CENTER, PW, UITheme.UI, UITheme.LEAF)
		if not owner_ov._new_facts.is_empty():
			var fact: Dictionary = owner_ov._new_facts[0]
			var fbox := Rect2(px + 60, py + 290, PW - 120, 130)
			var wood_sb: StyleBoxTexture = UITheme.make_stylebox("ui_wood", Game.sprites, 14)
			draw_style_box(wood_sb, fbox)
			draw_string(f, Vector2(fbox.position.x + 24, fbox.position.y + 38), "Catatan Tani baru: " + str(fact["title"]), HORIZONTAL_ALIGNMENT_LEFT, fbox.size.x - 48, UITheme.UI, UITheme.GOLD)
			draw_multiline_string(f, Vector2(fbox.position.x + 24, fbox.position.y + 66), str(fact["text"]), HORIZONTAL_ALIGNMENT_LEFT, fbox.size.x - 48, UITheme.SMALL, -1, UITheme.CREAM)
		if owner_ov._rt > 0.9:
			var pulse: float = 0.6 + 0.4 * sin(owner_ov._rt * 5.0)
			draw_string(f, Vector2(px, py + PH - 28), "Spasi / klik / Esc: lanjut", HORIZONTAL_ALIGNMENT_CENTER, PW, UITheme.SMALL, Color(UITheme.INK.r, UITheme.INK.g, UITheme.INK.b, pulse))
