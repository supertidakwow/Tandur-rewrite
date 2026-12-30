class_name GridPathfind
extends RefCounted
## Pathfinding grid 4-arah berbasis node/kelas native Godot `AStarGrid2D`.


static func free_tile(world: MapData, x: int, y: int) -> bool:
	var k: String = world.kind_at(x, y)
	if k.is_empty() or MapData.NOT_WALKABLE.has(k):
		return false
	return not world.blockers.has(Vector2i(x, y))


static func find_path(world: MapData, start: Vector2i, goal: Vector2i, margin: int = 14) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if start == goal:
		return out
	if not free_tile(world, goal.x, goal.y):
		return out

	var x0: int = mini(start.x, goal.x) - margin
	var x1: int = maxi(start.x, goal.x) + margin
	var y0: int = mini(start.y, goal.y) - margin
	var y1: int = maxi(start.y, goal.y) + margin

	var astar := AStarGrid2D.new()
	astar.region = Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()

	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var pt := Vector2i(x, y)
			if pt == start:
				continue
			if not free_tile(world, x, y) or world.height_at(x, y) != world.height_at(start.x, start.y):
				astar.set_point_solid(pt, true)

	var pts: Array[Vector2i] = astar.get_id_path(start, goal, false)
	if pts.size() <= 1:
		return out
	for i in range(1, pts.size()):
		out.append(pts[i])
	return out


static func _point_id(x: int, y: int, x0: int, width: int) -> int:
	return (y * 100000 + (x - x0)) + 100000000 + width * 0


static func find_player_path(world: MapData, start: Vector2i, goal: Vector2i, margin: int = 18) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if start == goal:
		return out
	if not free_tile(world, goal.x, goal.y):
		return out

	var max_span: int = 64
	var x0: int = maxi(start.x - max_span, mini(start.x, goal.x) - margin)
	var x1: int = mini(start.x + max_span, maxi(start.x, goal.x) + margin)
	var y0: int = maxi(start.y - max_span, mini(start.y, goal.y) - margin)
	var y1: int = mini(start.y + max_span, maxi(start.y, goal.y) + margin)
	if goal.x < x0 or goal.x > x1 or goal.y < y0 or goal.y > y1:
		return out

	var width: int = x1 - x0 + 1
	var astar := AStar2D.new()
	var valid: Dictionary = {}

	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var pt := Vector2i(x, y)
			if not free_tile(world, x, y):
				continue
			if pt != start and pt != goal and world.dynamic_blockers.has(pt):
				continue
			valid[pt] = _point_id(x, y, x0, width)
			astar.add_point(valid[pt], Vector2(float(x), float(y)))

	if not valid.has(start) or not valid.has(goal):
		return out

	for pt in valid.keys():
		var id_a: int = valid[pt]
		var ha: int = world.height_at(pt.x, pt.y)
		# Tetangga kardinal (mendukung tangga elevasi via world.passable)
		for dir in [Vector2i(1, 0), Vector2i(0, 1)]:
			var nb: Vector2i = pt + dir
			if valid.has(nb) and world.passable(pt, nb):
				astar.connect_points(id_a, valid[nb], true)
		# Tetangga diagonal (hanya bila satu elevasi dan kedua petak pengapit bebas)
		for ddir in [Vector2i(1, 1), Vector2i(-1, 1)]:
			var nb_d: Vector2i = pt + ddir
			if not valid.has(nb_d):
				continue
			if world.height_at(nb_d.x, nb_d.y) != ha:
				continue
			var s1 := Vector2i(pt.x + ddir.x, pt.y)
			var s2 := Vector2i(pt.x, pt.y + ddir.y)
			if valid.has(s1) and valid.has(s2) and world.height_at(s1.x, s1.y) == ha and world.height_at(s2.x, s2.y) == ha:
				astar.connect_points(id_a, valid[nb_d], true)

	var raw_pts: PackedVector2Array = astar.get_point_path(valid[start], valid[goal])
	if raw_pts.size() <= 1:
		return out
	for i in range(1, raw_pts.size()):
		out.append(Vector2i(roundi(raw_pts[i].x), roundi(raw_pts[i].y)))
	return out


static func find_player_path_near(world: MapData, start: Vector2i, goal: Vector2i, max_radius: int = 2, margin: int = 18) -> Array[Vector2i]:
	if start == goal:
		return []
	if free_tile(world, goal.x, goal.y) and not world.dynamic_blockers.has(goal):
		var direct: Array[Vector2i] = find_player_path(world, start, goal, margin)
		if not direct.is_empty():
			return direct

	var candidates: Array[Vector2i] = []
	for dy in range(-max_radius, max_radius + 1):
		for dx in range(-max_radius, max_radius + 1):
			if dx == 0 and dy == 0:
				continue
			var cand := Vector2i(goal.x + dx, goal.y + dy)
			if cand == start:
				return []
			if free_tile(world, cand.x, cand.y) and not world.dynamic_blockers.has(cand):
				candidates.append(cand)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = (a.x - goal.x) * (a.x - goal.x) + (a.y - goal.y) * (a.y - goal.y)
		var db: int = (b.x - goal.x) * (b.x - goal.x) + (b.y - goal.y) * (b.y - goal.y)
		if da != db:
			return da < db
		var sa: int = (a.x - start.x) * (a.x - start.x) + (a.y - start.y) * (a.y - start.y)
		var sb: int = (b.x - start.x) * (b.x - start.x) + (b.y - start.y) * (b.y - start.y)
		return sa < sb
	)
	for cand in candidates:
		var p: Array[Vector2i] = find_player_path(world, start, cand, margin)
		if not p.is_empty():
			return p
	return []
