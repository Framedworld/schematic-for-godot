extends SceneTree
## Kit API 2 (docs/KITS.md): nodes with several execution outputs (exec_outs, @exec), groups of pins the user adds to
## (repeat, @each), beats, texts of several lines and pins that name a row of a Data Table. The nodes are those of the
## fake addon in tests/fake_kit_v2/. The graphs are compiled, loaded and run; then every message of the checker, and
## that a kit written for kit API 1 gives the code it always gave.
## Files this test needs are written under res://tests/tmp/ (git-ignored) and removed at the end.
## Run: godot --headless --path . --script res://tests/test_kit_v2.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")
const Kits := preload("res://addons/schematic/core/sc_kits.gd")
const KitApi := preload("res://addons/schematic/core/sc_kit_api.gd")
const Table := preload("res://addons/schematic/runtime/data_table.gd")

const TMP := "res://tests/tmp/kit_v2"
const CAST := TMP + "/cast.tres"
const SECTIONS := ["pins", "options", "conditions", "order", "branches", "loops", "in_loops", "texts", "rows", "row_sources", "checker", "old_kits"]
var fails := 0
var done := 0
var tables := []   # (kept, so that loading one again gives the same table, as in the editor)


class Talk extends RefCounted:
	var said := []
	var offered := []
	var answers := []
	var moods := []

	func say(_beat: String, who: StringName, text: String) -> void:
		said.append("%s: %s" % [who, text])

	func choose(_beat: String, options: Array) -> int:
		offered.append(options.map(func(o): return "%d %s" % [o.id, o.text]))
		return int(answers.pop_front()) if not answers.is_empty() else -1

	func mood() -> int:
		return int(moods.pop_front())

	func guests() -> Array:
		return ["Ann", "Bo", "Cy"]


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", label, detail if not ok else ""])
	if not ok:
		fails += 1


func _init() -> void:
	T.refresh_globals()
	make_table(CAST, ["alice", "bob"])
	R.ensure_api()
	Kits.set_kit_roots(PackedStringArray(["res://tests/fake_kit_v2", "res://tests/fake_kit"]))
	R.reload_kits()
	run()


func run() -> void:
	await process_frame
	check("the kit loads without problems", R.kit_problems.is_empty() and R.templates.has("talk:choice"), str(R.kit_problems))
	for section in SECTIONS:
		print("==== %s ====" % section)
		await call(section)
	check("every section ran to its end", done == SECTIONS.size(), "%d of %d" % [done, SECTIONS.size()])
	for f in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP.path_join(f)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	print("KIT V2 FAILS: ", fails)
	quit(1 if fails else 0)


# ================================================================ building

func make_table(path: String, names: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP))
	var f := FileAccess.open(TMP + "/row.gd", FileAccess.WRITE)
	f.store_string("extends Resource\n@export var title := \"\"\n")
	f.close()
	var table: Resource = Table.new()
	table.row_script = load(TMP + "/row.gd")
	for nm in names:
		table.add_row(nm)
	table.take_over_path(path)
	ResourceSaver.save(table, path)
	tables.append(table)


func blank() -> Dictionary:
	var bp := Model.new_schematic("Node", "")
	bp.graphs[0].nodes.clear()
	bp.graphs[0].wires.clear()
	bp.variables.append({"name": "talk", "type": "any", "default": ""})
	bp.variables.append({"name": "log", "type": "Array", "default": "[]"})
	bp.variables.append({"name": "rich", "type": "bool", "default": "false"})
	Model.new_graph(bp, "play", "function")["latent"] = true
	return bp


func play_of(bp: Dictionary) -> Dictionary:
	return Model.graph_named(bp, "play")


func entry_of(g: Dictionary) -> Dictionary:
	return g.nodes.filter(func(n): return n.kind == "fn_entry")[0]


func add(g: Dictionary, kind: String, p := {}, d := {}) -> Dictionary:
	var n := Model.add_node(g, kind, Vector2.ZERO, p)
	n.d = d
	return n


func say(g: Dictionary, text: String, who := "alice") -> Dictionary:
	return add(g, "tpl", {"id": "talk:say"}, {"text": T.text_literal(text), "who": "&\"%s\"" % who})


func choice(g: Dictionary, texts: Array) -> Dictionary:
	var d := {}
	for i in texts.size():
		d["text_%d" % i] = T.text_literal(texts[i])
	return add(g, "tpl", {"id": "talk:choice", "n": texts.size()}, d)


## log.append(<expression>), the names in it being input pins.
func note(g: Dictionary, code: String, ins := []) -> Dictionary:
	return add(g, "code", {"code": "log.append(%s)" % code, "ins": ins})


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into := "exec") -> void:
	g.wires.append([a.id, out, b.id, into])


func compiled(bp: Dictionary) -> Array:
	var c := Compiler.new()
	var code := c.compile(bp.duplicate(true))
	return [code, c.errors.filter(func(e): return not e.w), c.errors.filter(func(e): return e.w)]


func body(code: String) -> String:
	var at := code.find("func play(")
	var end := code.find("\n\n", at)
	return code.substr(at, (end if end != -1 else code.length()) - at).strip_edges()


## Compiles, loads and runs play(). Gives {said, offered, log, code}.
func played(what: String, bp: Dictionary, answers := [], moods := [], rich := false) -> Dictionary:
	var out := compiled(bp)
	var gs := GDScript.new()
	gs.source_code = out[0]
	var ok: bool = out[1].is_empty() and gs.reload() == OK
	check("%s: compiles and loads" % what, ok, "%s\n%s" % [out[1], out[0]])
	if not ok:
		return {"said": [], "offered": [], "log": [], "code": out[0]}
	var o: Node = gs.new()
	root.add_child(o)
	var talk := Talk.new()
	talk.answers = answers.duplicate()
	talk.moods = moods.duplicate()
	o.talk = talk
	o.rich = rich
	await o.play()
	var res := {"said": talk.said, "offered": talk.offered, "log": o.log, "code": out[0]}
	o.free()
	return res


func ids(pins: Array) -> Array:
	return pins.map(func(x): return String(x.id))


# ================================================================ the sections

## What a node with a group looks like, and how many items it has.
func pins() -> void:
	var bp := blank()
	var g := play_of(bp)
	var c := choice(g, ["a", "b"])
	var d := R.describe(c, bp, g)
	check("a node has the pins of each item", ids(d.ins) == ["exec", "text_0", "if_0", "text_1", "if_1"], str(ids(d.ins)))
	check("the group's outputs come before the node's own, and there is no 'then'", ids(d.outs) == ["opt_0", "opt_1", "none", "pick"], str(ids(d.outs)))
	check("{n} in a label counts from 1", d.ins[1].name == "Option 1" and d.outs[1].name == "Option 2", str(d.ins))
	check("the defaults are there", String(d.ins[2].def) == "true")
	c.p.erase("n")
	check("a new node has 'min' items", ids(R.describe(c, bp, g).outs) == ["opt_0", "none", "pick"])
	c.p["n"] = 0
	check("... and never fewer", ids(R.describe(c, bp, g).outs) == ["opt_0", "none", "pick"] and not R.describe(c, bp, g).group.more)
	c.p["n"] = 3.0   # (as it is read from a file)
	check("a number read from JSON works", R.describe(c, bp, g).outs.size() == 5 and R.describe(c, bp, g).group.more)
	check("the kit's own template is not changed", R.templates["talk:choice"].get("ins", []).is_empty() and R.templates["talk:choice"].lines[1].begins_with("@each "))
	var s := R.describe(say(g, "x"), bp, g)
	check("colour and preview", s.color == Color("#7a4fc2") and s.preview == "{who}: {text}")
	check("the pins say how they are edited", s.ins[2].multiline == true and s.ins[1].rows == CAST, str(s.ins))
	done += 1


## A menu that comes back to itself: an option for each item, in beat form.
func options() -> void:
	var bp := blank()
	var g := play_of(bp)
	var hello := say(g, "Coffee?")
	var menu := choice(g, ["Yes", "Say it again", "No"])
	var bye := say(g, "Bye", "bob")
	var yes := note(g, "\"yes\"")
	wire(g, entry_of(g), "then", hello)
	wire(g, hello, "then", menu)
	wire(g, menu, "opt_0", yes)
	wire(g, yes, "then", bye)
	wire(g, menu, "opt_1", hello)
	wire(g, menu, "none", note(g, "\"none\""))
	var out: Dictionary = await played("a menu", bp, [1, 1, 0])
	check("goes round and on", out.said == ["alice: Coffee?", "alice: Coffee?", "alice: Coffee?", "bob: Bye"] and out.log == ["yes"], str(out))
	check("offers every option", out.offered[0] == ["0 Yes", "1 Say it again", "2 No"], str(out.offered))
	out = await played("an option with nothing wired", bp, [2])
	check("... ends there", out.said.size() == 1 and out.log == [], str(out))
	out = await played("no answer", bp, [-1])
	check("... takes the last output", out.log == ["none"], str(out))
	check("the lines of an item are written together", body(out.code).contains("\n\t\t\t\tif true:\n\t\t\t\t\t__opts_%d.append({\"id\": 0, \"text\": \"Yes\"})\n\t\t\t\tif true:\n" % menu.id), out.code)
	var lines := []
	for count in [2, 12]:
		var big := blank()
		var bg := play_of(big)
		wire(bg, entry_of(bg), "then", choice(bg, range(count).map(func(i): return "Option %d" % i)))
		out = await played("%d options" % count, big, [count - 1])
		check("... are all offered", out.offered[0].size() == count and out.offered[0][-1] == "%d Option %d" % [count - 1, count - 1])
		lines.append(body(out.code).count("\n"))
	check("each option adds four lines", lines[1] - lines[0] == 40, str(lines))
	done += 1


## A wire into a pin of the group is the value of that item only.
func conditions() -> void:
	var bp := blank()
	var g := play_of(bp)
	var menu := choice(g, ["Pay", "Leave"])
	var rich := add(g, "var_get", {"name": "rich"})
	wire(g, entry_of(g), "then", menu)
	g.wires.append([rich.id, ids(R.describe(rich, bp, g).outs)[0], menu.id, "if_0"])
	var poor: Dictionary = await played("a condition that does not hold", bp, [1])
	check("... hides its option, and the others keep their numbers", poor.offered == [["1 Leave"]], str(poor.offered))
	var out: Dictionary = await played("a condition that holds", bp, [1], [], true)
	check("... shows it", out.offered == [["0 Pay", "1 Leave"]], str(out.offered))
	done += 1


## The outputs are written before the first @exec, so what follows can read them.
func order() -> void:
	var bp := blank()
	var g := play_of(bp)
	var menu := choice(g, ["a", "b"])
	var tell := note(g, "x", ["x"])
	var late := say(g, "later")
	var after := note(g, "y * 10", ["y"])
	wire(g, entry_of(g), "then", menu)
	wire(g, menu, "opt_1", tell)
	wire(g, menu, "pick", tell, "x_x")
	wire(g, tell, "then", late)
	wire(g, late, "then", after)
	wire(g, menu, "pick", after, "x_y")
	var out: Dictionary = await played("an output read in a branch, and in a later beat", bp, [1])
	check("... has its value in both", out.log == [1, 10], str(out))
	done += 1


## Nodes with several ways on and no beats.
func branches() -> void:
	var bp := blank()
	var g := play_of(bp)
	var ask := add(g, "tpl", {"id": "talk:ask_mood"})
	var good := note(g, "[\"good\", x]", ["x"])
	var again := add(g, "tpl", {"id": "talk:ask_mood"})
	var bad := note(g, "[\"bad\", x, y]", ["x", "y"])
	wire(g, entry_of(g), "then", ask)
	wire(g, ask, "good", good)
	wire(g, ask, "mood", good, "x_x")
	wire(g, ask, "bad", again)
	wire(g, again, "bad", bad)
	wire(g, ask, "mood", bad, "x_x")
	wire(g, again, "mood", bad, "x_y")
	var out: Dictionary = await played("one way", bp, [], [4])
	check("... runs only that way", out.log == [["good", 4]], str(out))
	out = await played("the other way, twice", bp, [], [-1, -2])
	check("... with the values of both nodes", out.log == [["bad", -1, -2]], str(out))
	check("an output with nothing wired is a pass", body(out.code).contains("> 0:\n\t\t\tpass\n"), out.code)
	bp["trace"] = true
	out = await played("Show Flow", bp, [], [4])
	check("... changes nothing", out.log == [["good", 4]], str(out))
	done += 1


## An @exec in a loop of the kit's own lines, and one after it.
func loops() -> void:
	var bp := blank()
	var g := play_of(bp)
	var each := add(g, "tpl", {"id": "talk:each_guest"})
	var name_it := note(g, "x", ["x"])
	wire(g, entry_of(g), "then", each)
	wire(g, each, "body", name_it)
	wire(g, each, "guest", name_it, "x_x")
	wire(g, each, "then", note(g, "\"done\""))
	var out: Dictionary = await played("a loop", bp)
	check("... runs its body each time, then goes on", out.log == ["Ann", "Bo", "Cy", "done"], str(out))
	check("the last output at the start of a line goes on at the same depth", body(out.code).ends_with("\n\tlog.append(\"done\")"), out.code)
	wire(g, name_it, "then", add(g, "loop_break"))
	out = await played("a Break in it", bp)
	check("... leaves the loop", out.log == ["Ann", "done"], str(out))
	done += 1


## A beat can't be reached from an output that has more of the node's lines to come.
func in_loops() -> void:
	var bp := blank()
	var g := play_of(bp)
	var each := add(g, "tpl", {"id": "talk:each_guest"})
	var line := say(g, "hi")
	wire(g, entry_of(g), "then", each)
	wire(g, each, "body", line)
	var errors: Array = compiled(bp)[1]
	check("a beat in a loop's body is refused", errors.size() == 1 and int(errors[0].n) == int(line.id) and String(errors[0].m).contains("For Each Guest"), str(errors))
	g.wires.pop_back()
	wire(g, each, "then", line)
	var out: Dictionary = await played("a beat after the loop", bp)
	check("... is fine", out.said == ["alice: hi"], str(out))
	bp = blank()
	g = play_of(bp)
	var ask := add(g, "tpl", {"id": "talk:ask_mood"})
	wire(g, entry_of(g), "then", ask)
	wire(g, ask, "good", say(g, "great"))
	wire(g, ask, "bad", say(g, "oh"))
	out = await played("a beat behind each of two branches", bp, [], [1])
	check("... is fine too", out.said == ["alice: great"], str(out))
	done += 1


## Texts reach the game as they were typed.
func texts() -> void:
	for text in ["two\nlines", "a \"quote\" and a \\ and a tab\t.", "You have {id} coins, {text} {beat}", "{0} {i} {n}", "}{", "ünï — 漢字", "@exec none"]:
		var bp := blank()
		var g := play_of(bp)
		var line := say(g, text)
		var menu := choice(g, [text])
		wire(g, entry_of(g), "then", line)
		wire(g, line, "then", menu)
		var out: Dictionary = await played(var_to_str(text).replace("\n", "\\n"), bp)
		check("... arrives unchanged", out.said == ["alice: " + text] and out.offered == [["0 " + text]], str(out))
	var fb := blank()
	var fg := play_of(fb)
	var fmt := add(fg, "format", {"text": "one {a}\ntwo"}, {"f_a": "1"})
	var tell := note(fg, "x", ["x"])
	wire(fg, entry_of(fg), "then", tell)
	wire(fg, fmt, "ret", tell, "x_x")
	var got: Dictionary = await played("Format String over two lines", fb)
	check("... works", got.log == ["one 1\ntwo"], str(got))
	done += 1


## Rows of a Data Table: a name the table does not have is an error on the node.
func rows() -> void:
	var bp := blank()
	var g := play_of(bp)
	var line := say(g, "hi", "carol")
	wire(g, entry_of(g), "then", line)
	var out := compiled(bp)
	check("a row that is not there is an error", out[1].size() == 1 and int(out[1][0].n) == int(line.id) and String(out[1][0].m).contains("no row 'carol'"), str(out[1]))
	load(CAST).add_row(&"carol")
	check("... and none once the table has it", compiled(bp)[1].is_empty())
	load(CAST).rename_row(&"carol", &"caroline")
	check("... and again when the row is renamed", compiled(bp)[1].size() == 1)
	line.d.erase("who")
	check("no row picked is no error", compiled(bp)[1].is_empty(), str(compiled(bp)[1]))
	line.d["who"] = "&\"al\" + \"ice\""
	check("an expression is left alone", compiled(bp)[1].is_empty(), str(compiled(bp)[1]))
	line.d["who"] = "&\"carol\""
	var pick := add(g, "const", {"expr": "&\"anyone\"", "t": "StringName", "label": "x"})
	g.wires.append([pick.id, ids(R.describe(pick, bp, g).outs)[0], line.id, "who"])
	check("a wired pin is not checked", compiled(bp)[1].is_empty(), str(compiled(bp)[1]))
	done += 1


## The three places a table can come from: a path, a project setting, another pin of the node.
func row_sources() -> void:
	make_table(TMP + "/other.tres", ["x"])
	var t := {"title": "T", "ins": [["table", "Table", "Resource", ""], ["a", "A", "String", "", "row:kit_v2_test/table"], ["b", "B", "StringName", "", "row:table"]], "outs": [], "lines": ["log.append([{a}, {b}])"]}
	var bp := blank()
	var g := play_of(bp)
	var n := add(g, "tpl", {"t": t}, {"a": "\"nobody\"", "b": "&\"y\""})
	wire(g, entry_of(g), "then", n)
	var out := compiled(bp)
	check("a table that is not known is not checked", out[1].is_empty() and out[2].is_empty(), str(out[1] + out[2]))
	ProjectSettings.set_setting("kit_v2_test/table", CAST)
	n.d["table"] = "preload(\"%s\")" % (TMP + "/other.tres")
	out = compiled(bp)
	check("a setting and a pin say where the table is", out[1].size() == 2 and String(out[1][0].m).contains("'nobody'") and String(out[1][1].m).contains("other.tres has no row 'y'"), str(out[1]))
	ProjectSettings.set_setting("kit_v2_test/table", TMP + "/gone.tres")
	n.d["b"] = "&\"x\""
	out = compiled(bp)
	check("a table that is not at its path is a warning", out[1].is_empty() and out[2].size() == 1 and str(out[2]).contains("no Data Table at"), str(out[1] + out[2]))
	ProjectSettings.set_setting("kit_v2_test/table", null)
	done += 1


## The checker: [what is wrong, a template, words its message has].
func checker() -> void:
	var one := {"min": 1, "label": "Add", "ins": [["a_{i}", "A", "int", "0"]]}
	var two := {"exec_outs": [["o_{i}", "O"]]}
	var bad := [
		["a beat that does not wait", {"beat": true, "lines": ["pass"]}, "latent"],
		["a pure node with ways on", {"pure": true, "outs": [["r", "R", "int"]], "exprs": {"r": "1"}, "exec_outs": [["a", "A"]]}, "pure"],
		["an output nothing runs", {"exec_outs": [["a", "A"], ["b", "B"]], "lines": ["@exec a"]}, "nothing runs the execution output 'b'"],
		["an @exec of nothing", {"exec_outs": [["a", "A"]], "lines": ["@exec a", "@exec c"]}, "no execution output with that id"],
		["an @exec without exec_outs", {"lines": ["@exec then"]}, "no execution output with that id"],
		["an @exec without a pin", {"exec_outs": [["a", "A"]], "lines": ["@exec a", "@exec"]}, "nothing after it"],
		["an @exec in a function", {"exec_outs": [["a", "A"]], "lines": ["var f := func():", "\t@exec a"]}, "function of its own"],
		["{i} outside @each", {"repeat": one, "lines": ["print({a_{i}})"]}, "only for lines that start with @each"],
		["@each without a group", {"lines": ["@each pass"]}, "no 'repeat'"],
		["a group without {i}", {"repeat": {"ins": [["a", "A", "int"]]}, "lines": ["pass"]}, "needs {i}"],
		["a group without pins", {"repeat": {"min": 1}, "lines": ["pass"]}, "no pins"],
		["a group with an unknown key", {"repeat": {"max": 3, "ins": [["a_{i}", "A", "int"]]}, "lines": ["pass"]}, "unknown key 'max'"],
		["a 'min' that is no number", {"repeat": {"min": "1", "ins": [["a_{i}", "A", "int"]]}, "lines": ["pass"]}, "'min'"],
		["a group output nothing runs", {"repeat": two, "lines": ["pass"]}, "nothing runs"],
		["ids that meet later", {"ins": [["a_3", "A", "int"]], "repeat": one, "lines": ["pass"]}, "two pins with the id 'a_3'"],
		["an output with an input's id", {"ins": [["a", "A", "int"]], "exec_outs": [["a", "A"]], "lines": ["@exec a"]}, "another pin"],
		["a block that can be empty", {"repeat": {"min": 0, "exec_outs": [["o_{i}", "O"]]}, "lines": ["match 1:", "@each \t{i}:", "@each \t\t@exec o_{i}"]}, "nothing in it"],
		["a pin called beat on a beat", {"beat": true, "latent": true, "ins": [["beat", "B", "int"]], "lines": ["await x"]}, "'beat'"],
		["{beat} on another node", {"lines": ["print({beat})"]}, "{beat}"],
		["a colour that is none", {"color": "purplish", "lines": ["pass"]}, "colour"],
		["a preview of a pin that is not there", {"preview": "{nope}", "lines": ["pass"]}, "{nope}"],
		["several lines of a number", {"ins": [["a", "A", "int", "0", "multiline"]], "lines": ["pass"]}, "String pins"],
		["rows for a number", {"ins": [["a", "A", "int", "0", "row:res://x.tres"]], "lines": ["pass"]}, "StringName and String"],
		["rows of nowhere", {"ins": [["a", "A", "String", "", "row:tabel"]], "lines": ["pass"]}, "names no table"],
		["an unknown way to edit", {"ins": [["a", "A", "String", "", "big"]], "lines": ["pass"]}, "not a way to edit"],
	]
	for b in bad:
		var t: Dictionary = b[1].duplicate(true)
		t["title"] = "T"
		var api := KitApi.new("x", "X", "", 2)
		var out: Dictionary = api.check(t, "x")
		check(b[0], out.is_empty() and api._problems.any(func(p): return String(p.problem).contains(b[2])), str(api._problems))
	for b in [["color", "#fff"], ["preview", "x"], ["beat", true], ["exec_outs", []], ["repeat", one]]:
		var api := KitApi.new("x", "X", "", 1)
		check("a kit API 1 kit is told '%s' is newer" % b[0], api.check({"title": "T", "lines": ["pass"], b[0]: b[1]}, "x").is_empty() and str(api._problems).contains("needs kit API 2"), str(api._problems))
	var old := KitApi.new("x", "X", "", 1)
	check("... and that a pin has four parts", old.check({"title": "T", "ins": [["a", "A", "String", "", "multiline"]], "lines": ["pass"]}, "x").is_empty() and str(old._problems).contains("[id, label, type, default]"), str(old._problems))
	done += 1


## The kit of tests/fake_kit says KIT_API := 1. Its code, and that of the same kit saying 2.
func old_kits() -> void:
	# (what the version before kit API 2 wrote for this graph)
	var expect := "func play() -> void:\n\t(get_parent()).heal(10)\n\tif (get_parent()).hp > 0:\n\t\tawait (get_parent()).died\n\tlog.append(((get_parent()).hp > 0))"
	var texts := []
	for id in ["heal", "is_alive", "wait_until_dead"]:
		var t: Dictionary = R.templates["health:" + id]
		texts.append(var_to_str(t))
		check("%s has none of the new keys" % id, not t.has("exec_outs") and not t.has("repeat") and not t.has("beat"))
	var bp := blank()
	var g := play_of(bp)
	var who := add(g, "expr", {"code": "get_parent()", "ins": []})
	var heal := add(g, "tpl", {"id": "health:heal"})
	var wait := add(g, "tpl", {"id": "health:wait_until_dead"})
	var alive := add(g, "tpl", {"id": "health:is_alive"})
	var tell := note(g, "x", ["x"])
	wire(g, entry_of(g), "then", heal)
	wire(g, heal, "then", wait)
	wire(g, wait, "then", tell)
	wire(g, alive, "ret", tell, "x_x")
	for n in [heal, wait, alive]:
		g.wires.append([who.id, ids(R.describe(who, bp, g).outs)[0], n.id, "target"])
	var out := compiled(bp)
	check("a kit API 1 kit gives the code it always gave", out[1].is_empty() and body(out[0]) == expect, "%s\n%s" % [out[1], body(out[0])])
	var src := FileAccess.get_file_as_string("res://tests/fake_kit/health/schematic_kit.gd")
	check("(the kit says 1)", src.contains("const KIT_API := 1"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP + "/kits/health"))
	var f := FileAccess.open(TMP + "/kits/health/schematic_kit.gd", FileAccess.WRITE)
	f.store_string(src.replace("const KIT_API := 1", "const KIT_API := 2"))
	f.close()
	Kits.set_kit_roots(PackedStringArray([TMP + "/kits"]))
	R.reload_kits()
	check("the same kit saying 2 loads the same nodes", ["heal", "is_alive", "wait_until_dead"].map(func(id): return var_to_str(R.templates["health:" + id])) == texts, str(R.kit_problems))
	check("... and gives the same code", compiled(bp)[0] == out[0])
	for p in ["/kits/health/schematic_kit.gd", "/kits/health", "/kits"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP + p))
	done += 1
