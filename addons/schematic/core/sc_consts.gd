@tool
extends RefCounted
## The constants of a schematic. A converted script's constants are kept as the script wrote them, in the text of
## everything the graph has no place for (`extra_code`: constants, inner classes, enums written over several lines). This
## reads them out of that text and changes one at a time in it, so the file format and Re-import stay as they are.

const Parser := preload("res://addons/schematic/core/sc_gd_parser.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")

const HEAD := "extends Node\n"   # (one line, so line n of the parsed text is line n - 1 of extra_code)

static var _read_text := ""      # the text read last, and what was in it
static var _read_list: Array = []


## [{name, type (what pins show), written (the type in the code, "" for none), infer (:=), value, tail (the comment at the
## end of its line), from, to (its lines in extra_code), pre (annotation lines above it), note (comment lines above it)}]
static func list(bp: Dictionary) -> Array:
	var text := String(bp.get("extra_code", ""))
	if not text.contains("const"):
		return []
	if text != _read_text:
		_read_list = _read(text)
		_read_text = text
	return _read_list


static func find(bp: Dictionary, name: String) -> Dictionary:
	for c in list(bp):
		if c.name == name:
			return c
	return {}


static func names(bp: Dictionary) -> Array:
	return list(bp).map(func(c): return c.name)


static func _read(text: String) -> Array:
	var out := []
	var lines := text.split("\n")
	for v in Parser.new().parse(HEAD + text).get("vars", []):
		if not bool(v.const):
			continue
		var body := String(v.get("text_tail", v.text)).split("\n")
		var pre := []
		while pre.size() < body.size() - 1 and body[pre.size()].begins_with("@"):
			pre.append(body[pre.size()])
		var from := int(v.line) - 2 - pre.size()
		if from < 0 or lines.slice(from, from + body.size()) != body:
			continue   # (not where it should be: better left out than changed in the wrong place)
		var written := String(v.type)
		out.append({"name": String(v.name), "type": written if written != "" else _type_of(String(v.init_src)), "written": written, "infer": bool(v.infer),
			"value": String(v.init_src), "tail": String(v.get("tail", "")), "from": from, "to": from + body.size() - 1, "pre": pre, "note": v.get("note", [])})
	return out


## The type of a constant that does not state one, where its value says it.
static func _type_of(value: String) -> String:
	var parsed: Variant = T.parse_literal(value, null)
	if parsed != null:
		return type_string(typeof(parsed))
	if value.begins_with("[") or value.begins_with("{"):
		return "Array" if value.begins_with("[") else "Dictionary"
	return "PackedScene" if value.begins_with("preload(") and value.contains(".tscn") else "any"


static func add(bp: Dictionary, name: String, type: String, value: String) -> void:
	var text := String(bp.get("extra_code", ""))
	bp["extra_code"] = (text + "\n" if text != "" else "") + "const %s: %s = %s" % [name, type, value]


## Writes a constant again with another value, and with another type when one is given. False, with nothing changed, when
## the text would no longer read as the same constants.
static func change(bp: Dictionary, name: String, value: String, type := "") -> bool:
	var c := find(bp, name)
	if c.is_empty() or value.strip_edges() == "":
		return false
	var sign := " = "
	if type != "":
		sign = ": %s = " % type
	elif c.written != "":
		sign = ": %s = " % c.written
	elif c.infer:
		sign = " := "
	return _put(bp, c, PackedStringArray(c.pre + ["const " + name + sign + value.strip_edges() + c.tail]), names(bp), int(c.from))


static func remove(bp: Dictionary, name: String) -> bool:
	var c := find(bp, name)
	if c.is_empty():
		return false
	var left := names(bp)
	left.erase(name)
	# the comment lines right above it are about it
	var lines := String(bp.extra_code).split("\n")
	var from := int(c.from)
	while from > 0 and lines[from - 1].begins_with("#") and not lines[from - 1].begins_with("#region") and not lines[from - 1].begins_with("#endregion"):
		from -= 1
	return _put(bp, c, PackedStringArray(), left, from)


static func _put(bp: Dictionary, c: Dictionary, now: PackedStringArray, expected: Array, from: int) -> bool:
	var lines := String(bp.extra_code).split("\n")
	var out := lines.slice(0, from)
	out.append_array(now)
	out.append_array(lines.slice(int(c.to) + 1))
	var text := "\n".join(out)
	if text.strip_edges() == "":
		bp.erase("extra_code")
		return true
	var after := _read(text)
	if after.map(func(x): return x.name) != expected:
		return false
	bp["extra_code"] = text
	return true
