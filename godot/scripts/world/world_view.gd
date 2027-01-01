class_name WorldView
extends Node2D
## Renderer dunia isometrik penuh: chunk 16x16, animasi reveal, elevasi 0-2 (tebing, tangga, air terjun),
## objek bersway angin, tanaman, NPC, hewan (critter), pemain, partikel, halo cahaya malam, dan kunang-kunang.

const MAX_LIGHTS: int = 24
const RISE_PIXELS: float = 44.0
const OBJECT_RISE: float = 70.0
const TILE_SPAN: float = 0.75
const TILE_TIME: float = 0.55
const OBJECT_LAG: float = 0.4
const OBJECT_TIME: float = 0.5
const CHUNK_PAD_X: float = 40.0
const CHUNK_PAD_TOP: float = 120.0
const CHUNK_PAD_BOTTOM: float = 140.0

const WARM: Color = Color(1.0, 0.72, 0.38)
const COOL: Color = Color(0.62, 0.86, 1.0)

const LIGHT_SOURCES: Dictionary = {
	"house": [[-14, -18, 64, 0.85, WARM], [12, -10, 52, 0.70, WARM]],
	"house_blue": [[-14, -18, 64, 0.85, WARM], [12, -10, 52, 0.70, WARM]],
	"house_green": [[-14, -18, 64, 0.85, WARM], [12, -10, 52, 0.70, WARM]],
	"stall": [[0, -16, 56, 0.75, WARM]],
	"windmill": [[0, -20, 46, 0.55, WARM]],
	"lantern_off": [[0, -28, 74, 0.95, Color(1.0, 0.84, 0.46)]],
	"well": [[0, -8, 30, 0.35, COOL]],
	"lamp_post": [[7, -36, 72, 0.95, Color(1.0, 0.84, 0.50)]],
	"campfire": [[0, -8, 84, 1.0, Color(1.0, 0.62, 0.30)]],
	"shrine": [[0, -19, 38, 0.60, Color(1.0, 0.84, 0.46)]],
	"barn": [[-12, -12, 50, 0.60, WARM]],
	"hut": [[0, -14, 44, 0.50, WARM]],
}

const CHIMNEYS: Dictionary = {
	"house": Vector2(-8, -60),
	"house_blue": Vector2(-8, -60),
	"house_green": Vector2(-8, -60),
}

const WRAP_W: float = 760.0
const WRAP_H: float = 460.0

var map_data: MapData
var farm: FarmField
var player: PlayerEntity
var npcs: Array[NPCEntity] = []
var critters: Array[CritterEntity] = []
var cursor_tile: Dictionary = {}
var world_time: float = 0.0
var wind_strength: float = 1.0
var night_amount: float = 0.0
var weather: String = "clear"
var dry: bool = false
var lanterns_lit: bool = false
var fireflies_strength: float = 0.35
var foam_points: Array[Vector2] = []
var current_tint: Color = Color.WHITE
var camera_center: Vector2 = Vector2.ZERO
var view_size: Vector2 = Vector2(640, 360)
var show_pattern_guide: bool = false
var active_pattern: String = "bebas"

var _mat: ShaderMaterial
var _halo_layer: _HaloOverlay
var _static_lights: Array = []
var _emitters: Array = []
var _light_key: String = ""
var _particles: Array = []
var _puffs: Array = []
var _clouds: Array = []
var _flies: Array = []
var _smoke_t: float = 0.0
var _rng := RandomNumberGenerator.new()


static func _ease_out_cubic(t: float) -> float:
	var c: float = clampf(t, 0.0, 1.0)
	return 1.0 - pow(1.0 - c, 3.0)


static func _ease_out_back(t: float) -> float:
	var s: float = 1.70158
	var c: float = clampf(t, 0.0, 1.0) - 1.0
	return 1.0 + c * c * ((s + 1.0) * c + s)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var sh: Shader = load("res://shaders/world_lighting.gdshader")
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material = _mat

	_halo_layer = _HaloOverlay.new()
	_halo_layer.world_view = self
	_halo_layer.z_index = 5
	add_child(_halo_layer)

	_rng.seed = 20240
	for i in range(7):
		_clouds.append([_rng.randf_range(0, WRAP_W), _rng.randf_range(0, WRAP_H), i % 3, _rng.randf_range(5.0, 9.0)])
	for _i in range(26):
		_flies.append([_rng.randf_range(0, WRAP_W), _rng.randf_range(0, WRAP_H), _rng.randf_range(0, TAU), _rng.randf_range(0.6, 1.4)])


func setup(tmap: MapData, farm_field: FarmField, ply: PlayerEntity, npc_list: Array[NPCEntity], critter_list: Array[CritterEntity] = []) -> void:
	map_data = tmap
	farm = farm_field
	player = ply
	npcs = npc_list
	critters = critter_list
	_light_key = ""
	_rebuild_lights_if_needed()


func _rebuild_lights_if_needed() -> void:
	if map_data == null:
		return
	var vis_count: int = 0
	var total_chunks: int = 0
	if map_data is ChunkWorld:
		var cw := map_data as ChunkWorld
		total_chunks = cw.chunks.size()
		for ch in cw.chunks.values():
			if str(ch["state"]) != "hidden":
				vis_count += 1
	var key: String = "%d:%d:%s" % [total_chunks, vis_count, str(lanterns_lit)]
	if key == _light_key:
		return
	_light_key = key
	_static_lights.clear()
	_emitters.clear()

	var obj_sources: Array = []
	if map_data is ChunkWorld:
		var cw2 := map_data as ChunkWorld
		for ch in cw2.chunks.values():
			if str(ch["state"]) == "hidden":
				continue
			for o in ch["objects"]:
				obj_sources.append(o)
	else:
		obj_sources = map_data.objects

	for o in obj_sources:
		var def: Dictionary = o["def"]
		var sp: String = def["sprite"]
		var wp: Vector2 = o["world_pos"]
		var lift: float = float(o["lift"])
		if CHIMNEYS.has(sp) or sp == "campfire":
			var off: Vector2 = CHIMNEYS.get(sp, Vector2(0, -6))
			_emitters.append([wp.x + off.x, wp.y - lift + off.y, "fire" if sp == "campfire" else "smoke"])
		if LIGHT_SOURCES.has(sp):
			if sp == "lantern_off" and not lanterns_lit:
				continue
			for s in LIGHT_SOURCES[sp]:
				_static_lights.append([wp.x + float(s[0]), wp.y - lift + float(s[1]), float(s[2]), float(s[3]), s[4]])


func burst(wx: float, wy: float, col: Color, n: int = 8, speed: float = 26.0, life: float = 0.5, up: float = 22.0, sz: float = 2.0) -> void:
	for _i in range(n):
		var ang: float = _rng.randf_range(0.0, TAU)
		var sp: float = _rng.randf_range(0.3, 1.0) * speed
		_particles.append([wx, wy, cos(ang) * sp, sin(ang) * sp * 0.5 - up, life * _rng.randf_range(0.7, 1.2), life, col, sz])


func _puff(wx: float, wy: float, life: float = 2.6) -> void:
	_puffs.append([wx, wy, 0.0, life * _rng.randf_range(0.8, 1.2), _rng.randf_range(2.0, 7.0)])


func tick(dt: float, minutes: float) -> void:
	world_time += dt
	_rebuild_lights_if_needed()

	var wmul: float = 2.4 if weather == "wind" else 1.0
	for c in _clouds:
		c[0] = fposmod(float(c[0]) + float(c[3]) * wmul * dt, WRAP_W)
		c[1] = fposmod(float(c[1]) + float(c[3]) * 0.35 * wmul * dt, WRAP_H)
	for f in _flies:
		f[2] = float(f[2]) + dt * float(f[3])
		f[0] = fposmod(float(f[0]) + cos(float(f[2]) * 0.7) * 9.0 * dt, WRAP_W)
		f[1] = fposmod(float(f[1]) + sin(float(f[2]) * 0.9) * 6.0 * dt, WRAP_H)

	var keep_p: Array = []
	for p in _particles:
		p[4] = float(p[4]) - dt
		if float(p[4]) > 0.0:
			p[2] = float(p[2]) * (1.0 - minf(1.0, dt * 2.0))
			p[3] = float(p[3]) + 90.0 * dt
			p[0] = float(p[0]) + float(p[2]) * dt
			p[1] = float(p[1]) + float(p[3]) * dt
			keep_p.append(p)
	_particles = keep_p

	var keep_s: Array = []
	for s in _puffs:
		s[2] = float(s[2]) + dt
		if float(s[2]) < float(s[3]):
			s[1] = float(s[1]) - 9.0 * dt
			s[0] = float(s[0]) + float(s[4]) * dt
			keep_s.append(s)
	_puffs = keep_s

	_smoke_t -= dt
	if _smoke_t <= 0.0 and player != null:
		_smoke_t = 0.3
		var cooking: bool = (minutes >= 360.0 and minutes < 570.0) or (minutes >= 1020.0 and minutes < 1320.0)
		var pp: Vector2 = player.world_position()
		for em in _emitters:
			var ex: float = float(em[0])
			var ey: float = float(em[1])
			if absf(ex - pp.x) > 420.0 or absf(ey - pp.y) > 260.0:
				continue
			if em[2] == "fire":
				_puff(ex + _rng.randf_range(-2.0, 2.0), ey - 8.0, 1.6)
				burst(ex, ey - 4.0, Color(1.0, 0.72, 0.30), 1, 10.0, 0.7, 34.0, 1.0)
			elif cooking:
				_puff(ex + _rng.randf_range(-1.0, 1.0), ey)

	_upload_shader_uniforms()
	queue_redraw()
	if _halo_layer != null:
		_halo_layer.queue_redraw()


func _active_lights() -> Array:
	if night_amount <= 0.01:
		return []
	var near: Array = []
	var hw: float = view_size.x * 0.5 + 120.0
	var hh: float = view_size.y * 0.5 + 120.0
	if player != null:
		var pp: Vector2 = player.world_position()
		near.append([pp.x, pp.y - 10.0 - player.lift, 58.0, 0.55 * night_amount, Color(1.0, 0.86, 0.60)])
	for l in _static_lights:
		var lx: float = float(l[0])
		var ly: float = float(l[1])
		var r: float = float(l[2])
		if absf(lx - camera_center.x) < hw + r and absf(ly - camera_center.y) < hh + r:
			var flick: float = 0.93 + 0.07 * sin(world_time * 4.3 + lx * 0.1)
			near.append([lx, ly, r, float(l[3]) * night_amount * flick, l[4]])
	if near.size() > MAX_LIGHTS:
		near.sort_custom(func(a: Array, b: Array) -> bool:
			var da: float = absf(float(a[0]) - camera_center.x) + absf(float(a[1]) - camera_center.y)
			var db: float = absf(float(b[0]) - camera_center.x) + absf(float(b[1]) - camera_center.y)
			return da < db
		)
		near.resize(MAX_LIGHTS)
	return near


func _upload_shader_uniforms() -> void:
	if _mat == null:
		return
	_mat.set_shader_parameter("u_tint", current_tint)
	var active: Array = _active_lights()
	var cnt: int = active.size()
	var vecs := PackedVector4Array()
	var cols := PackedVector3Array()
	vecs.resize(MAX_LIGHTS)
	cols.resize(MAX_LIGHTS)
	for i in range(cnt):
		var l: Array = active[i]
		vecs[i] = Vector4(float(l[0]), float(l[1]), float(l[2]), float(l[3]))
		var c: Color = l[4]
		cols[i] = Vector3(c.r, c.g, c.b)
	_mat.set_shader_parameter("u_light_count", cnt)
	_mat.set_shader_parameter("u_lights", vecs)
	_mat.set_shader_parameter("u_light_colors", cols)
	_mat.set_shader_parameter("u_pixel", 1.0)


static func _tile_hash(x: int, y: int) -> int:
	return ((x * 73856093) ^ (y * 19349663)) & 0x7FFFFFFF


static func _tile_sprite_name(kind: String, x: int, y: int, water_frame: int) -> String:
	var h: int = _tile_hash(x, y)
	match kind:
		"grass":
			var v: int = h % 23
			return "tile_grass_%d" % (v if v < 6 else v % 4)
		"stone": return "tile_stone_%d" % (h % 2)
		"paddy": return "tile_paddy_%d" % (h % 2)
		"path": return "tile_path_%d" % (h % 3)
		"sand": return "tile_sand_%d" % (h % 2)
		"farmland": return "tile_farmland_%d" % (h % 2)
		"planks": return "tile_planks"
		"water": return "tile_water_%d" % ((water_frame + (h & 3)) % 4)
	return "tile_grass_0"


static func _tile_progress(ch_t: float, lx: int, ly: int) -> float:
	var delay: float = float(2 * ChunkWorld.CHUNK - 2 - (lx + ly)) / float(2 * ChunkWorld.CHUNK - 2) * TILE_SPAN
	return clampf((ch_t - delay) / TILE_TIME, 0.0, 1.0)


func _sway(amount: float, x: int, y: int) -> float:
	if amount == 0.0:
		return 0.0
	var phase: float = float(x) * 0.37 + float(y) * 0.23
	return amount * wind_strength * (0.7 * sin(world_time * 1.3 + phase) + 0.3 * sin(world_time * 2.9 + phase * 1.7))


func _object_sprite_name(def: Dictionary, x: int, y: int) -> String:
	var sp_o: String = def["sprite"]
	var frames: int = int(def["frames"])
	var fps: float = float(def["fps"])
	if frames > 1:
		var speed_mul: float = wind_strength if sp_o == "windmill" else 1.0
		var fi: int = int(world_time * fps * speed_mul + float(x * 3 + y)) % frames
		return "%s_%d" % [sp_o, fi]
	if sp_o == "lantern_off" and lanterns_lit:
		return "lantern_on"
	if not str(def["lit"]).is_empty() and night_amount > 0.25:
		return str(def["lit"])
	return sp_o


func _draw_sprite(sprite_name: String, wx: float, wy: float, col: Color = Color.WHITE, flip_x: bool = false, shear: float = 0.0, scale_y: float = 1.0) -> void:
	var tex: Texture2D = Game.sprites.get_tex(sprite_name)
	var anc: Vector2 = Game.sprites.get_anchor(sprite_name)
	var sz: Vector2 = tex.get_size()
	var ax: float = (sz.x - anc.x) if flip_x else anc.x
	var x0: float = roundf(wx - ax)
	var y0: float = roundf(wy - anc.y * scale_y)
	if not flip_x and absf(shear) < 0.01 and is_equal_approx(scale_y, 1.0):
		draw_texture(tex, Vector2(x0, y0), col)
		return
	var x1: float = x0 + sz.x
	var y1: float = y0 + sz.y * scale_y
	var u0: float = 1.0 if flip_x else 0.0
	var u1: float = 0.0 if flip_x else 1.0
	var pts := PackedVector2Array([
		Vector2(x0 + shear, y0),
		Vector2(x1 + shear, y0),
		Vector2(x1, y1),
		Vector2(x0, y1),
	])
	var uvs := PackedVector2Array([
		Vector2(u0, 0.0),
		Vector2(u1, 0.0),
		Vector2(u1, 1.0),
		Vector2(u0, 1.0),
	])
	var cols := PackedColorArray([col, col, col, col])
	draw_polygon(pts, cols, uvs, tex)


func _draw_block(blk: Array, fall_frame: int, alpha: float, rise: float) -> void:
	var x: int = int(blk[0])
	var y: int = int(blk[1])
	var h: int = int(blk[4])
	var kind: String = str(blk[5])
	var drop_l: int = int(blk[6])
	var drop_r: int = int(blk[7])
	var face_l: String = str(blk[8])
	var face_r: String = str(blk[9])
	var wp: Vector2 = Iso.grid_to_world(float(x), float(y))
	var top_y: float = wp.y - float(h) * Iso.LEVEL_PX + rise
	var col := Color(1.0, 1.0, 1.0, alpha)

	for side_pair in [["l", drop_l, face_l], ["r", drop_r, face_r]]:
		var side: String = side_pair[0]
		var drop: int = int(side_pair[1])
		var face: String = side_pair[2]
		for j in range(drop):
			var sp_nm: String = "wall_" + side
			if face == "fall" and not dry:
				sp_nm = "fall_%s_%d" % [side, (fall_frame + j) % 4]
			elif face == "stairs" and j == 0:
				sp_nm = "stairs_" + side
			_draw_sprite(sp_nm, wp.x, top_y + float(j) * Iso.LEVEL_PX, col)

	var top_name: String = ""
	if kind == "water":
		top_name = "tile_dry" if dry else "tile_water_%d" % ((fall_frame + (_tile_hash(x, y) & 3)) % 4)
	else:
		top_name = _tile_sprite_name(kind, x, y, fall_frame)
	var lit: float = 1.0 + 0.05 * float(h)
	_draw_sprite(top_name, wp.x, top_y, Color(lit, lit, lit * 0.97, alpha))


func _draw_player_tool(wp: Vector2) -> void:
	if player.action_icon.is_empty():
		return
	var hand: Array = PlayerEntity.HAND_OFFSET.get(player.facing, [5.0, -9.0, false])
	var p: float = 1.0 - (player.action_t / PlayerEntity.ACTION_TIME)
	var swing: float = (-6.0 + 12.0 * p) if p < 0.6 else 4.0
	var tx: float = roundf(wp.x + float(hand[0]) - 8.0)
	var ty: float = roundf(wp.y + float(hand[1]) + swing - 8.0)
	var tex: Texture2D = Game.sprites.get_tex(player.action_icon)
	if bool(hand[2]):
		draw_texture_rect(tex, Rect2(tx + tex.get_width(), ty, -tex.get_width(), tex.get_height()), false)
	else:
		draw_texture(tex, Vector2(tx, ty))


func _draw() -> void:
	if map_data == null:
		return
	var left: float = camera_center.x - view_size.x * 0.5
	var right: float = camera_center.x + view_size.x * 0.5
	var top: float = camera_center.y - view_size.y * 0.5
	var bottom: float = camera_center.y + view_size.y * 0.5
	var water_frame: int = int(world_time * 2.0)
	var fall_frame: int = int(world_time * 7.0)
	var items: Array = []   # [depth, order, kind, ...]
	foam_points.clear()

	if map_data is ChunkWorld:
		var cw := map_data as ChunkWorld
		var vis_chunks: Array = []
		for ch in cw.chunks.values():
			if str(ch["state"]) == "hidden":
				continue
			var cx: int = int(ch["cx"])
			var cy: int = int(ch["cy"])
			var xs := [
				Iso.grid_to_world(float(cx * ChunkWorld.CHUNK), float(cy * ChunkWorld.CHUNK)),
				Iso.grid_to_world(float(cx * ChunkWorld.CHUNK + ChunkWorld.CHUNK), float(cy * ChunkWorld.CHUNK)),
				Iso.grid_to_world(float(cx * ChunkWorld.CHUNK), float(cy * ChunkWorld.CHUNK + ChunkWorld.CHUNK)),
				Iso.grid_to_world(float(cx * ChunkWorld.CHUNK + ChunkWorld.CHUNK), float(cy * ChunkWorld.CHUNK + ChunkWorld.CHUNK)),
			]
			var min_x: float = minf(minf(xs[0].x, xs[1].x), minf(xs[2].x, xs[3].x))
			var max_x: float = maxf(maxf(xs[0].x, xs[1].x), maxf(xs[2].x, xs[3].x))
			var min_y: float = minf(minf(xs[0].y, xs[1].y), minf(xs[2].y, xs[3].y))
			var max_y: float = maxf(maxf(xs[0].y, xs[1].y), maxf(xs[2].y, xs[3].y))
			if max_x + CHUNK_PAD_X < left or min_x - CHUNK_PAD_X > right or max_y + CHUNK_PAD_BOTTOM < top or min_y - CHUNK_PAD_TOP > bottom:
				continue
			vis_chunks.append(ch)
		vis_chunks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: int = int(a["cx"]) + int(a["cy"])
			var sb: int = int(b["cx"]) + int(b["cy"])
			return sa < sb if sa != sb else int(a["cx"]) < int(b["cx"])
		)

		for ch in vis_chunks:
			var settled: bool = str(ch["state"]) == "revealed"
			var cx_i: int = int(ch["cx"])
			var cy_i: int = int(ch["cy"])
			var ox: int = cx_i * ChunkWorld.CHUNK
			var oy: int = cy_i * ChunkWorld.CHUNK
			var g_rows: Array[String] = ch["ground"]
			var hgt: Array = ch["height"]
			var ch_t: float = float(ch["t"])
			var biome: String = str(ch["biome"])
			var river_dry: bool = dry and (biome == "falls" or biome == "pond")

			for d_i in range(2 * ChunkWorld.CHUNK - 1):
				for ly in range(ChunkWorld.CHUNK):
					var lx: int = d_i - ly
					if lx < 0 or lx >= ChunkWorld.CHUNK or int(hgt[ly][lx]) > 0:
						continue
					var x: int = ox + lx
					var y: int = oy + ly
					var wp: Vector2 = Iso.grid_to_world(float(x), float(y))
					if wp.x < left - 36.0 or wp.x > right + 36.0 or wp.y < top - 24.0 or wp.y > bottom + 80.0:
						continue
					var kind: String = str(MapData.GROUND_LEGEND.get(g_rows[ly][lx], "grass"))
					var sp_nm: String = ""
					if kind == "water" and river_dry and ((_tile_hash(x, y) & 3) != 0):
						sp_nm = "tile_dry"
					else:
						sp_nm = _tile_sprite_name(kind, x, y, water_frame)
					if settled:
						_draw_sprite(sp_nm, wp.x, wp.y)
					else:
						var p: float = _tile_progress(ch_t, lx, ly)
						if p > 0.0:
							_draw_sprite(sp_nm, wp.x, wp.y + (1.0 - _ease_out_cubic(p)) * RISE_PIXELS, Color(1, 1, 1, clampf(p * 2.2, 0.0, 1.0)))

			if settled:
				if not cw.is_chunk_settled(cx_i, cy_i + 1):
					for lx in range(ChunkWorld.CHUNK):
						var wp_s: Vector2 = Iso.grid_to_world(float(ox + lx), float(oy + ChunkWorld.CHUNK - 1))
						_draw_sprite("cliff_l", wp_s.x, wp_s.y)
				if not cw.is_chunk_settled(cx_i + 1, cy_i):
					for ly in range(ChunkWorld.CHUNK):
						var wp_e: Vector2 = Iso.grid_to_world(float(ox + ChunkWorld.CHUNK - 1), float(oy + ly))
						_draw_sprite("cliff_r", wp_e.x, wp_e.y)

			if bool(ch["raised"]):
				for blk in ch["blocks"]:
					var alpha: float = 1.0
					var rise: float = 0.0
					if not settled:
						var pb: float = _tile_progress(ch_t, int(blk[2]), int(blk[3]))
						if pb <= 0.0:
							continue
						alpha = clampf(pb * 2.2, 0.0, 1.0)
						rise = (1.0 - _ease_out_cubic(pb)) * RISE_PIXELS
					items.append([float(int(blk[0]) + int(blk[1])), 0, "block", blk, alpha, rise])
					if settled and not dry and (str(blk[8]) == "fall" or str(blk[9]) == "fall"):
						var wp_f: Vector2 = Iso.grid_to_world(float(blk[0]), float(blk[1]))
						var side_x: float = -8.0 if str(blk[8]) == "fall" else 8.0
						var drop_f: int = int(blk[6]) if str(blk[8]) == "fall" else int(blk[7])
						foam_points.append(Vector2(wp_f.x + side_x, wp_f.y + 4.0 - float(int(blk[4]) - drop_f) * Iso.LEVEL_PX))

			for o in ch["objects"]:
				var wp_o: Vector2 = o["world_pos"]
				var def: Dictionary = o["def"]
				var sp_o: String = _object_sprite_name(def, int(o["x"]), int(o["y"]))
				var oy_w: float = wp_o.y - float(o["lift"])
				if settled:
					if wp_o.x < left - 64.0 or wp_o.x > right + 64.0 or oy_w < top - 10.0 or oy_w > bottom + 130.0:
						continue
					if def["category"] == "water":
						oy_w += roundf(sin(world_time * 1.6 + float(o["x"]) * 1.3 + float(o["y"])) * 0.8)
					items.append([float(o["depth"]), 1, "sprite", sp_o, wp_o.x, oy_w, Color.WHITE, false, _sway(float(def["sway"]), int(o["x"]), int(o["y"]))])
				else:
					var lxo: int = roundi(float(o["cx"])) - ox
					var lyo: int = roundi(float(o["cy"])) - oy
					var delay_o: float = float(2 * ChunkWorld.CHUNK - 2 - (lxo + lyo)) / float(2 * ChunkWorld.CHUNK - 2) * TILE_SPAN + OBJECT_LAG
					var po: float = clampf((ch_t - delay_o) / OBJECT_TIME, 0.0, 1.0)
					if po > 0.0:
						items.append([float(o["depth"]), 1, "sprite", sp_o, wp_o.x, oy_w + (1.0 - _ease_out_back(po)) * OBJECT_RISE, Color(1, 1, 1, clampf(po * 2.0, 0.0, 1.0)), false, 0.0])
	else:
		# Fallback MapData datar
		for d_i in range(map_data.width + map_data.height - 1):
			for y in range(map_data.height):
				var x: int = d_i - y
				if x < 0 or x >= map_data.width:
					continue
				var wp: Vector2 = Iso.grid_to_world(float(x), float(y))
				if wp.x < left - 36.0 or wp.x > right + 36.0 or wp.y < top - 24.0 or wp.y > bottom + 36.0:
					continue
				_draw_sprite(_tile_sprite_name(map_data.kind_at(x, y), x, y, water_frame), wp.x, wp.y)
		for o in map_data.objects:
			var wp_o: Vector2 = o["world_pos"]
			var def: Dictionary = o["def"]
			items.append([float(o["depth"]), 1, "sprite", _object_sprite_name(def, int(o["x"]), int(o["y"])), wp_o.x, wp_o.y, Color.WHITE, false, _sway(float(def["sway"]), int(o["x"]), int(o["y"]))])

	# Panduan Pola Penanaman tipis di atas lahan kebun (14..23, 24..29)
	if show_pattern_guide and active_pattern != "bebas":
		for gy_p in range(24, 30):
			for gx_p in range(14, 24):
				var wp_g: Vector2 = Iso.grid_to_world(float(gx_p), float(gy_p))
				if wp_g.x < left - 24.0 or wp_g.x > right + 24.0 or wp_g.y < top - 24.0 or wp_g.y > bottom + 24.0:
					continue
				var z: int = PlantingTechniques.pattern_zone(gx_p, gy_p, active_pattern)
				var zcol: Color = Color(0.98, 0.80, 0.28, 0.24) if z == 0 else Color(0.32, 0.88, 0.56, 0.24)
				var bcol: Color = Color(0.98, 0.84, 0.36, 0.52) if z == 0 else Color(0.38, 0.94, 0.62, 0.52)
				var gpts := PackedVector2Array([
					Vector2(wp_g.x, wp_g.y - 7.0),
					Vector2(wp_g.x + 14.0, wp_g.y),
					Vector2(wp_g.x, wp_g.y + 7.0),
					Vector2(wp_g.x - 14.0, wp_g.y),
				])
				draw_colored_polygon(gpts, zcol)
				draw_polyline(PackedVector2Array([gpts[0], gpts[1], gpts[2], gpts[3], gpts[0]]), bcol, 1.0)

	# Tanah tercangkul, overlay agronomi lahan & tanaman
	if farm != null:
		for key in farm.plots.keys():
			var wp_p: Vector2 = Iso.grid_to_world(float(key.x), float(key.y))
			if wp_p.x < left - 24.0 or wp_p.x > right + 24.0 or wp_p.y < top - 24.0 or wp_p.y > bottom + 24.0:
				continue
			var pl: Dictionary = farm.plots[key]
			var wl: int = int(pl.get("water_level", 1 if bool(pl["watered"]) else 0))
			var need_w: int = farm.water_need_for(pl)
			var till_st: int = int(pl.get("till_stage", 1))
			if wl <= 0:
				_draw_sprite("tile_tilled", wp_p.x, wp_p.y, Color(0.86, 0.80, 0.75) if till_st >= 2 else Color.WHITE)
			elif wl < need_w:
				_draw_sprite("tile_tilled_wet", wp_p.x, wp_p.y, Color(1.15, 1.10, 1.05))
			else:
				_draw_sprite("tile_tilled_wet", wp_p.x, wp_p.y)
			# Strip jerami mulsa organik
			if int(pl.get("mulch_days", 0)) > 0:
				draw_rect(Rect2(roundf(wp_p.x) - 8.0, roundf(wp_p.y) - 1.0, 5.0, 1.5), Color(0.90, 0.76, 0.36, 0.85))
				draw_rect(Rect2(roundf(wp_p.x) + 3.0, roundf(wp_p.y) + 1.0, 5.0, 1.5), Color(0.82, 0.66, 0.28, 0.85))
			# Shimmer biru genangan berlebih (moisture > 85 tanpa drainase)
			if int(pl.get("moisture", 45)) > 85 and not farm.is_drained_tile(key):
				var shim: float = 0.28 + 0.10 * sin(world_time * 4.0 + float(key.x + key.y))
				var wpts := PackedVector2Array([
					Vector2(wp_p.x, wp_p.y - 6.0),
					Vector2(wp_p.x + 12.0, wp_p.y),
					Vector2(wp_p.x, wp_p.y + 6.0),
					Vector2(wp_p.x - 12.0, wp_p.y),
				])
				draw_colored_polygon(wpts, Color(0.24, 0.62, 0.96, shim))
			# Unit irigasi (sprinkler biru mini)
			if bool(pl.get("has_irrigation", false)):
				var ix: float = roundf(wp_p.x) - 10.0
				var iy: float = roundf(wp_p.y) - 4.0
				draw_rect(Rect2(ix - 1.0, iy - 3.0, 4.0, 5.0), Color(0.10, 0.18, 0.28))
				draw_rect(Rect2(ix, iy - 2.0, 2.0, 3.0), Color(0.32, 0.72, 0.98))
				draw_rect(Rect2(ix - 1.0, iy - 4.0, 4.0, 2.0), Color(0.62, 0.88, 1.0))
			# Unit drainase (kisi abu-biru mini)
			if bool(pl.get("has_drainage", false)):
				var dx_r: float = roundf(wp_p.x) + 6.0
				var dy_r: float = roundf(wp_p.y) - 2.0
				draw_rect(Rect2(dx_r, dy_r, 5.0, 4.0), Color(0.14, 0.18, 0.22))
				draw_rect(Rect2(dx_r + 1.0, dy_r + 1.0, 1.0, 2.0), Color(0.45, 0.72, 0.92))
				draw_rect(Rect2(dx_r + 3.0, dy_r + 1.0, 1.0, 2.0), Color(0.45, 0.72, 0.92))
			# Perangkap Tikus aktif (papan kayu + kawat + umpan kuning)
			if int(pl.get("rodent_trap_days", 0)) > 0:
				var tx_r: float = roundf(wp_p.x) - 10.0
				var ty_r: float = roundf(wp_p.y) + 1.0
				draw_rect(Rect2(tx_r - 1.0, ty_r - 1.0, 7.0, 5.0), Color(0.18, 0.11, 0.06))
				draw_rect(Rect2(tx_r, ty_r, 5.0, 3.0), Color(0.68, 0.46, 0.24))
				draw_rect(Rect2(tx_r + 1.0, ty_r - 1.0, 3.0, 2.0), Color(0.76, 0.80, 0.84))
				draw_rect(Rect2(tx_r + 2.0, ty_r + 1.0, 1.0, 1.0), Color(0.98, 0.82, 0.24))
			# Indikator gulma (tuft hijau kecil)
			var wlv: int = int(pl.get("weed_level", 0))
			if wlv > 0:
				draw_rect(Rect2(roundf(wp_p.x) - 6.0, roundf(wp_p.y) - 3.0, 2.0, 3.0), Color(0.32, 0.60, 0.18))
				draw_rect(Rect2(roundf(wp_p.x) - 4.0, roundf(wp_p.y) - 2.0, 1.0, 2.0), Color(0.48, 0.74, 0.26))
				if wlv >= 2:
					draw_rect(Rect2(roundf(wp_p.x) + 4.0, roundf(wp_p.y) - 4.0, 2.0, 4.0), Color(0.28, 0.52, 0.14))
					draw_rect(Rect2(roundf(wp_p.x) + 2.0, roundf(wp_p.y) - 3.0, 2.0, 3.0), Color(0.44, 0.70, 0.22))
			if pl["crop"] != null:
				var st: int = int(pl["stage"])
				var v_id: String = str(pl.get("variety", "reguler"))
				var status_s: String = str(pl.get("status", ""))
				var sp_mode: String = str(pl.get("spacing", "sedang"))
				var sc_n: int = int(pl.get("seed_count", 1))
				var csys: Dictionary = farm.cropping_system_at(key, active_pattern)
				var ck: String = str(csys["kind"])
				# Aura hijau tipis sinergi Tumpang Sari penuh (beda klasifikasi)
				if ck == "intercrop_class":
					var ic_a: float = 0.30 + 0.10 * sin(world_time * 3.0 + float(key.x * 2 + key.y))
					var ipts := PackedVector2Array([
						Vector2(wp_p.x, wp_p.y - 6.5),
						Vector2(wp_p.x + 12.0, wp_p.y),
						Vector2(wp_p.x, wp_p.y + 6.5),
						Vector2(wp_p.x - 12.0, wp_p.y),
					])
					draw_polyline(PackedVector2Array([ipts[0], ipts[1], ipts[2], ipts[3], ipts[0]]), Color(0.42, 0.96, 0.52, ic_a), 1.0)
				# Penanda pot/tanah tipis saat baru tanam pindah
				if str(pl.get("method", "direct")) == "transplant" and bool(pl.get("transplant_fresh", false)):
					draw_rect(Rect2(roundf(wp_p.x) - 3.0, roundf(wp_p.y) - 1.0, 6.0, 2.5), Color(0.76, 0.54, 0.32, 0.9))
				# Tunas ekstra visual untuk kepadatan (jumlah benih & jarak)
				if st <= 1 and sc_n >= 2:
					var dx_sp: float = 3.0 if sp_mode == "rapat" else (6.0 if sp_mode == "lebar" else 4.5)
					draw_rect(Rect2(roundf(wp_p.x - dx_sp) - 1.0, roundf(wp_p.y) - 2.0, 2.0, 2.0), Color(0.44, 0.84, 0.34, 0.95))
					if sc_n >= 3:
						draw_rect(Rect2(roundf(wp_p.x + dx_sp) - 1.0, roundf(wp_p.y) - 1.0, 2.0, 2.0), Color(0.56, 0.92, 0.42, 0.95))
				var crop_tint: Color = Color.WHITE
				var eff_tid_v: String = CropCare.effective_threat_id(pl)
				var crop_sy: float = 1.0
				if eff_tid_v == "wereng":
					crop_tint = Color(1.16, 0.76, 0.42)   # hopperburn cokelat-oranye
				elif eff_tid_v == "tikus":
					crop_tint = Color(0.92, 0.86, 0.76)
					crop_sy = 0.80
				elif eff_tid_v == "blas":
					crop_tint = Color(0.84, 0.90, 0.84)   # hijau pucat-kelabu
				elif eff_tid_v == "tungro":
					crop_tint = Color(1.18, 0.92, 0.30)   # kuning-jingga virus + kerdil
					crop_sy = 0.76
				elif int(pl.get("stress_days", 0)) > 0 or bool(pl.get("transplant_shock", false)):
					crop_tint = Color(1.10, 0.86, 0.68)
				elif v_id == "lokal":
					crop_tint = Color(0.93, 0.91, 0.86)
				elif v_id == "unggul":
					crop_tint = Color(0.94, 1.06, 0.94)
				elif v_id == "premium":
					crop_tint = Color(1.08, 1.02, 0.84)
				var warn_tag: String = eff_tid_v if not eff_tid_v.is_empty() else status_s
				if warn_tag.is_empty():
					if int(pl.get("stress_days", 0)) > 0 or bool(pl.get("transplant_shock", false)) or bool(pl.get("forked_root", false)):
						warn_tag = "stress"
					elif ck == "monoculture":
						warn_tag = "mono"
				var health_v: int = clampi(int(pl.get("health", 100)), 0, 100)
				var has_shield: bool = int(pl.get("pest_shield_days", 0)) > 0 or int(pl.get("disease_shield_days", 0)) > 0
				items.append([float(key.x + key.y), 1, "sprite", "crop_%s_%d" % [pl["crop"], st], wp_p.x, wp_p.y, crop_tint, false, _sway(0.7, key.x, key.y) if st > 0 else 0.0, warn_tag, health_v, has_shield, st, crop_sy])

	# Kursor tile (tanah datar langsung, di bukit digambar di atas bloknya)
	if player != null and player.has_path():
		var path_pts: Array[Vector2i] = player.path
		for pi in range(path_pts.size()):
			var pt_i: Vector2i = path_pts[pi]
			var wp_pt: Vector2 = Iso.grid_to_world(float(pt_i.x), float(pt_i.y))
			wp_pt.y -= map_data.lift_at(float(pt_i.x), float(pt_i.y))
			if pi == path_pts.size() - 1:
				draw_arc(wp_pt, 6.0, 0.0, TAU, 16, Color(0.98, 0.82, 0.34, 0.78), 1.5)
				draw_circle(wp_pt, 2.0, Color(1.0, 0.94, 0.62, 0.92))
			else:
				draw_circle(wp_pt, 1.5, Color(0.98, 0.82, 0.34, 0.55))

	var cursor_block_depth: float = -99999.0
	var cursor_pos := Vector2.ZERO
	var cursor_mode: String = ""
	var cursor_tx: int = -99999
	var cursor_ty: int = -99999
	if not cursor_tile.is_empty():
		cursor_tx = int(cursor_tile["x"])
		cursor_ty = int(cursor_tile["y"])
		cursor_mode = str(cursor_tile["mode"])
		var ch_lift: float = map_data.lift_at(float(cursor_tx), float(cursor_ty))
		var wp_c: Vector2 = Iso.grid_to_world(float(cursor_tx), float(cursor_ty))
		if ch_lift > 0.0:
			cursor_block_depth = float(cursor_tx + cursor_ty)
			cursor_pos = Vector2(wp_c.x, wp_c.y - ch_lift)
		else:
			_draw_sprite("cursor_" + cursor_mode, wp_c.x, wp_c.y)

	# Entitas dinamis: player, NPC, critter
	for cr in critters:
		if cr.hidden:
			continue
		var cr_d: float = cr.depth()
		items.append([cr_d, 2, "critter", cr])
	for n in npcs:
		if n.hidden:
			continue
		var nd: float = n.depth()
		var ntx: int = roundi(n.gx)
		var nty: int = roundi(n.gy)
		if map_data.height_at(ntx, nty) > 0:
			nd = maxf(nd, float(ntx + nty))
		items.append([nd, 2, "npc", n])
	if player != null:
		var pd: float = player.depth()
		var ptx: int = roundi(player.gx)
		var pty: int = roundi(player.gy)
		if map_data.height_at(ptx, pty) > 0:
			pd = maxf(pd, float(ptx + pty))
		items.append([pd, 2, "player", player])

	items.sort_custom(func(a: Array, b: Array) -> bool:
		if not is_equal_approx(float(a[0]), float(b[0])):
			return float(a[0]) < float(b[0])
		return int(a[1]) < int(b[1])
	)

	for it in items:
		var kind_it: String = it[2]
		if kind_it == "block":
			_draw_block(it[3], fall_frame, float(it[4]), float(it[5]))
			if cursor_mode != "" and is_equal_approx(float(it[0]), cursor_block_depth) and int(it[3][0]) == cursor_tx and int(it[3][1]) == cursor_ty:
				_draw_sprite("cursor_" + cursor_mode, cursor_pos.x, cursor_pos.y)
		elif kind_it == "sprite":
			var sy_it: float = float(it[13]) if it.size() >= 14 else 1.0
			_draw_sprite(it[3], float(it[4]), float(it[5]), it[6], bool(it[7]), float(it[8]), sy_it)
			var cx_i: float = roundf(float(it[4]))
			var cy_i: float = roundf(float(it[5]))
			if it.size() >= 10 and not str(it[9]).is_empty():
				var tag_s: String = str(it[9])
				if tag_s == "wereng":
					# Titik serangga cokelat kecil berkedip/melompat di pangkal batang
					var hop: float = roundf(absf(sin(world_time * 7.5 + cx_i)) * 3.0)
					draw_rect(Rect2(cx_i - 5.0, cy_i - 4.0 - hop, 2.0, 2.0), Color(0.28, 0.14, 0.06))
					draw_rect(Rect2(cx_i + 3.0, cy_i - 6.0 - (3.0 - hop), 2.0, 2.0), Color(0.36, 0.18, 0.08))
				elif tag_s == "tikus":
					# Goresan tanah gelap bekas gigitan tikus di pinggir petak
					draw_rect(Rect2(cx_i - 6.0, cy_i - 1.0, 4.0, 2.0), Color(0.18, 0.12, 0.08, 0.92))
					draw_rect(Rect2(cx_i + 2.0, cy_i + 1.0, 3.0, 2.0), Color(0.18, 0.12, 0.08, 0.92))
				elif tag_s == "blas":
					# Bercak belah ketupat abu-cokelat di tengah daun
					draw_rect(Rect2(cx_i - 4.0, cy_i - 11.0, 3.0, 2.0), Color(0.36, 0.34, 0.30, 0.95))
					draw_rect(Rect2(cx_i + 1.0, cy_i - 8.0, 3.0, 2.0), Color(0.42, 0.38, 0.32, 0.95))
				var ind_col: Color = Color(0.95, 0.30, 0.25)
				if tag_s == "wereng":
					ind_col = Color(0.88, 0.42, 0.16)
				elif tag_s == "tikus":
					ind_col = Color(0.56, 0.40, 0.26)
				elif tag_s == "blas":
					ind_col = Color(0.62, 0.68, 0.74)
				elif tag_s == "tungro" or tag_s == "disease":
					ind_col = Color(0.96, 0.80, 0.18)
				elif tag_s == "stress":
					ind_col = Color(0.98, 0.56, 0.16)
				elif tag_s == "mono":
					ind_col = Color(0.84, 0.62, 0.34)
				var ox_ind: float = 4.0 if tag_s == "mono" else -2.0
				draw_rect(Rect2(cx_i + ox_ind, cy_i - 22.0, 4.0, 4.0), Color(0.08, 0.04, 0.02))
				draw_rect(Rect2(cx_i + ox_ind + 1.0, cy_i - 21.0, 2.0, 2.0), ind_col)
			if it.size() >= 13:
				var h_val: int = int(it[10])
				var shield_on: bool = bool(it[11])
				var st_val: int = int(it[12])
				if h_val < 85 or (it.size() >= 10 and not str(it[9]).is_empty() and str(it[9]) != "mono"):
					var hcol: Color = CropCare.health_tier(h_val)["color"]
					draw_rect(Rect2(cx_i - 7.0, cy_i - 26.0, 14.0, 3.0), Color(0.08, 0.04, 0.02, 0.9))
					var fw: float = maxf(1.0, roundf(12.0 * float(h_val) / 100.0))
					draw_rect(Rect2(cx_i - 6.0, cy_i - 25.0, fw, 1.0), hcol)
				if shield_on:
					draw_rect(Rect2(cx_i + 6.0, cy_i - 16.0, 3.0, 3.0), Color(0.10, 0.22, 0.22))
					draw_rect(Rect2(cx_i + 7.0, cy_i - 15.0, 1.0, 1.0), Color(0.36, 0.92, 0.84))
				if st_val >= 3 and (int(world_time * 4.0) % 2 == 0):
					draw_rect(Rect2(cx_i - 1.0, cy_i - 29.0, 2.0, 2.0), Color(1.0, 0.92, 0.44, 0.95))
		elif kind_it == "critter":
			var cr: CritterEntity = it[3]
			var cp: Vector2 = cr.world_position()
			if cr.kind == "bird" and cr.state == "fly":
				draw_rect(Rect2(roundf(cp.x) - 2.0, roundf(cp.y) - 1.0, 5.0, 2.0), Color(0.04, 0.08, 0.06, 0.25))
			_draw_sprite(cr.frame_name(), roundf(cp.x), roundf(cp.y + cr.draw_offset_y()), cr.tint, cr.facing_left)
		elif kind_it == "npc":
			var n_ent: NPCEntity = it[3]
			var np: Vector2 = n_ent.world_position()
			_draw_sprite(n_ent.frame_name(), roundf(np.x), roundf(np.y - n_ent.lift), n_ent.tint, n_ent.facing == "left")
			if n_ent.role == "tengkulak":
				var bob_t: float = sin(world_time * 4.5 + n_ent.anim_t) * 2.0
				var bx: float = roundf(np.x)
				var by: float = roundf(np.y - n_ent.lift - 36.0 + bob_t)
				draw_rect(Rect2(bx - 6.0, by - 6.0, 12.0, 12.0), Color(0.16, 0.10, 0.04, 0.90))
				draw_rect(Rect2(bx - 5.0, by - 5.0, 10.0, 10.0), Color(0.98, 0.80, 0.24, 0.95), false, 1.0)
				draw_texture_rect(Game.sprites.get_tex("icon_coin"), Rect2(bx - 4.0, by - 4.0, 8.0, 8.0), false)
		elif kind_it == "player":
			var pp: Vector2 = player.world_position()
			var py: float = roundf(pp.y - player.lift)
			var behind: bool = player.is_acting() and not player.action_icon.is_empty() and player.facing == "up"
			if behind:
				_draw_player_tool(Vector2(roundf(pp.x), py))
			_draw_sprite(player.frame_name(), roundf(pp.x), py, Color.WHITE, player.facing == "left")
			if player.is_acting() and not player.action_icon.is_empty() and not behind:
				_draw_player_tool(Vector2(roundf(pp.x), py))

	for p in _particles:
		var a: float = minf(1.0, (float(p[4]) / float(p[5])) * 1.5)
		var c: Color = p[6]
		var sz: float = float(p[7])
		draw_rect(Rect2(roundf(float(p[0])), roundf(float(p[1])), sz, sz), Color(c.r, c.g, c.b, a))
	for s in _puffs:
		var k: float = float(s[2]) / float(s[3])
		var sz_s: float = 2.0 + float(int(k * 4.0))
		draw_rect(Rect2(roundf(float(s[0])) - sz_s * 0.5, roundf(float(s[1])) - sz_s * 0.5, sz_s, sz_s), Color(0.93, 0.93, 0.95, 0.42 * (1.0 - k)))


class _HaloOverlay extends Node2D:
	var world_view: WorldView

	func _draw() -> void:
		if world_view == null:
			return
		var left: float = world_view.camera_center.x - world_view.view_size.x * 0.5
		var right: float = world_view.camera_center.x + world_view.view_size.x * 0.5
		var top: float = world_view.camera_center.y - world_view.view_size.y * 0.5
		var bottom: float = world_view.camera_center.y + world_view.view_size.y * 0.5
		var cx: float = world_view.camera_center.x
		var cy: float = world_view.camera_center.y

		var cloud_str: float = 1.0 if (world_view.weather == "clear" or world_view.weather == "wind") else (0.5 if world_view.weather == "fog" else 0.0)
		cloud_str *= (1.0 - 0.7 * world_view.night_amount)
		if cloud_str > 0.02:
			for c in world_view._clouds:
				var tex: Texture2D = Game.sprites.get_tex("cloud_%d" % int(c[2]))
				var anc: Vector2 = Game.sprites.get_anchor("cloud_%d" % int(c[2]))
				var wx: float = cx + fposmod(float(c[0]) - cx, WRAP_W) - WRAP_W * 0.5
				var wy: float = cy + fposmod(float(c[1]) - cy, WRAP_H) - WRAP_H * 0.5
				draw_texture(tex, Vector2(roundf(wx - anc.x), roundf(wy - anc.y)), Color(0.04, 0.08, 0.16, 0.17 * cloud_str))

		if world_view.night_amount <= 0.01:
			return
		var glow: Texture2D = Game.sprites.get_tex("glow")
		var gsz: Vector2 = glow.get_size()
		var n: float = world_view.night_amount
		var lights: Array = world_view._active_lights()
		for i in range(lights.size()):
			var l: Array = lights[i]
			var lx: float = float(l[0])
			var ly: float = float(l[1])
			var r: float = float(l[2])
			if lx < left - 80.0 or lx > right + 80.0 or ly < top - 80.0 or ly > bottom + 80.0:
				continue
			var flick: float = 0.9 + 0.1 * sin(world_view.world_time * 5.0 + float(i) * 1.7)
			var sz1: Vector2 = gsz * (r / 64.0)
			var sz2: Vector2 = sz1 * 0.42
			draw_texture_rect(glow, Rect2(Vector2(roundf(lx), roundf(ly)) - sz1 * 0.5, sz1), false, Color(1.0, 0.80, 0.42, 0.45 * n * flick))
			draw_texture_rect(glow, Rect2(Vector2(roundf(lx), roundf(ly)) - sz2 * 0.5, sz2), false, Color(1.0, 0.93, 0.66, 0.50 * n * flick))

		# Kunang-kunang malam
		if world_view.fireflies_strength > 0.01 and n > 0.2:
			for f in world_view._flies:
				var fx: float = cx + fposmod(float(f[0]) - cx, WRAP_W) - WRAP_W * 0.5
				var fy: float = cy + fposmod(float(f[1]) - cy, WRAP_H) - WRAP_H * 0.5
				var a: float = (0.5 + 0.5 * sin(float(f[2]) * 2.3)) * n * world_view.fireflies_strength
				if a > 0.08:
					var fsz: Vector2 = gsz * 0.22
					draw_texture_rect(glow, Rect2(Vector2(roundf(fx), roundf(fy)) - fsz * 0.5, fsz), false, Color(0.78, 1.0, 0.45, 0.35 * a))
					draw_rect(Rect2(roundf(fx), roundf(fy), 1.0, 1.0), Color(0.92, 1.0, 0.62, a))
