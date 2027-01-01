class_name NPCEntity
extends RefCounted
## Warga desa (NPC) dengan jadwal harian, perjalanan AStarGrid2D, wander, dan personal space.

const IDLE_FPS: float = 1.6
const WALK_FPS: float = 9.0
const PERSONAL_SPACE: float = 1.5
const DEFAULT_SPEED: float = 1.15

var id: String = ""
var display_name: String = ""
var sprite_id: String = ""
var script_name: String = ""
var prompt: String = "Bicara"
var gx: float = 0.0
var gy: float = 0.0
var facing: String = "down"
var moving: bool = false
var lift: float = 0.0
var anim_t: float = 0.0
var home: Array = [0.0, 0.0, "down"]
var schedule: Array = []   # [[minute, x, y, facing], ...]
var wander: float = 0.0
var speed: float = DEFAULT_SPEED
var tint: Color = Color.WHITE
var role: String = "villager"
var badge_text: String = ""
var broker_id: String = ""
var interact_offset: Vector2 = Vector2.ZERO
var roam_points: Array[Vector2i] = []
var hidden: bool = false
var goal: Variant = null   # Vector2i atau null
var path: Array[Vector2i] = []
var pause_t: float = 0.0

var _spot: Array = []
var _roam_idx: int = 0
var _rng := RandomNumberGenerator.new()


func _init(entry: Dictionary) -> void:
	id = str(entry["id"])
	display_name = str(entry.get("name", id))
	sprite_id = str(entry["sprite"])
	script_name = str(entry["script"])
	prompt = str(entry.get("prompt", "Bicara"))
	gx = float(entry["x"])
	gy = float(entry["y"])
	facing = str(entry.get("facing", "down"))
	home = [float(entry["x"]), float(entry["y"]), facing]
	wander = float(entry.get("wander", 0.0))
	speed = float(entry.get("speed", DEFAULT_SPEED))
	role = str(entry.get("role", "villager"))
	badge_text = str(entry.get("badge_text", ""))
	broker_id = str(entry.get("broker_id", ""))
	var raw_io: Variant = entry.get("interact_offset", null)
	if raw_io is Array and (raw_io as Array).size() >= 2:
		interact_offset = Vector2(float(raw_io[0]), float(raw_io[1]))
	elif raw_io is Vector2:
		interact_offset = raw_io
	var raw_rp: Array = entry.get("roam_points", [])
	for rp in raw_rp:
		if rp is Array and (rp as Array).size() >= 2:
			roam_points.append(Vector2i(int(rp[0]), int(rp[1])))
		elif rp is Vector2i:
			roam_points.append(rp)
	var raw_tint: Variant = entry.get("tint", null)
	if raw_tint is Color:
		tint = raw_tint
	var raw_sched: Array = entry.get("schedule", [])
	for s in raw_sched:
		schedule.append([int(s[0]), float(s[1]), float(s[2]), str(s[3])])
	schedule.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var h: int = id.hash() & 0x7FFF
	anim_t = float(h % 100) / 50.0
	_rng.seed = h + 17
	if not roam_points.is_empty():
		pause_t = _rng.randf_range(0.15, 1.2)


func spot_for(minutes: float) -> Array:
	if schedule.is_empty():
		return home
	var last: Array = schedule[schedule.size() - 1]
	var spot: Array = [float(last[1]), float(last[2]), str(last[3])]
	for entry in schedule:
		if minutes >= float(entry[0]):
			spot = [float(entry[1]), float(entry[2]), str(entry[3])]
	return spot


func snap(minutes: float) -> void:
	var sp: Array = spot_for(minutes)
	gx = float(sp[0])
	gy = float(sp[1])
	facing = str(sp[2])
	goal = null
	path.clear()
	moving = false
	_spot = sp


func world_position() -> Vector2:
	return Iso.grid_to_world(gx, gy)


func depth() -> float:
	return gx + gy


func face_toward(wx: float, wy: float) -> void:
	var wp: Vector2 = world_position()
	var dx: float = wx - wp.x
	var dy: float = wy - wp.y
	if absf(dx) * 0.6 >= absf(dy):
		facing = "right" if dx > 0.0 else "left"
	else:
		facing = "down" if dy > 0.0 else "up"


func update(dt: float, world: MapData = null, minutes: float = -1.0, player_pos: Vector2 = Vector2(-999, -999)) -> void:
	anim_t += dt
	if hidden or world == null or minutes < 0.0:
		return
	moving = false

	# Pedagang lapak selalu tetap di balik meja dalam tendanya
	if role == "merchant":
		facing = str(home[2])
		return

	# Jarak berhenti per peran: pengunjung pasar tidak membeku di depan pemain agar selalu hidup & tidak mengurung
	var space: float = PERSONAL_SPACE
	if role == "shopper":
		space = 0.0
	elif role == "tengkulak":
		space = 0.90
	if space > 0.0 and player_pos.distance_to(Vector2(gx, gy)) < space:
		return

	var sp: Array = spot_for(minutes)
	var here := Vector2i(roundi(gx), roundi(gy))
	var sp_v := Vector2i(roundi(float(sp[0])), roundi(float(sp[1])))

	# Mode Roaming Kontinu untuk pengunjung & tengkulak aktif berkeliling pasar
	if not roam_points.is_empty():
		if sp != _spot:
			_spot = sp
			if here.distance_to(sp_v) > 16.0:
				goal = sp_v
				path = GridPathfind.find_path(world, here, sp_v, 48)
				pause_t = 0.0
		if path.is_empty():
			pause_t -= dt
			if pause_t <= 0.0:
				pause_t = _rng.randf_range(1.0, 2.4)
				if here.distance_to(sp_v) > 16.0:
					path = GridPathfind.find_path(world, here, sp_v, 48)
				else:
					_roam_idx = (_roam_idx + 1) % roam_points.size()
					var rt: Vector2i = roam_points[_roam_idx]
					if rt != here and GridPathfind.free_tile(world, rt.x, rt.y):
						path = GridPathfind.find_path(world, here, rt, 24)
					if path.is_empty():
						pause_t = 0.05
			else:
				facing = "up" if (_roam_idx % 2 == 0) else "down"
			return
	else:
		if sp != _spot:
			_spot = sp
			goal = null
			pause_t = 0.0
		if goal == null:
			goal = sp_v
			path = GridPathfind.find_path(world, here, goal)
		if path.is_empty():
			if here == sp_v and wander <= 0.0:
				facing = str(sp[2])
			if wander > 0.0:
				pause_t -= dt
				if pause_t <= 0.0:
					pause_t = _rng.randf_range(1.0, 4.0)
					var tx: int = sp_v.x + roundi(_rng.randf_range(-wander, wander))
					var ty: int = sp_v.y + roundi(_rng.randf_range(-wander, wander))
					if GridPathfind.free_tile(world, tx, ty) and world.height_at(tx, ty) == 0:
						path = GridPathfind.find_path(world, here, Vector2i(tx, ty), 6)
			return

	var nxt: Vector2i = path[0]
	var dx: float = float(nxt.x) - gx
	var dy: float = float(nxt.y) - gy
	var dist: float = sqrt(dx * dx + dy * dy)
	var step: float = speed * dt
	if dist <= step:
		gx = float(nxt.x)
		gy = float(nxt.y)
		path.pop_front()
	else:
		gx += (dx / dist) * step
		gy += (dy / dist) * step
	if dist > 0.05:
		var twp: Vector2 = Iso.grid_to_world(float(nxt.x), float(nxt.y))
		face_toward(twp.x, twp.y)
	moving = true


func frame_name() -> String:
	var dir_s: String = "side" if (facing == "left" or facing == "right") else facing
	if moving:
		return "%s_%s_walk_%d" % [sprite_id, dir_s, int(anim_t * WALK_FPS) % 4]
	return "%s_%s_idle_%d" % [sprite_id, dir_s, int(anim_t * IDLE_FPS) % 2]
