@tool
extends RefCounted
## Renames a member of a schematic everywhere the schematic names it: the declaration, every node that refers to it,
## the function its Notify On Change calls, and the code people typed (Code and Expression nodes, values on pins,
## defaults). Other scripts that use the name are not touched.

const T := preload("res://addons/schematic/core/sc_types.gd")
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")

const VAR_KINDS := ["var_get", "var_set", "var_inc"]
const LOCAL_KINDS := ["local_get", "local_set"]
const FN_KINDS := ["call_self", "event_ref", "closure"]
const SIGNAL_KINDS := ["bind_signal", "unbind_signal", "await_signal"]
const MARK := "\u0001"   # stands in for a name while its text is changed


## `kind`: var, const, dispatcher, fn, macro, event or local (of the graph `graph_id`). `now` has to be free.
static func member(bp: Dictionary, kind: String, old: String, now: String, graph_id := 0) -> void:
	match kind:
		"var":
			var v := Model.find_var(bp, old)
			v["name"] = now
			var told := "on_%s_changed" % T.ident(old)
			var tells := "on_%s_changed" % T.ident(now)
			if bool(v.get("notify", false)) and not Model.graph_named(bp, told).is_empty() and not Model.member_names(bp).has(tells):
				member(bp, "fn", told, tells)   # the function its setter calls goes by its name
		"dispatcher":
			Model.find_dispatcher(bp, old)["name"] = now
		"fn", "macro":
			Model.graph_named(bp, old)["name"] = now
		"event":
			Model.find_custom_event(bp, old).p["name"] = now
		"local":
			for l in Model.find_graph(bp, graph_id).get("locals", []):
				if String(l.name) == old:
					l["name"] = now
	var own_class := String(bp.get("class_name", ""))
	var in_macro := kind == "local" and String(Model.find_graph(bp, graph_id).get("kind", "")) == "macro"
	for g in bp.graphs:
		var here: bool = kind != "local" or int(g.id) == graph_id
		for n in g.nodes:
			var p: Dictionary = n.p
			var k := String(n.kind)
			match kind:
				"var":
					if k in VAR_KINDS:
						_swap(p, "name", old, now)
					elif k in ["get_prop", "set_prop"] and own_class != "" and String(p.get("cls", "")) == own_class:
						_swap(p, "prop", old, now)
				"local":
					if here and k in LOCAL_KINDS:
						_swap(p, "name", old, now)
					elif k == "macro" and p.get("names") is Dictionary:
						# a use of a macro says which local of its graph each local of the macro is
						if here:
							for ml in p.names:
								if String(p.names[ml]) == old:
									p.names[ml] = now
						if in_macro and String(p.get("lib", "")) == "" and String(p.name) == String(Model.find_graph(bp, graph_id).name) and p.names.has(old):
							p.names[now] = p.names[old]
							p.names.erase(old)
				"const":
					if k == "const" and String(p.get("expr", "")) == old:
						_swap(p, "label", old, now)   # (its expression is changed with the rest of the code)
				"dispatcher":
					if k == "emit":
						_swap(p, "name", old, now)
					elif k in SIGNAL_KINDS and own_class != "" and String(p.get("cls", "")) == own_class:
						_swap(p, "signal", old, now)
				"fn", "event":
					if k in FN_KINDS:
						_swap(p, "fn", old, now)
					elif k == "call" and own_class != "" and String(p.get("cls", "")) == own_class:
						_swap(p, "method", old, now)
				"macro":
					if k == "macro" and String(p.get("lib", "")) == "":   # (one from a library is another macro)
						_swap(p, "name", old, now)
	if kind == "macro":
		return
	if kind == "local":
		_texts(bp, func(text: String) -> String: return Compiler._replace_words(text, {old: now}), old, Model.find_graph(bp, graph_id))
		return
	var called := kind in ["fn", "event"]
	_texts(bp, func(text: String) -> String: return Compiler._replace_words(text, {old: now}, called), old)
	_texts(bp, func(text: String) -> String: return _of(text, "self", old, now), old, {}, true)


static func enumeration(bp: Dictionary, old: String, now: String) -> void:
	for e in bp.get("enums", []):
		if String(e.name) == old:
			e["name"] = now
	for list in [bp.variables] + bp.graphs.map(func(g): return g.get("locals", [])):
		for v in list:
			_swap(v, "enum", old, now)
	for g in bp.graphs:
		for n in g.nodes:
			_swap(n.p, "enum", "@" + old, "@" + now)
	_texts(bp, func(text: String) -> String: return Compiler._replace_word(text, old, now), old)


## One value of the enum `name`: `Mood.Angry` in the code people typed, and the cases of a Switch on it.
static func enum_value(bp: Dictionary, name: String, index: int, now: String) -> void:
	var old := ""
	for e in bp.get("enums", []):
		if String(e.name) == name:
			old = String(e.values[index])
			e.values[index] = now
	if old == "" or old == now:
		return
	for g in bp.graphs:
		for n in g.nodes:
			if String(n.kind) == "switch" and String(n.p.get("enum", "")) == "@" + name:
				for c in n.p.get("cases", []):
					if String(c[0]) in [old, old.capitalize()] and String(c[1]) == str(index):
						c[0] = now.capitalize() if String(c[0]) == old.capitalize() else now
	_texts(bp, func(text: String) -> String: return _of(text, name, old, now), name)


## `owner.old` as `owner.now`, wherever the code has it.
static func _of(text: String, owner: String, old: String, now: String) -> String:
	var marked := Compiler._replace_word(text, owner, MARK)
	if marked == text:
		return text
	var used := RegEx.create_from_string(MARK + "(\\s*\\.\\s*)" + old + "(?![\\w\\x{80}-\\x{10FFFF}])")
	return used.sub(marked, MARK + "$1" + now, true).replace(MARK, owner)


static func _swap(p: Dictionary, field: String, old: String, now: String) -> void:
	if p.has(field) and String(p[field]) == old:
		p[field] = now


## Runs `change` over every piece of GDScript the schematic holds (those of `only` alone when it is a graph). A graph
## with a parameter or a local called `name` means that one by it, and is left alone (not with `everywhere`).
static func _texts(bp: Dictionary, change: Callable, name: String, only := {}, everywhere := false) -> void:
	var fix := func(holder: Variant, key: Variant) -> void:
		if (holder is Array and int(key) < holder.size() or holder is Dictionary and holder.has(key)) and holder[key] is String and holder[key].contains(name):
			holder[key] = change.call(holder[key])
	if only.is_empty():
		for v in bp.variables:
			for field in ["default", "raw", "hint"]:
				fix.call(v, field)
		for d in bp.dispatchers:
			for prm in d.get("params", []):
				_param(prm, fix)
		fix.call(bp, "extra_code")
	for g in bp.graphs:
		if not only.is_empty() and int(g.id) != int(only.id):
			continue
		if only.is_empty() and not everywhere and (g.get("inputs", []).any(func(inp): return String(inp[0]) == name) or g.get("locals", []).any(func(l): return String(l.name) == name)):
			continue
		for prm in g.get("inputs", []) + g.get("outputs", []):
			_param(prm, fix)
		for l in g.get("locals", []):
			for field in ["default", "hint"]:
				fix.call(l, field)
		for field in ["ret_default", "ret_hint"]:
			fix.call(g, field)
		for n in g.nodes:
			var p: Dictionary = n.p
			for pin in n.get("d", {}):
				fix.call(n.d, pin)
			match String(n.kind):
				"code", "expr":
					if everywhere or not p.get("ins", []).has(name):   # (an input of that name is what the code means by it)
						fix.call(p, "code")
				"const":
					if not p.has("of"):   # (a parameter's name, or one a Match case binds)
						fix.call(p, "expr")
						fix.call(p, "label")
				"switch":
					for c in p.get("cases", []):
						fix.call(c, 1)
				"timeline":
					for tr in p.get("tracks", []):
						for key in tr.get("keys", []):
							fix.call(key, 1)
				"custom_event":
					for prm in p.get("params", []):
						_param(prm, fix)
				"local_set":
					fix.call(p, "decl")


## [name, type, default, type as written]
static func _param(prm: Array, fix: Callable) -> void:
	for i in range(1, prm.size()):
		fix.call(prm, i)
