class_name GameClock
extends RefCounted
## Waktu permainan: menit dalam hari, penghitung hari, musim, tint langit, dan cuaca deterministik.

const DAY_START: float = 6.0 * 60.0
const DAY_END: float = 24.0 * 60.0
const DAYS_PER_SEASON: int = 10
const SEASONS: Array[String] = ["Semi", "Panas", "Gugur", "Dingin"]

const _TINT_KEYS: Array = [
	[6.0 * 60.0, Color(0.93, 0.82, 0.80, 1.0)],
	[8.0 * 60.0, Color(1.00, 0.97, 0.90, 1.0)],
	[12.0 * 60.0, Color(1.00, 1.00, 1.00, 1.0)],
	[17.0 * 60.0, Color(1.00, 0.96, 0.86, 1.0)],
	[18.5 * 60.0, Color(1.00, 0.76, 0.58, 1.0)],
	[20.0 * 60.0, Color(0.70, 0.60, 0.80, 1.0)],
	[21.5 * 60.0, Color(0.48, 0.52, 0.78, 1.0)],
	[24.0 * 60.0, Color(0.40, 0.45, 0.74, 1.0)],
]

const WEATHER_NAMES: Dictionary = {
	"clear": "Cerah",
	"rain": "Hujan",
	"wind": "Berangin",
	"fog": "Berkabut",
	"snow": "Salju",
}

const ODDS: Dictionary = {
	"Semi": [0.28, 0.10, 0.14],
	"Panas": [0.12, 0.16, 0.04],
	"Gugur": [0.24, 0.26, 0.14],
	"Dingin": [0.30, 0.10, 0.18],
}

const SEASON_TINT: Dictionary = {
	"Semi": Color(1.00, 1.00, 1.00, 1.0),
	"Panas": Color(1.03, 1.00, 0.94, 1.0),
	"Gugur": Color(1.05, 0.95, 0.85, 1.0),
	"Dingin": Color(0.90, 0.95, 1.05, 1.0),
}

const WEATHER_TINT: Dictionary = {
	"rain": Color(0.80, 0.86, 0.96, 1.0),
	"fog": Color(0.95, 0.96, 0.98, 1.0),
	"snow": Color(0.92, 0.95, 1.00, 1.0),
}

var day: int = 1
var minutes: float = DAY_START
var rate: float = (DAY_END - DAY_START) / 240.0


func _init(real_seconds_per_day: float = 240.0) -> void:
	rate = (DAY_END - DAY_START) / maxf(real_seconds_per_day, 1.0)


func update(dt: float) -> bool:
	if minutes >= DAY_END:
		return false
	minutes += dt * rate
	if minutes >= DAY_END:
		minutes = DAY_END
		return true
	return false


func next_day() -> void:
	day += 1
	minutes = DAY_START


func hour() -> int:
	return int(minutes / 60.0) % 24


func clock_label() -> String:
	var total: int = int(minutes) % (24 * 60)
	var hh: int = total / 60
	var mm: int = ((total % 60) / 10) * 10
	return "%02d:%02d" % [hh, mm]


func season() -> String:
	return SEASONS[((day - 1) / DAYS_PER_SEASON) % SEASONS.size()]


func day_of_season() -> int:
	return ((day - 1) % DAYS_PER_SEASON) + 1


func year() -> int:
	return ((day - 1) / (DAYS_PER_SEASON * SEASONS.size())) + 1


func date_label() -> String:
	return "Musim %s, Hari %d" % [season(), day_of_season()]


func full_label() -> String:
	return "Tahun %d, Musim %s, Hari %d" % [year(), season(), day_of_season()]


func night_factor() -> float:
	return clampf((minutes - 18.2 * 60.0) / 100.0, 0.0, 1.0)


func tint() -> Color:
	var m: float = clampf(minutes, _TINT_KEYS[0][0], _TINT_KEYS[_TINT_KEYS.size() - 1][0])
	for i in range(_TINT_KEYS.size() - 1):
		var m0: float = _TINT_KEYS[i][0]
		var c0: Color = _TINT_KEYS[i][1]
		var m1: float = _TINT_KEYS[i + 1][0]
		var c1: Color = _TINT_KEYS[i + 1][1]
		if m >= m0 and m <= m1:
			var t: float = (m - m0) / (m1 - m0)
			return c0.lerp(c1, t)
	return _TINT_KEYS[_TINT_KEYS.size() - 1][1]


static func weather_for(seed_val: int, day_num: int, season_name: String, act_num: int) -> String:
	# Perbaikan H-01: Prolog (act == 0) diperiksa sebelum day <= 1 agar Hari 1 berkabut sesuai desain.
	if act_num == 0:
		return "fog"
	if day_num <= 1 or act_num == 5:
		return "clear"
	if act_num == 3:
		return "clear"
	var rng := RandomNumberGenerator.new()
	rng.seed = int((seed_val * 31 + day_num * 7919) & 0xFFFFFFFF)
	var r: float = rng.randf()
	var odds: Array = ODDS.get(season_name, ODDS["Semi"])
	var rain_p: float = float(odds[0])
	var wind_p: float = float(odds[1])
	var fog_p: float = float(odds[2])
	if r < rain_p:
		return "snow" if season_name == "Dingin" else "rain"
	if r < rain_p + wind_p:
		return "wind"
	if r < rain_p + wind_p + fog_p:
		return "fog"
	return "clear"


static func world_tint(base: Color, season_name: String, weather: String, drought: bool) -> Color:
	var s: Color = SEASON_TINT.get(season_name, Color.WHITE)
	var w: Color = WEATHER_TINT.get(weather, Color.WHITE)
	var d: Color = Color(1.04, 0.93, 0.70, 1.0) if drought else Color.WHITE
	return Color(base.r * s.r * w.r * d.r, base.g * s.g * w.g * d.g, base.b * s.b * w.b * d.b, 1.0)


func to_dict() -> Dictionary:
	return {"day": day, "minutes": minutes}


func load_dict(data: Dictionary) -> void:
	day = maxi(1, int(data.get("day", 1)))
	minutes = clampf(float(data.get("minutes", DAY_START)), 0.0, DAY_END)
