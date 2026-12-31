class_name SpriteDB
extends RefCounted
## Cache tekstur sprite dari res://assets/sprites/ beserta anchor dari meta.json.

const SPRITE_DIR: String = "res://assets/sprites"
const META_PATH: String = "res://assets/sprites/meta.json"

var _meta: Dictionary = {}
var _cache: Dictionary = {}
var _scaled_cache: Dictionary = {}
var _white_tex: Texture2D
var _missing_tex: Texture2D
var _missing_logged: Dictionary = {}


func _init() -> void:
	_build_synthetic()
	_load_meta()


func _build_synthetic() -> void:
	var wi := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	wi.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(wi)

	var mi := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in range(16):
		for x in range(16):
			var dark: bool = ((x / 4) + (y / 4)) % 2 == 1
			mi.set_pixel(x, y, Color(0.08, 0.0, 0.08, 1.0) if dark else Color(1.0, 0.0, 1.0, 1.0))
	_missing_tex = ImageTexture.create_from_image(mi)

	# Ikon sintetis 16x16 untuk Pupuk Kompos (kantong coklat + daun hijau terang)
	var fi := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	fi.fill(Color(0, 0, 0, 0))
	var outline := Color(0.18, 0.11, 0.06, 1.0)
	var bag := Color(0.55, 0.36, 0.21, 1.0)
	var bag_hi := Color(0.69, 0.48, 0.30, 1.0)
	var bag_dk := Color(0.41, 0.25, 0.14, 1.0)
	var tie := Color(0.86, 0.72, 0.40, 1.0)
	var leaf := Color(0.42, 0.80, 0.31, 1.0)
	var leaf_hi := Color(0.64, 0.92, 0.48, 1.0)
	for y in range(4, 15):
		var x0: int = 3 if y >= 6 else 4
		var x1: int = 12 if y >= 6 else 11
		if y == 4:
			x0 = 5
			x1 = 10
		for x in range(x0, x1 + 1):
			if y == 4 or y == 14 or x == x0 or x == x1:
				fi.set_pixel(x, y, outline)
			elif y == 5:
				fi.set_pixel(x, y, tie)
			elif x <= 5:
				fi.set_pixel(x, y, bag_hi)
			elif x >= 10:
				fi.set_pixel(x, y, bag_dk)
			else:
				fi.set_pixel(x, y, bag)
	# Tutup kantong atas
	for x in range(5, 11):
		fi.set_pixel(x, 2, outline)
		fi.set_pixel(x, 3, bag_hi if x < 8 else bag_dk)
	# Simbol daun di tengah kantong
	var leaf_pts := [
		Vector2i(8, 7), Vector2i(9, 7), Vector2i(7, 8), Vector2i(8, 8), Vector2i(9, 8),
		Vector2i(6, 9), Vector2i(7, 9), Vector2i(8, 9), Vector2i(9, 9),
		Vector2i(7, 10), Vector2i(8, 10), Vector2i(7, 11),
	]
	for pt in leaf_pts:
		fi.set_pixel(pt.x, pt.y, leaf_hi if pt.y <= 8 and pt.x >= 8 else leaf)
	fi.set_pixel(6, 12, outline)
	_cache["icon_fertilizer"] = ImageTexture.create_from_image(fi)

	# Ikon sintetis 16x16 untuk Kapur Dolomit (kantong putih kebiruan + kristal)
	var li := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	li.fill(Color(0, 0, 0, 0))
	var l_out := Color(0.22, 0.24, 0.28, 1.0)
	var l_bag := Color(0.84, 0.87, 0.90, 1.0)
	var l_hi := Color(0.95, 0.97, 0.99, 1.0)
	var l_dk := Color(0.65, 0.70, 0.76, 1.0)
	var l_band := Color(0.32, 0.62, 0.82, 1.0)
	for y in range(4, 15):
		var x0: int = 3 if y >= 6 else 4
		var x1: int = 12 if y >= 6 else 11
		if y == 4:
			x0 = 5
			x1 = 10
		for x in range(x0, x1 + 1):
			if y == 4 or y == 14 or x == x0 or x == x1:
				li.set_pixel(x, y, l_out)
			elif y == 5 or y == 9:
				li.set_pixel(x, y, l_band)
			elif x <= 5:
				li.set_pixel(x, y, l_hi)
			elif x >= 10:
				li.set_pixel(x, y, l_dk)
			else:
				li.set_pixel(x, y, l_bag)
	for x in range(5, 11):
		li.set_pixel(x, 2, l_out)
		li.set_pixel(x, 3, l_hi if x < 8 else l_dk)
	# Tanda "+" kecil (netralkan pH)
	for d in range(-1, 2):
		li.set_pixel(8 + d, 11, l_band)
		li.set_pixel(8, 11 + d, l_band)
	_cache["icon_lime"] = ImageTexture.create_from_image(li)

	# Ikon sintetis 16x16 untuk Mulsa Organik (ikat jerami keemasan)
	var mu := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	mu.fill(Color(0, 0, 0, 0))
	var m_out := Color(0.24, 0.16, 0.06, 1.0)
	var m_st := Color(0.84, 0.68, 0.30, 1.0)
	var m_hi := Color(0.95, 0.83, 0.48, 1.0)
	var m_dk := Color(0.62, 0.46, 0.18, 1.0)
	var m_rope := Color(0.45, 0.25, 0.12, 1.0)
	for y in range(5, 12):
		for x in range(2, 14):
			var edge_x: bool = (x == 2 or x == 13)
			var edge_y: bool = (y == 5 or y == 11)
			if edge_x or edge_y:
				if (y == 5 or y == 11) and (x == 2 or x == 13):
					continue
				mu.set_pixel(x, y, m_out)
			elif x == 6 or x == 9:
				mu.set_pixel(x, y, m_rope)
			elif y == 6 or y == 8:
				mu.set_pixel(x, y, m_hi)
			elif y == 10:
				mu.set_pixel(x, y, m_dk)
			else:
				mu.set_pixel(x, y, m_st)
	# Ujung jerami menonjol
	mu.set_pixel(1, 7, m_hi)
	mu.set_pixel(1, 9, m_st)
	mu.set_pixel(14, 6, m_st)
	mu.set_pixel(14, 8, m_hi)
	mu.set_pixel(14, 10, m_dk)
	_cache["icon_mulch"] = ImageTexture.create_from_image(mu)

	# Ikon sintetis 16x16 untuk Unit Irigasi (sprinkler pipa biru + percikan air)
	var ir := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	ir.fill(Color(0, 0, 0, 0))
	var i_out := Color(0.10, 0.16, 0.24, 1.0)
	var i_pipe := Color(0.28, 0.62, 0.88, 1.0)
	var i_hi := Color(0.60, 0.85, 1.0, 1.0)
	var i_base := Color(0.36, 0.42, 0.48, 1.0)
	var i_drop := Color(0.42, 0.82, 1.0, 1.0)
	# Alas & tiang sprinkler
	for x in range(4, 12):
		ir.set_pixel(x, 13, i_out)
		ir.set_pixel(x, 12, i_base if x > 4 and x < 11 else i_out)
	for y in range(6, 12):
		ir.set_pixel(6, y, i_out)
		ir.set_pixel(7, y, i_hi)
		ir.set_pixel(8, y, i_pipe)
		ir.set_pixel(9, y, i_out)
	# Kepala nozzle silang
	for x in range(4, 12):
		ir.set_pixel(x, 5, i_pipe if x > 4 and x < 11 else i_out)
		ir.set_pixel(x, 4, i_out)
	ir.set_pixel(7, 5, i_hi)
	ir.set_pixel(8, 5, i_hi)
	# Percikan air kiri/kanan/atas
	for p in [Vector2i(2, 3), Vector2i(3, 4), Vector2i(2, 5), Vector2i(13, 3), Vector2i(12, 4), Vector2i(13, 5), Vector2i(7, 2), Vector2i(8, 2), Vector2i(6, 1), Vector2i(9, 1)]:
		ir.set_pixel(p.x, p.y, i_drop)
	_cache["icon_irrigation"] = ImageTexture.create_from_image(ir)

	# Ikon sintetis 16x16 untuk Unit Drainase (kisi besi saluran air)
	var dr := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	dr.fill(Color(0, 0, 0, 0))
	var d_out := Color(0.12, 0.14, 0.18, 1.0)
	var d_met := Color(0.46, 0.52, 0.58, 1.0)
	var d_hi := Color(0.68, 0.74, 0.80, 1.0)
	var d_wat := Color(0.18, 0.42, 0.68, 1.0)
	var d_rip := Color(0.40, 0.70, 0.92, 1.0)
	for y in range(3, 13):
		for x in range(2, 14):
			if y == 3 or y == 12 or x == 2 or x == 13:
				dr.set_pixel(x, y, d_out)
			elif y == 4 or x == 3:
				dr.set_pixel(x, y, d_hi)
			elif x == 5 or x == 8 or x == 11 or y == 11 or x == 12:
				dr.set_pixel(x, y, d_met)
			else:
				dr.set_pixel(x, y, d_rip if (y == 7 and (x == 6 or x == 9)) else d_wat)
	_cache["icon_drainage"] = ImageTexture.create_from_image(dr)

	# Ikon sintetis 16x16 untuk Tas & Atur Hotbar (ransel kulit coklat + gesper emas)
	var bg := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	bg.fill(Color(0, 0, 0, 0))
	var b_out := Color(0.16, 0.10, 0.05, 1.0)
	var b_body := Color(0.56, 0.34, 0.17, 1.0)
	var b_hi := Color(0.74, 0.49, 0.27, 1.0)
	var b_dk := Color(0.39, 0.22, 0.10, 1.0)
	var b_flap := Color(0.64, 0.39, 0.20, 1.0)
	var b_gold := Color(0.95, 0.78, 0.28, 1.0)
	# Gagang atas
	for x in range(6, 10):
		bg.set_pixel(x, 2, b_out)
	bg.set_pixel(5, 3, b_out)
	bg.set_pixel(10, 3, b_out)
	# Badan ransel
	for y in range(4, 15):
		var x0: int = 3 if y >= 5 and y <= 13 else 4
		var x1: int = 12 if y >= 5 and y <= 13 else 11
		for x in range(x0, x1 + 1):
			if y == 4 or y == 14 or x == x0 or x == x1:
				bg.set_pixel(x, y, b_out)
			elif y <= 8:
				if y == 8:
					bg.set_pixel(x, y, b_out)
				elif x <= 5:
					bg.set_pixel(x, y, b_hi)
				else:
					bg.set_pixel(x, y, b_flap)
			elif x == 5 or x == 10:
				bg.set_pixel(x, y, b_dk)
			elif x <= 4:
				bg.set_pixel(x, y, b_hi)
			elif x >= 11:
				bg.set_pixel(x, y, b_dk)
			else:
				bg.set_pixel(x, y, b_body)
	# Kantong depan & gesper emas
	for x in range(6, 10):
		bg.set_pixel(x, 10, b_dk)
		bg.set_pixel(x, 12, b_dk)
	bg.set_pixel(7, 8, b_gold)
	bg.set_pixel(8, 8, b_gold)
	bg.set_pixel(7, 9, b_gold)
	bg.set_pixel(8, 9, b_gold)
	_cache["icon_bag"] = ImageTexture.create_from_image(bg)

	# Ikon sintetis 16x16 untuk Katalog Bibit (buku hijau + emblem tunas emas)
	var bk := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	bk.fill(Color(0, 0, 0, 0))
	var k_out := Color(0.14, 0.16, 0.10, 1.0)
	var k_cov := Color(0.28, 0.56, 0.28, 1.0)
	var k_hi := Color(0.45, 0.74, 0.39, 1.0)
	var k_dk := Color(0.19, 0.39, 0.20, 1.0)
	var k_pg := Color(0.95, 0.90, 0.76, 1.0)
	var k_em := Color(0.96, 0.82, 0.34, 1.0)
	for y in range(2, 14):
		for x in range(3, 13):
			if y == 2 or y == 13 or x == 3 or x == 12:
				bk.set_pixel(x, y, k_out)
			elif x == 4 or x == 5:
				bk.set_pixel(x, y, k_dk)
			elif y == 12:
				bk.set_pixel(x, y, k_pg)
			elif x <= 7 and y <= 5:
				bk.set_pixel(x, y, k_hi)
			else:
				bk.set_pixel(x, y, k_cov)
	# Tunas emas di sampul buku
	for pt in [Vector2i(8, 9), Vector2i(8, 8), Vector2i(8, 7), Vector2i(7, 6), Vector2i(9, 6), Vector2i(7, 7), Vector2i(9, 7)]:
		bk.set_pixel(pt.x, pt.y, k_em)
	_cache["icon_seed_catalog"] = ImageTexture.create_from_image(bk)

	# Ikon sintetis 16x16 untuk Manajemen Lahan (petak tanah belah ketupat + daun & tetes air)
	var ld := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	ld.fill(Color(0, 0, 0, 0))
	var t_out := Color(0.18, 0.12, 0.06, 1.0)
	var t_soil := Color(0.56, 0.38, 0.22, 1.0)
	var t_hi := Color(0.70, 0.50, 0.30, 1.0)
	var t_dk := Color(0.40, 0.26, 0.14, 1.0)
	var t_leaf := Color(0.40, 0.80, 0.30, 1.0)
	var t_wat := Color(0.38, 0.74, 0.96, 1.0)
	for y in range(6, 14):
		var dy: int = absi(y - 9)
		var half: int = maxi(0, 6 - dy * 2)
		for x in range(8 - half, 8 + half + 1):
			if y == 13 or x == 8 - half or x == 8 + half or y == 6:
				ld.set_pixel(x, y, t_out)
			elif y == 9 or y == 11:
				ld.set_pixel(x, y, t_dk)
			elif x < 8:
				ld.set_pixel(x, y, t_hi)
			else:
				ld.set_pixel(x, y, t_soil)
	# Tunas hijau kiri atas
	for pt in [Vector2i(6, 5), Vector2i(6, 4), Vector2i(5, 3), Vector2i(7, 3), Vector2i(5, 4)]:
		ld.set_pixel(pt.x, pt.y, t_leaf)
	# Tetes air biru kanan atas
	for pt in [Vector2i(10, 4), Vector2i(10, 5), Vector2i(11, 5), Vector2i(10, 3)]:
		ld.set_pixel(pt.x, pt.y, t_wat)
	_cache["icon_land"] = ImageTexture.create_from_image(ld)

	# Ikon sintetis 16x16 untuk Teknik Penanaman (baki semai kayu + 3 tunas hijau)
	var pl := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	pl.fill(Color(0, 0, 0, 0))
	var p_out := Color(0.16, 0.10, 0.05, 1.0)
	var p_wood := Color(0.58, 0.38, 0.20, 1.0)
	var p_hi := Color(0.74, 0.52, 0.30, 1.0)
	var p_soil := Color(0.28, 0.19, 0.12, 1.0)
	var p_leaf := Color(0.36, 0.78, 0.28, 1.0)
	var p_lhi := Color(0.62, 0.92, 0.44, 1.0)
	for y in range(8, 14):
		for x in range(1, 15):
			if y == 8 or y == 13 or x == 1 or x == 14:
				pl.set_pixel(x, y, p_out)
			elif y == 9:
				pl.set_pixel(x, y, p_soil if (x > 2 and x < 13) else p_hi)
			elif y == 10:
				pl.set_pixel(x, y, p_hi)
			else:
				pl.set_pixel(x, y, p_wood)
	for sx in [4, 8, 11]:
		pl.set_pixel(sx, 7, p_leaf)
		pl.set_pixel(sx, 6, p_leaf)
		pl.set_pixel(sx - 1, 5, p_lhi)
		pl.set_pixel(sx + 1, 5, p_leaf)
		pl.set_pixel(sx, 4, p_lhi)
	_cache["icon_planting"] = ImageTexture.create_from_image(pl)

	# Ikon sintetis 16x16 untuk Bibit Siap Pindah (3 komoditas dengan aksen warna berbeda)
	var seedling_defs := [
		["icon_turnip_seedling", Color(0.84, 0.52, 0.88, 1.0), Color(0.95, 0.88, 0.96, 1.0)],
		["icon_carrot_seedling", Color(0.95, 0.54, 0.18, 1.0), Color(1.00, 0.74, 0.36, 1.0)],
		["icon_tomato_seedling", Color(0.90, 0.28, 0.24, 1.0), Color(1.00, 0.52, 0.42, 1.0)],
	]
	for sd in seedling_defs:
		var si := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		si.fill(Color(0, 0, 0, 0))
		var s_out := Color(0.16, 0.10, 0.05, 1.0)
		var s_pot := Color(0.62, 0.40, 0.22, 1.0)
		var s_pdk := Color(0.42, 0.26, 0.14, 1.0)
		var s_soil := Color(0.28, 0.18, 0.11, 1.0)
		var s_acc: Color = sd[1]
		var s_ahi: Color = sd[2]
		var s_lf := Color(0.32, 0.76, 0.26, 1.0)
		var s_lhi := Color(0.58, 0.92, 0.44, 1.0)
		# Pot tanah / plug semai
		for y in range(9, 15):
			var x0: int = 4 if y <= 10 else 5
			var x1: int = 11 if y <= 10 else 10
			for x in range(x0, x1 + 1):
				if y == 9 or y == 14 or x == x0 or x == x1:
					si.set_pixel(x, y, s_out)
				elif y == 10:
					si.set_pixel(x, y, s_soil)
				elif x >= 9:
					si.set_pixel(x, y, s_pdk)
				else:
					si.set_pixel(x, y, s_pot)
		# Tunas & batang muda
		for pt in [Vector2i(7, 8), Vector2i(8, 8), Vector2i(7, 7), Vector2i(8, 6), Vector2i(7, 5)]:
			si.set_pixel(pt.x, pt.y, s_lf)
		for pt in [Vector2i(6, 5), Vector2i(5, 4), Vector2i(6, 4)]:
			si.set_pixel(pt.x, pt.y, s_lhi)
		for pt in [Vector2i(9, 5), Vector2i(10, 4), Vector2i(9, 4)]:
			si.set_pixel(pt.x, pt.y, s_lf)
		# Pita/emblem warna komoditas di pot
		si.set_pixel(7, 12, s_ahi)
		si.set_pixel(8, 12, s_acc)
		si.set_pixel(7, 11, s_acc)
		si.set_pixel(8, 11, s_acc)
		_cache[str(sd[0])] = ImageTexture.create_from_image(si)

	# Sprite dunia 32x24 untuk Bedengan Semai (objek fisik di utara pagar kebun)
	var sb := Image.create(32, 24, false, Image.FORMAT_RGBA8)
	sb.fill(Color(0, 0, 0, 0))
	var sb_out := Color(0.14, 0.09, 0.05, 1.0)
	var sb_wd := Color(0.56, 0.36, 0.19, 1.0)
	var sb_whi := Color(0.72, 0.50, 0.29, 1.0)
	var sb_wdk := Color(0.38, 0.23, 0.12, 1.0)
	var sb_soil := Color(0.28, 0.18, 0.11, 1.0)
	var sb_sd := Color(0.21, 0.13, 0.08, 1.0)
	var sb_lf := Color(0.34, 0.78, 0.28, 1.0)
	var sb_lhi := Color(0.60, 0.92, 0.44, 1.0)
	# Kaki meja kayu
	for y in range(16, 22):
		for lx in [5, 6, 25, 26]:
			sb.set_pixel(lx, y, sb_out if (lx == 5 or lx == 26 or y == 21) else sb_wdk)
	# Rangka kotak baki semai
	for y in range(10, 18):
		for x in range(3, 29):
			if y == 10 or y == 17 or x == 3 or x == 28:
				sb.set_pixel(x, y, sb_out)
			elif y == 11 or y == 12:
				sb.set_pixel(x, y, sb_whi if y == 11 else sb_wd)
			elif y >= 15:
				sb.set_pixel(x, y, sb_wdk)
			else:
				sb.set_pixel(x, y, sb_wd)
	# Permukaan tanah semai
	for y in range(7, 11):
		for x in range(4, 28):
			if y == 7:
				sb.set_pixel(x, y, sb_out)
			elif x == 4 or x == 27:
				sb.set_pixel(x, y, sb_out)
			else:
				sb.set_pixel(x, y, sb_sd if ((x + y) % 3 == 0) else sb_soil)
	# Sekat kayu bambu & 4 rumpun bibit semai
	for divx in [10, 16, 22]:
		for y in range(8, 11):
			sb.set_pixel(divx, y, sb_whi)
	for cx in [7, 13, 19, 25]:
		sb.set_pixel(cx, 7, sb_lf)
		sb.set_pixel(cx, 6, sb_lf)
		sb.set_pixel(cx - 1, 5, sb_lhi)
		sb.set_pixel(cx + 1, 5, sb_lf)
		sb.set_pixel(cx, 4, sb_lhi)
	# Papan nama kecil sisi kanan depan
	sb.set_pixel(15, 13, sb_whi)
	sb.set_pixel(16, 13, sb_whi)
	sb.set_pixel(17, 13, sb_whi)
	_cache["seedbed"] = ImageTexture.create_from_image(sb)


func _load_meta() -> void:
	if not FileAccess.file_exists(META_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	if typeof(parsed) == TYPE_DICTIONARY:
		_meta = parsed


func has_sprite(name: String) -> bool:
	if name == "white" or name == "missing" or _cache.has(name):
		return true
	if _meta.has(name):
		return true
	var p: String = "%s/%s.png" % [SPRITE_DIR, name]
	return ResourceLoader.exists(p) or FileAccess.file_exists(p)


func get_anchor(name: String) -> Vector2:
	if name == "missing":
		return Vector2(8, 14)
	if name == "seedbed":
		return Vector2(16, 18)
	if _meta.has(name):
		var a: Array = _meta[name].get("anchor", [0, 0])
		if a.size() >= 2:
			return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO


func get_tex(name: String) -> Texture2D:
	if name == "white":
		return _white_tex
	if name == "missing":
		return _missing_tex
	if _cache.has(name):
		return _cache[name]
	var p: String = "%s/%s.png" % [SPRITE_DIR, name]
	var tex: Texture2D = null
	if ResourceLoader.exists(p):
		var res: Resource = load(p)
		if res is Texture2D:
			tex = res
	if tex == null:
		var abs_p: String = ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_p):
			var img := Image.load_from_file(abs_p)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex == null:
		if not _missing_logged.has(name):
			_missing_logged[name] = true
			push_warning("[SpriteDB] sprite hilang: " + name)
		return _missing_tex
	_cache[name] = tex
	return tex


func get_scaled_tex(name: String, scale_int: int) -> Texture2D:
	var key: String = "%s@%d" % [name, scale_int]
	if _scaled_cache.has(key):
		return _scaled_cache[key]
	var base: Texture2D = get_tex(name)
	if scale_int <= 1:
		return base
	var img: Image = base.get_image()
	if img == null or img.is_empty():
		return base
	var copy: Image = img.duplicate()
	copy.resize(copy.get_width() * scale_int, copy.get_height() * scale_int, Image.INTERPOLATE_NEAREST)
	var tex := ImageTexture.create_from_image(copy)
	_scaled_cache[key] = tex
	return tex
