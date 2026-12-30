class_name PlayerEntity
extends RefCounted
## Entitas pemain: gerak isometrik 8 arah ternormalisasi, kolisi 4 sudut sliding, dan animasi ayun alat.

const RADIUS: float = 0.22
const ACTION_TIME: float = 0.36
const WALK_FPS: float = 9.0
const IDLE_FPS: float = 1.6

const HAND_OFFSET: Dictionary = {
	"right": [8.0, -13.0, false],
	"left": [-8.0, -13.0, true],
	"down": [5.0, -9.0, false],
	"up": [-5.0, -15.0, true],
}

var gx: float = 0.0
var gy: float = 0.0
var facing: String = "down"
var moving: bool = false
var anim_t: float = 0.0
var lift: float = 0.0
var action_t: float = 0.0
var action_icon: String = ""
var path: Array[Vector2i] = []
var _stuck_t: float = 0.0
var _last_pos: Vector2 = Vector2.ZERO


func _init(start_x: float = 0.0, start_y: float = 0.0) -> void:
	gx = start_x
	gy = start_y
	_last_pos = Vector2(gx, gy)


func set_path(pts: Array[Vector2i]) -> void:
	path.clear()
	for p in pts:
		path.append(p)
	_stuck_t = 0.0
	_last_pos = Vector2(gx, gy)


func clear_path() -> void:
	path.clear()
	_stuck_t = 0.0


func has_path() -> bool:
	return not path.is_empty()


func path_goal() -> Vector2i:
	if path.is_empty():
		return Vector2i(roundi(gx), roundi(gy))
	return path[path.size() - 1]


func is_acting() -> bool:
	return action_t > 0.0


func world_position() -> Vector2:
	return Iso.grid_to_world(gx, gy)


func depth() -> float:
	return gx + gy


func start_action(icon_name: String = "") -> void:
	action_t = ACTION_TIME
	action_icon = icon_name
	moving = false


func face_toward(wx: float, wy: float) -> void:
	var wp: Vector2 = world_position()
	var dx: float = wx - wp.x
	var dy: float = wy - wp.y
	if absf(dx) * 0.6 >= absf(dy):
		facing = "right" if dx > 0.0 else "left"
	else:
		facing = "down" if dy > 0.0 else "up"


func _can_stand(nx: float, ny: float, map_data: MapData) -> bool:
	var here := Vector2i(roundi(gx), roundi(gy))
	var there := Vector2i(roundi(nx), roundi(ny))
	if not map_data.passable(here, there):
		return false
	for ox in [-RADIUS, RADIUS]:
		for oy in [-RADIUS, RADIUS]:
			if not map_data.is_walkable(nx + ox, ny + oy):
				return false
			if not map_data.passable(there, Vector2i(roundi(nx + ox), roundi(ny + oy))):
				return false
	return true


func update(dt: float, move_dir: Vector2, running: bool, map_data: MapData, frozen: bool = false) -> void:
	anim_t += dt
	action_t = maxf(0.0, action_t - dt)
	moving = false
	if frozen or is_acting():
		return
	if move_dir != Vector2.ZERO:
		clear_path()
		var dir_norm: Vector2 = move_dir.normalized()
		var speed: float = Game.PLAYER_WALK_SPEED * (Game.PLAYER_RUN_MULT if running else 1.0)
		var delta_grid: Vector2 = Iso.world_to_grid(dir_norm.x * speed * dt, dir_norm.y * speed * dt)
		if _can_stand(gx + delta_grid.x, gy, map_data):
			gx += delta_grid.x
			moving = true
		if _can_stand(gx, gy + delta_grid.y, map_data):
			gy += delta_grid.y
			moving = true
		if move_dir.x != 0.0:
			facing = "right" if move_dir.x > 0.0 else "left"
		else:
			facing = "down" if move_dir.y > 0.0 else "up"
		lift = map_data.lift_at(gx, gy)
		return

	if path.is_empty():
		return

	var auto_run: bool = running or path.size() >= 4
	var step_px: float = Game.PLAYER_WALK_SPEED * (Game.PLAYER_RUN_MULT if auto_run else 1.0) * dt
	var wp_tile: Vector2i = path[0]
	var target_x: float = float(wp_tile.x)
	var target_y: float = float(wp_tile.y)
	var w_delta: Vector2 = Iso.grid_to_world(target_x - gx, target_y - gy)

	if w_delta.length() <= maxf(2.0, step_px):
		var here_t := Vector2i(roundi(gx), roundi(gy))
		if _can_stand(target_x, target_y, map_data) or (map_data.passable(here_t, wp_tile) and map_data.is_walkable(target_x, target_y)):
			gx = target_x
			gy = target_y
			moving = true
		path.pop_front()
	else:
		var w_dir: Vector2 = w_delta.normalized()
		var d_grid: Vector2 = Iso.world_to_grid(w_dir.x * step_px, w_dir.y * step_px)
		if _can_stand(gx + d_grid.x, gy + d_grid.y, map_data):
			gx += d_grid.x
			gy += d_grid.y
			moving = true
		else:
			if _can_stand(gx + d_grid.x, gy, map_data):
				gx += d_grid.x
				moving = true
			if _can_stand(gx, gy + d_grid.y, map_data):
				gy += d_grid.y
				moving = true

	if w_delta.length_squared() > 0.001:
		if absf(w_delta.x) * 0.6 >= absf(w_delta.y):
			facing = "right" if w_delta.x > 0.0 else "left"
		else:
			facing = "down" if w_delta.y > 0.0 else "up"
	lift = map_data.lift_at(gx, gy)

	if Vector2(gx, gy).distance_to(_last_pos) < 0.005:
		_stuck_t += dt
		if _stuck_t > 0.3:
			clear_path()
	else:
		_stuck_t = 0.0
	_last_pos = Vector2(gx, gy)


func front_world_point() -> Vector2:
	var wp: Vector2 = world_position()
	match facing:
		"right": return wp + Vector2(22.0, 0.0)
		"left": return wp + Vector2(-22.0, 0.0)
		"down": return wp + Vector2(0.0, 14.0)
		_: return wp + Vector2(0.0, -14.0)


func frame_name() -> String:
	var dir_s: String = "side" if (facing == "left" or facing == "right") else facing
	if moving:
		return "player_%s_walk_%d" % [dir_s, int(anim_t * WALK_FPS) % 4]
	return "player_%s_idle_%d" % [dir_s, int(anim_t * IDLE_FPS) % 2]
