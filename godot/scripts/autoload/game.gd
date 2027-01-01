extends Node
## Autoload tunggal `Game`: single source of truth untuk layanan, state, sinyal, dan InputMap.

signal toast_requested(text: String, icon: String)
signal vn_event(event_name: String, args: Array)
signal state_changed()
signal hotbar_changed()
signal planting_config_changed()
signal waypoint_changed()

const HOTBAR_CUSTOM_COUNT: int = 5
const DEFAULT_HOTBAR_SLOTS: Array[String] = ["turnip_seed", "carrot_seed", "tomato_seed", "fertilizer", ""]

const ENERGY_MAX: int = 100
const ENERGY_COST: Dictionary = {"hoe": 3, "can": 2, "seed": 1, "seedling": 1}
const FAINT_ENERGY: int = 60
const MASTERY_STREAK: int = 3
const DAY_REAL_SECONDS: float = 240.0
const PLAYER_WALK_SPEED: float = 56.0
const PLAYER_RUN_MULT: float = 1.7
const CAMERA_SMOOTHING: float = 7.0
const INTERACT_RADIUS: float = 1.9
const TOOL_REACH: float = 2.8

const OBJECT_LIMITS: Dictionary = {
	"tree": 110,
	"bush": 20,
	"rock": 16,
	"flower": 70,
	"tuft": 90,
	"reed": 26,
	"water": 14,
	"decor": 80,
	"building": 12,
}

const INPUT_ACTIONS: Dictionary = {
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"move_up": [KEY_W, KEY_UP],
	"move_down": [KEY_S, KEY_DOWN],
	"run": [KEY_SHIFT],
	"interact": [KEY_E],
	"confirm": [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E],
	"use_tool": [KEY_SPACE, KEY_J],
	"cancel": [KEY_ESCAPE],
	"inventory": [KEY_G, KEY_TAB, KEY_I],
	"seed_catalog": [KEY_B],
	"cycle_variety": [KEY_V],
	"quests": [KEY_Q],
	"journal": [KEY_C],
	"land_panel": [KEY_L],
	"planting_panel": [KEY_T],
	"crop_care_panel": [KEY_K],
	"world_map": [KEY_M],
	"market_panel": [KEY_P],
	"save_game": [KEY_F5],
	"skip_vn": [KEY_CTRL],
}

var sprites: SpriteDB
var items: ItemSystem
var seeds: SeedCatalog
var storage: SeedStorage
var nursery: NurserySystem
var vn_lib: VNLibrary
var saves: SaveSystem
var sfx: SoundFX
var state: Dictionary = {}
var clock: GameClock
var inv: ItemSystem.Inventory
var debt: DebtSystem
var quests: QuestSystem
var journal: JournalSystem
var story: StorySystem
var storyline: StorylineSystem
var exploration: MapExploration
var market: MarketSystem
var pending_load: Dictionary = {}
var last_mouse_down: bool = false


func _ready() -> void:
	_setup_input_map()
	sprites = SpriteDB.new()
	items = ItemSystem.new()
	items.load_from_file("res://assets/data/items.json")
	seeds = SeedCatalog.new()
	seeds.load_from_file("res://assets/data/seeds.json")
	vn_lib = VNLibrary.new("res://assets/vn")
	saves = SaveSystem.new()
	sfx = SoundFX.new()
	add_child(sfx)
	_install_custom_cursor()
	new_game()


func _install_custom_cursor() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if sprites.has_sprite("ui_cursor"):
		var cur_tex: Texture2D = sprites.get_scaled_tex("ui_cursor", 3)
		Input.set_custom_mouse_cursor(cur_tex, Input.CURSOR_ARROW, Vector2(13, 1))
		Input.set_custom_mouse_cursor(cur_tex, Input.CURSOR_POINTING_HAND, Vector2(13, 1))


func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless":
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)
		Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)


func is_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var mode: int = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func toggle_fullscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var go_full: bool = not is_fullscreen()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if go_full else DisplayServer.WINDOW_MODE_WINDOWED)
	return go_full


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
			toggle_fullscreen()
			get_viewport().set_input_as_handled()


func _setup_input_map() -> void:
	for action in INPUT_ACTIONS.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode in INPUT_ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			if not InputMap.action_has_event(action, ev):
				InputMap.action_add_event(action, ev)


func _wire_services() -> void:
	inv = ItemSystem.Inventory.new(items, state)
	storage = SeedStorage.new(state)
	nursery = NurserySystem.new(state)
	debt = DebtSystem.new(state)
	story = StorySystem.new(state)
	quests = QuestSystem.new("res://assets/data/quests.json", state)
	journal = JournalSystem.new("res://assets/data/facts.json", state)
	storyline = StorylineSystem.new("res://assets/data/story.json", state)
	exploration = MapExploration.new(state)
	market = MarketSystem.new(items, state)
	market.ensure_initialized(clock.day if clock != null else 1, clock.season() if clock != null else "Semi")


func new_game() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	state = {
		"player_name": "Nak",
		"gold": 150,
		"energy": ENERGY_MAX,
		"world_seed": rng.randi_range(1, 1 << 29),
		"rings_open": 1,
		"mini_mode": "skip",
		"sound_muted": false,
		"act": 0,
		"act_day": 1,
		"beat": 0,
		"beat_on": false,
		"debt": DebtSystem.START_DEBT,
		"debt_start": DebtSystem.START_DEBT,
		"debt_paid": 0,
		"debt_season_paid": 0,
		"debt_missed": 0,
		"debt_missed_total": 0,
		"debt_rate": DebtSystem.BASE_RATE,
		"debt_grace": 1,
		"memories": 0,
		"intro_done": false,
		"seed_var_turnip": "reguler",
		"seed_var_carrot": "reguler",
		"seed_var_tomato": "reguler",
		"seed_storage": {"level": 1, "freshness": {}},
		"seed_nursery": {"level": 1, "slots": []},
		"planting_config": PlantingTechniques.DEFAULT_CONFIG.duplicate(),
		"water_supply": 100,
		"water_refill_day": 0,
		"hotbar_slots": DEFAULT_HOTBAR_SLOTS.duplicate(),
		"map_regions": {"home": true},
		"map_waypoint": {},
		"market": {},
	}
	clock = GameClock.new(DAY_REAL_SECONDS)
	pending_load = {}
	_wire_services()
	if sfx != null:
		sfx.set_muted(false)
	state_changed.emit()


func load_game() -> bool:
	var data: Dictionary = saves.load_data()
	if data.is_empty():
		return false
	state = (data["state"] as Dictionary).duplicate(true)
	if not state.has("player_name"):
		state["player_name"] = "Nak"
	state.get_or_add("mini_mode", "skip")
	state.get_or_add("sound_muted", false)
	state.get_or_add("rings_open", 1)
	state.get_or_add("seed_var_turnip", "reguler")
	state.get_or_add("seed_var_carrot", "reguler")
	state.get_or_add("seed_var_tomato", "reguler")
	state.get_or_add("seed_storage", {"level": 1, "freshness": {}})
	state.get_or_add("seed_nursery", {"level": 1, "slots": []})
	state.get_or_add("planting_config", PlantingTechniques.DEFAULT_CONFIG.duplicate())
	state["planting_config"] = PlantingTechniques.sanitize_config(state["planting_config"])
	state.get_or_add("water_supply", 100)
	state.get_or_add("water_refill_day", 0)
	state.get_or_add("hotbar_slots", DEFAULT_HOTBAR_SLOTS.duplicate())
	state["hotbar_slots"] = _sanitize_hotbar_slots(state["hotbar_slots"])
	state.get_or_add("map_regions", {"home": true})
	if typeof(state["map_regions"]) != TYPE_DICTIONARY:
		state["map_regions"] = {"home": true}
	state["map_regions"]["home"] = true
	state.get_or_add("map_waypoint", {})
	state.get_or_add("market", {})
	clock = GameClock.new(DAY_REAL_SECONDS)
	clock.load_dict(data["clock"])
	pending_load = data
	_wire_services()
	if sfx != null:
		sfx.set_muted(bool(state.get("sound_muted", false)))
	state_changed.emit()
	return true


func planting_config() -> Dictionary:
	var clean: Dictionary = PlantingTechniques.sanitize_config(state.get(PlantingTechniques.STATE_KEY, PlantingTechniques.DEFAULT_CONFIG))
	state[PlantingTechniques.STATE_KEY] = clean
	return clean


func set_planting_config(patch: Dictionary) -> void:
	var cur: Dictionary = planting_config().duplicate()
	for k in patch.keys():
		cur[k] = patch[k]
	state[PlantingTechniques.STATE_KEY] = PlantingTechniques.sanitize_config(cur)
	planting_config_changed.emit()
	state_changed.emit()


func get_var(key: String, default_val: Variant = false) -> Variant:
	return state.get(key, default_val)


func set_var(key: String, value: Variant) -> void:
	state[key] = value
	state_changed.emit()


func add_var(key: String, delta: Variant) -> Variant:
	var cur: Variant = state.get(key, 0)
	if typeof(cur) == TYPE_FLOAT or typeof(delta) == TYPE_FLOAT:
		state[key] = float(cur) + float(delta)
	else:
		state[key] = int(cur) + int(delta)
	state_changed.emit()
	return state[key]


func get_active_variety(crop_id: String) -> String:
	var v: String = str(state.get("seed_var_" + crop_id, "reguler"))
	return v if v in SeedCatalog.VARIETY_ORDER else "reguler"


func set_active_variety(crop_id: String, variety_id: String) -> void:
	if variety_id in SeedCatalog.VARIETY_ORDER:
		set_var("seed_var_" + crop_id, variety_id)


func water_supply() -> int:
	return clampi(int(state.get("water_supply", 100)), 0, 100)


func use_water(amount: int) -> bool:
	var cur: int = water_supply()
	if cur < amount:
		return false
	set_var("water_supply", cur - amount)
	return true


func add_water(amount: int) -> int:
	var nxt: int = clampi(water_supply() + amount, 0, 100)
	set_var("water_supply", nxt)
	return nxt


func _sanitize_hotbar_slots(raw: Variant) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	var src: Array = raw if typeof(raw) == TYPE_ARRAY else []
	for i in range(HOTBAR_CUSTOM_COUNT):
		var sid: String = str(src[i]) if i < src.size() else ""
		if sid.is_empty():
			out.append("")
			continue
		if items != null and not items.is_equippable(sid):
			out.append("")
			continue
		if seen.has(sid):
			out.append("")
			continue
		seen[sid] = true
		out.append(sid)
	return out


func hotbar_slots() -> Array[String]:
	var clean: Array[String] = _sanitize_hotbar_slots(state.get("hotbar_slots", DEFAULT_HOTBAR_SLOTS))
	state["hotbar_slots"] = clean
	return clean


func find_hotbar_slot(item_id: String) -> int:
	if item_id.is_empty():
		return -1
	var slots: Array[String] = hotbar_slots()
	for i in range(slots.size()):
		if slots[i] == item_id:
			return i
	return -1


func set_hotbar_slot(custom_idx: int, item_id: String) -> bool:
	if custom_idx < 0 or custom_idx >= HOTBAR_CUSTOM_COUNT:
		return false
	var slots: Array[String] = hotbar_slots()
	if item_id.is_empty():
		slots[custom_idx] = ""
		state["hotbar_slots"] = slots
		hotbar_changed.emit()
		state_changed.emit()
		return true
	if items == null or not items.is_equippable(item_id):
		return false
	var existing_idx: int = -1
	for i in range(slots.size()):
		if slots[i] == item_id:
			existing_idx = i
			break
	if existing_idx != -1 and existing_idx != custom_idx:
		var prev: String = slots[custom_idx]
		slots[existing_idx] = prev
	slots[custom_idx] = item_id
	var idef: Dictionary = items.get_item(item_id)
	var kind_eq: String = str(idef.get("kind", ""))
	if kind_eq == "seed" or kind_eq == "seedling":
		var cid: String = str(idef.get("crop", ""))
		var vid: String = str(idef.get("variety", "reguler"))
		if not cid.is_empty() and vid in SeedCatalog.VARIETY_ORDER:
			state["seed_var_" + cid] = vid
	state["hotbar_slots"] = slots
	hotbar_changed.emit()
	state_changed.emit()
	return true


func quick_equip_to_hotbar(item_id: String) -> int:
	if items == null or not items.is_equippable(item_id):
		return -2
	var existing: int = find_hotbar_slot(item_id)
	if existing != -1:
		return existing
	var slots: Array[String] = hotbar_slots()
	for i in range(slots.size()):
		if slots[i].is_empty():
			set_hotbar_slot(i, item_id)
			return i
	return -1


func clear_hotbar_slot(custom_idx: int) -> void:
	set_hotbar_slot(custom_idx, "")


func get_waypoint() -> Dictionary:
	var raw: Variant = state.get("map_waypoint", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	if not d.has("x") or not d.has("y"):
		return {}
	return d


func set_waypoint(tx: int, ty: int, label_s: String, kind_s: String = "pin") -> void:
	state["map_waypoint"] = {"x": tx, "y": ty, "label": label_s, "kind": kind_s}
	waypoint_changed.emit()
	state_changed.emit()


func clear_waypoint() -> void:
	state["map_waypoint"] = {}
	waypoint_changed.emit()
	state_changed.emit()


static func fmt_num(n: int) -> String:
	var neg: bool = n < 0
	var s: String = str(absi(n))
	var out: String = ""
	var cnt: int = 0
	for i in range(s.length() - 1, -1, -1):
		if cnt > 0 and cnt % 3 == 0:
			out = "." + out
		out = s[i] + out
		cnt += 1
	return ("-" + out) if neg else out
