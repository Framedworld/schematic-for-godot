extends SceneTree
## Say and Choice (DIALOGUE in sc_compiler.gd): conversations are compiled, loaded and run with a box that writes down
## what it is given. Checks the code itself (plain lines, what follows a choice written once, `while` for a wire back,
## a loop of beats only where nothing else will do), every way through each conversation, and that the converter
## reads the code back as the same nodes.
## Files this test needs are written under res://tests/tmp/ (git-ignored) and removed at the end.
## Run: godot --headless --path . --script res://tests/test_dialogue.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const Importer := preload("res://addons/schematic/core/sc_importer.gd")
const Sync := preload("res://addons/schematic/core/sc_sync.gd")
const Starters := preload("res://addons/schematic/core/sc_starters.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")

const SECTIONS := ["straight", "branches", "early_ends", "hidden_options", "loops", "tangles", "names", "events", "own_box", "values", "calls",
	"random_graphs", "back_to_nodes", "hand_edits", "starter"]
var fails := 0
var done := 0


class Box extends Node:
	var log := []
	var answers := []

	func say(who: String, text: String) -> void:
		log.append("%s: %s" % [who, text])

	func choose(options: Array) -> int:
		log.append("? " + "/".join(options))
		return int(answers.pop_front()) if not answers.is_empty() else -1


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", label, detail if not ok else ""])
	if not ok:
		fails += 1


func same(label: String, got: Variant, want: Variant) -> void:
	check(label, got == want, "\n    got  %s\n    want %s" % [got, want])


func _init() -> void:
	run()


func run() -> void:
	await process_frame
	T.refresh_globals()
	R.ensure_api()
	for section in SECTIONS:
		print("==== %s ====" % section)
		await call(section)
	check("every section ran to its end", done == SECTIONS.size(), "%d of %d" % [done, SECTIONS.size()])
	print("DIALOGUE FAILS: ", fails)
	quit(1 if fails else 0)


# ================================================================ building

func blank() -> Dictionary:
	var bp := Model.new_schematic("Node", "")
	bp.graphs[0].nodes.clear()
	bp.graphs[0].wires.clear()
	bp.variables.append({"name": "rich", "type": "bool", "default": "false"})
	bp.variables.append({"name": "log", "type": "Array", "default": "[]"})
	Model.new_graph(bp, "talk", "function")["latent"] = true
	return bp


func talk_of(bp: Dictionary) -> Dictionary:
	return Model.graph_named(bp, "talk")


func entry_of(g: Dictionary) -> Dictionary:
	return g.nodes.filter(func(n): return n.kind == "fn_entry")[0]


func add(g: Dictionary, kind: String, p := {}, d := {}) -> Dictionary:
	var n := Model.add_node(g, kind, Vector2.ZERO, p)
	n.d = d
	return n


func say(g: Dictionary, text: String, beat := "") -> Dictionary:
	var p := {"id": "say"}
	if beat != "":
		p["beat"] = beat
	return add(g, "tpl", p, {"who": "\"Al\"", "text": T.text_literal(text)})


func choice(g: Dictionary, texts: Array, beat := "") -> Dictionary:
	var p := {"id": "choice", "n": texts.size()}
	if beat != "":
		p["beat"] = beat
	var d := {}
	for i in texts.size():
		d["text_%d" % i] = T.text_literal(texts[i])
	return add(g, "tpl", p, d)


## log.append(<expression>): a step that is not dialogue.
func note(g: Dictionary, code: String) -> Dictionary:
	return add(g, "code", {"code": "log.append(%s)" % code, "ins": []})


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into := "exec") -> void:
	g.wires.append([a.id, out, b.id, into])


func compiled(bp: Dictionary) -> Array:
	var c := Compiler.new()
	var code := c.compile(bp.duplicate(true))
	return [code, c.errors.filter(func(e): return not e.w), c.errors.filter(func(e): return e.w)]


## The lines of a function, without its header.
func body(code: String, fn := "talk") -> String:
	var out := PackedStringArray()
	var on := false
	for l in code.split("\n"):
		if l.begins_with("func %s(" % fn):
			on = true
		elif on and l != "" and not l.begins_with("\t"):
			break
		elif on:
			out.append(l)
	return "\n".join(out).strip_edges(false, true)


## Loads the code and runs `fn`, giving the box these answers. Returns what was said and offered.
func play(code: String, answers := [], args := [], setup := {}, fn := "talk") -> Array:
	var script := GDScript.new()
	script.source_code = code
	if script.reload() != OK:
		return ["(does not load)"]
	var box := Box.new()
	box.answers = answers.duplicate()
	box.add_to_group("dialogue_box")
	root.add_child(box)
	var node: Node = script.new()
	for k in setup:
		node.set(k, setup[k])
	root.add_child(node)
	await node.callv(fn, args)
	var out := box.log
	for l in node.get("log"):
		out.append("* %s" % l)
	node.free()
	box.free()
	return out


func shown(label: String, bp: Dictionary) -> String:
	var r := compiled(bp)
	check(label + ": compiles", r[1].is_empty() and r[2].is_empty(), str(r[1] + r[2]) + "\n" + r[0])
	return r[0]


# ================================================================ sections

func straight() -> void:
	var bp := blank()
	var g := talk_of(bp)
	var a := say(g, "Hello {id}, \"you\".\nSit down.")
	var b := say(g, "Bye")
	wire(g, entry_of(g), "then", a)
	wire(g, a, "then", b)
	var code := shown("two lines", bp)
	same("they are two lines of code", body(code), "\tawait dialogue_box().say(\"Al\", \"Hello {id}, \\\"you\\\".\\nSit down.\")\n\tawait dialogue_box().say(\"Al\", \"Bye\")")
	check("and one small function", code.count("func dialogue_box() -> Node:\n\treturn get_tree().get_first_node_in_group(&\"dialogue_box\")") == 1, code)
	check("nothing of Schematic is needed to run it", not code.contains("addons/"), code)
	same("they run", await play(code), ["Al: Hello {id}, \"you\".\nSit down.", "Al: Bye"])
	bp["trace"] = true
	var traced := shown("with Show Flow on", bp)
	same("they run with Show Flow on", (await play(traced)).size(), 2)
	done += 1


func branches() -> void:
	# two answers that come together again
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["Yes", "No"])
	var a := say(g, "Good")
	var b := say(g, "Shame")
	var bye := say(g, "Bye")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", a)
	wire(g, c, "pick_1", b)
	wire(g, a, "then", bye)
	wire(g, b, "then", bye)
	var code := shown("a choice", bp)
	same("what follows both answers is written once, after them", body(code), "\n".join([
		"\tmatch await dialogue_box().choose([\"Yes\", \"No\"]):", "\t\t0:", "\t\t\tawait dialogue_box().say(\"Al\", \"Good\")",
		"\t\t1:", "\t\t\tawait dialogue_box().say(\"Al\", \"Shame\")", "\t\t_:", "\t\t\treturn", "\tawait dialogue_box().say(\"Al\", \"Bye\")"]))
	same("first answer", await play(code, [0]), ["? Yes/No", "Al: Good", "Al: Bye"])
	same("second answer", await play(code, [1]), ["? Yes/No", "Al: Shame", "Al: Bye"])
	same("no answer ends it", await play(code, [-1]), ["? Yes/No"])
	check("the graph itself is not changed", g.nodes.size() == 6 and g.wires.size() == 5, str(g.nodes.size()))
	bp["trace"] = true
	var traced := shown("with Show Flow on", bp)
	check("the choice is reported once", traced.count("__sc_trace(%d, %d" % [g.id, c.id]) == 1, body(traced))
	same("and it runs", await play(traced, [1]), ["? Yes/No", "Al: Shame", "Al: Bye"])
	bp.erase("trace")
	wire(g, c, "none", a)
	same("a way for no answer", await play(shown("none wired", bp), [-1]), ["? Yes/No", "Al: Good", "Al: Bye"])

	# one after another, with a Branch, and one inside another
	bp = blank()
	g = talk_of(bp)
	var from := entry_of(g)
	var pin := "then"
	for i in 8:
		var q := choice(g, ["a%d" % i, "b%d" % i, "c%d" % i])
		var next := say(g, "next %d" % i)
		wire(g, from, pin, q)
		for k in 3:
			var line := say(g, "%d.%d" % [i, k])
			wire(g, q, "pick_%d" % k, line)
			wire(g, line, "then", next)
		from = next
	code = shown("eight choices in a row", bp)
	check("the code grows with the nodes, not with the ways through", code.split("\n").size() < 110, str(code.split("\n").size()))
	check("without a loop", not code.contains("while"), code)
	same("all eight are asked", (await play(code, [0, 1, 2, 0, 1, 2, 0, 1])).size(), 24)

	bp = blank()
	g = talk_of(bp)
	var outer := choice(g, ["Buy", "Leave"])
	var inner := choice(g, ["Red", "Blue"])
	var red := say(g, "Red it is")
	var blue := say(g, "Blue it is")
	var pay := say(g, "Pay here")
	var pity := say(g, "Pity")
	var end := say(g, "Bye")
	wire(g, entry_of(g), "then", outer)
	wire(g, outer, "pick_0", inner)
	wire(g, inner, "pick_0", red)
	wire(g, inner, "pick_1", blue)
	wire(g, red, "then", pay)
	wire(g, blue, "then", pay)
	wire(g, pay, "then", end)
	wire(g, outer, "pick_1", pity)
	wire(g, pity, "then", end)
	code = shown("a choice in a choice", bp)
	same("in, then out", await play(code, [0, 1]), ["? Buy/Leave", "? Red/Blue", "Al: Blue it is", "Al: Pay here", "Al: Bye"])
	same("straight out", await play(code, [1]), ["? Buy/Leave", "Al: Pity", "Al: Bye"])
	same("no answer inside ends it", await play(code, [0, -1]), ["? Buy/Leave", "? Red/Blue"])
	check("each line is written once", code.count("Bye") == 1 and code.count("Pay here") == 1, code)

	bp = blank()
	g = talk_of(bp)
	var br := add(g, "branch")
	var get_rich := add(g, "var_get", {"name": "rich"})
	var yes := say(g, "Sir!")
	var no := say(g, "You!")
	end = say(g, "Welcome")
	wire(g, entry_of(g), "then", br)
	wire(g, get_rich, "value", br, "cond")
	wire(g, br, "true", yes)
	wire(g, br, "false", no)
	wire(g, yes, "then", end)
	wire(g, no, "then", end)
	code = shown("a Branch", bp)
	same("is an if and an else", body(code), "\n".join(["\tif rich:", "\t\tawait dialogue_box().say(\"Al\", \"Sir!\")", "\telse:",
		"\t\tawait dialogue_box().say(\"Al\", \"You!\")", "\tawait dialogue_box().say(\"Al\", \"Welcome\")"]))
	done += 1


func early_ends() -> void:
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["A", "B", "Go"])
	var a := say(g, "a")
	var b := say(g, "b")
	var go := say(g, "go")
	var j := say(g, "end")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", a)
	wire(g, c, "pick_1", b)
	wire(g, c, "pick_2", go)
	wire(g, a, "then", j)
	wire(g, b, "then", j)
	var code := shown("one answer ends the talk", bp)
	check("with a return", not code.contains("while") and code.contains("\"go\")\n\t\t\treturn"), code)
	same("it ends there", await play(code, [2]), ["? A/B/Go", "Al: go"])
	same("the others go on", await play(code, [1]), ["? A/B/Go", "Al: b", "Al: end"])
	# in a function that gives something back a bare return won't do
	g.outputs = [["ok", "bool"]]
	code = shown("in a function with an output", bp)
	same("it still ends there", await play(code, [2]), ["? A/B/Go", "Al: go"])
	same("and the others go on", await play(code, [0]), ["? A/B/Go", "Al: a", "Al: end"])
	done += 1


func hidden_options() -> void:
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["Pay", "Run", "Never"])
	c.d["show_2"] = "false"
	var get_rich := add(g, "var_get", {"name": "rich"})
	wire(g, get_rich, "value", c, "show_0")
	var a := say(g, "Thanks")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", a)
	var code := shown("options with a condition", bp)
	check("the condition is in the list", code.contains("choose([\"Pay\" if rich else \"\", \"Run\", \"Never\" if false else \"\"])"), code)
	same("an option left out is empty", await play(code, [1]), ["? /Run/"])
	same("shown, it keeps its number", await play(code, [0], [], {"rich": true}), ["? Pay/Run/", "Al: Thanks"])
	done += 1


func loops() -> void:
	# ask again until "Bye"
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["Name?", "Bye"])
	var a := say(g, "Al")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", a)
	wire(g, a, "then", c)
	var code := shown("a wire back", bp)
	check("is a while loop", code.contains("while ") and not code.contains("__beat"), code)
	same("it asks again", await play(code, [0, 0, 1]), ["? Name?/Bye", "Al: Al", "? Name?/Bye", "Al: Al", "? Name?/Bye"])
	# several answers that come together, then back to the question
	var b := say(g, "Here")
	c.p.n = 3
	c.d["text_2"] = "\"Where?\""
	g.wires.pop_back()
	var more := say(g, "What else?")
	var bye := say(g, "Bye!")
	wire(g, c, "pick_2", b)
	wire(g, c, "pick_1", bye)
	wire(g, a, "then", more)
	wire(g, b, "then", more)
	wire(g, more, "then", c)
	code = shown("a hub", bp)
	check("each line is written once, without beats", code.count("What else?") == 1 and not code.contains("__beat"), code)
	same("a hub runs", await play(code, [2, 0, 1]), ["? Name?/Bye/Where?", "Al: Here", "Al: What else?", "? Name?/Bye/Where?", "Al: Al",
		"Al: What else?", "? Name?/Bye/Where?", "Al: Bye!"])
	# lines in a For loop are plain lines
	bp = blank()
	g = talk_of(bp)
	var loop := add(g, "for", {"wait": true}, {"first": "0", "last": "2"})
	var in_loop := say(g, "again")
	wire(g, entry_of(g), "then", loop)
	wire(g, loop, "body", in_loop)
	wire(g, loop, "completed", say(g, "done"))
	code = shown("in a For loop", bp)
	same("they run in order", await play(code), ["Al: again", "Al: again", "Al: again", "Al: done"])
	done += 1


func tangles() -> void:
	# a -> x, b -> y, and x also goes on into y's line: no block of code can say that
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["A", "B", "C"])
	var c2 := choice(g, ["To y", "To z"])
	var y := say(g, "y")
	var z := say(g, "z")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", c2)
	wire(g, c, "pick_1", y)
	wire(g, c, "pick_2", z)
	wire(g, c2, "pick_0", y)
	wire(g, c2, "pick_1", z)
	wire(g, z, "then", c)
	var code := shown("a tangle", bp)
	check("is a loop of beats, with each line once", code.contains("__beat") and code.count("\"y\")") == 1 and code.count("\"z\")") == 1, code)
	check("with a beat only where ways meet", code.count("__beat = \"\"") == 1 and not code.contains("\"n%d\":" % c2.id), code)
	same("it runs", await play(code, [0, 1, 1]), ["? A/B/C", "? To y/To z", "Al: z", "? A/B/C", "Al: y"])
	# the ways of a tangle meet in a step that is not dialogue
	bp = blank()
	g = talk_of(bp)
	var from := entry_of(g)
	var pin := "then"
	for i in 7:
		var q := choice(g, ["a", "b", "c"])
		var q2 := choice(g, ["d", "e"])
		var meet := note(g, str(i))
		var skip := say(g, "skip %d" % i)
		var next := say(g, "next %d" % i)
		wire(g, from, pin, q)
		wire(g, q, "pick_0", meet)
		wire(g, q, "pick_1", q2)
		wire(g, q, "pick_2", skip)
		wire(g, q2, "pick_0", meet)
		wire(g, q2, "pick_1", skip)
		wire(g, meet, "then", next)
		wire(g, skip, "then", next)
		from = next
	code = shown("seven tangles in a row", bp)
	check("do not grow with the ways through", code.split("\n").size() < 260, str(code.split("\n").size()))
	same("they run", (await play(code, [0, 1, 0, 1, 1, 2, 2, 0, 0])).filter(func(l): return l.begins_with("*")).size(), 4)
	done += 1


func names() -> void:
	# lines started by name, no wire leading to them
	var bp := blank()
	var g := talk_of(bp)
	g.inputs = [["start_beat", "String"]]
	var hello := say(g, "Hello", "hello")
	var more := say(g, "More")
	var order := choice(g, ["Tea", "Coffee"], "order")
	var tea := say(g, "Tea!")
	var coffee := say(g, "Coffee!")
	var enjoy := say(g, "Enjoy")
	wire(g, hello, "then", more)
	wire(g, order, "pick_0", tea)
	wire(g, order, "pick_1", coffee)
	wire(g, tea, "then", enjoy)
	wire(g, coffee, "then", enjoy)
	var code := shown("named lines", bp)
	same("a line by name", await play(code, [], ["hello"]), ["Al: Hello", "Al: More"])
	same("a choice by name", await play(code, [1], ["order"]), ["? Tea/Coffee", "Al: Coffee!", "Al: Enjoy"])
	same("nothing without a name", await play(code, [], [""]), [])
	# a name inside the branches: started there, it goes on to the end
	tea.p["beat"] = "tea"
	code = shown("a name inside a branch", bp)
	same("started inside a branch", await play(code, [], ["tea"]), ["Al: Tea!", "Al: Enjoy"])
	same("and reached by the choice", await play(code, [0], ["order"]), ["? Tea/Coffee", "Al: Tea!", "Al: Enjoy"])
	# mistakes
	coffee.p["beat"] = "tea"
	check("two of one name is an error", compiled(bp)[1].any(func(e): return e.n == coffee.id and e.m.contains("already named")), str(compiled(bp)[1]))
	for n in [hello, order, tea, coffee]:
		n.p.erase("beat")
	check("start_beat without a name is a warning", compiled(bp)[2].any(func(e): return e.m.contains("start_beat")), str(compiled(bp)[2]))
	done += 1


func events() -> void:
	var bp := blank()
	var eg: Dictionary = bp.graphs[0]
	var ev := add(eg, "custom_event", {"name": "greet", "params": []})
	var c := choice(eg, ["A", "B"])
	var a := say(eg, "a")
	var b := say(eg, "b")
	var end := say(eg, "end")
	wire(eg, ev, "then", c)
	wire(eg, c, "pick_0", a)
	wire(eg, c, "pick_1", b)
	wire(eg, a, "then", end)
	wire(eg, b, "then", end)
	var code := shown("a talk in the event graph", bp)
	same("runs", await play(code, [1], [], {}, "greet"), ["? A/B", "Al: b", "Al: end"])
	check("is written once", code.count("\"end\"") == 1, code)
	a.p["beat"] = "x"
	check("a Beat Name there is a warning", compiled(bp)[2].any(func(e): return e.n == a.id), str(compiled(bp)[2]))
	done += 1


func own_box() -> void:
	var bp := blank()
	var g := talk_of(bp)
	wire(g, entry_of(g), "then", say(g, "hi"))
	var own := Model.new_graph(bp, "dialogue_box", "function")
	own.outputs = [["box", "Node"]]
	var get_box := add(own, "tpl", {"id": "get_first_node_in_group"}, {"group": "&\"dialogue_box\""})
	var ret: Dictionary = own.nodes.filter(func(n): return n.kind == "fn_return")[0]
	wire(own, entry_of(own), "then", ret)
	wire(own, get_box, "ret", ret, "r_box")
	var code := shown("a function of one's own called dialogue_box", bp)
	check("is the only one", code.count("func dialogue_box(") == 1, code)
	same("and is used", await play(code), ["Al: hi"])
	done += 1


func values() -> void:
	# a value made in one branch and read after the branches
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["A", "B"])
	var a := add(g, "var_set", {"name": "rich"}, {"value": "true"})
	var b := say(g, "b")
	var fmt := add(g, "format", {"text": "Rich: {r}"})
	var get_rich := add(g, "var_get", {"name": "rich"})
	var end := say(g, "")
	wire(g, get_rich, "value", fmt, "f_r")
	wire(g, fmt, "ret", end, "text")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", a)
	wire(g, c, "pick_1", b)
	wire(g, a, "then", end)
	wire(g, b, "then", end)
	var code := shown("a text with a value in it", bp)
	same("shows the value", await play(code, [0]), ["? A/B", "Al: Rich: true"])
	done += 1


## A function with a conversation in it needs nothing set on it, and is waited for by the one that calls it.
func calls() -> void:
	var bp := blank()
	var g := talk_of(bp)
	g.erase("latent")
	g.outputs = [["bought", "bool"]]
	var c := choice(g, ["Buy", "No"])
	var yes := add(g, "fn_return", {}, {"r_bought": "true"})
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", yes)
	var eg: Dictionary = bp.graphs[0]
	var ev := add(eg, "custom_event", {"name": "greet", "params": []})
	var call_talk := add(eg, "call_self", R.schematic_actions(bp, eg).filter(func(a): return a.k == "call_self" and a.p.fn == "talk")[0].p.duplicate())
	var put := add(eg, "var_set", {"name": "rich"})
	var after := say(eg, "after")
	wire(eg, ev, "then", call_talk)
	wire(eg, call_talk, "then", put)
	wire(eg, call_talk, "r_bought", put, "value")
	wire(eg, put, "then", after)
	var code := shown("a call of a talk", bp)
	check("waits for it", body(code, "greet").contains("rich = await talk()"), code)
	same("so what follows comes after", await play(code, [0], [], {}, "greet"), ["? Buy/No", "Al: after"])
	call_talk.p.erase("await")
	check("using its answer without waiting is an error", compiled(bp)[1].any(func(e): return e.n == call_talk.id and e.m.contains("Wait Until Done")), str(compiled(bp)[1]))
	eg.wires.remove_at(2)
	code = shown("without waiting for it", bp)
	same("it still runs", await play(code, [0], [], {}, "greet"), ["? Buy/No", "Al: after"])
	done += 1


## Conversations wired at random: played by walking the graph and by running the code, both must say the same.
func random_graphs() -> void:
	var rng := RandomNumberGenerator.new()
	var bad := 0
	var shapes := {"plain": 0, "while": 0, "beats": 0}
	for seed_no in 400:
		rng.seed = seed_no
		var bp := blank()
		var g := talk_of(bp)
		var count := rng.randi_range(3, 14)
		var made := []
		for i in count:
			match rng.randi_range(0, 5):
				0, 1, 2: made.append(say(g, "s%d" % i))
				3, 4: made.append(choice(g, range(rng.randi_range(2, 3)).map(func(k): return "%d.%d" % [i, k])))
				5: made.append(note(g, "\"n%d\"" % i))
		var backwards := rng.randf() < 0.5
		wire(g, entry_of(g), "then", made[0])
		for i in count:
			var pins := range(int(made[i].p.n)).map(func(k): return "pick_%d" % k) if made[i].p.get("id", "") == "choice" else ["then"]
			if pins.size() > 1 and rng.randf() < 0.2:
				pins.append("none")
			for pin in pins:
				var to := rng.randi_range(0 if backwards and rng.randf() < 0.25 and pins.size() > 1 else i + 1, mini(count, i + 4))
				if to < count:
					wire(g, made[i], pin, made[to])
		var r := compiled(bp)
		if not r[1].is_empty():
			bad += 1
			print("    seed %d: %s" % [seed_no, r[1]])
			continue
		shapes["beats" if r[0].contains("__beat") else ("while" if r[0].contains("while ") else "plain")] += 1
		for k in 4:
			var answers := []
			for i in 12:
				answers.append(rng.randi_range(-1 if i > 6 else 0, 2))
			var want := walk(g, answers)
			var got: Array = await play(r[0], answers)
			if got != want:
				bad += 1
				print("    seed %d, answers %s\n      got  %s\n      want %s\n%s" % [seed_no, answers, got, want, body(r[0]) if bad < 3 else ""])
				break
	print("    shapes: ", shapes)
	same("400 random conversations run as they are wired", bad, 0)
	check("all three kinds of code came up", shapes.values().min() > 10, str(shapes))
	done += 1


func walk(g: Dictionary, answers: Array) -> Array:
	var out := []
	var notes := []
	var left := answers.duplicate()
	var next := {}
	for w in g.wires:
		next["%d:%s" % [w[0], w[1]]] = w[2]
	var by_id := {}
	for n in g.nodes:
		by_id[int(n.id)] = n
	var at: int = next["%d:then" % entry_of(g).id]
	while at != -1:
		var n: Dictionary = by_id[at]
		var pin := "then"
		if n.kind == "code":
			notes.append("* " + String(n.p.code).get_slice("\"", 1))
		elif n.p.id == "say":
			out.append("Al: " + T.parse_literal(n.d.text))
		else:
			out.append("? " + "/".join(range(int(n.p.n)).map(func(k): return T.parse_literal(n.d["text_%d" % k]))))
			var pick: int = left.pop_front() if not left.is_empty() else -1
			pin = "pick_%d" % pick if pick >= 0 and pick < int(n.p.n) else "none"
		at = int(next.get("%d:%s" % [at, pin], -1))
	return out + notes


func kinds(g: Dictionary) -> Dictionary:
	var out := {}
	for n in g.nodes:
		var k := String(n.p.get("id", n.kind))
		out[k] = int(out.get(k, 0)) + 1
	return out


func back_to_nodes() -> void:
	var src := "\n".join(["extends Node", "", "var rich := false", "", "", "func talk(price: int) -> void:",
		"\tawait dialogue_box().say(\"Al\", \"That is %d.\" % price)",
		"\tmatch await dialogue_box().choose([\"Pay\" if can_pay(price) else \"\", \"Leave\"]):",
		"\t\t0:", "\t\t\tawait dialogue_box().say(\"Al\", \"Thanks\")", "\t\t1:", "\t\t\tawait dialogue_box().say(\"Al\", \"Pity\")",
		"\t\t_:", "\t\t\treturn", "\tawait dialogue_box().say(\"Al\", \"Bye\")", "", "",
		"func can_pay(price: int) -> bool:", "\treturn rich and price > 0", "", "",
		"func dialogue_box() -> Node:", "\treturn get_tree().get_first_node_in_group(\"dialogue_box\")", ""])
	var made: Dictionary = Importer.new().convert(src)
	var g := talk_of(made.bp)
	same("the lines come back as Say and Choice", [kinds(g).get("say"), kinds(g).get("choice"), kinds(g).get("switch"), kinds(g).get("code")], [4, 1, null, null])
	var code := shown("converted", made.bp)
	same("and are written as they were", body(code), body(src))
	# what a Choice could not write the same stays a Switch
	for other in ["\tmatch await dialogue_box().choose([\"A\", \"B\"]):\n\t\t0:\n\t\t\tprint(1)",
			"\tmatch await dialogue_box().choose([\"A\"]):\n\t\t0:\n\t\t\tprint(1)\n\t\t_:\n\t\t\tpass",
			"\tmatch await dialogue_box().choose(list):\n\t\t0:\n\t\t\tprint(1)",
			"\tvar n: int = await dialogue_box().choose([\"A\", \"B\"])\n\tprint(n)"]:
		var s := "extends Node\n\nvar list := []\n\n\nfunc talk() -> void:\n%s\n\n\nfunc dialogue_box() -> Node:\n\treturn null\n" % other
		var m: Dictionary = Importer.new().convert(s)
		check("no Choice for: " + other.get_slice("\n", 0).strip_edges(), not kinds(talk_of(m.bp)).has("choice"), str(kinds(talk_of(m.bp))))
		check("  the call is still there", body(shown("  converted", m.bp)).contains("await dialogue_box().choose("), "")
	done += 1


func hand_edits() -> void:
	# a graph, its code, an edit in the code, back in the graph
	var bp := blank()
	var g := talk_of(bp)
	var c := choice(g, ["Yes", "No"])
	var a := say(g, "Good")
	var end := say(g, "Bye")
	wire(g, entry_of(g), "then", c)
	wire(g, c, "pick_0", a)
	wire(g, c, "pick_1", end)
	wire(g, a, "then", end)
	var code := shown("before the edit", bp)
	var edited := code.replace("\"Good\")", "\"Good\")\n\t\t\tawait dialogue_box().say(\"Bo\", \"Great\")")
	var r: Dictionary = Sync.new().reimport(bp, edited, {})
	check("the edit is taken in", r.report.refused.is_empty(), str(r.report.refused))
	var after: Dictionary = r.get("bp", {})
	if not after.is_empty():
		same("as one more Say", kinds(talk_of(after)).get("say"), 3)
		same("and the code is the edited code", body(compiled(after)[0]), body(edited))
		check("the box's function is still Schematic's", Model.graph_named(after, "dialogue_box").is_empty(), "")
	done += 1


func starter() -> void:
	var bp := Starters.build("dialogue_box", "")
	check("there is a Dialogue Box starter", not bp.is_empty())
	if bp.is_empty():
		return
	var code := shown("the starter", bp)
	var script := GDScript.new()
	script.source_code = code
	check("it loads", script.reload() == OK, code)
	var box: Node = script.new()
	root.add_child(box)
	await process_frame
	check("it joins the group and starts hidden", box.is_in_group("dialogue_box") and not box.visible)
	var talk := blank()
	var g := talk_of(talk)
	var c := choice(g, ["Yes", "Hidden", "No"])
	c.d["show_1"] = "false"
	var first := say(g, "Coffee?")
	wire(g, entry_of(g), "then", first)
	wire(g, first, "then", c)
	wire(g, c, "pick_2", say(g, "Fine"))
	var talker := GDScript.new()
	talker.source_code = compiled(talk)[0]
	talker.reload()
	var who: Node = talker.new()
	root.add_child(who)
	who.talk()
	await process_frame
	check("it shows the line", box.visible and _texts(box).has("Al") and _texts(box).has("Coffee?"), str(_texts(box)))
	await _press()
	var buttons := _buttons(box)
	same("then the options that are shown", buttons.map(func(b): return b.text), ["Yes", "No"])
	check("the first one has the focus", not buttons.is_empty() and buttons[0].has_focus())
	if buttons.size() == 2:
		buttons[1].pressed.emit()
	await process_frame
	await process_frame
	check("the pick leads to its line", _texts(box).has("Fine"), str(_texts(box)))
	check("the options are gone", _buttons(box).is_empty())
	await _press()
	check("after the last line it hides", not box.visible)
	who.free()
	box.free()
	done += 1


func _press() -> void:
	for down in [true, false]:
		var ev := InputEventAction.new()
		ev.action = "ui_accept"
		ev.pressed = down
		Input.parse_input_event(ev)
		await process_frame
	await process_frame
	await process_frame


func _texts(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)


func _buttons(n: Node) -> Array:
	return n.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())
