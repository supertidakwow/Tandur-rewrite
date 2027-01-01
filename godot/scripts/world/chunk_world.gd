class_name ChunkWorld
extends MapData
## Dunia chunk 16x16 tanpa batas (mendukung koordinat negatif, elevasi 0-2, tangga, 7 biome, dan kabut).
## Peta anchor Desa Sekar (farm.json) disalin ke chunk (0..2, 0..2) dan selalu terbuka.

const CHUNK: int = 16
const REVEAL_RADIUS: float = 9.0
const REVEAL_SECONDS: float = 1.8
const ANCHOR_X0: int = 0
const ANCHOR_Y0: int = 0
const ANCHOR_X1: int = 2
const ANCHOR_Y1: int = 2

const CHUNK_CAPS: Dictionary = {
	"tree": 34, "bush": 8, "rock": 18, "flower": 24, "tuft": 46, "decor": 14, "reed": 12, "water": 6,
}

const BIOME_NAMES: Dictionary = {
	"home": "Desa Sekar",
	"city": "Pusat Kota · Kota Lembah",
	"meadow": "Padang Rumput",
	"forest": "Hutan Kecil",
	"pond": "Telaga",
	"rocky": "Bukit Batu",
	"fields": "Lahan Terbuka",
	"falls": "Air Terjun Lentera",
}

const CITY_CHUNKS: Array[Vector2i] = [
	Vector2i(3, 1),
	Vector2i(4, 1),
	Vector2i(3, 2),
	Vector2i(4, 2),
]

const FORCED_BIOMES: Dictionary = {
	Vector2i(3, 1): "city",
	Vector2i(4, 1): "city",
	Vector2i(3, 2): "city",
	Vector2i(4, 2): "city",
	Vector2i(1, 3): "fields",
	Vector2i(-1, 1): "fields",
	Vector2i(1, -1): "meadow",
	Vector2i(3, 3): "pond",
	Vector2i(-1, -1): "forest",
	Vector2i(3, -1): "rocky",
	Vector2i(0, -1): "rocky",
	Vector2i(-2, 1): "falls",
}

var world_seed: int = 20240
var chunks: Dictionary = {}   # Vector2i(cx, cy) -> Dictionary{cx, cy, biome, ground, height, ramps, raised, objects, entities, anchor, state, t}


static func _fdiv(v: int, d: int) -> int:
	return floori(float(v) / float(d))


static func _pmod(v: int, d: int) -> int:
	return posmod(v, d)


static func mix_seed(seed_val: int, cx: int, cy: int, salt: int = 0) -> int:
	return ((seed_val * 2654435761) ^ (cx * 73856093) ^ (cy * 19349663) ^ (salt * 83492791)) & 0x7FFFFFFF


static func ring_of(cx: int, cy: int) -> int:
	var dx: int = maxi(maxi(ANCHOR_X0 - cx, 0), cx - ANCHOR_X1)
	var dy: int = maxi(maxi(ANCHOR_Y0 - cy, 0), cy - ANCHOR_Y1)
	return maxi(dx, dy)


static func biome_for(seed_val: int, cx: int, cy: int) -> String:
	if ring_of(cx, cy) == 0:
		return "home"
	var key := Vector2i(cx, cy)
	if FORCED_BIOMES.has(key):
		return str(FORCED_BIOMES[key])
	var rng := RandomNumberGenerator.new()
	rng.seed = mix_seed(seed_val, cx, cy, 1)
	var r: float = rng.randf()
	if r < 0.28:
		return "meadow"
	if r < 0.52:
		return "forest"
	if r < 0.64:
		return "fields"
	if r < 0.74:
		return "pond"
	if r < 0.82:
		return "falls"
	return "rocky"


static func _pick(rng: RandomNumberGenerator, arr: Array) -> String:
	return str(arr[rng.randi_range(0, arr.size() - 1)])


static func is_city_chunk(cx: int, cy: int) -> bool:
	return (cx == 3 or cx == 4) and (cy == 1 or cy == 2)


static func _generate_city_chunk(cx: int, cy: int) -> Dictionary:
	var ox: int = cx * CHUNK
	var oy: int = cy * CHUNK
	var g: Array = []
	var hgt: Array = []
	for ly in range(CHUNK):
		var ty: int = oy + ly
		var gr: Array[String] = []
		var hr: Array[int] = []
		for lx in range(CHUNK):
			var tx: int = ox + lx
			var ch_g: String = "g"
			# Alun-alun & kawasan pasar batu besar
			if tx >= 50 and tx <= 77 and ty >= 20 and ty <= 41:
				ch_g = "c"
			# Boulevard batu utara-selatan & barat-timur
			if (tx >= 54 and tx <= 56) or (tx >= 70 and tx <= 72):
				if ty >= 17 and ty <= 43:
					ch_g = "c"
			if (ty >= 22 and ty <= 24) or (ty >= 38 and ty <= 40):
				if tx >= 48 and tx <= 77:
					ch_g = "c"
			# Jalur masuk barat dari jalan Desa Sekar
			if tx >= 48 and tx <= 54 and ((ty >= 17 and ty <= 18) or (ty >= 22 and ty <= 24)):
				ch_g = "d"
			# Tepi taman rumput di sisi terluar kota
			if tx <= 49 and (ty < 17 or (ty > 18 and ty < 22) or ty > 24):
				ch_g = "g"
			if tx >= 78 or ty <= 16 or ty >= 44:
				ch_g = "g"
			gr.append(ch_g)
			hr.append(0)
		g.append(gr)
		hgt.append(hr)

	var placed: Array = []
	var ents: Array[Dictionary] = []
	var add_o := func(t_nm: String, tx: int, ty: int) -> void:
		placed.append([t_nm, tx, ty])
	var add_int := func(ident: String, tx: int, ty: int, sc: String, pr: String) -> void:
		ents.append({"type": "interact", "id": ident, "x": tx, "y": ty, "script": sc, "prompt": pr})

	if cx == 3 and cy == 1:
		# Bangunan & 4 lapak barat-utara
		add_o.call("house_blue", 50, 17)
		add_o.call("house", 58, 17)
		add_o.call("stall", 51, 20)
		add_o.call("stall", 58, 20)
		add_o.call("stall", 51, 26)
		add_o.call("stall", 58, 26)
		# Decor (12 <= 14)
		add_o.call("signpost", 49, 21)
		add_int.call("city_gate_sign", 49, 21, "@city_sign", "Papan Kota")
		add_o.call("flag", 49, 22)
		add_o.call("flag", 49, 24)
		add_o.call("lamp_post", 54, 21)
		add_o.call("lamp_post", 56, 21)
		add_o.call("lamp_post", 54, 25)
		add_o.call("lamp_post", 56, 25)
		add_o.call("crates", 50, 20)
		add_o.call("crates", 57, 20)
		add_o.call("barrel", 53, 20)
		add_o.call("flowerbed", 53, 18)
		add_o.call("flowerbed", 57, 18)
		# Pohon (6) & bunga (8)
		for p in [[48, 16], [53, 16], [57, 16], [62, 16], [48, 26], [48, 29]]:
			add_o.call("tree_oak", p[0], p[1])
		for f in [["flower_yellow", 49, 16], ["flower_red", 51, 16], ["flower_blue", 59, 16], ["flower_white", 61, 16], ["flower_yellow", 48, 20], ["flower_red", 48, 22], ["flower_blue", 48, 27], ["flower_white", 48, 30]]:
			add_o.call(f[0], f[1], f[2])
		ents.append({"type": "critter", "kind": "bird", "x": 54, "y": 24, "count": 2, "radius": 3.0})
	elif cx == 4 and cy == 1:
		# Bangunan & 4 lapak timur-utara (Pupuk, Sarana, Pos Tengkulak, Ekspor)
		add_o.call("house_green", 66, 17)
		add_o.call("house_blue", 73, 17)
		add_o.call("stall", 66, 20)
		add_o.call("stall", 73, 20)
		add_o.call("stall", 66, 26)
		add_o.call("stall", 73, 26)
		# Decor (12 <= 14)
		add_o.call("well", 64, 28)
		add_int.call("city_well", 64, 28, "@city_well", "Isi Air")
		add_o.call("noticeboard", 69, 25)
		add_int.call("city_board", 69, 25, "@city_board", "Berita Pasar")
		add_o.call("lamp_post", 70, 21)
		add_o.call("lamp_post", 72, 21)
		add_o.call("lamp_post", 70, 25)
		add_o.call("lamp_post", 72, 25)
		add_o.call("flag", 65, 20)
		add_o.call("flag", 75, 20)
		add_o.call("cart", 69, 28)
		add_o.call("crates", 65, 26)
		add_o.call("crates", 75, 26)
		add_o.call("bench", 68, 29)
		add_int.call("city_bench_1", 68, 29, "@sit", "Duduk")
		# Pohon (6) & bunga (8)
		for p in [[65, 16], [69, 16], [73, 16], [78, 16], [78, 26], [78, 29]]:
			add_o.call("tree_sakura" if p[0] == 78 else "tree_birch", p[0], p[1])
		for f in [["flower_white", 66, 16], ["flower_red", 68, 16], ["flower_yellow", 74, 16], ["flower_blue", 76, 16], ["flower_red", 78, 20], ["flower_yellow", 78, 22], ["flower_white", 78, 27], ["flower_blue", 78, 30]]:
			add_o.call(f[0], f[1], f[2])
		ents.append({"type": "critter", "kind": "butterfly", "x": 70, "y": 24, "count": 3, "radius": 3.0})
	elif cx == 3 and cy == 2:
		# Kawasan gudang barat & hunian selatan
		add_o.call("barn", 50, 33)
		add_o.call("barn", 58, 33)
		add_o.call("stall", 51, 36)
		add_o.call("hut", 58, 36)
		add_o.call("house", 50, 42)
		add_o.call("house_green", 58, 42)
		# Decor (11 <= 14)
		add_o.call("cart", 53, 35)
		add_o.call("cart", 57, 35)
		add_o.call("crates", 53, 36)
		add_o.call("crates", 60, 36)
		add_o.call("barrel", 50, 36)
		add_o.call("lamp_post", 54, 37)
		add_o.call("lamp_post", 56, 37)
		add_o.call("lamp_post", 54, 41)
		add_o.call("lamp_post", 56, 41)
		add_o.call("bench", 53, 40)
		add_int.call("city_bench_2", 53, 40, "@sit", "Duduk")
		add_o.call("flowerbed", 57, 40)
		# Pohon (6) & bunga (8)
		for p in [[48, 34], [48, 43], [49, 46], [53, 46], [57, 46], [62, 46]]:
			add_o.call("tree_oak", p[0], p[1])
		for f in [["flower_blue", 48, 36], ["flower_white", 48, 41], ["flower_yellow", 50, 46], ["flower_red", 52, 46], ["flower_blue", 58, 46], ["flower_white", 60, 46], ["flower_red", 63, 46], ["flower_yellow", 49, 45]]:
			add_o.call(f[0], f[1], f[2])
	else:
		# Kawasan gudang timur, 2 lapak selatan & hunian kota
		add_o.call("barn", 66, 33)
		add_o.call("house_blue", 73, 33)
		add_o.call("stall", 66, 36)
		add_o.call("stall", 73, 36)
		add_o.call("house", 66, 42)
		add_o.call("house_blue", 73, 42)
		# Decor (11 <= 14)
		add_o.call("cart", 69, 35)
		add_o.call("cart", 75, 35)
		add_o.call("crates", 65, 36)
		add_o.call("crates", 75, 36)
		add_o.call("barrel", 68, 36)
		add_o.call("lamp_post", 70, 37)
		add_o.call("lamp_post", 72, 37)
		add_o.call("lamp_post", 70, 41)
		add_o.call("lamp_post", 72, 41)
		add_o.call("bench", 68, 40)
		add_int.call("city_bench_3", 68, 40, "@sit", "Duduk")
		add_o.call("flag", 72, 33)
		# Pohon (6) & bunga (8)
		for p in [[78, 34], [78, 43], [65, 46], [69, 46], [73, 46], [77, 46]]:
			add_o.call("tree_maple" if p[0] == 78 else "tree_birch", p[0], p[1])
		for f in [["flower_red", 78, 36], ["flower_yellow", 78, 41], ["flower_white", 66, 46], ["flower_blue", 68, 46], ["flower_yellow", 74, 46], ["flower_red", 76, 46], ["flower_white", 79, 46], ["flower_blue", 77, 45]]:
			add_o.call(f[0], f[1], f[2])

	var rows: Array[String] = []
	for y in range(CHUNK):
		var s: String = ""
		for x in range(CHUNK):
			s += str(g[y][x])
		rows.append(s)

	return {
		"cx": cx,
		"cy": cy,
		"biome": "city",
		"ground": rows,
		"height": hgt,
		"ramps": {},
		"objects_raw": placed,
		"entities": ents,
	}


static func generate_chunk(seed_val: int, cx: int, cy: int, forced_biome: String = "", anchor_rect: Array = []) -> Dictionary:
	var biome: String = forced_biome if not forced_biome.is_empty() else biome_for(seed_val, cx, cy)
	if biome == "city":
		return _generate_city_chunk(cx, cy)
	var rng := RandomNumberGenerator.new()
	rng.seed = mix_seed(seed_val, cx, cy, 0)
	var ox: int = cx * CHUNK
	var oy: int = cy * CHUNK

	var g: Array = []
	var hgt: Array = []
	for _y in range(CHUNK):
		var gr: Array[String] = []
		var hr: Array[int] = []
		for _x in range(CHUNK):
			gr.append("g")
			hr.append(0)
		g.append(gr)
		hgt.append(hr)

	var ramps: Dictionary = {}      # Vector2i(lx, ly) -> Vector2i(dx, dy)
	var reserved: Dictionary = {}   # Vector2i(lx, ly) -> true
	for y in range(CHUNK):
		for x in range(CHUNK):
			if x == 7 or x == 8 or y == 7 or y == 8:
				reserved[Vector2i(x, y)] = true

	var placed: Array = []          # [type, abs_x, abs_y]
	var taken: Dictionary = {}      # Vector2i(lx, ly) -> true
	var ents: Array[Dictionary] = []

	var scatter := func(kinds: Array, count: int, gap: int = 2, blocking: bool = true, on_chars: String = "g", near_ch: String = "") -> void:
		var done_n: int = 0
		var tries: int = 0
		while done_n < count and tries < 400:
			tries += 1
			var x: int = rng.randi_range(0, CHUNK - 1)
			var y: int = rng.randi_range(0, CHUNK - 1)
			var lv := Vector2i(x, y)
			if not on_chars.contains(str(g[y][x])) or taken.has(lv) or ramps.has(lv):
				continue
			if near_ch.is_empty() and on_chars != "w" and reserved.has(lv):
				continue
			if not near_ch.is_empty():
				var touches: bool = false
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and nx < CHUNK and ny >= 0 and ny < CHUNK and str(g[ny][nx]) == near_ch:
						touches = true
						break
				if not touches:
					continue
			if blocking:
				var too_close: bool = false
				for tk in taken.keys():
					if maxi(absi(x - tk.x), absi(y - tk.y)) < gap:
						too_close = true
						break
				if too_close:
					continue
			placed.append([_pick(rng, kinds), ox + x, oy + y])
			if blocking:
				taken[lv] = true
			done_n += 1

	var plateau := func(qx: int, qy: int, top: bool = true, ramp_side: String = "") -> Array[Vector2i]:
		var cut: Dictionary = {}
		if rng.randf() < 0.6:
			cut[Vector2i(qx + 5, qy + 1)] = true
		if rng.randf() < 0.6:
			cut[Vector2i(qx + 1, qy + 5)] = true
		for y in range(qy + 1, qy + 6):
			for x in range(qx + 1, qx + 6):
				if not cut.has(Vector2i(x, y)):
					hgt[y][x] = 1
		for y in range(qy, qy + 7):
			for x in range(qx, qx + 7):
				if x == qx or x == qx + 6 or y == qy or y == qy + 6:
					reserved[Vector2i(x, y)] = true
		var side: String = ramp_side if not ramp_side.is_empty() else ("l" if rng.randf() < 0.5 else "r")
		var k: int = rng.randi_range(2, 3)

		var add_stair := func(tiles: Array, face: Vector2i) -> void:
			for tv in tiles:
				hgt[tv.y][tv.x] = maxi(int(hgt[tv.y][tv.x]), 1)
				ramps[tv] = face
				reserved[tv] = true
				reserved[tv + face] = true

		if side == "l":
			add_stair.call([Vector2i(qx + k, qy + 5), Vector2i(qx + k + 1, qy + 5)], Vector2i(0, 1))
		else:
			add_stair.call([Vector2i(qx + 5, qy + k), Vector2i(qx + 5, qy + k + 1)], Vector2i(1, 0))

		if not top:
			var low_out: Array[Vector2i] = []
			for y in range(qy + 1, qy + 6):
				for x in range(qx + 1, qx + 6):
					if int(hgt[y][x]) == 1:
						low_out.append(Vector2i(x, y))
			return low_out

		for y in range(qy + 1, qy + 4):
			for x in range(qx + 1, qx + 4):
				hgt[y][x] = 2
		if side == "r":
			add_stair.call([Vector2i(qx + 2, qy + 3), Vector2i(qx + 3, qy + 3)], Vector2i(0, 1))
		else:
			add_stair.call([Vector2i(qx + 3, qy + 1), Vector2i(qx + 3, qy + 2)], Vector2i(1, 0))
		var hi_out: Array[Vector2i] = []
		for y in range(qy + 1, qy + 4):
			for x in range(qx + 1, qx + 4):
				hi_out.append(Vector2i(x, y))
		return hi_out

	var add_landmark := func(kind: String, lx: int, ly: int, script_nm: String = "", prompt_s: String = "Periksa", ident: String = "") -> void:
		placed.append([kind, ox + lx, oy + ly])
		taken[Vector2i(lx, ly)] = true
		if not script_nm.is_empty():
			ents.append({
				"type": "interact",
				"id": ident if not ident.is_empty() else "%s_%d_%d" % [kind, cx, cy],
				"x": ox + lx,
				"y": oy + ly,
				"script": script_nm,
				"prompt": prompt_s,
			})

	var add_critters := func(kind: String, lx: int, ly: int, cnt: int, rad: float = 3.0) -> void:
		ents.append({"type": "critter", "kind": kind, "x": ox + lx, "y": oy + ly, "count": cnt, "radius": rad})

	var flowers: Array = ["flower_red", "flower_yellow", "flower_blue", "flower_white"]
	var pcx: int = 3
	var pcy: int = 3

	if biome == "pond":
		pcx = 3 + 9 * rng.randi_range(0, 1)
		pcy = 3 + 9 * rng.randi_range(0, 1)
		for y in range(CHUNK):
			for x in range(CHUNK):
				var d1: float = pow(float(x - pcx) / 2.7, 2.0) + pow(float(y - pcy) / 2.3, 2.0)
				if d1 <= 1.0:
					g[y][x] = "w"
				elif pow(float(x - pcx) / 4.1, 2.0) + pow(float(y - pcy) / 3.7, 2.0) <= 1.0:
					g[y][x] = "s"
	elif biome == "fields":
		for box in [[9, 1], [1, 10]]:
			for y in range(int(box[1]), int(box[1]) + 5):
				for x in range(int(box[0]), int(box[0]) + 6):
					g[y][x] = "f"

	if biome != "home":
		for i in range(CHUNK):
			g[7][i] = "d"
			g[i][7] = "d"

	if biome == "rocky":
		var quads: Array = [Vector2i(0, 0), Vector2i(9, 0), Vector2i(0, 9), Vector2i(9, 9)]
		for i in range(quads.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: Vector2i = quads[i]
			quads[i] = quads[j]
			quads[j] = tmp
		var peak_all: Array[Vector2i] = plateau.call(quads[0].x, quads[0].y, true, "")
		var best_peak := Vector2i(quads[0].x + 1, quads[0].y + 1)
		var best_p_sum: int = 999
		for t in peak_all:
			if not ramps.has(t) and not reserved.has(t) and (t.x + t.y) < best_p_sum:
				best_p_sum = t.x + t.y
				best_peak = t
		add_landmark.call("bench", best_peak.x, best_peak.y, "@sit", "Duduk", "bench_%d_%d" % [cx, cy])

		var low_all: Array[Vector2i] = plateau.call(quads[1].x, quads[1].y, false, "")
		var best_low := Vector2i(quads[1].x + 1, quads[1].y + 1)
		var best_l_sum: int = 999
		for t in low_all:
			if not ramps.has(t) and not reserved.has(t) and (t.x + t.y) < best_l_sum:
				best_l_sum = t.x + t.y
				best_low = t
		add_landmark.call("menhir", best_low.x, best_low.y)
	elif biome == "falls":
		plateau.call(0, 0, true, "r")
		for y in range(1, 6):
			g[y][1] = "w"
			hgt[y][1] = 2 if y <= 3 else 1
		for y in range(6, 11):
			for x in range(0, 6):
				var df: float = pow((float(x) - 1.6) / 2.6, 2.0) + pow((float(y) - 7.6) / 2.4, 2.0)
				if df <= 1.0 or (x == 1 and y == 6):
					g[y][x] = "b" if (y == 7 or y == 8) else "w"
				elif df <= 1.9 and str(g[y][x]) == "g":
					g[y][x] = "s"
		add_landmark.call("lantern", 5, 5, "lentera", "Periksa", "lentera_%d_%d" % [cx, cy])
		add_landmark.call("bench", 3, 1, "@sit", "Duduk", "bench_%d_%d" % [cx, cy])
		for y in range(1, 6):
			for x in range(2, 6):
				reserved[Vector2i(x, y)] = true

	match biome:
		"meadow":
			if rng.randf() < 0.4:
				for p_st in [Vector2i(10, 3), Vector2i(12, 2), Vector2i(14, 3), Vector2i(10, 5), Vector2i(14, 5), Vector2i(12, 6)]:
					add_landmark.call("menhir", p_st.x, p_st.y)
				ents.append({"type": "interact", "id": "stones_%d_%d" % [cx, cy], "x": ox + 12, "y": oy + 4, "script": "stones", "prompt": "Periksa"})
				for y in range(2, 7):
					for x in range(10, 15):
						reserved[Vector2i(x, y)] = true
			if rng.randf() < 0.45:
				add_landmark.call("campfire", 3, 12, "@sit", "Duduk di dekat api", "camp_%d_%d" % [cx, cy])
				add_landmark.call("tent", 2, 10)
				add_landmark.call("log", 5, 13)
				for y in range(9, 15):
					for x in range(1, 7):
						reserved[Vector2i(x, y)] = true
			scatter.call(["tree_oak", "tree_birch"], rng.randi_range(3, 6), 3)
			scatter.call(["bush", "bush_berry"], rng.randi_range(2, 4))
			scatter.call(flowers, rng.randi_range(14, 22), 2, false)
			scatter.call(["grass_tuft"], rng.randi_range(10, 16), 2, false)
			scatter.call(["tree_sakura", "tree_maple", "tree_fruit"], rng.randi_range(1, 3), 3)
			scatter.call(["tall_grass_0", "tall_grass_1"], rng.randi_range(14, 22), 2, false)
			add_critters.call("butterfly", 4, 4, rng.randi_range(2, 4))
			add_critters.call("butterfly", 12, 11, rng.randi_range(1, 3))
			add_critters.call("bird", 10, 5, rng.randi_range(1, 3), 4.0)
			# Perbaikan L-11: sertakan kind eksplisit ("chicken").
			if rng.randf() < 0.5:
				add_critters.call("chicken", 11, 11, rng.randi_range(1, 3), 3.0)
		"forest":
			if (cx == -1 and cy == -1) or rng.randf() < 0.3:
				add_landmark.call("tree_giant", 11, 11, "tree_giant", "Periksa", "giant_%d_%d" % [cx, cy])
				for y in range(10, 14):
					for x in range(9, 14):
						reserved[Vector2i(x, y)] = true
			scatter.call(["tree_oak", "tree_pine", "tree_birch", "tree_pine"], rng.randi_range(18, 24), 2)
			scatter.call(["bush", "bush_berry"], rng.randi_range(4, 6))
			scatter.call(["stump"], rng.randi_range(1, 3), 3)
			scatter.call(flowers, rng.randi_range(3, 6), 2, false)
			scatter.call(["grass_tuft"], rng.randi_range(6, 10), 2, false)
			scatter.call(["log", "tree_dead", "rock_moss"], rng.randi_range(2, 4), 2)
			scatter.call(["mushroom", "fern", "fern"], rng.randi_range(12, 18), 2, false)
			add_critters.call("bird", 5, 9, rng.randi_range(2, 3), 4.0)
			add_critters.call("bird", 11, 4, rng.randi_range(1, 2), 3.0)
		"pond":
			scatter.call(["tree_oak", "tree_birch"], rng.randi_range(2, 4), 3)
			scatter.call(["rock"], rng.randi_range(1, 3))
			scatter.call(flowers, rng.randi_range(8, 14), 2, false)
			scatter.call(["grass_tuft"], rng.randi_range(6, 10), 2, false)
			scatter.call(["tree_palm", "tree_willow"], rng.randi_range(2, 4), 3, true, "gs")
			scatter.call(["reeds"], rng.randi_range(8, 12), 2, false, "s", "w")
			scatter.call(["lilypad_0", "lilypad_1"], rng.randi_range(3, 5), 2, false, "w")
			scatter.call(["tall_grass_0", "tall_grass_1"], rng.randi_range(6, 10), 2, false)
			add_critters.call("duck", pcx, pcy, rng.randi_range(2, 3), 2.0)
			add_critters.call("butterfly", 8, 8, rng.randi_range(1, 3))
		"rocky":
			scatter.call(["rock", "rock_big", "rock"], rng.randi_range(7, 10), 2)
			scatter.call(["bush"], rng.randi_range(2, 3))
			scatter.call(["tree_pine"], rng.randi_range(3, 5), 3)
			scatter.call(flowers, rng.randi_range(4, 8), 2, false)
			scatter.call(["grass_tuft"], rng.randi_range(8, 12), 2, false)
			scatter.call(["ruin", "rock_moss", "tree_dead"], rng.randi_range(2, 4), 2)
			scatter.call(["fern", "tall_grass_1"], rng.randi_range(6, 10), 2, false)
			add_critters.call("bird", 8, 12, rng.randi_range(1, 2), 3.0)
		"falls":
			scatter.call(["tree_pine", "tree_birch"], rng.randi_range(5, 8), 2)
			scatter.call(["rock", "rock_big"], rng.randi_range(3, 5), 2)
			scatter.call(["bush"], rng.randi_range(2, 3))
			scatter.call(flowers, rng.randi_range(8, 12), 2, false)
			scatter.call(["grass_tuft"], rng.randi_range(8, 12), 2, false)
			scatter.call(["bamboo", "tree_willow"], rng.randi_range(3, 5), 2)
			scatter.call(["rock_moss"], rng.randi_range(1, 2), 2)
			scatter.call(["fern", "mushroom", "tall_grass_0"], rng.randi_range(10, 16), 2, false)
			add_critters.call("butterfly", 9, 11, rng.randi_range(2, 3))
			add_critters.call("duck", 2, 9, 2, 1.5)
		"fields":
			placed.append(["scarecrow", ox + 9, oy + 6])
			taken[Vector2i(9, 6)] = true
			scatter.call(["tree_oak"], rng.randi_range(2, 3), 3)
			scatter.call(["rock"], rng.randi_range(1, 2))
			scatter.call(flowers, rng.randi_range(8, 12), 2, false)
			scatter.call(["grass_tuft"], rng.randi_range(8, 12), 2, false)
			scatter.call(["haystack", "hay_bale", "tree_banana"], rng.randi_range(2, 4), 2)
			scatter.call(["tall_grass_0", "tall_grass_1"], rng.randi_range(8, 14), 2, false)
			add_critters.call("bird", 4, 4, rng.randi_range(2, 3), 3.0)
		"home":
			scatter.call(["tree_oak", "tree_birch"], rng.randi_range(2, 4), 3)
			scatter.call(flowers, rng.randi_range(8, 12), 2, false)

	var rows: Array[String] = []
	for y in range(CHUNK):
		var s: String = ""
		for x in range(CHUNK):
			s += str(g[y][x])
		rows.append(s)

	if anchor_rect.size() == 4:
		var ax0: int = int(anchor_rect[0])
		var ay0: int = int(anchor_rect[1])
		var ax1: int = int(anchor_rect[2])
		var ay1: int = int(anchor_rect[3])
		var keep_o: Array = []
		for o in placed:
			var ox_: int = int(o[1])
			var oy_: int = int(o[2])
			if not (ox_ >= ax0 and ox_ <= ax1 and oy_ >= ay0 and oy_ <= ay1):
				keep_o.append(o)
		placed = keep_o
		var keep_e: Array[Dictionary] = []
		for e in ents:
			var ex: int = int(e["x"])
			var ey: int = int(e["y"])
			if not (ex >= ax0 and ex <= ax1 and ey >= ay0 and ey <= ay1):
				keep_e.append(e)
		ents = keep_e

	return {
		"cx": cx,
		"cy": cy,
		"biome": biome,
		"ground": rows,
		"height": hgt,
		"ramps": ramps,
		"objects_raw": placed,
		"entities": ents,
	}


func init_with_anchor(p_seed: int, defs: Dictionary, anchor: MapData) -> void:
	world_seed = p_seed
	object_defs = defs
	chunks.clear()
	blockers.clear()
	dynamic_blockers.clear()
	map_name = anchor.map_name
	spawn = anchor.spawn
	entities = anchor.entities.duplicate(true)
	width = anchor.width
	height = anchor.height
	ground = anchor.ground.duplicate()

	var rect: Array = [0, 0, anchor.width - 1, anchor.height - 1]
	for cy in range(ANCHOR_Y0, ANCHOR_Y1 + 1):
		for cx in range(ANCHOR_X0, ANCHOR_X1 + 1):
			var gen: Dictionary = generate_chunk(world_seed, cx, cy, "home", rect)
			var g_rows: Array[String] = []
			for ly in range(CHUNK):
				var row_chars: String = gen["ground"][ly]
				var out_row: String = ""
				for lx in range(CHUNK):
					var tx: int = cx * CHUNK + lx
					var ty: int = cy * CHUNK + ly
					if tx >= 0 and tx < anchor.width and ty >= 0 and ty < anchor.height:
						out_row += anchor.ground[ty][tx]
					elif cx == 2 and cy == 0 and tx >= 46 and ty == 15:
						out_row += "d"
					elif cx == 2 and cy == 1 and tx >= 46 and ty >= 16 and ty <= 23:
						out_row += "d"
					else:
						out_row += row_chars[lx]
				g_rows.append(out_row)

			var objs: Array[Dictionary] = []
			for raw_o in gen["objects_raw"]:
				var r_x: int = int(raw_o[1])
				var r_y: int = int(raw_o[2])
				if cx == 2 and cy == 0 and r_x >= 46 and r_y >= 14:
					continue
				if cx == 2 and cy == 1 and r_x >= 46 and r_y <= 24:
					continue
				objs.append(_make_placed(str(raw_o[0]), r_x, r_y, 0.0))
			for ao in anchor.objects:
				if _fdiv(int(ao["x"]), CHUNK) == cx and _fdiv(int(ao["y"]), CHUNK) == cy:
					objs.append(ao)
			objs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))
			_register_chunk(cx, cy, "home", g_rows, gen["height"], gen["ramps"], objs, gen["entities"], true, "revealed")


func _make_placed(type_name: String, ox: int, oy: int, lift: float) -> Dictionary:
	var def: Dictionary = object_defs[type_name]
	var cx: float = float(ox) + float(def["fw"] - 1) * 0.5
	var cy: float = float(oy) + float(def["fh"] - 1) * 0.5
	return {
		"def": def,
		"x": ox,
		"y": oy,
		"lift": lift,
		"cx": cx,
		"cy": cy,
		"depth": cx + cy,
		"world_pos": Iso.grid_to_world(cx, cy),
	}


func _register_chunk(cx: int, cy: int, biome: String, g_rows: Array[String], hgt: Array, ramps: Dictionary, objs: Array[Dictionary], ents: Array[Dictionary], is_anchor: bool, st: String) -> Dictionary:
	var raised: bool = false
	for r in hgt:
		for v in r:
			if int(v) > 0:
				raised = true
				break
		if raised:
			break
	var ch: Dictionary = {
		"cx": cx,
		"cy": cy,
		"biome": biome,
		"name": str(BIOME_NAMES.get(biome, biome)),
		"ground": g_rows,
		"height": hgt,
		"ramps": ramps,
		"raised": raised,
		"objects": objs,
		"entities": ents,
		"anchor": is_anchor,
		"state": st,   # hidden | revealing | revealed
		"t": 0.0,
		"blocks": [],
	}
	if raised:
		ch["blocks"] = _build_blocks(ch)
	chunks[Vector2i(cx, cy)] = ch
	for o in objs:
		var def: Dictionary = o["def"]
		if bool(def["blocking"]):
			for j in range(int(def["fh"])):
				for i in range(int(def["fw"])):
					blockers[Vector2i(int(o["x"]) + i, int(o["y"]) + j)] = true
	return ch


func _build_blocks(ch: Dictionary) -> Array:
	var out: Array = []
	var ox: int = int(ch["cx"]) * CHUNK
	var oy: int = int(ch["cy"]) * CHUNK
	var hgt: Array = ch["height"]
	var g_rows: Array[String] = ch["ground"]
	var ramps: Dictionary = ch["ramps"]
	for ly in range(CHUNK):
		for lx in range(CHUNK):
			var h: int = int(hgt[ly][lx])
			if h <= 0:
				continue
			var kind: String = str(GROUND_LEGEND.get(g_rows[ly][lx], "grass"))
			var nl_h: int = int(hgt[ly + 1][lx]) if ly + 1 < CHUNK else 0
			var nr_h: int = int(hgt[ly][lx + 1]) if lx + 1 < CHUNK else 0
			var nl_g: String = g_rows[ly + 1][lx] if ly + 1 < CHUNK else "g"
			var nr_g: String = g_rows[ly][lx + 1] if lx + 1 < CHUNK else "g"
			var drop_l: int = maxi(0, h - nl_h)
			var drop_r: int = maxi(0, h - nr_h)
			var face_l: String = "wall"
			if drop_l > 0 and kind == "water" and (nl_g == "w" or nl_g == "b"):
				face_l = "fall"
			elif drop_l > 0 and ramps.get(Vector2i(lx, ly), Vector2i.ZERO) == Vector2i(0, 1):
				face_l = "stairs"
			var face_r: String = "wall"
			if drop_r > 0 and kind == "water" and (nr_g == "w" or nr_g == "b"):
				face_r = "fall"
			elif drop_r > 0 and ramps.get(Vector2i(lx, ly), Vector2i.ZERO) == Vector2i(1, 0):
				face_r = "stairs"
			out.append([ox + lx, oy + ly, lx, ly, h, kind, drop_l, drop_r, face_l, face_r])
	return out


func ensure_chunk(cx: int, cy: int) -> Dictionary:
	var key := Vector2i(cx, cy)
	if chunks.has(key):
		return chunks[key]
	var gen: Dictionary = generate_chunk(world_seed, cx, cy)
	var hgt: Array = gen["height"]
	var objs: Array[Dictionary] = []
	for raw_o in gen["objects_raw"]:
		var ox_: int = int(raw_o[1])
		var oy_: int = int(raw_o[2])
		var lvl: int = int(hgt[_pmod(oy_, CHUNK)][_pmod(ox_, CHUNK)])
		objs.append(_make_placed(str(raw_o[0]), ox_, oy_, float(lvl) * Iso.LEVEL_PX))
	objs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))
	return _register_chunk(cx, cy, gen["biome"], gen["ground"], hgt, gen["ramps"], objs, gen["entities"], false, "hidden")


func chunk_at(x: int, y: int) -> Dictionary:
	var key := Vector2i(_fdiv(x, CHUNK), _fdiv(y, CHUNK))
	return chunks.get(key, {})


func is_chunk_settled(cx: int, cy: int) -> bool:
	var key := Vector2i(cx, cy)
	return chunks.has(key) and str(chunks[key]["state"]) == "revealed"


func kind_at(x: int, y: int) -> String:
	var ch: Dictionary = chunk_at(x, y)
	if ch.is_empty() or str(ch["state"]) == "hidden":
		return ""
	var row: String = ch["ground"][_pmod(y, CHUNK)]
	return str(GROUND_LEGEND.get(row[_pmod(x, CHUNK)], ""))


func in_bounds(x: int, y: int) -> bool:
	return not kind_at(x, y).is_empty()


func height_at(x: int, y: int) -> int:
	var ch: Dictionary = chunk_at(x, y)
	if ch.is_empty() or str(ch["state"]) == "hidden":
		return 0
	return int(ch["height"][_pmod(y, CHUNK)][_pmod(x, CHUNK)])


func ramp_dir(x: int, y: int) -> Vector2i:
	var ch: Dictionary = chunk_at(x, y)
	if ch.is_empty():
		return Vector2i.ZERO
	return ch["ramps"].get(Vector2i(_pmod(x, CHUNK), _pmod(y, CHUNK)), Vector2i.ZERO)


func passable(a: Vector2i, b: Vector2i) -> bool:
	if a == b:
		return true
	var ha: int = height_at(a.x, a.y)
	var hb: int = height_at(b.x, b.y)
	if ha == hb:
		return true
	if absi(ha - hb) != 1:
		return false
	var hi: Vector2i = a if ha > hb else b
	var lo: Vector2i = b if ha > hb else a
	return ramp_dir(hi.x, hi.y) == (lo - hi)


func reveal(cx: int, cy: int, animate: bool = true) -> Dictionary:
	var ch: Dictionary = ensure_chunk(cx, cy)
	if str(ch["state"]) != "hidden":
		return ch
	ch["state"] = "revealing" if animate else "revealed"
	ch["t"] = 0.0
	return ch


func update_reveal(px: float, py: float, dt: float, rings_open: int = 1) -> Dictionary:
	var started: Array[Dictionary] = []
	var locked: bool = false
	var x0: int = floori((px - REVEAL_RADIUS) / float(CHUNK))
	var x1: int = floori((px + REVEAL_RADIUS) / float(CHUNK))
	var y0: int = floori((py - REVEAL_RADIUS) / float(CHUNK))
	var y1: int = floori((py + REVEAL_RADIUS) / float(CHUNK))
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var ch: Dictionary = ensure_chunk(cx, cy)
			if str(ch["state"]) != "hidden":
				continue
			var eff_ring: int = 1 if is_city_chunk(cx, cy) else ring_of(cx, cy)
			if eff_ring > rings_open:
				locked = true
				continue
			reveal(cx, cy, true)
			started.append(ch)
			if is_city_chunk(cx, cy):
				for cc in CITY_CHUNKS:
					if cc.x == cx and cc.y == cy:
						continue
					var c_ch: Dictionary = ensure_chunk(cc.x, cc.y)
					if str(c_ch["state"]) == "hidden":
						reveal(cc.x, cc.y, true)
						started.append(c_ch)
	for ch in chunks.values():
		if str(ch["state"]) == "revealing":
			ch["t"] = float(ch["t"]) + dt
			if float(ch["t"]) >= REVEAL_SECONDS:
				ch["state"] = "revealed"
	return {"started": started, "locked": locked}


func to_dict() -> Dictionary:
	var rev: Array = []
	for ch in chunks.values():
		if not bool(ch["anchor"]) and str(ch["state"]) != "hidden":
			rev.append([int(ch["cx"]), int(ch["cy"])])
	rev.sort_custom(func(a: Array, b: Array) -> bool:
		if int(a[0]) != int(b[0]):
			return int(a[0]) < int(b[0])
		return int(a[1]) < int(b[1])
	)
	return {"seed": world_seed, "revealed": rev}


func load_dict(data: Dictionary) -> void:
	for entry in data.get("revealed", []):
		if typeof(entry) == TYPE_ARRAY and entry.size() >= 2:
			reveal(int(entry[0]), int(entry[1]), false)
