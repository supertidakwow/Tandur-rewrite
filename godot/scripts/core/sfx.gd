class_name SoundFX
extends Node
## Sistem audio & SFX prosedural 16-bit mono WAV di memori (tanpa file audio eksternal).

const MIX_RATE: int = 22050
const POOL_SIZE: int = 6

var muted: bool = false
var _clips: Dictionary = {}   # name -> AudioStreamWAV
var _pool: Array[AudioStreamPlayer] = []
var _pool_idx: int = 0
var _rain_player: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _last_blip_ms: int = 0


func _ready() -> void:
	_rng.seed = 9001
	_build_all_clips()
	for _i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_rain_player = AudioStreamPlayer.new()
	_rain_player.stream = _clips["rain_loop"]
	_rain_player.volume_db = -14.0
	add_child(_rain_player)


func _pcm_wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var n: int = samples.size()
	var buf := PackedByteArray()
	buf.resize(n * 2)
	for i in range(n):
		var s: int = clampi(roundi(samples[i] * 32767.0), -32768, 32767)
		buf.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = buf
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	return wav


func _make_tone(dur: float, f0: float, f1: float, amp: float, wave: String = "tri", decay: float = 4.0) -> PackedFloat32Array:
	var n: int = maxi(1, int(dur * float(MIX_RATE)))
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	for i in range(n):
		var u: float = float(i) / float(n)
		var freq: float = lerpf(f0, f1, u)
		phase += TAU * freq / float(MIX_RATE)
		var env: float = minf(1.0, u * 35.0) * exp(-decay * u)
		var v: float = 0.0
		match wave:
			"sin": v = sin(phase)
			"sq": v = 1.0 if sin(phase) >= 0.0 else -1.0
			"tri": v = (2.0 / PI) * asin(sin(phase))
			"noise": v = _rng.randf_range(-1.0, 1.0)
		out[i] = v * env * amp
	return out


func _concat(parts: Array) -> PackedFloat32Array:
	var total: int = 0
	for p in parts:
		total += (p as PackedFloat32Array).size()
	var out := PackedFloat32Array()
	out.resize(total)
	var pos: int = 0
	for p in parts:
		var arr: PackedFloat32Array = p
		for j in range(arr.size()):
			out[pos + j] = arr[j]
		pos += arr.size()
	return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = maxi(a.size(), b.size())
	var out := PackedFloat32Array()
	out.resize(n)
	for i in range(n):
		var va: float = a[i] if i < a.size() else 0.0
		var vb: float = b[i] if i < b.size() else 0.0
		out[i] = clampf(va + vb, -1.0, 1.0)
	return out


func _build_all_clips() -> void:
	# till: thud tanah hangat + sedikit noise
	_clips["till"] = _pcm_wav(_mix(_make_tone(0.14, 150.0, 62.0, 0.45, "sin", 5.5), _make_tone(0.10, 1.0, 1.0, 0.16, "noise", 9.0)))
	# water: percikan lembut
	_clips["water"] = _pcm_wav(_mix(_make_tone(0.18, 420.0, 260.0, 0.18, "sin", 4.5), _make_tone(0.20, 1.0, 1.0, 0.18, "noise", 5.0)))
	# plant: pop daun naik
	_clips["plant"] = _pcm_wav(_make_tone(0.12, 280.0, 560.0, 0.30, "tri", 5.0))
	# harvest: arpeggio C5-E5-G5
	_clips["harvest"] = _pcm_wav(_concat([
		_make_tone(0.08, 523.25, 523.25, 0.28, "tri", 4.0),
		_make_tone(0.08, 659.25, 659.25, 0.28, "tri", 4.0),
		_make_tone(0.16, 783.99, 783.99, 0.32, "tri", 3.5),
	]))
	# coin: chime ganda B5-E6
	_clips["coin"] = _pcm_wav(_concat([
		_make_tone(0.06, 987.77, 987.77, 0.24, "sin", 4.0),
		_make_tone(0.22, 1318.51, 1318.51, 0.28, "sin", 4.5),
	]))
	# click: ketukan kayu UI
	_clips["click"] = _pcm_wav(_make_tone(0.045, 520.0, 240.0, 0.25, "tri", 8.0))
	# blip: tick typewriter lembut
	_clips["blip"] = _pcm_wav(_make_tone(0.032, 640.0, 580.0, 0.10, "sin", 9.0))
	# step: langkah kaki pelan
	_clips["step"] = _pcm_wav(_mix(_make_tone(0.055, 130.0, 75.0, 0.14, "sin", 8.0), _make_tone(0.045, 1.0, 1.0, 0.08, "noise", 10.0)))
	# pet: chime elus hangat
	_clips["pet"] = _pcm_wav(_concat([
		_make_tone(0.09, 587.33, 659.25, 0.22, "sin", 3.5),
		_make_tone(0.16, 880.0, 880.0, 0.20, "sin", 4.0),
	]))
	# catch: kicau tangkap ayam
	_clips["catch"] = _pcm_wav(_concat([
		_make_tone(0.06, 480.0, 860.0, 0.24, "tri", 4.0),
		_make_tone(0.10, 700.0, 1080.0, 0.22, "tri", 5.0),
	]))
	# quest: fanfare C5-E5-G5-C6
	_clips["quest"] = _pcm_wav(_concat([
		_make_tone(0.09, 523.25, 523.25, 0.24, "tri", 3.0),
		_make_tone(0.09, 659.25, 659.25, 0.24, "tri", 3.0),
		_make_tone(0.09, 783.99, 783.99, 0.26, "tri", 3.0),
		_make_tone(0.28, 1046.50, 1046.50, 0.30, "tri", 3.2),
	]))
	# error: bonk rendah lembut
	_clips["error"] = _pcm_wav(_make_tone(0.14, 210.0, 130.0, 0.28, "tri", 4.5))
	# sleep: akor turun menenangkan
	_clips["sleep"] = _pcm_wav(_concat([
		_make_tone(0.22, 523.25, 523.25, 0.20, "sin", 2.5),
		_make_tone(0.24, 392.00, 392.00, 0.20, "sin", 2.5),
		_make_tone(0.40, 261.63, 261.63, 0.22, "sin", 2.8),
	]))
	# rain_loop: 2 detik hujan lembut terfilter low-pass sederhana
	var n_rain: int = MIX_RATE * 2
	var rain := PackedFloat32Array()
	rain.resize(n_rain)
	var lp: float = 0.0
	for i in range(n_rain):
		var wn: float = _rng.randf_range(-1.0, 1.0)
		lp = lp * 0.86 + wn * 0.14
		# Crossfade tepi agar loop mulus tanpa klik
		var edge: float = 1.0
		if i < 400:
			edge = float(i) / 400.0
		elif i > n_rain - 400:
			edge = float(n_rain - i) / 400.0
		rain[i] = lp * 0.45 * edge
	_clips["rain_loop"] = _pcm_wav(rain, true)


func has_clip(clip_name: String) -> bool:
	return _clips.has(clip_name)


func clip_names() -> PackedStringArray:
	var out: Array[String] = []
	for k in _clips.keys():
		out.append(str(k))
	out.sort()
	return PackedStringArray(out)


func set_muted(m: bool) -> void:
	muted = m
	if muted and _rain_player != null and _rain_player.playing:
		_rain_player.stop()


func set_rain_ambient(raining: bool) -> void:
	if _rain_player == null:
		return
	if muted or not raining:
		if _rain_player.playing:
			_rain_player.stop()
	elif not _rain_player.playing:
		_rain_player.play()


func play(clip_name: String, vol_db: float = -4.0) -> void:
	if muted or not _clips.has(clip_name) or _pool.is_empty():
		return
	if clip_name == "blip":
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - _last_blip_ms < 45:
			return
		_last_blip_ms = now_ms
	var p: AudioStreamPlayer = _pool[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool.size()
	p.stream = _clips[clip_name]
	p.volume_db = vol_db
	p.pitch_scale = _rng.randf_range(0.96, 1.04) if clip_name != "quest" else 1.0
	p.play()
