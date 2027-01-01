class_name VNRuntime
extends RefCounted
## State machine interpreter skrip .vn murni (tanpa grafis, dapat diuji headless).

const MAX_STEPS: int = 5000

var script_data: VNScript
var state: Dictionary
var loader: Callable
var emit_cb: Callable

var mode: String = "idle"      # idle | say | choice | wait | done
var speaker: String = ""
var expr: String = ""
var text: String = ""
var line_id: int = 0
var choices: Array[Dictionary] = []   # [{text, label}]
var actors: Dictionary = {}           # char_id -> {slot, expr}
var bg: String = ""
var history: Array = []               # [[speaker, text], ...]
var runtime_error: String = ""

var _pc: int = 0
var _timer: float = 0.0
var _rx_interp: RegEx


func _init(sc: VNScript, game_state: Dictionary, script_loader: Callable = Callable(), on_emit: Callable = Callable()) -> void:
	script_data = sc
	state = game_state
	loader = script_loader
	emit_cb = on_emit
	_rx_interp = RegEx.new()
	_rx_interp.compile("\\{(\\w+)\\}")


func start(label: String = "start") -> void:
	if script_data == null or not script_data.ok:
		runtime_error = script_data.error if script_data != null else "null script"
		mode = "done"
		return
	if script_data.labels.has(label):
		_pc = int(script_data.labels[label])
	elif label == "start":
		_pc = 0
	else:
		runtime_error = "%s: unknown label '%s'" % [script_data.script_name, label]
		mode = "done"
		return
	_run()


func is_finished() -> bool:
	return mode == "done"


func advance() -> void:
	if mode == "say":
		_run()


func choose(index: int) -> void:
	if mode == "choice" and index >= 0 and index < choices.size():
		_pc = int(script_data.labels[choices[index]["label"]])
		choices.clear()
		_run()


func update(dt: float) -> void:
	if mode == "wait":
		_timer -= dt
		if _timer <= 0.0:
			_run()


func skip_wait() -> void:
	if mode == "wait":
		_timer = 0.0
		_run()


func _getter(var_name: String) -> Variant:
	return state.get(var_name, false)


func _interpolate(raw: String) -> String:
	var result: String = raw
	var matches: Array[RegExMatch] = _rx_interp.search_all(raw)
	# Ganti dari belakang agar indeks tidak bergeser
	for i in range(matches.size() - 1, -1, -1):
		var m: RegExMatch = matches[i]
		var key: String = m.get_string(1)
		if state.has(key):
			var rep: String = str(state[key])
			result = result.substr(0, m.get_start()) + rep + result.substr(m.get_end())
	return result


func _run() -> void:
	var nodes: Array[Dictionary] = script_data.nodes
	var labels: Dictionary = script_data.labels
	for _step in range(MAX_STEPS):
		if _pc >= nodes.size():
			mode = "done"
			return
		var node: Dictionary = nodes[_pc]
		_pc += 1
		var op: String = node["op"]
		if op == "say":
			speaker = node["speaker"]
			expr = node["expr"]
			text = _interpolate(node["text"])
			if not speaker.is_empty() and actors.has(speaker) and not expr.is_empty():
				actors[speaker]["expr"] = expr
			line_id += 1
			history.append([speaker, text])
			mode = "say"
			return
		elif op == "show":
			actors[node["char"]] = {"slot": node["slot"], "expr": node["expr"]}
		elif op == "hide":
			actors.erase(node["char"])
		elif op == "bg":
			bg = node["name"]
		elif op == "goto":
			_pc = int(labels[node["label"]])
		elif op == "set":
			var nm: String = node["name"]
			var aop: String = node["assign_op"]
			var val: Variant = node["value"]
			var cur: Variant = state.get(nm, 0)
			if aop == "=":
				state[nm] = val
			elif aop == "+=":
				state[nm] = (float(cur) + float(val)) if (typeof(cur) == TYPE_FLOAT or typeof(val) == TYPE_FLOAT) else (int(cur) + int(val))
			else:
				state[nm] = (float(cur) - float(val)) if (typeof(cur) == TYPE_FLOAT or typeof(val) == TYPE_FLOAT) else (int(cur) - int(val))
		elif op == "if":
			if VNScript.evaluate(node["cond"], _getter):
				_pc = int(labels[node["label"]])
		elif op == "menu":
			choices.clear()
			for opt in node["options"]:
				var cond_groups: Array = opt["cond"]
				if cond_groups.is_empty() or VNScript.evaluate(cond_groups, _getter):
					choices.append({"text": _interpolate(opt["text"]), "label": opt["label"]})
			if not choices.is_empty():
				mode = "choice"
				return
		elif op == "emit":
			if emit_cb.is_valid():
				emit_cb.call(node["name"], node["args"])
		elif op == "wait":
			_timer = float(node["seconds"])
			mode = "wait"
			return
		elif op == "end":
			mode = "done"
			return
		elif op == "run":
			if not loader.is_valid():
				runtime_error = "`run` needs a script loader"
				mode = "done"
				return
			var next_sc: VNScript = loader.call(node["script"])
			if next_sc == null or not next_sc.ok:
				runtime_error = next_sc.error if next_sc != null else "failed to run " + str(node["script"])
				mode = "done"
				return
			script_data = next_sc
			nodes = script_data.nodes
			labels = script_data.labels
			_pc = int(labels.get(node["label"], 0))
	runtime_error = "%s: more than %d steps without a say/menu (infinite loop?)" % [script_data.script_name, MAX_STEPS]
	mode = "done"
