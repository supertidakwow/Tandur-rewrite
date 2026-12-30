class_name CritterEntity
extends RefCounted
## 7 jenis hewan lembah (chicken + loose, butterfly, bird, duck, goat, cat, dog).

const FLOATING: Dictionary = {"duck": true}
const AIRBORNE: Dictionary = {"butterfly": true}
const BUTTERFLY_COLORS: Array[Color] = [
	Color(1.0, 0.92, 0.45),
	Color(1.0, 0.62, 0.72),
	Color(0.66, 0.84, 1.0),
	Color(1.0, 1.0, 1.0),
	Color(0.98, 0.70, 0.36),
]

var kind: String = "chicken"
var gx: float = 0.0
var gy: float = 0.0
var home := Vector2.ZERO
var radius: float = 3.0
var speed: float = 0.55
var state: String = "idle"
var timer: float = 1.0
var target := Vector2.ZERO
var has_target: bool = false
var facing_left: bool = false
var t: float = 0.0
var hidden: bool = false
var pettable: String = ""
var loose: bool = false
var tint: Color = Color.WHITE
var h: float = 0.0
var friend: float = 0.0
var happy: float = 0.0

var _p1: float = 0.0
var _p2: float = 0.0
var _k: float = 1.0
var _fly: Array = []   # [x0, y0, x1, y1, dur]
var _fly_t: float = 0.0
var _rng := RandomNumberGenerator.new()


static func make(p_kind: String, px: float, py: float, p_radius: float, p_seed: int, is_loose: bool = false) -> CritterEntity:
	var c := CritterEntity.new()
	c.kind = p_kind if not p_kind.is_empty() else "chicken"
	c.gx = px
	c.gy = py
	c.home = Vector2(px, py)
	c.radius = p_radius
	c.loose = is_loose
	c._rng.seed = p_seed
	c.timer = c._rng.randf_range(0.5, 2.5)
	c.t = c._rng.randf_range(0.0, 10.0)
	match c.kind:
		"chicken":
			c.speed = 0.55
			c.pettable = "Tangkap" if is_loose else ""
		"butterfly":
			c.tint = BUTTERFLY_COLORS[posmod(p_seed, BUTTERFLY_COLORS.size())]
			c._p1 = c._rng.randf_range(0.0, TAU)
			c._p2 = c._rng.randf_range(0.0, TAU)
			c._k = c._rng.randf_range(0.7, 1.2)
			c.h = 10.0
		"bird":
			c.speed = 0.55
		"duck":
			c.speed = 0.38
		"goat":
			c.speed = 0.45
		"cat":
			c.speed = 0.8
			c.pettable = "Elus"
		"dog":
			c.speed = 1.0
			c.pettable = "Elus"
	return c


func depth() -> float:
	if kind == "butterfly":
		return gx + gy + 0.6
	if kind == "bird" and state == "fly":
		return gx + gy + 2.0
	if kind == "duck":
		return gx + gy - 0.4
	return gx + gy


func world_position() -> Vector2:
	return Iso.grid_to_world(gx, gy)


func pet() -> void:
	happy = 1.2
	if kind == "dog":
		friend = 90.0
	state = "idle"
	timer = 1.5


func _ok(world: MapData, x: float, y: float) -> bool:
	return world.is_walkable(x, y) and world.height_at(roundi(x), roundi(y)) == 0


func _wet(world: MapData, x: float, y: float) -> bool:
	return world.kind_at(roundi(x), roundi(y)) == "water" and world.height_at(roundi(x), roundi(y)) == 0


func _pick_target(custom_rad: float = -1.0) -> void:
	var r: float = custom_rad if custom_rad > 0.0 else radius
	target = Vector2(home.x + _rng.randf_range(-r, r), home.y + _rng.randf_range(-r, r))
	has_target = true


func _step_move(dt: float, world: MapData, custom_speed: float = -1.0) -> bool:
	if not has_target:
		return false
	var dx: float = target.x - gx
	var dy: float = target.y - gy
	var dist: float = sqrt(dx * dx + dy * dy)
	var sp: float = custom_speed if custom_speed > 0.0 else speed
	var stp: float = sp * dt
	if dist < maxf(stp, 0.05):
		return false
	var nx: float = gx + (dx / dist) * stp
	var ny: float = gy + (dy / dist) * stp
	if not _ok(world, nx, ny):
		return false
	gx = nx
	gy = ny
	var sx: float = dx - dy
	if absf(sx) > 0.001:
		facing_left = sx < 0.0
	return true


func update(dt: float, world: MapData, ctx: Dictionary) -> void:
	var px: float = float(ctx.get("px", 0.0))
	var py: float = float(ctx.get("py", 0.0))
	var night: float = float(ctx.get("night", 0.0))
	var raining: bool = bool(ctx.get("raining", false))
	var running: bool = bool(ctx.get("running", false))

	match kind:
		"chicken":
			t += dt
			timer -= dt
			var d: float = Vector2(px - gx, py - gy).length()
			var scared: bool = d < (2.4 if loose else 1.3) and (loose or running)
			if scared and state != "flee":
				var away: float = atan2(gy - py, gx - px) + _rng.randf_range(-0.7, 0.7)
				var run_d: float = 2.2 if loose else 1.6
				target = Vector2(gx + cos(away) * run_d, gy + sin(away) * run_d)
				has_target = true
				state = "flee"
				timer = 1.1
			if state == "flee":
				if not _step_move(dt, world, 2.3 if loose else 1.7) or timer <= 0.0:
					state = "idle"
					timer = _rng.randf_range(0.4, 1.2)
			elif state == "walk":
				if not _step_move(dt, world):
					state = "idle"
					timer = _rng.randf_range(0.8, 3.0)
			elif timer <= 0.0:
				if state == "idle" and _rng.randf() < 0.55:
					state = "peck"
					timer = _rng.randf_range(0.8, 1.6)
				elif _rng.randf() < 0.6 and not loose:
					_pick_target()
					state = "walk"
				else:
					state = "idle"
					timer = _rng.randf_range(0.8, 2.5)
		"butterfly":
			t += dt * _k
			hidden = night > 0.3 or raining
			var x: float = home.x + radius * sin(t * 0.43 + _p1) * cos(t * 0.19)
			var y: float = home.y + radius * 0.8 * sin(t * 0.31 + _p2)
			facing_left = (x - gx) - (y - gy) < 0.0
			gx = x
			gy = y
			h = 11.0 + 5.0 * sin(t * 2.1 + _p1) + 2.0 * sin(t * 9.0)
		"bird":
			t += dt
			timer -= dt
			hidden = night > 0.55
			if hidden:
				return
			if state == "fly":
				_fly_t += dt
				var dur: float = float(_fly[4])
				var p: float = minf(1.0, _fly_t / dur)
				var e: float = p * p * (3.0 - 2.0 * p)
				gx = lerpf(float(_fly[0]), float(_fly[2]), e)
				gy = lerpf(float(_fly[1]), float(_fly[3]), e)
				h = sin(p * PI) * (22.0 + dur * 6.0)
				if p >= 1.0:
					h = 0.0
					state = "idle"
					timer = _rng.randf_range(0.5, 2.0)
				return
			var near: bool = Vector2(px - gx, py - gy).length() < (3.2 if running else 2.2)
			if near or (timer <= 0.0 and _rng.randf() < 0.12):
				for _try in range(8):
					_pick_target(radius * (1.6 if near else 1.0))
					var far_ok: bool = Vector2(px - target.x, py - target.y).length() > 3.0
					if _ok(world, target.x, target.y) and far_ok:
						var dist_b: float = Vector2(target.x - gx, target.y - gy).length()
						_fly = [gx, gy, target.x, target.y, maxf(0.7, dist_b / 4.5)]
						_fly_t = 0.0
						state = "fly"
						facing_left = (target.x - gx) - (target.y - gy) < 0.0
						return
				timer = 0.6
			elif timer <= 0.0:
				if state == "idle":
					state = "peck"
					timer = _rng.randf_range(0.6, 1.4)
				else:
					if _rng.randf() < 0.5:
						var nx: float = gx + _rng.randf_range(-0.4, 0.4)
						var ny: float = gy + _rng.randf_range(-0.4, 0.4)
						if _ok(world, nx, ny):
							facing_left = (nx - gx) - (ny - gy) < 0.0
							gx = nx
							gy = ny
					state = "idle"
					timer = _rng.randf_range(0.5, 1.8)
		"duck":
			t += dt
			timer -= dt
			if night > 0.6:
				return
			if state == "walk" and has_target:
				var dx_d: float = target.x - gx
				var dy_d: float = target.y - gy
				var dist_d: float = sqrt(dx_d * dx_d + dy_d * dy_d)
				var stp_d: float = speed * dt
				var inv: float = 1.0 / maxf(dist_d, 0.0001)
				var nx_d: float = gx + dx_d * inv * stp_d
				var ny_d: float = gy + dy_d * inv * stp_d
				if dist_d < stp_d or not _wet(world, nx_d + 0.35 * dx_d * inv, ny_d + 0.35 * dy_d * inv):
					state = "idle"
					timer = _rng.randf_range(1.0, 4.0)
				else:
					gx = nx_d
					gy = ny_d
					if absf(dx_d - dy_d) > 0.001:
						facing_left = (dx_d - dy_d) < 0.0
			elif timer <= 0.0:
				_pick_target()
				if _wet(world, target.x, target.y):
					state = "walk"
				else:
					timer = 0.4
		"goat":
			t += dt
			timer -= dt
			if state == "walk":
				if not _step_move(dt, world):
					state = "graze"
					timer = _rng.randf_range(2.0, 5.0)
			elif timer <= 0.0:
				if _rng.randf() < 0.5 and night <= 0.6:
					_pick_target()
					state = "walk"
				else:
					state = "graze" if _rng.randf() < 0.5 else "idle"
					timer = _rng.randf_range(1.5, 4.0)
		"cat", "dog":
			t += dt
			timer -= dt
			happy = maxf(0.0, happy - dt)
			friend = maxf(0.0, friend - dt)
			if kind == "dog" and friend > 0.0:
				var dp: float = Vector2(px - gx, py - gy).length()
				if dp > 12.0:
					friend = 0.0
				elif dp > 1.7:
					target = Vector2(px, py)
					has_target = true
					state = "walk" if _step_move(dt, world, 2.3 if dp > 4.0 else 1.4) else "idle"
					return
				else:
					state = "idle"
					facing_left = (px - gx) - (py - gy) < 0.0
					return
			if state == "walk":
				if not _step_move(dt, world):
					state = "idle"
					timer = _rng.randf_range(2.0, 7.0 if kind == "cat" else 4.0)
			elif timer <= 0.0:
				var asleep: bool = night > 0.6
				if _rng.randf() < (0.35 if kind == "cat" else 0.6) and not asleep:
					_pick_target()
					state = "walk"
				else:
					state = "sniff" if _rng.randf() < 0.5 else "idle"
					timer = _rng.randf_range(1.5, 5.0)


func frame_name() -> String:
	match kind:
		"chicken":
			if state == "walk" or state == "flee":
				return "chicken_walk_%d" % (int(t * (12.0 if state == "flee" else 6.0)) % 2)
			if state == "peck":
				return "chicken_peck" if int(t * 4.0) % 2 == 0 else "chicken_idle"
			return "chicken_idle"
		"butterfly":
			return "butterfly_%d" % (int(t * 9.0) % 2)
		"bird":
			if state == "fly":
				return "bird_fly_%d" % (int(t * 10.0) % 2)
			return "bird_peck" if (state == "peck" and int(t * 5.0) % 2 == 0) else "bird_idle"
		"duck":
			return "duck_%d" % (int(t * 2.0) % 2)
		"goat":
			if state == "walk":
				return "goat_walk_%d" % (int(t * 5.0) % 2)
			if state == "graze":
				return "goat_%d" % (1 if int(t * 1.5) % 3 != 0 else 0)
			return "goat_0"
		"cat":
			if state == "walk":
				return "cat_walk_%d" % (int(t * 7.0) % 2)
			return "cat_idle" if (state == "sniff" or timer < 1.5) else "cat_sit"
		"dog":
			if state == "walk":
				return "dog_walk_%d" % (int(t * 7.0) % 2)
			return "dog_sniff" if (state == "sniff" and int(t * 2.0) % 2 != 0) else "dog_idle"
	return "chicken_idle"


func draw_offset_y() -> float:
	if kind == "butterfly":
		return -h
	if kind == "bird":
		return -h
	if kind == "duck":
		return 2.0 + roundf(sin(t * 2.2) * 0.6)
	if (kind == "cat" or kind == "dog") and happy > 0.0:
		return -roundf(absf(sin(happy * 9.0)) * 3.0)
	return 0.0
