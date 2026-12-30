class_name VNScript
extends RefCounted
## Parser format skrip .vn (murni, tanpa dependensi grafis).

const KEYWORDS: Array[String] = [
	"label", "show", "hide", "bg", "goto", "set", "if", "menu", "emit", "wait", "end", "run"
]

var script_name: String = "<script>"
var nodes: Array[Dictionary] = []
var labels: Dictionary = {}
var ok: bool = true
var error: String = ""


static func parse_value(token: String) -> Variant:
	var t: String = token.strip_edges()
	var low: String = t.to_lower()
	if low == "true":
		return true
	if low == "false":
		return false
	if t.length() >= 2 and ((t[0] == '"' and t[t.length() - 1] == '"') or (t[0] == "'" and t[t.length() - 1] == "'")):
		return t.substr(1, t.length() - 2)
	if t.is_valid_int():
		return t.to_int()
	if t.is_valid_float():
		return t.to_float()
	return t


static func _split_tokens(text: String) -> Array[String]:
	var out: Array[String] = []
	var cur: String = ""
	var quote: String = ""
	var i: int = 0
	while i < text.length():
		var ch: String = text[i]
		if quote.is_empty():
			if ch == '"' or ch == "'":
				quote = ch
			elif ch == " " or ch == "\t":
				if not cur.is_empty():
					out.append(cur)
					cur = ""
			else:
				cur += ch
		else:
			if ch == quote:
				quote = ""
			else:
				cur += ch
		i += 1
	if not cur.is_empty():
		out.append(cur)
	return out


static func _split_keyword(s: String, sep: String) -> PackedStringArray:
	var out := PackedStringArray()
	var lower_s: String = s
	var start: int = 0
	while true:
		var idx: int = lower_s.find(sep, start)
		if idx == -1:
			out.append(lower_s.substr(start))
			break
		out.append(lower_s.substr(start, idx - start))
		start = idx + sep.length()
	return out


static func parse_condition(expr: String) -> Dictionary:
	var rx := RegEx.new()
	rx.compile("^(not\\s+)?(\\w+)(?:\\s*(==|!=|>=|<=|>|<)\\s*(.+))?$")
	var groups: Array = []
	var or_parts: PackedStringArray = _split_keyword(expr.strip_edges(), " or ")
	for or_part in or_parts:
		var clauses: Array = []
		var and_parts: PackedStringArray = _split_keyword(or_part, " and ")
		for and_part in and_parts:
			var m: RegExMatch = rx.search(and_part.strip_edges())
			if m == null:
				return {"ok": false, "error": "bad condition: %s" % expr, "groups": []}
			var neg: bool = not m.get_string(1).is_empty()
			var var_name: String = m.get_string(2)
			var op: String = m.get_string(3)
			var val: Variant = parse_value(m.get_string(4)) if not op.is_empty() else null
			clauses.append({"neg": neg, "name": var_name, "op": op, "value": val})
		groups.append(clauses)
	return {"ok": true, "error": "", "groups": groups}


static func _is_num(v: Variant) -> bool:
	var t: int = typeof(v)
	return t == TYPE_INT or t == TYPE_FLOAT


static func evaluate(groups: Array, getter: Callable) -> bool:
	for group in groups:
		var all_ok: bool = true
		for c in group:
			var cur: Variant = getter.call(c["name"])
			var op: String = c["op"]
			var val: Variant = c["value"]
			var res: bool = false
			if op.is_empty():
				res = bool(cur)
			elif op == "==":
				if _is_num(cur) and _is_num(val):
					res = is_equal_approx(float(cur), float(val))
				elif typeof(cur) == typeof(val):
					res = cur == val
				else:
					res = false
			elif op == "!=":
				if _is_num(cur) and _is_num(val):
					res = not is_equal_approx(float(cur), float(val))
				elif typeof(cur) == typeof(val):
					res = cur != val
				else:
					res = true
			elif _is_num(cur) and _is_num(val):
				var fc: float = float(cur)
				var fv: float = float(val)
				if op == ">=":
					res = fc >= fv
				elif op == "<=":
					res = fc <= fv
				elif op == ">":
					res = fc > fv
				elif op == "<":
					res = fc < fv
			else:
				res = false
			if res == bool(c["neg"]):
				all_ok = false
				break
		if all_ok:
			return true
	return false


static func parse_text(text: String, name: String = "<script>") -> VNScript:
	var sc := VNScript.new()
	sc.script_name = name

	var rx_say := RegEx.new()
	rx_say.compile("^([A-Za-z_]\\w*)?(?:\\((\\w+)\\))?\\s*:\\s*(.*)$")
	var rx_set := RegEx.new()
	rx_set.compile("^(\\w+)\\s*(=|\\+=|-=)\\s*(.+)$")

	var lines: PackedStringArray = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
	var i: int = 0
	while i < lines.size():
		var lineno: int = i + 1
		var line: String = lines[i].strip_edges()
		i += 1
		if line.is_empty() or line.begins_with("#"):
			continue

		var sp_idx: int = line.find(" ")
		var head: String = line if sp_idx == -1 else line.substr(0, sp_idx)
		var rest: String = "" if sp_idx == -1 else line.substr(sp_idx + 1).strip_edges()

		if head in KEYWORDS:
			if head == "label":
				if rest.is_empty():
					return sc._fail(lineno, "label needs a name")
				if sc.labels.has(rest):
					return sc._fail(lineno, "duplicate label '%s'" % rest)
				sc.labels[rest] = sc.nodes.size()
			elif head == "show":
				var parts: PackedStringArray = rest.split(" ", false)
				if parts.is_empty():
					return sc._fail(lineno, "show needs a character id")
				var slot: String = "center"
				var expr: String = "neutral"
				for p_i in range(1, parts.size()):
					var eq: int = parts[p_i].find("=")
					if eq != -1:
						var k: String = parts[p_i].substr(0, eq)
						var v: String = parts[p_i].substr(eq + 1)
						if k == "at":
							slot = v
						elif k == "expr":
							expr = v
				sc.nodes.append({"op": "show", "line": lineno, "char": parts[0], "slot": slot, "expr": expr})
			elif head == "hide":
				sc.nodes.append({"op": "hide", "line": lineno, "char": rest})
			elif head == "bg":
				var bg_name: String = "" if (rest.is_empty() or rest == "none") else rest
				sc.nodes.append({"op": "bg", "line": lineno, "name": bg_name})
			elif head == "goto":
				sc.nodes.append({"op": "goto", "line": lineno, "label": rest})
			elif head == "set":
				var ms: RegExMatch = rx_set.search(rest)
				if ms == null:
					return sc._fail(lineno, "expected: set name = value")
				sc.nodes.append({
					"op": "set",
					"line": lineno,
					"name": ms.get_string(1),
					"assign_op": ms.get_string(2),
					"value": parse_value(ms.get_string(3)),
				})
			elif head == "if":
				var g_idx: int = rest.rfind(" goto ")
				if g_idx == -1:
					return sc._fail(lineno, "expected: if <condition> goto <label>")
				var cond_text: String = rest.substr(0, g_idx)
				var target_lbl: String = rest.substr(g_idx + 6).strip_edges()
				var cond_res: Dictionary = parse_condition(cond_text)
				if not cond_res["ok"]:
					return sc._fail(lineno, cond_res["error"])
				sc.nodes.append({"op": "if", "line": lineno, "cond": cond_res["groups"], "label": target_lbl})
			elif head == "menu":
				var options: Array[Dictionary] = []
				while i < lines.size():
					var nxt: String = lines[i].strip_edges()
					if nxt.is_empty() or nxt.begins_with("#"):
						i += 1
						continue
					if not nxt.begins_with("*"):
						break
					var opt_line: int = i + 1
					i += 1
					var body: String = nxt.substr(1).strip_edges()
					var arr_idx: int = body.rfind(" -> ")
					if arr_idx == -1:
						return sc._fail(opt_line, "menu option must look like: * text -> label [if cond]")
					var text_part: String = body.substr(0, arr_idx).strip_edges()
					var target_part: String = body.substr(arr_idx + 4)
					var lbl: String = target_part.strip_edges()
					var cond_groups: Array = []
					var if_idx: int = target_part.find(" if ")
					if if_idx != -1:
						lbl = target_part.substr(0, if_idx).strip_edges()
						var cond_s: String = target_part.substr(if_idx + 4)
						var c_res: Dictionary = parse_condition(cond_s)
						if not c_res["ok"]:
							return sc._fail(opt_line, c_res["error"])
						cond_groups = c_res["groups"]
					options.append({"text": text_part, "label": lbl, "cond": cond_groups, "line": opt_line})
				if options.is_empty():
					return sc._fail(lineno, "menu has no options")
				sc.nodes.append({"op": "menu", "line": lineno, "options": options})
			elif head == "emit":
				var toks: Array[String] = _split_tokens(rest)
				if toks.is_empty():
					return sc._fail(lineno, "emit needs an event name")
				var ev_args: Array = []
				for ti in range(1, toks.size()):
					ev_args.append(parse_value(toks[ti]))
				sc.nodes.append({"op": "emit", "line": lineno, "name": toks[0], "args": ev_args})
			elif head == "wait":
				if not rest.is_valid_float():
					return sc._fail(lineno, "wait needs a number of seconds")
				sc.nodes.append({"op": "wait", "line": lineno, "seconds": rest.to_float()})
			elif head == "end":
				sc.nodes.append({"op": "end", "line": lineno})
			elif head == "run":
				var rparts: PackedStringArray = rest.split(" ", false)
				if rparts.is_empty():
					return sc._fail(lineno, "run needs a script name")
				sc.nodes.append({
					"op": "run",
					"line": lineno,
					"script": rparts[0],
					"label": rparts[1] if rparts.size() > 1 else "start",
				})
			continue

		var m: RegExMatch = rx_say.search(line)
		if m == null:
			return sc._fail(lineno, "cannot understand: '%s'" % line)
		var speaker: String = m.get_string(1)
		if speaker == "narrator":
			speaker = ""
		var expr_inline: String = m.get_string(2)
		var text_part: String = m.get_string(3).replace("\\n", "\n")
		sc.nodes.append({"op": "say", "line": lineno, "speaker": speaker, "expr": expr_inline, "text": text_part})

	# Validasi semua target label
	for node in sc.nodes:
		var targets: Array[String] = []
		if node["op"] == "goto" or node["op"] == "if":
			targets.append(node["label"])
		elif node["op"] == "menu":
			for opt in node["options"]:
				targets.append(opt["label"])
		for t in targets:
			if not sc.labels.has(t):
				return sc._fail(int(node["line"]), "unknown label '%s'" % t)
	return sc


func _fail(lineno: int, msg: String) -> VNScript:
	ok = false
	error = "%s:%d: %s" % [script_name, lineno, msg]
	return self
