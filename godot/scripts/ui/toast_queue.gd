class_name ToastQueue
extends VBoxContainer
## Antrean maksimal 4 notifikasi kayu di kiri-bawah dengan deduplikasi pesan beruntun.

const TTL: float = 3.4
const MAX_VISIBLE: int = 4

var _entries: Array[Dictionary] = []   # {node, age, text}


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func push_toast(text_str: String, icon_name: String = "") -> void:
	if not _entries.is_empty():
		var last: Dictionary = _entries[_entries.size() - 1]
		if str(last["text"]) == text_str and float(last["age"]) < 1.5:
			last["age"] = 0.5
			return
	var panel: PanelContainer = UITheme.make_panel(Game.sprites, "wood", 10)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hb)
	if not icon_name.is_empty() and Game.sprites.has_sprite(icon_name):
		var tr := TextureRect.new()
		tr.texture = Game.sprites.get_tex(icon_name)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.custom_minimum_size = Vector2(32, 32)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(tr)
	var lbl: Label = UITheme.make_label(text_str, UITheme.UI, UITheme.CREAM, true)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if text_str.length() > 38:
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(460, 0)
	hb.add_child(lbl)
	add_child(panel)
	_entries.append({"node": panel, "age": 0.0, "text": text_str})
	while _entries.size() > MAX_VISIBLE:
		var old: Dictionary = _entries.pop_front()
		(old["node"] as Control).queue_free()


func _process(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for e in _entries:
		var age: float = float(e["age"]) + dt
		e["age"] = age
		var node: Control = e["node"]
		if age >= TTL:
			node.queue_free()
		else:
			var a: float = clampf(minf(age / 0.12, (TTL - age) / 0.45), 0.0, 1.0)
			node.modulate = Color(1.0, 1.0, 1.0, a)
			keep.append(e)
	_entries = keep
