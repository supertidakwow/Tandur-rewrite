class_name SitOverlay
extends CanvasLayer
## Mode duduk sejenak: letterbox hitam 78px, pikiran tokoh sesuai babak/malam, waktu 8x (dikelola PlayScene).

signal stood_up

const BAR_H: float = 78.0

var active: bool = false
var _closing: bool = false
var _t: float = 0.0
var _ct: float = 0.0
var _thought: String = ""

var _root: Control
var _top_bar: ColorRect
var _bot_bar: ColorRect
var _clock_lbl: Label
var _thought_lbl: Label
var _hint_lbl: Label


func _ready() -> void:
	layer = 22
	visible = false
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_top_bar = ColorRect.new()
	_top_bar.color = Color(0.02, 0.02, 0.03, 1.0)
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_bottom = 0.0
	_root.add_child(_top_bar)

	_bot_bar = ColorRect.new()
	_bot_bar.color = Color(0.02, 0.02, 0.03, 1.0)
	_bot_bar.anchor_top = 1.0
	_bot_bar.anchor_right = 1.0
	_bot_bar.anchor_bottom = 1.0
	_root.add_child(_bot_bar)

	_clock_lbl = UITheme.make_label("06:00", UITheme.SMALL, UITheme.GOLD, true)
	_clock_lbl.anchor_left = 0.5
	_clock_lbl.anchor_right = 0.5
	_clock_lbl.offset_left = -80
	_clock_lbl.offset_right = 80
	_clock_lbl.offset_top = 26
	_clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_clock_lbl)

	_thought_lbl = UITheme.make_label("", UITheme.UI, UITheme.CREAM, true)
	_thought_lbl.anchor_left = 0.5
	_thought_lbl.anchor_right = 0.5
	_thought_lbl.anchor_top = 1.0
	_thought_lbl.anchor_bottom = 1.0
	_thought_lbl.offset_left = -430
	_thought_lbl.offset_right = 430
	_thought_lbl.offset_top = -170
	_thought_lbl.offset_bottom = -94
	_thought_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_thought_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_thought_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_root.add_child(_thought_lbl)

	_hint_lbl = UITheme.make_label("Klik / E / Esc: berdiri", UITheme.SMALL, UITheme.DIM, true)
	_hint_lbl.anchor_left = 0.5
	_hint_lbl.anchor_right = 0.5
	_hint_lbl.anchor_top = 1.0
	_hint_lbl.anchor_bottom = 1.0
	_hint_lbl.offset_left = -140
	_hint_lbl.offset_right = 140
	_hint_lbl.offset_top = -48
	_hint_lbl.offset_bottom = -20
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_hint_lbl)


func open(minutes: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Game.clock.day * 977 + int(minutes))
	_thought = Game.story.thought(minutes, rng)
	_thought_lbl.text = _thought
	_t = 0.0
	_ct = 0.0
	_closing = false
	active = true
	visible = true


func _process(dt: float) -> void:
	if not active:
		return
	_t += dt
	if _closing:
		_ct += dt
		if _ct > 0.45:
			active = false
			visible = false
			stood_up.emit()
			return
	var k_in: float = 1.0 - pow(1.0 - clampf(_t / 0.8, 0.0, 1.0), 3.0)
	var k_out: float = 1.0 - (1.0 - pow(1.0 - clampf(_ct / 0.45, 0.0, 1.0), 3.0))
	var k: float = k_in * k_out
	_top_bar.offset_bottom = BAR_H * k
	_bot_bar.offset_top = -BAR_H * k
	var a: float = clampf((_t - 0.9) / 0.9, 0.0, 1.0) * (1.0 - clampf(_ct / 0.3, 0.0, 1.0))
	_clock_lbl.text = Game.clock.clock_label()
	_clock_lbl.modulate = Color(1, 1, 1, a)
	_thought_lbl.modulate = Color(1, 1, 1, a)
	_hint_lbl.modulate = Color(1, 1, 1, a * 0.85)


func _unhandled_input(event: InputEvent) -> void:
	if not active or _closing or _t < 0.8:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		get_viewport().set_input_as_handled()
		_closing = true
		return
	for act in ["cancel", "interact", "confirm", "move_left", "move_right", "move_up", "move_down"]:
		if event.is_action_pressed(act):
			get_viewport().set_input_as_handled()
			_closing = true
			return
