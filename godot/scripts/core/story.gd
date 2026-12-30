class_name StorySystem
extends RefCounted
## Enam babak cerita (Prolog -> Festival Panen), 4 ending, 5 kenangan Sekar, dan pikiran saat duduk.

const PROLOG: int = 0
const BERTAHAN: int = 1
const AKAR: int = 2
const KEMARAU: int = 3
const LENTERA: int = 4
const EPILOG: int = 5

const ACTS: Array = [
	["Prolog", "Kedatangan"],
	["Babak 1", "Bertahan"],
	["Babak 2", "Akar"],
	["Babak 3", "Kemarau"],
	["Babak 4", "Lentera"],
	["Epilog", "Festival Panen"],
]

const DROUGHT_DAYS: int = GameClock.DAYS_PER_SEASON
const DROUGHT_PAID: int = 1500
const DROUGHT_LATEST: int = 3 * GameClock.DAYS_PER_SEASON
const DROUGHT_PRICE_BONUS: float = 0.25
const DROUGHT_WATER_COST: int = 1
const MEMORIES: Array[String] = ["scarecrow", "well", "windmill", "tree", "lantern"]

const THOUGHTS: Dictionary = {
	0: [
		"Sunyi. Tapi bukan sunyi yang kosong. Lebih seperti tanah yang sedang menahan napas.",
		"Bibi Sekar pernah duduk di sini juga, barangkali. Memandang hal yang sama.",
	],
	1: [
		"Enam ribu keping. Angka itu terasa lebih kecil kalau dipecah jadi musim demi musim.",
		"Tangan pegal, tapi tunas pertama itu milikku sendiri.",
	],
	2: [
		"Dulu aku cuma numpang lewat. Sekarang orang di sini tahu namaku.",
		"Akar tidak terlihat, tapi dialah yang membuat pohon tetap berdiri saat angin datang.",
	],
	3: [
		"Langit biru tanpa awan. Dulu itu kabar baik.",
		"Tabungan bukan untuk hari cerah. Tabungan itu untuk hari seperti ini.",
		"Sungai surut, tapi belum habis. Aku juga belum.",
	],
	4: [
		"Hujan pertama setelah kemarau baunya lain. Seperti tanah yang memaafkan.",
		"Lentera-lentera itu bukan untuk menerangi jalan pergi. Mereka menandai jalan pulang.",
	],
	5: [
		"Utang sudah lunas. Yang tersisa hanya ladang, musim, dan pilihan-pilihanku sendiri.",
		"Bebas itu ternyata tenang. Bukan sorak-sorai, tapi napas yang panjang.",
	],
}

const NIGHT_THOUGHTS: Array[String] = [
	"Bintang di sini lebih banyak daripada di kota. Atau mungkin aku baru sempat melihatnya.",
	"Jendela-jendela menyala satu per satu. Setiap cahaya itu satu keluarga yang bertahan.",
	"Besok tanah itu masih ada. Itu sudah cukup alasan untuk tidur nyenyak.",
]

var state: Dictionary


func _init(game_state: Dictionary) -> void:
	state = game_state
	if not state.has("act"):
		state["act"] = PROLOG
	if not state.has("act_day"):
		state["act_day"] = 1
	if not state.has("memories"):
		state["memories"] = 0
	if not state.has("debt_missed_total"):
		state["debt_missed_total"] = 0


func act() -> int:
	return clampi(int(state.get("act", PROLOG)), PROLOG, EPILOG)


func title() -> String:
	var pair: Array = ACTS[act()]
	return "%s: %s" % [pair[0], pair[1]]


func is_drought() -> bool:
	return act() == KEMARAU


func drought_days_left(day_num: int) -> int:
	if not is_drought():
		return 0
	return maxi(0, int(state.get("drought_until", 0)) - day_num)


func _set_act(new_act: int, day_num: int) -> int:
	state["act"] = new_act
	state["act_day"] = day_num
	if new_act == KEMARAU:
		state["drought_until"] = day_num + DROUGHT_DAYS
	if new_act == EPILOG:
		state["ending"] = ending(day_num)
	return new_act


func ending(day_num: int) -> String:
	if int(state.get("memories", 0)) >= MEMORIES.size():
		return "penjaga"
	if int(state.get("debt_missed_total", 0)) >= 2:
		return "gigih"
	if day_num <= 6 * GameClock.DAYS_PER_SEASON:
		return "cepat"
	return "tekun"


func advance(day_num: int, quest_done_cb: Callable, new_day: bool = false) -> int:
	var cur: int = act()
	if cur >= EPILOG:
		return -1
	if bool(state.get("debt_free", false)):
		return _set_act(EPILOG, day_num)
	if cur == PROLOG and (day_num >= 2 or bool(quest_done_cb.call("q_till"))):
		return _set_act(BERTAHAN, day_num)
	if cur == BERTAHAN and bool(quest_done_cb.call("q_first_pay")):
		return _set_act(AKAR, day_num)
	if cur == AKAR and new_day and ((day_num - 1) % GameClock.DAYS_PER_SEASON == 0):
		var waited: int = day_num - int(state.get("act_day", day_num))
		if int(state.get("debt_paid", 0)) >= DROUGHT_PAID or waited >= DROUGHT_LATEST:
			return _set_act(KEMARAU, day_num)
	if cur == KEMARAU and new_day and day_num >= int(state.get("drought_until", day_num)):
		return _set_act(LENTERA, day_num)
	return -1


func thought(minutes: float, rng: RandomNumberGenerator) -> String:
	if minutes >= 19.0 * 60.0:
		return NIGHT_THOUGHTS[rng.randi_range(0, NIGHT_THOUGHTS.size() - 1)]
	var pool: Array = THOUGHTS.get(act(), THOUGHTS[PROLOG])
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func remember(mem_name: String) -> bool:
	var ck: String = "mem_%s_counted" % mem_name
	if not (mem_name in MEMORIES) or bool(state.get(ck, false)):
		return false
	state[ck] = true
	state["memories"] = int(state.get("memories", 0)) + 1
	return true
