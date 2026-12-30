class_name HarvestMinigames
extends RefCounted
## Logika murni 3 minigame panen (TurnipPull, CarrotRhythm, TomatoPick).
## Termasuk perbaikan M-02: TomatoPick segera berakhir saat seluruh tomat non-hijau sudah dipetik.


class BaseGame extends RefCounted:
	var title: String = ""
	var hint: String = ""
	var crop: String = ""
	var block: bool = false
	var rng := RandomNumberGenerator.new()
	var t: float = 0.0
	var done: bool = false
	var result: Dictionary = {}   # {stars, message, facts, bonus, detail}

	func _init(p_crop: String, p_block: bool = false, p_seed: int = 0) -> void:
		crop = p_crop
		block = p_block
		rng.seed = p_seed

	func finish(stars: int, message: String, detail: Dictionary = {}) -> void:
		var facts: Array[String] = [crop + "_first"]
		if stars == 3:
			facts.append(crop + "_perfect")
		if block:
			facts.append("block_first")
		result = {
			"stars": stars,
			"message": message,
			"facts": facts,
			"bonus": (stars == 3 and block),
			"detail": detail,
		}
		done = true


class TurnipPull extends BaseGame:
	const TIME_LIMIT: float = 28.0

	var zone: float = 0.30
	var needle: float = 0.0
	var vel: float = 0.0
	var progress: float = 0.0
	var snaps: int = 0
	var pull_time: float = 0.0
	var good_time: float = 0.0
	var pulling: bool = false
	var _edge: bool = false
	var _p1: float = 0.0
	var _p2: float = 0.0

	func _init(p_crop: String = "turnip", p_block: bool = false, p_seed: int = 0) -> void:
		super._init(p_crop, p_block, p_seed)
		title = "Cabut Lobak"
		hint = "Tahan Spasi / klik untuk menarik. A/D atau gerakkan mouse agar jarum tetap di zona hijau."
		zone = 0.22 if block else 0.30
		_p1 = rng.randf_range(0.0, TAU)
		_p2 = rng.randf_range(0.0, TAU)

	func in_zone() -> bool:
		return absf(needle) <= zone

	func step_game(dt: float, pull: bool = false, steer: float = 0.0) -> void:
		if done:
			return
		t += dt
		pulling = pull
		var wind: float = sin(t * 1.7 + _p1) * 0.9 + sin(t * 3.1 + _p2) * 0.6
		vel += (wind * (1.0 + 1.6 * progress) + steer * 7.0) * dt
		vel *= maxf(0.0, 1.0 - 2.0 * dt)
		needle += vel * dt
		if absf(needle) >= 0.96:
			needle = signf(needle) * 0.96
			vel *= -0.4
			if not _edge:
				_edge = true
				snaps += 1
				progress = maxf(0.0, progress - 0.10)
		elif absf(needle) < 0.88:
			_edge = false

		if pulling:
			pull_time += dt
			if in_zone():
				good_time += dt
				progress += 0.17 * dt
			else:
				progress = maxf(0.0, progress - 0.08 * dt)

		if progress >= 1.0:
			var eff: float = good_time / maxf(pull_time, 0.000001)
			if snaps == 0 and eff >= 0.75:
				finish(3, "Dicabut pelan dan lurus, akar lobak tetap utuh.", {"snaps": snaps, "eff": eff})
			elif snaps <= 1 and eff >= 0.5:
				finish(2, "Lumayan! Tapi akar sempat tegang. Tarik lebih pelan.", {"snaps": snaps, "eff": eff})
			else:
				finish(1, "Terlalu kasar: ujung akar lobak patah. Cabut perlahan agar utuh.", {"snaps": snaps, "eff": eff})
		elif t >= TIME_LIMIT:
			finish(1, "Waktu habis. Lobak akhirnya terangkat, tapi kurang rapi.", {"snaps": snaps})


class CarrotRhythm extends BaseGame:
	const SPEEDS: Array[float] = [0.55, 0.75, 0.95]
	const PAUSE: float = 0.7

	var perfect: float = 0.05
	var good: float = 0.13
	var round_idx: int = 0
	var results: Array[String] = []
	var rt: float = 0.0
	var pause_t: float = 0.0
	var last_kind: String = ""

	func _init(p_crop: String = "carrot", p_block: bool = false, p_seed: int = 0) -> void:
		super._init(p_crop, p_block, p_seed)
		title = "Tarik Wortel"
		hint = "Tekan Spasi / klik tepat saat penanda melewati zona tengah."
		perfect = 0.035 if block else 0.05
		good = 0.10 if block else 0.13

	func speed() -> float:
		return SPEEDS[mini(round_idx, 2)] * (1.15 if block else 1.0)

	func marker() -> float:
		var p: float = fposmod(rt * speed(), 1.0)
		return (2.0 * p) if p < 0.5 else (2.0 - 2.0 * p)

	func step_game(dt: float) -> void:
		if done:
			return
		t += dt
		if pause_t > 0.0:
			pause_t -= dt
			if pause_t <= 0.0:
				_next()
			return
		rt += dt
		if rt * speed() >= 2.0:
			_score("miss")

	func press() -> void:
		if done or pause_t > 0.0:
			return
		var d: float = absf(marker() - 0.5)
		_score("perfect" if d <= perfect else ("good" if d <= good else "miss"))

	func _score(kind: String) -> void:
		results.append(kind)
		last_kind = kind
		pause_t = PAUSE

	func _next() -> void:
		round_idx += 1
		rt = 0.0
		if round_idx >= 3:
			var pts: int = 0
			for r in results:
				if r == "perfect":
					pts += 2
				elif r == "good":
					pts += 1
			if pts >= 5:
				finish(3, "Ditarik tepat dan lurus. Wortel keluar utuh!", {"points": pts})
			elif pts >= 3:
				finish(2, "Bagus. Tarik lurus ke atas agar wortel tidak patah.", {"points": pts})
			else:
				finish(1, "Wortel ditarik miring dan sebagian patah. Tarik lurus ke atas!", {"points": pts})


class TomatoPick extends BaseGame:
	const RIPEN_AT: float = 6.0

	var kinds: Array[String] = []
	var ripe_at: Dictionary = {}
	var picked: Array[bool] = []
	var good: int = 0
	var wrong: int = 0
	var time_limit: float = 18.0
	var targets: int = 0
	var last_event: Array = []   # [kind, index]

	func _init(p_crop: String = "tomato", p_block: bool = false, p_seed: int = 0) -> void:
		super._init(p_crop, p_block, p_seed)
		title = "Petik Tomat"
		hint = "Pilih tomat yang sudah MERAH. Kuning akan matang sebentar lagi, hijau belum matang."
		var reds: int = 4 if block else 3
		var yellows: int = 3 if block else 2
		var greens: int = 3
		for _i in range(reds):
			kinds.append("red")
		for _i in range(yellows):
			kinds.append("yellow")
		for _i in range(greens):
			kinds.append("green")
		# Fisher-Yates deterministik dengan rng
		for i in range(kinds.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: String = kinds[i]
			kinds[i] = kinds[j]
			kinds[j] = tmp
		for i in range(kinds.size()):
			picked.append(false)
			if kinds[i] == "yellow":
				ripe_at[i] = RIPEN_AT + rng.randf_range(0.0, 2.5)
			if kinds[i] != "green":
				targets += 1
		time_limit = 22.0 if block else 18.0

	func color_at(i: int) -> String:
		var k: String = kinds[i]
		if k == "yellow" and t >= float(ripe_at[i]):
			return "red"
		return k

	func _all_targets_picked() -> bool:
		for i in range(kinds.size()):
			if kinds[i] != "green" and not picked[i]:
				return false
		return true

	func step_game(dt: float) -> void:
		if done:
			return
		t += dt
		if good >= targets or _all_targets_picked() or t >= time_limit:
			_end()

	func pick(i: int) -> void:
		if done or i < 0 or i >= kinds.size() or picked[i]:
			return
		picked[i] = true
		if color_at(i) == "red":
			good += 1
			last_event = ["good", i]
		else:
			wrong += 1
			last_event = ["wrong", i]
		# Perbaikan M-02: akhiri segera jika tidak ada lagi tomat non-hijau tersisa.
		if good >= targets or _all_targets_picked():
			_end()

	func _end() -> void:
		if done:
			return
		if good == targets and wrong == 0:
			finish(3, "Semua dipetik saat merah dan matang. Manis dan segar!", {"good": good, "wrong": wrong})
		elif good >= ceili(float(targets) * 0.6) and wrong <= 1:
			finish(2, "Hampir sempurna. Sabar menunggu tomat matang untuk rasa terbaik.", {"good": good, "wrong": wrong})
		elif wrong > 0:
			finish(1, "Tomat hijau dipetik terlalu dini: rasanya asam dan keras. Tunggu sampai merah.", {"good": good, "wrong": wrong})
		else:
			finish(1, "Banyak tomat matang yang terlewat. Petik saat merah sebelum terlalu masak.", {"good": good, "wrong": wrong})


static func create(crop: String, block: bool = false, seed_val: int = 0) -> BaseGame:
	match crop:
		"carrot": return CarrotRhythm.new(crop, block, seed_val)
		"tomato": return TomatoPick.new(crop, block, seed_val)
		_: return TurnipPull.new(crop, block, seed_val)
