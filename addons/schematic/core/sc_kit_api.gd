@tool
extends RefCounted
## The object a kit's `register(kit)` receives (see docs/KITS.md). It is the whole surface a kit can touch, so it
## stays small and stable: `template(id, t)` adds a node, `full_id(id)` says how that node is stored in graphs,
## and `addon` / `kit_name` say which kit this is. Everything a kit hands over is checked here; a template with a
## problem is skipped with a message that names the addon, the node and the problem, and the rest of the kit
## still loads.

const T := preload("res://addons/schematic/core/sc_types.gd")

## Between the addon's folder name and the kit's own id in a stored template id: "health:heal".
const SEP := ":"

## Every key a template may have. Anything else is reported (usually a typo).
const KEYS := ["title", "cat", "tip", "search", "ins", "outs", "lines", "exprs", "helper", "pure", "latent", "node", "always", "for"]
## The keys a kit that says KIT_API := 2 (or more) may use as well.
const KEYS_2 := ["beat", "exec_outs", "repeat", "color", "preview"]
const BOOL_KEYS := ["pure", "latent", "node", "always", "beat"]
const TEXT_KEYS := ["cat", "tip", "search", "color", "preview"]
const REPEAT_KEYS := ["min", "label", "ins", "exec_outs"]
## Pin ids a template cannot use: Schematic gives every non-pure node "exec" and "then", and {id} is the node's number.
const RESERVED_PINS := ["exec", "then", "id"]

## The addon's folder name (the namespace of its ids).
var addon := ""
## KIT_NAME, or the folder name.
var kit_name := ""
## The kit script's path.
var path := ""
## The kit API the kit was written for (its KIT_API).
var api := 1

var _templates: Dictionary = {}   # own id -> checked template, in the order they came
var _problems: Array = []         # [{template, problem}]
var _placeholder := RegEx.create_from_string("\\{([A-Za-z_][A-Za-z0-9_]*)\\}")
var _own_id := RegEx.create_from_string("^[A-Za-z0-9_]+$")


func _init(p_addon := "", p_name := "", p_path := "", p_api := 1) -> void:
	api = p_api
	addon = p_addon
	kit_name = p_name if p_name != "" else p_addon
	path = p_path


## Adds a node. `id` is the kit's own name for it (letters, digits and _); graphs store it as "<addon>:<id>".
func template(id: String, t: Dictionary) -> void:
	if not _own_id.search(id):
		_problem(id, "the id must be letters, digits and _ only (the addon's folder name is added in front of it by Schematic)")
		return
	if _templates.has(id):
		_problem(id, "a node with this id was already added by this kit")
		return
	var checked := check(t, id)
	if checked.is_empty():
		return
	_templates[id] = checked


## How a node of this kit is stored in graphs (and what Schematic's own code calls it): "<addon>:<id>".
func full_id(id: String) -> String:
	return addon + SEP + id


# ---------------------------------------------------------------- groups of pins and lines that branch (kit API 2)
# `repeat` is a group of pins the user can add to: a node stores how many it has (`p.n`), and everything that reads a
# template gets it with the group written out (see SCRegistry.template_of). In the group {i} is the item's number from
# 0, and in a label {n} counts from 1. Among `lines`, a run that starts with "@each " is written once per item, and
# "@exec <pin>" stands for what is wired to that execution output.

const EACH := "@each "
const EXEC := "@exec "


## How many items of its group a node has. `p` is the node's own data.
static func group_count(t: Dictionary, p: Dictionary) -> int:
	return maxi(int(p.get("n", 0)), int(t.get("repeat", {}).get("min", 1)))


## `t` with `count` items of its group among its pins and lines. A group's execution outputs come before the
## template's own, so one that means "none of these" stays last.
static func expand(t: Dictionary, count: int) -> Dictionary:
	var group: Dictionary = t.get("repeat", {})
	var out := t.duplicate()
	var ins: Array = t.get("ins", []).duplicate()
	var execs := []
	for i in count:
		for pin in group.get("ins", []):
			ins.append(_numbered(pin, i))
		for pin in group.get("exec_outs", []):
			execs.append(_numbered(pin, i))
	out["ins"] = ins
	if t.has("exec_outs") or group.has("exec_outs"):
		out["exec_outs"] = execs + t.get("exec_outs", [])
	var lines := []
	var run := []
	for l in t.get("lines", []) + [""]:   # (the empty one ends a run that goes to the last line)
		if is_each(String(l)):
			run.append(each_text(String(l)))
			continue
		for i in count:
			for r in run:
				lines.append(String(r).replace("{i}", str(i)))
		run = []
		lines.append(l)
	lines.pop_back()
	out["lines"] = lines
	return out


static func _numbered(pin: Array, i: int) -> Array:
	var out := pin.duplicate()
	out[0] = String(pin[0]).replace("{i}", str(i))
	out[1] = String(pin[1]).replace("{i}", str(i)).replace("{n}", str(i + 1))
	if pin.size() > 4:
		out[4] = String(pin[4]).replace("{i}", str(i))
	return out


## How many tabs a line starts with.
static func depth(line: String) -> int:
	return line.length() - line.lstrip("\t").length()


static func is_each(line: String) -> bool:
	return line.lstrip("\t").begins_with(EACH)


## An "@each" line without the word (tabs before and after it both count).
static func each_text(line: String) -> String:
	var tabs := depth(line)
	return line.left(tabs) + line.substr(tabs + EACH.length())


## The execution output an "@exec" line runs ("" for any other line).
static func exec_pin(line: String) -> String:
	var bare := line.lstrip("\t")
	return bare.substr(EXEC.length()).strip_edges() if bare.begins_with(EXEC) else ""


## The lines that open the blocks line `k` is in, innermost first.
static func openers(lines: Array, k: int) -> Array:
	var out := []
	var at := depth(String(lines[k]))
	for j in range(k - 1, -1, -1):
		var d := depth(String(lines[j]))
		if d < at and String(lines[j]).strip_edges() != "":
			out.append(String(lines[j]).strip_edges())
			at = d
	return out


static func is_loop(opener: String) -> bool:
	return opener.begins_with("for ") or opener.begins_with("while ")


## True when lines of the template can still run after line `k` did: it is in a loop, or there is a line behind it
## that is not another branch of the same if or match.
static func goes_on(lines: Array, k: int) -> bool:
	if openers(lines, k).any(is_loop):
		return true
	var at := depth(String(lines[k]))
	var other := false   # going past a branch that is not taken
	for j in range(k + 1, lines.size()):
		var text := String(lines[j]).strip_edges()
		var d := depth(String(lines[j]))
		if text == "" or text.begins_with("#") or (other and d > at):
			continue
		if d > at or (d == at and not other):
			return true
		at = d
		var around := openers(lines, j)
		other = text.begins_with("elif ") or text.begins_with("else:") or (not around.is_empty() and String(around[0]).begins_with("match "))
		if not other:
			return true
	return false


# ---------------------------------------------------------------- checking

## A checked copy of `t` ({} after reporting its problems). `label` names it in messages. Also used for the
## project-specific nodes a kit's actions() offers.
func check(t: Dictionary, label: String) -> Dictionary:
	var before := _problems.size()
	var keys := KEYS + KEYS_2 if api >= 2 else KEYS
	for key in t:
		if String(key) in KEYS_2 and api < 2:
			_problem(label, "the key '%s' needs kit API 2, and this kit says KIT_API := %d" % [key, api])
		elif not String(key) in keys:
			_problem(label, "unknown key '%s' (a template may have: %s)" % [key, ", ".join(keys)])
	if not (t.get("title") is String) or String(t.get("title", "")).strip_edges() == "":
		_problem(label, "it has no title (\"title\": the text on the node)")
	for key in TEXT_KEYS:
		if t.has(key) and not (t[key] is String):
			_problem(label, "'%s' must be text" % key)
	for key in BOOL_KEYS:
		if t.has(key) and not (t[key] is bool):
			_problem(label, "'%s' must be true or false" % key)
	if _problems.size() > before:
		return {}
	var pure := bool(t.get("pure", false))
	var latent := bool(t.get("latent", false))
	var beat := bool(t.get("beat", false))
	var ins := _pins(t.get("ins", []), true, label)
	var outs := _pins(t.get("outs", []), false, label)
	if _problems.size() > before:
		return {}
	var group := _group(t.repeat, label) if t.has("repeat") else {}
	var execs := _exec_pins(t.exec_outs, label) if t.has("exec_outs") else []
	if _problems.size() > before:
		return {}
	var branches := t.has("exec_outs") or group.has("exec_outs")
	var own_ids := ins.map(func(x): return String(x[0]))
	var whole := {"ins": ins, "exec_outs": execs}
	if not group.is_empty():
		_check_group_ids(ins, execs, outs, group, label)
		whole = expand({"ins": ins, "exec_outs": execs, "repeat": group}, 1)
	var in_ids: Array = whole.ins.map(func(x): return String(x[0]))
	var exec_ids: Array = whole.exec_outs.map(func(x): return String(x[0]))
	for pin in whole.ins:
		var why := _edit_problem(pin, in_ids)
		if why != "":
			_problem(label, "pin '%s': %s" % [pin[0], why])
	for word in (["i"] if not group.is_empty() else []) + (["beat"] if beat else []):
		if in_ids.has(word):
			_problem(label, "the pin id '%s' can't be used here: {%s} in the lines means something else on this node; pick another" % [word, word])
	var out_ids := outs.map(func(x): return String(x[0]))
	for oid in out_ids:
		if in_ids.has(oid):
			_problem(label, "'%s' is both an input and an output pin; give them different ids" % oid)
	for eid in exec_ids:
		if in_ids.has(eid) or out_ids.has(eid):
			_problem(label, "the execution output '%s' has the id of another pin; give them different ids" % eid)
	var lines: Array = []
	if t.has("lines"):
		if not (t.lines is Array) or not t.lines.all(func(x): return x is String):
			_problem(label, "'lines' must be a list of text lines")
		else:
			lines = t.lines.duplicate()
	var exprs: Dictionary = {}
	if t.has("exprs"):
		if not (t.exprs is Dictionary) or not t.exprs.values().all(func(x): return x is String):
			_problem(label, "'exprs' must map output pin ids to text")
		else:
			exprs = t.exprs.duplicate()
	if _problems.size() > before:
		return {}
	if pure and latent:
		_problem(label, "a node cannot be both pure and latent")
	if pure and not lines.is_empty():
		_problem(label, "a pure node has no 'lines' (it is only an expression); put its value in 'exprs'")
	if pure and (branches or beat or not group.is_empty()):
		_problem(label, "a pure node has no execution pins, so it can't have 'beat', 'exec_outs' or 'repeat'")
	if beat and not latent:
		_problem(label, "a node that starts a beat has to wait: add \"latent\": true, and an await to its lines")
	if t.has("color") and not Color.html_is_valid(String(t.color)):
		_problem(label, "'color' must be a colour such as \"#7a4fc2\"")
	if t.has("preview"):
		_check_text(String(t.preview), "the preview", own_ids, label)
	if pure and outs.is_empty():
		_problem(label, "a pure node needs at least one output pin")
	if not pure and lines.is_empty() and exprs.is_empty():
		_problem(label, "it compiles to nothing: give it 'lines' (statements) or 'exprs' (values)")
	if latent and not lines.any(func(l): return String(l).contains("await")):
		_problem(label, "a latent node must wait: one of its lines needs an await")
	if api >= 2:
		_check_lines(lines, in_ids, exec_ids, branches, not group.is_empty(), beat, label)
		if _problems.size() == before and int(group.get("min", 1)) == 0:
			_check_empty_group(lines, group, label)
	else:
		for i in lines.size():
			_check_text(String(lines[i]), "line %d" % (i + 1), in_ids, label)
	for key in exprs:
		if not out_ids.has(String(key)):
			_problem(label, "'exprs' has '%s', but the node has no output pin with that id (outputs: %s)" % [key, _list(out_ids)])
		else:
			_check_text(String(exprs[key]), "the expression of '%s'" % key, in_ids, label)
	for oid in out_ids:
		if not exprs.has(oid):
			_problem(label, "output pin '%s' has no expression in 'exprs' (it would always be null)" % oid)
	var for_classes: Array = []
	if t.has("for"):
		if not (t["for"] is Array) or t["for"].is_empty() or not t["for"].all(func(x): return x is String and x != ""):
			_problem(label, "'for' must be a list of class names, such as [\"Node3D\"]")
		else:
			for_classes = t["for"].duplicate()
	var helper: Array = []
	if t.has("helper"):
		helper = _helper(t.helper, label)
	if _problems.size() > before:
		return {}
	var out := {"title": String(t.title), "cat": String(t.get("cat", kit_name)), "ins": ins, "outs": outs}
	for key in ["tip", "search", "color", "preview"]:
		if t.has(key):
			out[key] = String(t[key])
	if t.has("exec_outs"):
		out["exec_outs"] = execs
	if not group.is_empty():
		out["repeat"] = group
	for key in BOOL_KEYS:
		if bool(t.get(key, false)):
			out[key] = true
	if not lines.is_empty():
		out["lines"] = lines
	if not exprs.is_empty():
		out["exprs"] = exprs
	if not helper.is_empty():
		out["helper"] = helper
	if not for_classes.is_empty():
		out["for"] = for_classes
	return out


## Pins in Schematic's form: inputs [id, label, type, default] (and from kit API 2 how the value is edited, when the
## kit says so), outputs [id, label, type]. `of` names the list in messages when it is not the node's own.
func _pins(list: Variant, is_in: bool, label: String, of := "") -> Array:
	var side := of + ("ins" if is_in else "outs")
	var most := (5 if api >= 2 else 4) if is_in else 3
	if not (list is Array):
		_problem(label, "'%s' must be a list of pins" % side)
		return []
	var out := []
	var seen := {}
	for i in list.size():
		var pin: Variant = list[i]
		var where := "%s%s pin %d" % [of, "input" if is_in else "output", i + 1]
		if not (pin is Array) or pin.size() < 3 or pin.size() > most or not pin.all(func(x): return x is String):
			_problem(label, "%s must be [id, label, type%s] (all text)" % [where, ["", ", default", ", default, edit"][most - 3]])
			continue
		var pid := String(pin[0])
		if pid == "":
			_problem(label, "%s has no id" % where)
			continue
		if not pid.is_valid_identifier():
			_problem(label, "%s: the id '%s' must be a name (letters, digits and _, not starting with a digit)" % [where, pid])
			continue
		if pid in RESERVED_PINS:
			_problem(label, "%s: the id '%s' is used by Schematic itself; pick another" % [where, pid])
			continue
		if seen.has(pid):
			_problem(label, "%s: there are two %s pins with the id '%s'" % [where, "input" if is_in else "output", pid])
			continue
		seen[pid] = true
		var type := String(pin[2])
		var why := type_problem(type)
		if why != "":
			_problem(label, "pin '%s': %s" % [pid, why])
			continue
		var row := [pid, String(pin[1]) if String(pin[1]) != "" else pid.capitalize(), type]
		if is_in:
			row.append(String(pin[3]) if pin.size() > 3 else "")
			if pin.size() > 4 and String(pin[4]) != "":
				row.append(String(pin[4]))
		out.append(row)
	return out


## Execution outputs: [[id, label], ...].
func _exec_pins(list: Variant, label: String, of := "") -> Array:
	if not (list is Array):
		_problem(label, "'%sexec_outs' must be a list of [id, label]" % of)
		return []
	var out := []
	var seen := {}
	for i in list.size():
		var pin: Variant = list[i]
		var where := "%sexecution output %d" % [of, i + 1]
		if not (pin is Array) or pin.size() != 2 or not pin.all(func(x): return x is String):
			_problem(label, "%s must be [id, label] (both text)" % where)
		elif not String(pin[0]).is_valid_identifier():
			_problem(label, "%s: the id '%s' must be a name (letters, digits and _, not starting with a digit)" % [where, pin[0]])
		elif String(pin[0]) in ["exec", "id"]:
			_problem(label, "%s: the id '%s' is used by Schematic itself; pick another" % [where, pin[0]])
		elif seen.has(pin[0]):
			_problem(label, "%s: there are two execution outputs with the id '%s'" % [where, pin[0]])
		else:
			seen[pin[0]] = true
			out.append([String(pin[0]), String(pin[1])])
	return out


## The checked `repeat` group ({} after reporting its problems).
func _group(g: Variant, label: String) -> Dictionary:
	if not (g is Dictionary):
		_problem(label, "'repeat' must be {\"min\": 1, \"label\": \"Add ...\", \"ins\": [...], \"exec_outs\": [...]}")
		return {}
	var before := _problems.size()
	for key in g:
		if not String(key) in REPEAT_KEYS:
			_problem(label, "unknown key '%s' in 'repeat' (it may have: %s)" % [key, ", ".join(REPEAT_KEYS)])
	if typeof(g.get("min", 1)) != TYPE_INT or int(g.get("min", 1)) < 0:
		_problem(label, "'min' in 'repeat' must be a whole number, 0 or more")
	if not (g.get("label", "") is String):
		_problem(label, "'label' in 'repeat' must be text")
	var out := {"min": g.get("min", 1), "label": g.get("label", "") if g.get("label", "") is String and g.get("label", "") != "" else "Add Pin"}
	for side in ["ins", "exec_outs"]:
		if not g.has(side):
			continue
		if not (g[side] is Array):
			_problem(label, "'%s' in 'repeat' must be a list of pins" % side)
			continue
		var first := []   # the pins of the first item, checked like any others
		for pin in g[side]:
			if pin is Array and pin.size() >= 2 and pin[0] is String and pin[1] is String:
				if String(pin[0]).count("{i}") != 1:
					_problem(label, "the pin id '%s' in 'repeat' needs {i} in it once, so that each item's pin has its own id" % pin[0])
				first.append(_numbered(pin, 0))
			else:
				first.append(pin)
		var good := _pins(first, true, label, "repeat ") if side == "ins" else _exec_pins(first, label, "repeat ")
		if _problems.size() == before:
			for i in good.size():
				good[i][0] = g[side][i][0]
				good[i][1] = String(g[side][i][1]) if String(g[side][i][1]) != "" or side != "ins" else good[i][1]
				if good[i].size() > 4:
					good[i][4] = g[side][i][4]
			if not good.is_empty():
				out[side] = good
	if _problems.size() == before and not out.has("ins") and not out.has("exec_outs"):
		_problem(label, "'repeat' has no pins: give it 'ins' or 'exec_outs'")
	return out if _problems.size() == before else {}


## Reports ids that come to be the same once there are more items ("opt_3" beside "opt_{i}").
func _check_group_ids(ins: Array, execs: Array, outs: Array, group: Dictionary, label: String) -> void:
	var many := expand({"ins": ins, "exec_outs": execs, "repeat": group}, maxi(12, int(group.min)))
	var seen := {}
	for pin in many.ins + many.exec_outs + outs:
		if seen.has(pin[0]):
			_problem(label, "with more items in 'repeat' there are two pins with the id '%s'; pick ids that stay different" % pin[0])
			return
		seen[pin[0]] = true


## Why an input pin can't be edited the way its fifth part says ("" when it can).
static func _edit_problem(pin: Array, in_ids: Array) -> String:
	if pin.size() < 5:
		return ""
	var edit := String(pin[4])
	if edit == "multiline":
		return "" if String(pin[2]) == "String" else "\"multiline\" is for String pins"
	if not edit.begins_with("row:"):
		return "'%s' is not a way to edit a value (it may be \"multiline\" or \"row:<table>\")" % edit
	if not String(pin[2]) in ["String", "StringName"]:
		return "\"row:\" is for StringName and String pins"
	var from := edit.trim_prefix("row:")
	if from.contains("/") or in_ids.has(from):
		return ""
	return "\"row:%s\" names no table: write a path (\"row:res://...\"), a project setting that holds one (\"row:my_addon/table\"), or the id of the input pin with the table" % from


## Checks the lines of a kit API 2 template: placeholders, and what @exec and @each say.
func _check_lines(lines: Array, in_ids: Array, exec_ids: Array, branches: bool, grouped: bool, beat: bool, label: String) -> void:
	var run := {}
	var first := []   # the lines, each @each line as the first item has it
	for i in lines.size():
		var where := "line %d" % (i + 1)
		var text := String(lines[i])
		if is_each(text):
			if not grouped:
				_problem(label, "%s starts with @each, but the node has no 'repeat'" % where)
			text = each_text(text).replace("{i}", "0")
		elif grouped and text.contains("{i}"):
			_problem(label, "%s uses {i}, which is only for lines that start with @each" % where)
			text = text.replace("{i}", "0")
		first.append(text)
		var bare := text.strip_edges()
		if bare == "@each" or bare == "@exec":
			_problem(label, "%s says %s and nothing after it" % [where, bare])
			continue
		var pin := exec_pin(text)
		if pin == "":
			_check_text(text, where, in_ids, label, beat)
			continue
		if not exec_ids.has(pin):
			_problem(label, "%s runs '%s', but the node has no execution output with that id (%s)" % [where, pin, _list(exec_ids)])
		run[pin] = true
		for opener in openers(first, i):
			if opener.contains("func(") or opener.begins_with("func "):
				_problem(label, "%s: @exec can't be inside a function of its own" % where)
	if branches and not lines.is_empty():
		for eid in exec_ids:
			if not run.has(eid):
				_problem(label, "nothing runs the execution output '%s': one of the lines has to be \"@exec %s\"" % [eid, eid])


## With no items at all, a line that opens a block for @each lines has nothing in it.
func _check_empty_group(lines: Array, group: Dictionary, label: String) -> void:
	for i in lines.size() - 1:
		var d := depth(String(lines[i]))
		if is_each(String(lines[i])) or not String(lines[i]).strip_edges().ends_with(":") or not is_each(String(lines[i + 1])):
			continue
		var next := i + 1
		while next < lines.size() and is_each(String(lines[next])):
			next += 1
		if next == lines.size() or depth(String(lines[next])) <= d:
			_problem(label, "with no items ('min' is 0) line %d opens a block with nothing in it; add a line to it that is always there, or make 'min' 1" % (i + 1))


## "" when a pin can have this type, else why not.
static func type_problem(type: String) -> String:
	if type == "":
		return "it has no type (use \"any\" for a pin that takes anything)"
	if type == "exec":
		return "\"exec\" pins are added by Schematic (every node that is not pure has one in and one out; for others see 'exec_outs')"
	if type in ["Variant", "var"]:
		return "unknown type '%s' (use \"any\" for a pin that takes anything)" % type
	if type == "any" or T.BUILTIN.has(type):
		return ""
	if type.begins_with("Array[") and type.ends_with("]"):
		var inner := type.substr(6, type.length() - 7)
		var why := type_problem(inner)
		return "" if why == "" and inner != "any" else "unknown element type in '%s'" % type
	if T.class_known(type):
		return ""
	return "unknown type '%s' (a pin type is \"any\", a built-in type such as int or Vector3, Array[...] of one, or a class: an engine class or a script's class_name)" % type


func _check_text(text: String, where: String, in_ids: Array, label: String, beat := false) -> void:
	for m in _placeholder.search_all(text):
		var name := m.get_string(1)
		if name != "id" and not in_ids.has(name) and not (beat and name == "beat"):
			_problem(label, "%s uses {%s}, but the node has no input pin '%s' (inputs: %s; {id} is the node's own number)" % [where, name, name, _list(in_ids)])


func _helper(h: Variant, label: String) -> Array:
	var shape := "'helper' must be [name, \"func name(...) -> Type:\", [[indent, \"line\"], ...]]"
	if not (h is Array) or h.size() != 3 or not (h[0] is String) or not (h[1] is String) or not (h[2] is Array):
		_problem(label, shape)
		return []
	var name := String(h[0])
	if not name.is_valid_identifier():
		_problem(label, "the helper's name '%s' must be a name" % name)
		return []
	if name.begins_with("__sc_"):
		_problem(label, "helper names starting with __sc_ are Schematic's own; start yours with your addon's name")
		return []
	if not String(h[1]).begins_with("func %s(" % name):
		_problem(label, "the helper's header must start with \"func %s(\"" % name)
		return []
	var body := []
	for row in h[2]:
		if not (row is Array) or row.size() != 2 or not (typeof(row[0]) in [TYPE_INT, TYPE_FLOAT]) or not (row[1] is String) or int(row[0]) < 1:
			_problem(label, shape + "; each line is [indent (1 or more), \"text\"]")
			return []
		body.append([int(row[0]), String(row[1])])
	if body.is_empty():
		_problem(label, "the helper has no lines")
		return []
	return [name, String(h[1]), body]


func _list(ids: Array) -> String:
	return ", ".join(ids) if not ids.is_empty() else "none"


func _problem(template_id: String, text: String) -> void:
	_problems.append({"template": template_id, "problem": text})
