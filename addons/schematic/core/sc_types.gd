@tool
extends RefCounted
## Pin type helpers. A pin type is a String:
##   "exec"            execution wire
##   "any"             wildcard / Variant
##   "int", "Vector3"  built-in Variant types (GDScript spelling)
##   "Node3D", "MyBP"  Object classes (engine or script class_name)
##   "Array[Node]"     typed arrays

const BUILTIN := {
	"bool": TYPE_BOOL, "int": TYPE_INT, "float": TYPE_FLOAT, "String": TYPE_STRING,
	"Vector2": TYPE_VECTOR2, "Vector2i": TYPE_VECTOR2I, "Rect2": TYPE_RECT2, "Rect2i": TYPE_RECT2I,
	"Vector3": TYPE_VECTOR3, "Vector3i": TYPE_VECTOR3I, "Transform2D": TYPE_TRANSFORM2D,
	"Vector4": TYPE_VECTOR4, "Vector4i": TYPE_VECTOR4I, "Plane": TYPE_PLANE, "Quaternion": TYPE_QUATERNION,
	"AABB": TYPE_AABB, "Basis": TYPE_BASIS, "Transform3D": TYPE_TRANSFORM3D, "Projection": TYPE_PROJECTION,
	"Color": TYPE_COLOR, "StringName": TYPE_STRING_NAME, "NodePath": TYPE_NODE_PATH, "RID": TYPE_RID,
	"Callable": TYPE_CALLABLE, "Signal": TYPE_SIGNAL, "Dictionary": TYPE_DICTIONARY, "Array": TYPE_ARRAY,
	"PackedByteArray": TYPE_PACKED_BYTE_ARRAY, "PackedInt32Array": TYPE_PACKED_INT32_ARRAY,
	"PackedInt64Array": TYPE_PACKED_INT64_ARRAY, "PackedFloat32Array": TYPE_PACKED_FLOAT32_ARRAY,
	"PackedFloat64Array": TYPE_PACKED_FLOAT64_ARRAY, "PackedStringArray": TYPE_PACKED_STRING_ARRAY,
	"PackedVector2Array": TYPE_PACKED_VECTOR2_ARRAY, "PackedVector3Array": TYPE_PACKED_VECTOR3_ARRAY,
	"PackedColorArray": TYPE_PACKED_COLOR_ARRAY, "PackedVector4Array": TYPE_PACKED_VECTOR4_ARRAY,
}

## Types offered in the variable type dropdown, most used first (Unreal order-ish).
const COMMON := ["bool", "int", "float", "String", "StringName", "Vector2", "Vector3", "Color",
	"Transform3D", "Transform2D", "Basis", "Quaternion", "Vector2i", "Vector3i", "Vector4", "Rect2", "AABB", "Plane",
	"NodePath", "Array", "Dictionary", "Callable", "PackedScene", "Node", "Node2D", "Node3D", "Control", "Resource", "Object", "any"]

# Unreal's pin palette.
const C_EXEC := Color(1, 1, 1)
const COLORS := {
	"exec": Color(1, 1, 1), "any": Color(0.55, 0.55, 0.55),
	"bool": Color(0.58, 0.0, 0.0), "int": Color(0.12, 0.89, 0.67), "float": Color(0.62, 1.0, 0.27),
	"String": Color(0.98, 0.0, 0.83), "StringName": Color(0.79, 0.53, 0.95), "NodePath": Color(0.79, 0.53, 0.95),
	"Vector2": Color(1.0, 0.78, 0.14), "Vector2i": Color(1.0, 0.78, 0.14), "Vector3": Color(1.0, 0.78, 0.14),
	"Vector3i": Color(1.0, 0.78, 0.14), "Vector4": Color(1.0, 0.78, 0.14), "Vector4i": Color(1.0, 0.78, 0.14),
	"Quaternion": Color(0.62, 0.7, 1.0), "Basis": Color(0.62, 0.7, 1.0),
	"Transform3D": Color(1.0, 0.45, 0.0), "Transform2D": Color(1.0, 0.45, 0.0), "Projection": Color(1.0, 0.45, 0.0),
	"Color": Color(0.0, 0.35, 0.8), "Rect2": Color(0.0, 0.35, 0.8), "Rect2i": Color(0.0, 0.35, 0.8),
	"AABB": Color(0.0, 0.35, 0.8), "Plane": Color(0.0, 0.35, 0.8), "RID": Color(0.0, 0.35, 0.8),
	"Callable": Color(1.0, 0.22, 0.22), "Signal": Color(1.0, 0.22, 0.22),
	"Dictionary": Color(0.35, 0.75, 0.75), "Array": Color(0.75, 0.75, 0.9),
}
const C_OBJECT := Color(0.0, 0.66, 0.96)
const C_ENUM := Color(0.0, 0.43, 0.39)

static var _globals: Dictionary = {}  # class_name -> {base, path}
static var _globals_stamp: int = -1
static var constants: Dictionary = {}  # "Vector2.ONE" -> "Vector2(1, 1)", from the registry's list of built-in types
static var _by_path: Dictionary = {}  # "res://script.gd" in quotes -> {base, path}, for scripts without a class name


static func refresh_globals() -> void:
	_globals.clear()
	_by_path.clear()
	for c in ProjectSettings.get_global_class_list():
		_globals[String(c["class"])] = {"base": String(c["base"]), "path": String(c["path"])}
	_globals_stamp = Engine.get_process_frames()


static func globals() -> Dictionary:
	if _globals_stamp == -1:
		refresh_globals()
	return _globals


## Where a script class comes from: {base, path}, or {} for anything else. A script with no class name is
## known by its path in quotes, exactly as `extends "res://base.gd"` names it.
static func script_entry(cls: String) -> Dictionary:
	if globals().has(cls):
		return _globals[cls]
	if not (cls.begins_with("\"res://") and cls.ends_with("\"")):
		return {}
	if not _by_path.has(cls):
		var path := cls.substr(1, cls.length() - 2)
		var entry := {}
		var scr := (load(path) as Script) if ResourceLoader.exists(path) else null
		if scr != null:
			var above := scr.get_base_script()
			var base := String(scr.get_instance_base_type())
			if above != null:
				base = String(above.get_global_name()) if above.get_global_name() != &"" else "\"%s\"" % above.resource_path
			entry = {"base": base, "path": path}
		_by_path[cls] = entry
	return _by_path[cls]


static func is_builtin(t: String) -> bool:
	return BUILTIN.has(t) or t.begins_with("Array[")


static func is_object(t: String) -> bool:
	return t != "" and t != "exec" and t != "any" and not is_builtin(t)


static func class_known(t: String) -> bool:
	return ClassDB.class_exists(t) or not script_entry(t).is_empty()


static func parent_of(cls: String) -> String:
	if ClassDB.class_exists(cls):
		return String(ClassDB.get_parent_class(cls))
	return String(script_entry(cls).get("base", ""))


## The nearest engine (ClassDB) class in the ancestry of `cls`.
static func native_of(cls: String) -> String:
	var guard := 0
	while cls != "" and not ClassDB.class_exists(cls) and guard < 64:
		cls = parent_of(cls)
		guard += 1
	return cls


static func is_a(cls: String, base: String) -> bool:
	if cls == base or base == "Object" and is_object(cls):
		return true
	var guard := 0
	while cls != "" and guard < 64:
		if cls == base:
			return true
		if ClassDB.class_exists(cls):
			return ClassDB.class_exists(base) and ClassDB.is_parent_class(cls, base)
		cls = parent_of(cls)
		guard += 1
	return false


static func color(t: String, is_enum := false) -> Color:
	if is_enum:
		return C_ENUM
	if COLORS.has(t):
		return COLORS[t]
	if t.begins_with("Array") or t.begins_with("Packed"):
		return COLORS["Array"]
	return C_OBJECT


## Converts a PropertyInfo dictionary (from ClassDB / get_method_list) to a pin type. "" means void.
static func from_info(info: Dictionary, is_return := false) -> String:
	var t: int = info.get("type", TYPE_NIL)
	match t:
		TYPE_NIL:
			if is_return and not (int(info.get("usage", 0)) & PROPERTY_USAGE_NIL_IS_VARIANT):
				return ""
			return "any"
		TYPE_OBJECT:
			var cn := String(info.get("class_name", ""))
			if cn == "":
				cn = String(info.get("hint_string", "")) if int(info.get("hint", 0)) == PROPERTY_HINT_RESOURCE_TYPE else ""
			if cn == "" or cn.contains(","):
				return "Object"
			return cn
		TYPE_ARRAY:
			if int(info.get("hint", 0)) == PROPERTY_HINT_ARRAY_TYPE:
				var hs := String(info.get("hint_string", ""))
				if hs != "" and not hs.contains("/") and not hs.contains(":") and (BUILTIN.has(hs) or class_known(hs)):
					return "Array[%s]" % hs
			return "Array"
	return type_string(t)


## Returns "Class.EnumName" when the info describes an enum-typed int, else "".
static func enum_from_info(info: Dictionary) -> String:
	if int(info.get("type", 0)) != TYPE_INT:
		return ""
	var u := int(info.get("usage", 0))
	if u & (PROPERTY_USAGE_CLASS_IS_ENUM | PROPERTY_USAGE_CLASS_IS_BITFIELD):
		return String(info.get("class_name", ""))
	return ""


## Type of a runtime value, as a pin type.
static func of_value(v: Variant) -> String:
	if typeof(v) == TYPE_OBJECT:
		return (v as Object).get_class() if v != null else "Object"
	if typeof(v) == TYPE_NIL:
		return "any"
	return type_string(typeof(v))


static func element_type(t: String) -> String:
	if t.begins_with("Array[") and t.ends_with("]"):
		return t.substr(6, t.length() - 7)
	match t:
		"PackedByteArray", "PackedInt32Array", "PackedInt64Array": return "int"
		"PackedFloat32Array", "PackedFloat64Array": return "float"
		"PackedStringArray": return "String"
		"PackedVector2Array": return "Vector2"
		"PackedVector3Array": return "Vector3"
		"PackedColorArray": return "Color"
		"PackedVector4Array": return "Vector4"
	return "any"


static func _num(t: String) -> bool:
	return t == "int" or t == "float"


static func _strish(t: String) -> bool:
	return t == "String" or t == "StringName" or t == "NodePath"


## Can a wire run from an output of type `from` to an input of type `to`?
static func can_connect(from: String, to: String) -> bool:
	if from == "exec" or to == "exec":
		return from == to
	if from == to or to == "any" or from == "any":
		return true
	if to == "String":
		return true  # everything prints
	if _num(from) and _num(to):
		return true
	if to == "bool" and (_num(from) or is_object(from)):
		return true
	if _strish(from) and _strish(to):
		return true
	if is_object(from) and is_object(to):
		return is_a(from, to)
	if to.begins_with("Array") and from.begins_with("Array"):
		return to == "Array" or from == "Array"
	if to == "Array" and from.begins_with("Packed"):
		return true
	if (to == "Vector2" and from == "Vector2i") or (to == "Vector2i" and from == "Vector2"):
		return true
	if (to == "Vector3" and from == "Vector3i") or (to == "Vector3i" and from == "Vector3"):
		return true
	if (to == "Quaternion" and from == "Basis") or (to == "Basis" and from == "Quaternion"):
		return true
	return false


## Stricter test used for context-sensitive palette filtering.
static func matches(from: String, to: String) -> bool:
	if from == to:
		return true
	if from == "exec" or to == "exec" or from == "any" or to == "any":
		return false
	if _num(from) and _num(to):
		return true
	if _strish(from) and _strish(to):
		return true
	if is_object(from) and is_object(to):
		return is_a(from, to)
	if from.begins_with("Array") and to.begins_with("Array"):
		return true
	return false


## Wraps `expr` so a value of type `from` can feed an input of type `to`.
static func coerce(expr: String, from: String, to: String) -> String:
	if from == to or to == "any" or from == "any" or to == "exec":
		return expr
	if to == "String":
		return "str(%s)" % expr
	if to == "int" and from == "float":
		return "int(%s)" % expr
	if to == "bool" and _num(from):
		return "(%s != 0)" % expr
	if to == "bool" and is_object(from):
		return "is_instance_valid(%s)" % expr
	if to == "StringName" and from == "String":
		return "StringName(%s)" % expr
	if to == "NodePath" and _strish(from):
		return "NodePath(%s)" % expr
	if BUILTIN.has(to) and BUILTIN.has(from) and not _num(from):
		if to in ["Vector2", "Vector2i", "Vector3", "Vector3i", "Quaternion", "Basis", "Array"]:
			return "%s(%s)" % [to, expr]
	return expr


## GDScript literal for the zero value of a type.
static func default_literal(t: String) -> String:
	match t:
		"bool": return "false"
		"int": return "0"
		"float": return "0.0"
		"String": return "\"\""
		"StringName": return "&\"\""
		"NodePath": return "^\"\""
		"any", "exec", "": return "null"
		"Array": return "[]"
		"Dictionary": return "{}"
	if t.begins_with("Array["):
		return "[]"
	if BUILTIN.has(t):
		return "%s()" % t
	return "null"


## Type annotation text (without the colon), or "" when the pin is untyped.
static func hint(t: String) -> String:
	if t == "any" or t == "exec" or t == "" or t.begins_with("\""):
		return ""   # (a script known only by its path has no type name to write)
	if is_builtin(t):
		if t.begins_with("Array["):
			var e := element_type(t)
			return t if (BUILTIN.has(e) or class_known(e)) else "Array"
		return t
	return t if class_known(t) else ""


## For each line of GDScript `text`: true when the line begins inside a string that was opened on an earlier
## line. Such a line is part of the string's value, so it must be passed on exactly as it is: no indenting,
## no trimming.
static func lines_in_string(text: String) -> Array:
	var out := [false]
	var quote := ""
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == "\n":
			out.append(quote != "")
		elif quote != "":
			if c == "\\":
				if i + 1 < n and text[i + 1] == "\n":
					out.append(true)
				i += 1
			elif text.substr(i, quote.length()) == quote:
				i += quote.length() - 1
				quote = ""
		elif c == "#":
			var nl := text.find("\n", i)
			if nl == -1:
				break
			i = nl - 1
		elif c == "\"" or c == "'":
			quote = c + c + c if text.substr(i, 3) == c + c + c else c
			i += quote.length() - 1
		i += 1
	return out


## A name in GDScript text, as a regular expression. Letters beyond a-z count (größe, скорость), as they do in GDScript.
const NAME_RE := "[A-Za-z_\\x{80}-\\x{10FFFF}][0-9A-Za-z_\\x{80}-\\x{10FFFF}]*"


## The text as a GDScript name: every character a name cannot have becomes a _ .
static func ident(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s[i]
		var ok := (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_" or (c >= "0" and c <= "9")
		if not ok and c.unicode_at(0) >= 0x80:
			ok = ("_" + c).is_valid_unicode_identifier()
		out += c if ok else "_"
	if not out.is_valid_unicode_identifier():   # empty, or it starts with a digit
		out = "_" + out
	return out


## True for a character of a name in GDScript text.
static func is_word_char(c: String) -> bool:
	return (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_" or (c >= "0" and c <= "9") or (c != "" and c.unicode_at(0) >= 0x80)


## Literal -> value (literals are stored as var_to_str text so they are valid GDScript). What only the running
## script can know, such as one of its constants or a sum, gives the fallback.
## A text as a string literal on one line of code.
static func text_literal(text: String) -> String:
	return var_to_str(text).replace("\r", "").replace("\n", "\\n")


static func parse_literal(lit: String, fallback: Variant = null) -> Variant:
	if lit == "":
		return fallback
	var v: Variant = _read(lit)
	if v == null and lit.contains("."):
		v = _read(constants.get(lit, _leading_zeros(lit)))
	if v == null and lit.begins_with("Color"):
		v = _color(lit)
	return fallback if v == null and lit != "null" else v


## str_to_var, but null when it stopped halfway: it reads `2 * PI` as 2, `Vector2(1, 2) * 3` as Vector2(1, 2) and
## `"a" + NAME` as "a".
static func _read(lit: String) -> Variant:
	if lit.begins_with("^\""):   # (a node path, which str_to_var knows by another form)
		var path: Variant = _read(lit.substr(1))
		return null if path == null else NodePath(path)
	var v: Variant = str_to_var(lit)
	match typeof(v):
		TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH:
			return v if _one_text(lit) else null
		TYPE_INT, TYPE_FLOAT:
			return v if lit.is_valid_float() else null
		TYPE_VECTOR2, TYPE_VECTOR2I, TYPE_VECTOR3, TYPE_VECTOR3I, TYPE_VECTOR4, TYPE_VECTOR4I, TYPE_QUATERNION, TYPE_COLOR:
			return v if lit.ends_with(")") and lit.count("(") == 1 else null
	return v


## True when the text has one string in it, and ends with it.
static func _one_text(lit: String) -> bool:
	if lit.begins_with("NodePath(") and lit.ends_with(")"):
		lit = lit.trim_prefix("NodePath(").trim_suffix(")").strip_edges()
	lit = lit.trim_prefix("&")
	if lit.length() < 2 or lit[0] != "\"":
		return false
	var i := 1
	while i < lit.length() and lit[i] != "\"":
		i += 2 if lit[i] == "\\" else 1
	return i == lit.length() - 1


## The ways GDScript writes a color that str_to_var does not read: Color.RED, Color(1, 0, 0), Color("ff8800") and
## the last two with an alpha. Null for anything else, such as a color made from a constant of the script.
static func _color(lit: String) -> Variant:
	if lit.begins_with("Color."):
		var name := lit.trim_prefix("Color.")
		return _named_color(name) if name == name.to_upper() else null
	if not lit.begins_with("Color(") or not lit.ends_with(")"):
		return null
	var args := lit.trim_prefix("Color(").trim_suffix(")").split(",")
	for i in args.size():
		args[i] = args[i].strip_edges()
	if args.size() == 3 and Array(args).all(func(a): return a.is_valid_float()):
		return Color(args[0].to_float(), args[1].to_float(), args[2].to_float())
	if args.size() > 2:
		return null
	var first := args[0]
	if first == "" and args.size() == 1:
		return Color()
	var base: Variant = null
	if first.begins_with("Color."):
		base = _color(first)
	elif first.length() > 2 and first[0] in "\"'" and first.ends_with(first[0]):
		base = _named_color(first.substr(1, first.length() - 2))
	if base == null or args.size() == 1:
		return base
	return Color(base, args[1].to_float()) if args[1].is_valid_float() else null


## The color with a name or an HTML code, null when there is none.
static func _named_color(name: String) -> Variant:
	var c := Color.from_string(name, Color.BLACK)
	return c if c == Color.from_string(name, Color.WHITE) else null


## `.5` as `0.5`, which GDScript reads the same but str_to_var only reads the second way. Text in quotes stays as
## it is.
static func _leading_zeros(lit: String) -> String:
	var out := ""
	var quote := ""
	var i := 0
	while i < lit.length():
		var c := lit[i]
		if quote != "":
			if c == "\\":
				out += c
				i += 1
				c = lit.substr(i, 1)
			elif c == quote:
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "." and lit.substr(i + 1, 1).is_valid_int() and (i == 0 or lit[i - 1] in " \t\n(,[{:+-"):
			out += "0"
		out += c
		i += 1
	return out


static func to_literal(v: Variant) -> String:
	match typeof(v):
		TYPE_FLOAT:
			if not is_finite(v):
				return "NAN" if is_nan(v) else ("INF" if v > 0.0 else "-INF")
			var s := var_to_str(v)
			return s if (s.contains(".") or s.contains("e")) else s + ".0"
		TYPE_NIL:
			return "null"
		TYPE_OBJECT:
			if v is Resource and (v as Resource).resource_path != "":
				return "preload(\"%s\")" % (v as Resource).resource_path
			return "null"
	return var_to_str(v)
