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
var home: Array = [0, 0, "down"]
var schedule: Array = []   # [[minute, x, y, facing], ...]
var wander: float = 0.0
var speed: float = DEFAULT_SPEED
var goal: Variant = null   # Vector2i atau null
var path: Array[Vector2i] = []
var pause_t: float = 0.0

var _spot: Array = []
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
	home = [int(entry["x"]), int(entry["y"]), facing]
	wander = float(entry.get("wander", 0.0))
	speed = float(entry.get("speed", DEFAULT_SPEED))
	var raw_sched: Array = entry.get("schedule", [])
	for s in raw_sched:
		schedule.append([int(s[0]), int(s[1]), int(s[2]), str(s[3])])
	schedule.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var h: int = id.hash() & 0x7FFF
	anim_t = float(h % 100) / 50.0
	_rng.seed = h + 17


func spot_for(minutes: float) -> Array:
	if schedule.is_empty():
		return home
	var last: Array = schedule[schedule.size() - 1]
	var spot: Array = [int(last[1]), int(last[2]), str(last[3])]
	for entry in schedule:
		if minutes >= float(entry[0]):
			spot = [int(entry[1]), int(entry[2]), str(entry[3])]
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
	if world == null or minutes < 0.0:
		return
	moving = false
	if player_pos.distance_to(Vector2(gx, gy)) < PERSONAL_SPACE:
		return

	var sp: Array = spot_for(minutes)
	var here := Vector2i(roundi(gx), roundi(gy))
	if sp != _spot:
		_spot = sp
		goal = null
		pause_t = 0.0
	if goal == null:
		goal = Vector2i(int(sp[0]), int(sp[1]))
		path = GridPathfind.find_path(world, here, goal)
	if path.is_empty():
		if here == Vector2i(int(sp[0]), int(sp[1])) and wander <= 0.0:
			facing = str(sp[2])
		if wander > 0.0:
			pause_t -= dt
			if pause_t <= 0.0:
				pause_t = _rng.randf_range(1.0, 4.0)
				var tx: int = int(sp[0]) + roundi(_rng.randf_range(-wander, wander))
				var ty: int = int(sp[1]) + roundi(_rng.randf_range(-wander, wander))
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
