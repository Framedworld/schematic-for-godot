@tool
extends RefCounted
## Changing the order of a schematic's members. The variables are written in the order of the variable list, and that
## order means two things in GDScript: a variable can start from the value of one declared above it, and an
## @export_group line covers every exported variable below it.

## Moves an entry of a list to index `to` (counted after it was taken out).
static func move(list: Array, from: int, to: int) -> void:
	var entry: Variant = list[from]
	list.remove_at(from)
	list.insert(to, entry)


## [variable, the one it starts from] when the move would put a variable above one its starting value reads, which
## GDScript allows but reads as empty. [] when nothing is in the way.
static func clash(list: Array, from: int, to: int) -> Array:
	var after := list.duplicate()
	move(after, from, to)
	for i in range(mini(from, to), maxi(from, to) + 1):
		for j in range(i + 1, maxi(from, to) + 1):
			# (only a pair the move turns around: one that was wrong before is not the move's doing)
			if list.find(after[j]) < list.find(after[i]) and _starts_from(after[i], String(after[j].name)) \
					and _onready(after[i]) == _onready(after[j]):
				return [String(after[i].name), String(after[j].name)]
	return []


## [variable without a category, variable with one] when the move would put an exported variable that stands above the
## first @export_category below one that has a category: GDScript has no line that ends a category. [] when it is fine.
static func category_clash(list: Array, from: int, to: int) -> Array:
	var now := ["", "", ""]
	var category := {}   # name -> category line, of the variables the Inspector shows
	for v in list:
		_enter(now, v)
		var body := String(_split(v)[1])
		if (v.get("export", false) or body.contains("@export")) and not body.contains("@export_storage"):
			category[String(v.name)] = now[0]
	var after := list.duplicate()
	move(after, from, to)
	var inside := ""
	for v in after:
		var nm := String(v.name)
		if not category.has(nm):
			continue
		if category[nm] != "":
			inside = nm
		elif inside != "":
			return [nm, inside]
	return []


static func _onready(v: Dictionary) -> bool:
	return String(v.get("raw", "")).contains("@onready")


static func _starts_from(v: Dictionary, other: String) -> bool:
	var value := String(v.get("default", ""))
	if not value.contains(other):
		return false
	var strings := RegEx.create_from_string("\"(\\\\.|[^\"\\\\])*\"|'(\\\\.|[^'\\\\])*'")
	value = strings.sub(value, "\"\"", true)
	return RegEx.create_from_string("(?<![\\w.$%%])(self\\.)?%s\\b" % other).search(value) != null


## Moves a variable. A converted script's @export_group, @export_subgroup and @export_category lines are kept in the text
## of the variable they stood above; they are written again where they are needed, so every variable stays in its group.
static func move_variable(list: Array, from: int, to: int) -> void:
	var grouped := list.any(func(v): return not _split(v)[0].is_empty())
	var wanted := []   # [variable, [category line, group line, subgroup line]]
	if grouped:
		var now := ["", "", ""]
		for v in list:
			_enter(now, v)
			wanted.append([v, now.duplicate()])
	move(list, from, to)
	if not grouped:
		return
	var now := ["", "", ""]
	for v in list:
		var want: Array = wanted.filter(func(w): return is_same(w[0], v))[0][1]
		if String(v.get("raw", "")) == "":
			_enter(now, v)
			continue
		var body: String = _split(v)[1]
		if not body.contains("@export"):
			v["raw"] = body
			continue
		var lines := PackedStringArray()
		var restart := false   # a category or group line also ends the ones below its level
		for level in 3:
			if want[level] != now[level] or (restart and want[level] != ""):
				if want[level] != "":
					lines.append(want[level])
				elif level > 0 and not restart:
					lines.append(["", "@export_group(\"\")", "@export_subgroup(\"\")"][level])
				restart = true
		now = want.duplicate()
		lines.append(body)
		v["raw"] = "\n".join(lines)


## Follows the group lines into variable `v`, the way the compiler writes them.
static func _enter(now: Array, v: Dictionary) -> void:
	if String(v.get("raw", "")) != "":
		for line: String in _split(v)[0]:
			var level := 0 if line.begins_with("@export_category") else (1 if line.begins_with("@export_group") else 2)
			now[level] = "" if line.contains("(\"\")") else line
			for below in range(level + 1, 3):
				now[below] = ""
	elif v.get("export", false):
		var group := String(v.get("category", ""))
		if group != _group_name(now[1]):
			now[1] = "@export_group(\"%s\")" % group.c_escape() if group != "" else ""
			now[2] = ""


static func _group_name(line: String) -> String:
	var at := line.find("(\"")
	return line.substr(at + 2, line.find("\"", at + 2) - at - 2) if at != -1 else ""


## [the group lines at the top of a variable kept as written, the rest of its text].
static func _split(v: Dictionary) -> Array:
	var heads := []
	var rest := PackedStringArray()
	# (a name can have brackets in it, as in @export_group("Movement (2D)"))
	var line_re := RegEx.create_from_string("^@export_(category|group|subgroup)\\(([^)\"']|\"(\\\\.|[^\"\\\\])*\"|'(\\\\.|[^'\\\\])*')*\\)\\s*(#.*)?$")
	for line in String(v.get("raw", "")).split("\n"):
		if rest.is_empty() and line_re.search(line.strip_edges()) != null:
			heads.append(line)
		else:
			rest.append(line)
	return [heads, "\n".join(rest)]
