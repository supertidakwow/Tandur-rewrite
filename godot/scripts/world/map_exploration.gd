class_name MapExploration
extends RefCounted
## Pelacak eksplorasi peta per region (per desa/wilayah).
## - Desa Sekar ("home") terbuka penuh sejak awal (seluruh jalan, bangunan, & landmark terlihat).
## - Region/desa lain di luar Desa Sekar disembunyikan total hingga pemain mengeksplorasinya.

const HOME_REGION: String = "home"
const CITY_REGION: String = "city"
const CITY_BOUNDS: Rect2i = Rect2i(48, 16, 32, 32)
const EXPLORE_RADIUS: float = 9.0
const VILLAGE_W: int = 46
const VILLAGE_H: int = 38

const LANDMARKS: Array[Dictionary] = [
	{"id": "home", "name": "Rumahmu", "x": 9, "y": 8, "kind": "building", "priority": 1},
	{"id": "well", "name": "Sumur Desa", "x": 12, "y": 10, "kind": "water", "priority": 2},
	{"id": "spring", "name": "Mata Air Utara", "x": 19, "y": 2, "kind": "water", "priority": 3},
	{"id": "noticeboard", "name": "Papan Misi", "x": 21, "y": 13, "kind": "landmark", "priority": 2},
	{"id": "signpost", "name": "Penunjuk Arah", "x": 17, "y": 17, "kind": "landmark", "priority": 3},
	{"id": "square", "name": "Alun-alun Desa", "x": 25, "y": 16, "kind": "landmark", "priority": 1},
	{"id": "darto", "name": "Lapak Pak Darto", "x": 26, "y": 17, "kind": "shop", "priority": 1},
	{"id": "east_road", "name": "Jalan ke Pusat Kota", "x": 44, "y": 15, "kind": "landmark", "priority": 2},
	{"id": "seedbed", "name": "Persemaian", "x": 15, "y": 22, "kind": "farm", "priority": 2},
	{"id": "farm", "name": "Kebun Sekar", "x": 18, "y": 26, "kind": "farm", "priority": 1},
	{"id": "wira", "name": "Kakek Wira", "x": 7, "y": 19, "kind": "building", "priority": 1},
	{"id": "lastri", "name": "Bu Lastri", "x": 36, "y": 14, "kind": "building", "priority": 1},
	{"id": "pond_east", "name": "Telaga Timur", "x": 38, "y": 8, "kind": "water", "priority": 2},
	{"id": "sari", "name": "Sawah Bu Sari", "x": 29, "y": 32, "kind": "farm", "priority": 1},
	{"id": "windmill", "name": "Kincir Angin", "x": 36, "y": 26, "kind": "landmark", "priority": 1},
	{"id": "campfire", "name": "Api Unggun", "x": 6, "y": 33, "kind": "landmark", "priority": 2},
]

const CITY_LANDMARKS: Array[Dictionary] = [
	{"id": "city_gate", "name": "Gerbang Pusat Kota", "x": 49, "y": 23, "kind": "landmark", "priority": 1},
	{"id": "city_plaza", "name": "Alun-alun Pasar Besar", "x": 63, "y": 24, "kind": "landmark", "priority": 1},
	{"id": "city_veg", "name": "Lapak Sayur & Buah", "x": 55, "y": 21, "kind": "shop", "priority": 2},
	{"id": "city_seed", "name": "Lapak Bibit Unggul", "x": 52, "y": 27, "kind": "shop", "priority": 1},
	{"id": "city_care", "name": "Lapak Pupuk & Obat", "x": 67, "y": 21, "kind": "shop", "priority": 1},
	{"id": "city_land", "name": "Lapak Sarana Lahan", "x": 74, "y": 21, "kind": "shop", "priority": 2},
	{"id": "city_broker", "name": "Pos Tengkulak & Borongan", "x": 67, "y": 27, "kind": "shop", "priority": 1},
	{"id": "city_export", "name": "Lapak Ekspor & Grosir", "x": 74, "y": 27, "kind": "shop", "priority": 2},
	{"id": "city_board", "name": "Papan Berita Pasar", "x": 69, "y": 25, "kind": "landmark", "priority": 2},
	{"id": "city_warehouse", "name": "Gudang Pasar", "x": 55, "y": 35, "kind": "building", "priority": 2},
]

# Urutan indeks sesuai atan2(dy, dx) dalam kelipatan 45 derajat (Timur = 0, Selatan = 2, Barat = 4, Utara = 6).
const CARDINAL_NAMES: Array[String] = [
	"Timur", "Tenggara", "Selatan", "Barat Daya",
	"Barat", "Barat Laut", "Utara", "Timur Laut",
]
const CARDINAL_SHORT: Array[String] = [
	"T", "TG", "S", "BD", "B", "BL", "U", "TL",
]

var _state: Dictionary


func _init(state: Dictionary) -> void:
	_state = state
	_regions()


func _regions() -> Dictionary:
	if not _state.has("map_regions") or typeof(_state["map_regions"]) != TYPE_DICTIONARY:
		_state["map_regions"] = {}
	var r: Dictionary = _state["map_regions"]
	r[HOME_REGION] = true
	return r


static func region_id_for_tile(tx: int, ty: int) -> String:
	var cx: int = floori(float(tx) / float(ChunkWorld.CHUNK))
	var cy: int = floori(float(ty) / float(ChunkWorld.CHUNK))
	if cx >= ChunkWorld.ANCHOR_X0 and cx <= ChunkWorld.ANCHOR_X1 and cy >= ChunkWorld.ANCHOR_Y0 and cy <= ChunkWorld.ANCHOR_Y1:
		return HOME_REGION
	if ChunkWorld.is_city_chunk(cx, cy):
		return CITY_REGION
	return "%d,%d" % [cx, cy]


static func parse_outer_region(region_id: String) -> Vector2i:
	var parts: PackedStringArray = region_id.split(",")
	if parts.size() != 2:
		return Vector2i.ZERO
	return Vector2i(int(parts[0]), int(parts[1]))


static func region_bounds(region_id: String) -> Rect2i:
	if region_id == HOME_REGION:
		return Rect2i(0, 0, VILLAGE_W, VILLAGE_H)
	if region_id == CITY_REGION:
		return CITY_BOUNDS
	var c: Vector2i = parse_outer_region(region_id)
	return Rect2i(c.x * ChunkWorld.CHUNK, c.y * ChunkWorld.CHUNK, ChunkWorld.CHUNK, ChunkWorld.CHUNK)


func _city_has_visible_chunk(map_data: MapData) -> bool:
	if not (map_data is ChunkWorld):
		return true
	var cw := map_data as ChunkWorld
	for cc in ChunkWorld.CITY_CHUNKS:
		var ch: Dictionary = cw.chunks.get(cc, {})
		if not ch.is_empty() and str(ch.get("state", "hidden")) != "hidden":
			return true
	return false


func is_region_discovered(region_id: String, map_data: MapData = null) -> bool:
	if region_id == HOME_REGION:
		return true
	if not bool(_regions().get(region_id, false)):
		return false
	if region_id == CITY_REGION:
		return _city_has_visible_chunk(map_data)
	if map_data is ChunkWorld:
		var c: Vector2i = parse_outer_region(region_id)
		var ch: Dictionary = (map_data as ChunkWorld).chunks.get(c, {})
		if ch.is_empty() or str(ch.get("state", "hidden")) == "hidden":
			return false
	return true


func is_tile_explored(tx: int, ty: int, map_data: MapData = null) -> bool:
	return is_region_discovered(region_id_for_tile(tx, ty), map_data)


func sync_from_world(map_data: MapData) -> void:
	var regs: Dictionary = _regions()
	if not (map_data is ChunkWorld):
		return
	var cw := map_data as ChunkWorld
	for ch in cw.chunks.values():
		if bool(ch.get("anchor", false)) or str(ch.get("state", "hidden")) == "hidden":
			continue
		var chx: int = int(ch["cx"])
		var chy: int = int(ch["cy"])
		var rid: String = CITY_REGION if ChunkWorld.is_city_chunk(chx, chy) else ("%d,%d" % [chx, chy])
		regs[rid] = true


func _build_city_region_entry() -> Dictionary:
	return {
		"id": CITY_REGION,
		"cx": 3,
		"cy": 1,
		"biome": "city",
		"name": "Pusat Kota",
		"dir_tag": "T",
		"display_name": "Pusat Kota (T)",
		"bounds": CITY_BOUNDS,
		"x": 64,
		"y": 32,
	}


func _build_region_entry(ch: Dictionary) -> Dictionary:
	var chx: int = int(ch["cx"])
	var chy: int = int(ch["cy"])
	var rid: String = "%d,%d" % [chx, chy]
	var rx: int = chx * ChunkWorld.CHUNK + int(ChunkWorld.CHUNK / 2.0)
	var ry: int = chy * ChunkWorld.CHUNK + int(ChunkWorld.CHUNK / 2.0)
	var dtag: String = cardinal_short(Vector2(23.0, 19.0), Vector2(float(rx), float(ry)))
	var nm: String = str(ch.get("name", ch.get("biome", "Wilayah")))
	return {
		"id": rid,
		"cx": chx,
		"cy": chy,
		"biome": str(ch.get("biome", "meadow")),
		"name": nm,
		"dir_tag": dtag,
		"display_name": "%s (%s)" % [nm, dtag],
		"bounds": region_bounds(rid),
		"x": rx,
		"y": ry,
	}


func explore_around(gx: float, gy: float, map_data: MapData = null, radius: float = EXPLORE_RADIUS) -> Dictionary:
	var regs: Dictionary = _regions()
	var new_regions: Array[Dictionary] = []
	if not (map_data is ChunkWorld):
		return {"new_regions": new_regions}
	var cw := map_data as ChunkWorld
	var x0: int = floori((gx - radius) / float(ChunkWorld.CHUNK))
	var x1: int = floori((gx + radius) / float(ChunkWorld.CHUNK))
	var y0: int = floori((gy - radius) / float(ChunkWorld.CHUNK))
	var y1: int = floori((gy + radius) / float(ChunkWorld.CHUNK))
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			if cx >= ChunkWorld.ANCHOR_X0 and cx <= ChunkWorld.ANCHOR_X1 and cy >= ChunkWorld.ANCHOR_Y0 and cy <= ChunkWorld.ANCHOR_Y1:
				continue
			var ch: Dictionary = cw.chunks.get(Vector2i(cx, cy), {})
			if ch.is_empty() or bool(ch.get("anchor", false)) or str(ch.get("state", "hidden")) == "hidden":
				continue
			var is_city: bool = ChunkWorld.is_city_chunk(cx, cy)
			var rid: String = CITY_REGION if is_city else ("%d,%d" % [cx, cy])
			if not bool(regs.get(rid, false)):
				regs[rid] = true
				new_regions.append(_build_city_region_entry() if is_city else _build_region_entry(ch))
	return {"new_regions": new_regions}


func discovered_regions(map_data: MapData = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{
		"id": HOME_REGION,
		"cx": 1,
		"cy": 1,
		"biome": "home",
		"name": "Desa Sekar",
		"dir_tag": "Pusat",
		"display_name": "Desa Sekar",
		"bounds": Rect2i(0, 0, VILLAGE_W, VILLAGE_H),
		"x": 23,
		"y": 19,
	}]
	var regs: Dictionary = _regions()
	var outers: Array[Dictionary] = []
	if map_data is ChunkWorld:
		var cw := map_data as ChunkWorld
		if bool(regs.get(CITY_REGION, false)) and _city_has_visible_chunk(cw):
			outers.append(_build_city_region_entry())
		for rid in regs.keys():
			var rs: String = str(rid)
			if rs == HOME_REGION or rs == CITY_REGION or not bool(regs[rid]):
				continue
			var c: Vector2i = parse_outer_region(rs)
			if ChunkWorld.is_city_chunk(c.x, c.y):
				continue
			var ch: Dictionary = cw.chunks.get(c, {})
			if ch.is_empty() or str(ch.get("state", "hidden")) == "hidden":
				continue
			outers.append(_build_region_entry(ch))
	outers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a["id"]) == CITY_REGION:
			return true
		if str(b["id"]) == CITY_REGION:
			return false
		if int(a["cy"]) != int(b["cy"]):
			return int(a["cy"]) < int(b["cy"])
		return int(a["cx"]) < int(b["cx"])
	)
	for rg in outers:
		out.append(rg)
	return out


func region_landmarks(region_id: String, map_data: MapData = null) -> Array[Dictionary]:
	if region_id == HOME_REGION:
		return LANDMARKS.duplicate(true)
	if not is_region_discovered(region_id, map_data):
		return []
	if region_id == CITY_REGION:
		return CITY_LANDMARKS.duplicate(true)
	var out: Array[Dictionary] = []
	if map_data is ChunkWorld:
		var c: Vector2i = parse_outer_region(region_id)
		var ch: Dictionary = (map_data as ChunkWorld).chunks.get(c, {})
		if not ch.is_empty():
			for ent in ch.get("entities", []):
				if str(ent.get("type", "")) != "interact":
					continue
				var eid: String = str(ent.get("id", ""))
				var sc: String = str(ent.get("script", ""))
				var nm: String = str(ent.get("prompt", "Lokasi"))
				var kind_l: String = "landmark"
				if sc == "lentera" or eid.begins_with("lentera"):
					nm = "Lentera Air Terjun"
				elif eid.begins_with("bench_"):
					nm = "Bangku Pemandangan"
				elif eid.begins_with("stones_"):
					nm = "Lingkaran Batu"
				elif eid.begins_with("camp_"):
					nm = "Api Unggun"
				elif eid.begins_with("giant_"):
					nm = "Pohon Raksasa"
				out.append({
					"id": eid,
					"name": nm,
					"x": int(ent["x"]),
					"y": int(ent["y"]),
					"kind": kind_l,
					"priority": 1,
				})
			if out.is_empty():
				var b: Rect2i = region_bounds(region_id)
				out.append({
					"id": "ctr_" + region_id,
					"name": str(ch.get("name", "Pusat Wilayah")),
					"x": b.position.x + int(b.size.x / 2.0),
					"y": b.position.y + int(b.size.y / 2.0),
					"kind": "landmark",
					"priority": 1,
				})
	return out


func discovered_landmarks(map_data: MapData = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rg in discovered_regions(map_data):
		for lm in region_landmarks(str(rg["id"]), map_data):
			out.append(lm)
	return out


func discovered_outer_regions(map_data: MapData) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rg in discovered_regions(map_data):
		if str(rg["id"]) != HOME_REGION:
			out.append(rg)
	return out


static func _dir_index(from_pos: Vector2, to_pos: Vector2) -> int:
	var d: Vector2 = to_pos - from_pos
	if d.length_squared() < 0.0001:
		return -1
	return posmod(roundi(rad_to_deg(atan2(d.y, d.x)) / 45.0), 8)


static func cardinal_dir(from_pos: Vector2, to_pos: Vector2) -> String:
	var idx: int = _dir_index(from_pos, to_pos)
	return "Di Sini" if idx < 0 else CARDINAL_NAMES[idx]


static func cardinal_short(from_pos: Vector2, to_pos: Vector2) -> String:
	var idx: int = _dir_index(from_pos, to_pos)
	return "·" if idx < 0 else CARDINAL_SHORT[idx]


static func grid_steps(from_pos: Vector2, to_pos: Vector2) -> int:
	return maxi(0, roundi(from_pos.distance_to(to_pos)))
