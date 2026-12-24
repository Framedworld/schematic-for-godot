extends SceneTree
## Functions in beat form (BEATS in core/sc_compiler.gd): a graph with nodes that start a beat is written as a loop
## around a match, one arm per beat. One section per rule; the code is compiled, loaded and run.
## Run: godot --headless --path . --script res://tests/test_beats.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")

const SECTIONS := ["shape", "names", "starting", "growth", "jumps", "merges", "held", "values", "locals", "macros", "elsewhere", "returns", "traced"]
var fails := 0
var done := 0   # sections that ran to their last line


## What the test nodes talk to: it writes down what it is told and answers from a list, at once or a frame later.
class Talk extends RefCounted:
	var said := []
	var beats := []
	var answers := []
	var tree: SceneTree
	var wait := false

	func say(beat: String, text: String) -> void:
		said.append(text)
		beats.append(beat)
		if wait:
			await tree.process_frame

	func choose(beat: String, count: int) -> int:
		beats.append(beat)
		if wait:
			await tree.process_frame
		return int(answers.pop_front()) % count if not answers.is_empty() else -1


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", label, detail if not ok else ""])
	if not ok:
		fails += 1


func _init() -> void:
	T.refresh_globals()
	R.ensure_api()
	R.register_template("test_say", {"title": "Say", "latent": true, "beat": true, "ins": [["text", "Text", "String", "\"\""]], "outs": [],
		"lines": ["await talk.say({beat}, {text})"]})
	R.register_template("test_choose", {"title": "Choose", "latent": true, "beat": true, "ins": [["count", "Count", "int", "3"]],
		"outs": [["pick", "Pick", "int"]], "lines": ["var __pick_{id}: int = await talk.choose({beat}, {count})"], "exprs": {"pick": "__pick_{id}"}})
	run()


func run() -> void:
	await process_frame
	for section in SECTIONS:
		print("==== %s ====" % section)
		await call(section)
	check("every section ran to its end", done == SECTIONS.size(), "%d of %d" % [done, SECTIONS.size()])
	print("BEATS FAILS: ", fails)
	quit(1 if fails else 0)


# ================================================================ building

## A schematic with a function `play(start_beat)` that waits, and a variable `log` its ordinary nodes can add to.
func blank(parent := "Node", inputs := [["start_beat", "String", "\"\""]]) -> Dictionary:
	var bp := Model.new_schematic(parent, "")
	bp.graphs[0].nodes.clear()
	bp.graphs[0].wires.clear()
	bp.variables.append({"name": "talk", "type": "any", "default": ""})
	bp.variables.append({"name": "log", "type": "Array", "default": "[]"})
	var g := Model.new_graph(bp, "play", "function")
	g["latent"] = true
	g.inputs = inputs
	return bp


func play_of(bp: Dictionary) -> Dictionary:
	return Model.graph_named(bp, "play")


func entry_of(g: Dictionary) -> Dictionary:
	return g.nodes.filter(func(n): return n.kind == "fn_entry")[0]


func add(g: Dictionary, kind: String, p := {}, d := {}) -> Dictionary:
	var n := Model.add_node(g, kind, Vector2.ZERO, p)
	n.d = d
	return n


func say(g: Dictionary, text: String, beat := "") -> Dictionary:
	return add(g, "tpl", {"id": "test_say", "beat": beat} if beat != "" else {"id": "test_say"}, {"text": "\"%s\"" % text})


func choose(g: Dictionary, count: int, beat := "") -> Dictionary:
	return add(g, "tpl", {"id": "test_choose", "beat": beat} if beat != "" else {"id": "test_choose"}, {"count": str(count)})


## A Choose with a Switch behind it: [the Choose, the Switch] (pins case_0 ... and default).
func choice(g: Dictionary, count: int, beat := "") -> Array:
	var c := choose(g, count, beat)
	var sw := add(g, "switch", {"t": "int", "cases": range(count).map(func(i): return [str(i), str(i)])})
	wire(g, c, "then", sw, "exec")
	wire(g, c, "pick", sw, "sel")
	return [c, sw]


## An ordinary node that leaves a mark: log.append(text).
func note(g: Dictionary, text: String) -> Dictionary:
	return add(g, "code", {"code": "log.append(\"%s\")" % text, "ins": []})


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into := "exec") -> void:
	g.wires.append([a.id, out, b.id, into])


## Wires the entry to the first node and each node's Completed pin to the next.
func line_up(g: Dictionary, nodes: Array) -> void:
	var from := entry_of(g)
	for n in nodes:
		wire(g, from, "then", n)
		from = n


# ================================================================ compiling and running

## [the code, the errors, the warnings]
func compiled(bp: Dictionary) -> Array:
	var c := Compiler.new()
	var code := c.compile(bp.duplicate(true))
	return [code, c.errors.filter(func(e): return not e.w), c.errors.filter(func(e): return e.w)]


## The text of a function in the code, without the blank lines around it.
func body(code: String, name := "play") -> String:
	var at := code.find("func %s(" % name)
	var end := code.find("\n\n", at)
	return code.substr(at, (end if end != -1 else code.length()) - at).strip_edges()


func loaded(what: String, bp: Dictionary) -> GDScript:
	var out := compiled(bp)
	var gs := GDScript.new()
	gs.source_code = out[0]
	var ok: bool = out[1].is_empty() and gs.reload() == OK
	check("%s: compiles and loads" % what, ok, "%s\n%s" % [out[1], out[0]])
	return gs if ok else null


## Runs play() and returns {said, beats, log, ret}. `answers` are the picks; `wait`: each answer comes a frame later.
func played(what: String, bp: Dictionary, answers := [], start := "", wait := false) -> Dictionary:
	var gs := loaded(what, bp)
	if gs == null:
		return {"said": [], "beats": [], "log": [], "ret": null}
	var o: Node = gs.new()
	root.add_child(o)
	var talk := Talk.new()
	talk.tree = self
	talk.answers = answers.duplicate()
	talk.wait = wait
	o.talk = talk
	var ret: Variant = await o.callv("play", [start] if not play_of(bp).inputs.is_empty() else [])
	var out := {"said": talk.said, "beats": talk.beats, "log": o.log, "ret": ret}
	o.free()
	return out


## Checks that compiling gives exactly one error, on node `n`, whose text has `words`.
func refused(what: String, bp: Dictionary, n: Dictionary, words: String) -> void:
	var errors: Array = compiled(bp)[1]
	check(what, errors.size() == 1 and int(errors[0].n) == int(n.id) and String(errors[0].m).contains(words), str(errors))


# ================================================================ the rules

## What it looks like, and that it runs, answered at once and later.
func shape() -> void:
	var bp := blank()
	var g := play_of(bp)
	var coffee := say(g, "I need some coffee.")
	var ask := choice(g, 2, "ask")
	var gave := note(g, "gave it")
	var thanks := say(g, "Thanks.")
	line_up(g, [coffee, ask[0]])
	wire(g, ask[1], "case_0", gave)
	wire(g, gave, "then", thanks)
	wire(g, ask[1], "case_1", coffee)
	var want := """func play(start_beat: String = "") -> void:
	var __beat: String = start_beat if start_beat != "" else "start"
	while __beat != "":
		var __at: String = __beat
		__beat = ""
		match __at:
			"start":
				__beat = "n3"
			"n3":
				await talk.say("n3", "I need some coffee.")
				__beat = "ask"
			"ask":
				var __pick_4: int = await talk.choose("ask", 2)
				var pick_4: int = __pick_4
				match pick_4:
					0:
						log.append("gave it")
						__beat = "n7"
					1:
						__beat = "n3"
					_:
						pass
			"n7":
				await talk.say("n7", "Thanks.")
			_:
				push_error("There is no beat named '%s' here" % __at)"""
	var got := body(compiled(bp)[0])
	check("the code is one arm per beat", got == want, "\n" + got)
	for wait in [false, true]:
		var r := await played("answers %s" % ("a frame later" if wait else "at once"), bp, [1, 1, 0], "", wait)
		check("  it plays through", r.said == ["I need some coffee.", "I need some coffee.", "I need some coffee.", "Thanks."] and r.log == ["gave it"], str(r))
	var ends := await played("an answer no case has", bp, [])
	check("  a pin with nothing on it ends the function", ends.said == ["I need some coffee."], str(ends))
	done += 1


## Names are the author's or n<id>, are unique, and two kinds are Schematic's own.
func names() -> void:
	for pair in [["start", "can't be the name"], ["n12", "can't be the name"]]:
		var bp := blank()
		var a := say(play_of(bp), "a", pair[0])
		line_up(play_of(bp), [a])
		refused("a beat can't be called %s" % pair[0], bp, a, pair[1])
	var twice := blank()
	var first := say(play_of(twice), "a", "hello")
	var second := say(play_of(twice), "b", "hello")
	line_up(play_of(twice), [first, second])
	refused("two beats can't share a name", twice, second, "already named 'hello'")
	var odd := blank()
	var quoted := say(play_of(odd), "a", "say \"hi\" \\ 100%")
	line_up(play_of(odd), [quoted])
	var r := await played("a name with quotes, a backslash and a percent sign", odd, [], "say \"hi\" \\ 100%")
	check("  starts there", r.beats == ["say \"hi\" \\ 100%"], str(r))
	for taken in ["__beat", "__at"]:
		var clash := blank()
		play_of(clash).locals.append({"name": taken, "type": "int", "default": ""})
		line_up(play_of(clash), [say(play_of(clash), "a")])
		var errors: Array = compiled(clash)[1]
		check("a local can't be called %s" % taken, errors.size() == 1 and String(errors[0].m).contains("'%s' is a name Schematic uses" % taken), str(errors))
	done += 1


## Starting at a beat: the author's names, one no wire leads to, one that is not there; and where the name comes from.
func starting() -> void:
	var bp := blank()
	var g := play_of(bp)
	var a := say(g, "a")
	var b := say(g, "b", "middle")
	var c := say(g, "c")
	line_up(g, [a, b, c])
	var cue := say(g, "cue", "ambient")
	var after := say(g, "after the cue")
	wire(g, cue, "then", after)
	var loose := say(g, "never")
	check("from the top", (await played("three beats", bp)).said == ["a", "b", "c"])
	check("from a named beat", (await played("start in the middle", bp, [], "middle")).said == ["b", "c"])
	check("a named beat no wire leads to can be started", (await played("start at a loose cue", bp, [], "ambient")).said == ["cue", "after the cue"])
	check("one with no name and no wire is not written", not String(compiled(bp)[0]).contains("never"), str(loose.id))
	print("(one error about a beat named 'gone' is expected here)")
	check("a beat that is not there ends the function", (await played("start at a beat that is gone", bp, [], "gone")).said == [])
	var plain := blank("Node", [])
	line_up(play_of(plain), [say(play_of(plain), "a")])
	check("without the input it starts at the top", (await played("no start_beat input", plain)).said == ["a"])
	var wrong := blank("Node", [["start_beat", "int", "0"]])
	line_up(play_of(wrong), [say(play_of(wrong), "a")])
	refused("start_beat has to be a String", wrong, entry_of(play_of(wrong)), "must be a String")
	var nothing := blank()
	say(play_of(nothing), "cue", "ambient")
	check("nothing wired to the entry", (await played("an entry that leads nowhere", nothing)).said == [])
	done += 1


## `k` three-way choices in a row, each arm with a line of its own, all meeting again at the next.
func row(k: int) -> Dictionary:
	var bp := blank()
	var g := play_of(bp)
	var ends := [[entry_of(g), "then"]]
	for i in k:
		var c := choice(g, 3)
		for e in ends:
			wire(g, e[0], e[1], c[0])
		ends = []
		for pin in ["case_0", "case_1", "default"]:
			var s := say(g, "%d %s" % [i, pin])
			wire(g, c[1], pin, s)
			ends.append([s, "then"])
	return bp


## Paths that meet again cost nothing: the code grows by the same amount for each choice.
func growth() -> void:
	var sizes := {}
	for k in [10, 20, 30, 40]:
		var out := compiled(row(k))
		sizes[k] = String(out[0]).count("\n")
		check("%d choices in a row compile" % k, out[1].is_empty(), str(out[1]))
	print("lines: ", sizes)
	check("every ten choices add the same number of lines", sizes[20] - sizes[10] == sizes[30] - sizes[20] and sizes[40] - sizes[30] == sizes[30] - sizes[20], str(sizes))
	var answers := range(40).map(func(i): return i % 2)
	var r := await played("forty choices", row(40), answers)
	check("they play in order", r.said == range(40).map(func(i): return "%d case_%d" % [i, i % 2]), str(r.said))
	done += 1


## A wire back is a jump, not a loop or a call; a loop among ordinary nodes is still written as one.
func jumps() -> void:
	var bp := blank()
	var g := play_of(bp)
	var hub := choice(g, 3, "hub")
	wire(g, entry_of(g), "then", hub[0])
	for i in 2:
		var s := say(g, "topic %d" % i)
		wire(g, hub[1], "case_%d" % i, s)
		wire(g, s, "then", hub[0])
	var bye := say(g, "bye")
	wire(g, hub[1], "case_2", bye)
	var code: String = compiled(bp)[0]
	check("no loop is made for the wire back", not code.contains("again_"), code)
	check("and nothing calls play()", code.count("play(") == 1, code)   # (its header)
	var many := []
	for i in 5000:
		many.append(i % 2)
	var r := await played("a hub gone round 5000 times", bp, many + [2])
	check("  without running out of stack", r.said.size() == 5001 and r.said[-1] == "bye", str(r.said.size()))
	var own := blank()
	var self_loop := choice(play_of(own), 2)
	wire(play_of(own), entry_of(play_of(own)), "then", self_loop[0])
	wire(play_of(own), self_loop[1], "case_0", self_loop[0])
	check("a beat wired straight back to itself", (await played("a choice that asks again", own, [0, 0, 0, 1])).beats.size() == 4)
	# an ordinary loop between two beats: count to three, then go on
	var mixed := blank()
	mixed.variables.append({"name": "count", "type": "int", "default": "0"})
	var mg := play_of(mixed)
	var a := say(mg, "a")
	var inc := add(mg, "var_inc", {"name": "count", "by": 1})
	var mark := note(mg, "round")
	var again := add(mg, "branch", {})
	var test := add(mg, "expr", {"code": "count < 3", "ins": []})
	var b := say(mg, "b")
	line_up(mg, [a, inc, mark, again])
	wire(mg, test, "ret", again, "cond")
	wire(mg, again, "true", inc)
	wire(mg, again, "false", b)
	check("an ordinary loop inside a beat is still a while", String(compiled(mixed)[0]).contains("while again_"))
	var m := await played("a loop of ordinary nodes between beats", mixed)
	check("  it goes round and then on to the next beat", m.said == ["a", "b"] and m.log == ["round", "round", "round"], str(m))
	done += 1


## Ordinary nodes that several paths reach are copied, but only up to the next beat.
func merges() -> void:
	var bp := blank()
	var g := play_of(bp)
	var c := choice(g, 2)
	var shared := note(g, "shared")
	var next := say(g, "after")
	var tail := note(g, "tail")
	wire(g, entry_of(g), "then", c[0])
	for pin in ["case_0", "case_1", "default"]:
		wire(g, c[1], pin, shared)
	wire(g, shared, "then", next)
	wire(g, next, "then", tail)
	var code: String = compiled(bp)[0]
	check("the shared node is in each of the three paths", code.count("\"shared\"") == 3, code)
	check("the beat after it, and what follows that, is there once", code.count("\"after\"") == 1 and code.count("\"tail\"") == 1, code)
	var r := await played("a merge", bp, [1])
	check("  it runs once", r.log == ["shared", "tail"] and r.said == ["after"], str(r))
	done += 1


## A beat can't be reached from where more of the arm would still run.
func held() -> void:
	var loops := [["for", {}, {"first": "0", "last": "2"}], ["while", {}, {"cond": "true"}], ["for_each", {"t": "any"}, {"array": "[1]"}],
		["for_each", {"t": "any", "rev": true}, {"array": "[1]"}], ["for_each_dict", {}, {"dict": "{}"}]]
	for l in loops:
		var bp := blank()
		var loop := add(play_of(bp), l[0], l[1], l[2])
		var s := say(play_of(bp), "a")
		line_up(play_of(bp), [loop])
		wire(play_of(bp), loop, "body", s)
		refused("not from the body of %s%s" % [l[0], " backwards" if l[1].has("rev") else ""], bp, s, "the loop would finish first")
	var deep := blank()
	var dg := play_of(deep)
	var loop := add(dg, "for", {}, {"first": "0", "last": "2"})
	var inc := note(dg, "x")
	var br := add(dg, "branch", {}, {"cond": "false"})
	var inner := say(dg, "a")
	line_up(dg, [loop])
	wire(dg, loop, "body", inc)
	wire(dg, inc, "then", br)
	wire(dg, br, "true", inc)
	wire(dg, br, "false", inner)
	refused("nor from a loop of ordinary nodes inside a loop's body", deep, inner, "the loop would finish first")
	for waits in [false, true]:
		var early := blank()
		var seq := add(play_of(early), "sequence", {"n": 2, "wait": true} if waits else {"n": 2})
		var s := say(play_of(early), "a")
		line_up(play_of(early), [seq])
		wire(play_of(early), seq, "then_0", s)
		wire(play_of(early), seq, "then_1", note(play_of(early), "b"))
		refused("not from an earlier pin of a Sequence%s" % (" that waits" if waits else ""), early, s, "Connect it to the last pin")
	# the places it is allowed
	var ok := blank()
	var g := play_of(ok)
	var seq := add(g, "sequence", {"n": 3})
	var each := add(g, "for", {}, {"first": "0", "last": "2"})
	var last := say(g, "after the loop")
	line_up(g, [say(g, "first"), seq])
	wire(g, seq, "then_0", note(g, "one"))
	wire(g, seq, "then_1", each)
	wire(g, each, "body", note(g, "round"))
	wire(g, each, "completed", note(g, "two"))
	var each2 := add(g, "for", {}, {"first": "0", "last": "1"})
	wire(g, seq, "then_2", each2)
	wire(g, each2, "body", note(g, "again"))
	wire(g, each2, "completed", last)
	var r := await played("from the last pin of a Sequence and a loop's Completed", ok)
	check("  in order", r.said == ["first", "after the loop"] and r.log == ["one", "round", "round", "round", "two", "again", "again"], str(r))
	done += 1


## A value read in a later beat is kept, with a warning where a named beat could start past it.
func values() -> void:
	# pick (beat 1) -> [between] -> print the pick in a later beat
	var with := func(between: String, first := "", reader := "") -> Array:
		var bp := blank()
		var g := play_of(bp)
		var c := choose(g, 9, first)
		var mid := say(g, "between", between)
		var use := say(g, "", reader)
		var text := add(g, "expr", {"code": "str(v)", "ins": ["v"]})
		line_up(g, [c, mid, use])
		wire(g, c, "pick", text, "x_v")
		wire(g, text, "ret", use, "text")
		return [bp, use, text]
	var plain: Array = with.call("")
	var out := compiled(plain[0])
	check("it is kept in a member", String(out[0]).contains("\nvar __pick_3_g2: int = 0"), out[0])
	check("with no named beat there is nothing to warn about", out[2].is_empty(), str(out[2]))
	check("  and it arrives", (await played("a value two beats later", plain[0], [7])).said == ["between", "7"])
	var past: Array = with.call("between")
	var warned: Array = compiled(past[0])[2]
	check("a named beat after it: one warning, that says which", warned.size() == 1 and int(warned[0].n) == int(past[2].id)
		and String(warned[0].m).contains("started at the beat 'between'") and String(warned[0].m).contains("'Choose'"), str(warned))
	check("  which is true", (await played("started past the value", past[0], [7], "between")).said == ["between", "0"])
	var at_reader: Array = with.call("", "", "reader")
	check("a named beat that reads it warns too", compiled(at_reader[0])[2].size() == 1, str(compiled(at_reader[0])[2]))
	var before: Array = with.call("", "ask")
	check("a named beat that makes the value again does not", compiled(before[0])[2].is_empty(), str(compiled(before[0])[2]))
	var here := blank()
	var one := choice(play_of(here), 2, "ask")
	wire(play_of(here), entry_of(play_of(here)), "then", one[0])
	out = compiled(here)
	check("a value read in its own beat stays a local", not String(out[0]).contains("_g2") and out[2].is_empty(), out[0])
	var fixed: Array = with.call("")
	play_of(fixed[0])["static"] = true
	refused("a static function has nowhere to keep one", fixed[0], fixed[2], "Turn Static off")
	done += 1


## The function's locals are declared above the loop, so that every arm sees the same one.
func locals() -> void:
	var bp := blank()
	var g := play_of(bp)
	g.locals.append({"name": "mood", "type": "String", "default": ""})
	g.locals.append({"name": "unused", "type": "int", "default": ""})
	var set_it := add(g, "local_set", {"name": "mood"}, {"value": "\"happy\""})
	var use := say(g, "")
	line_up(g, [say(g, "a"), set_it, say(g, "b"), use])
	wire(g, add(g, "local_get", {"name": "mood"}), "value", use, "text")
	var code := body(compiled(bp)[0])
	check("declared once, above the loop", code.count("var mood") == 1 and code.find("var mood") < code.find("while __beat"), code)
	check("one nothing uses is not declared", not code.contains("unused"), code)
	check("  and it keeps its value from beat to beat", (await played("a local over two beats", bp)).said == ["a", "b", "happy"])
	done += 1


## A macro with a beat in it can be used twice, unless the beat has a name.
func macros() -> void:
	var with := func(beat: String, uses: int) -> Array:
		var bp := blank()
		var m := Model.new_graph(bp, "Greet", "macro")
		var s := say(m, "hello", beat)
		wire(m, m.nodes[0], "In", s)
		wire(m, s, "then", m.nodes[1], "Out")
		var g := play_of(bp)
		var from := [entry_of(g), "then"]
		var last := {}
		for i in uses:
			last = add(g, "macro", {"name": "Greet"})
			wire(g, from[0], from[1], last, "In")
			from = [last, "Out"]
		return [bp, last]
	check("twice without a name", (await played("a macro used twice", with.call("", 2)[0])).said == ["hello", "hello"])
	check("once with a name", (await played("a named beat in a macro", with.call("greet", 1)[0], [], "greet")).said == ["hello"])
	var twice: Array = with.call("greet", 2)
	refused("twice with a name", twice[0], twice[1], "inside a macro that is used more than once")
	done += 1


## Beats are for functions; an event graph says so. Other functions of the same schematic are written as ever.
func elsewhere() -> void:
	var bp := blank()
	var eg: Dictionary = bp.graphs[0]
	var ev := add(eg, "custom_event", {"name": "go"})
	var s := say(eg, "a")
	wire(eg, ev, "then", s)
	refused("not in an event graph", bp, s, "only works inside a function")
	var both := blank()
	line_up(play_of(both), [say(play_of(both), "a")])
	var alone := blank()
	for b in [both, alone]:
		var g := Model.new_graph(b, "other", "function")
		var one := note(g, "one")
		line_up(g, [one, note(g, "two")])
	check("a function without beats next to one with them", body(compiled(both)[0], "other") == body(compiled(alone)[0], "other"), compiled(both)[0])
	check("  and one that has no beats is no loop", not String(compiled(alone)[0]).contains("__beat"))
	done += 1


## A Return inside a beat ends the function; falling off the end gives the default.
func returns() -> void:
	var bp := blank()
	var g := play_of(bp)
	g.outputs = [["result", "int"]]
	var c := choice(g, 2)
	var ret: Dictionary = g.nodes.filter(func(n): return n.kind == "fn_return")[0]
	ret.d = {R.describe(ret, bp, g).ins[-1].id: "42"}
	wire(g, entry_of(g), "then", c[0])
	wire(g, c[1], "case_0", ret)
	wire(g, c[1], "case_1", say(g, "no"))
	check("a Return in an arm", (await played("a function that returns", bp, [0])).ret == 42)
	check("falling off the end", (await played("a function that ends", bp, [1])).ret == 0)
	done += 1


## With Show Flow and Values on, each jump leaves where it came from for the next beat's trace line.
func traced() -> void:
	var bp := blank()
	var g := play_of(bp)
	var a := say(g, "a")
	var mid := note(g, "x")
	var b := say(g, "b")
	line_up(g, [a, mid, b])
	var off: String = compiled(bp)[0]
	check("off: no trace of it", not off.contains("__beat_from"))
	bp["trace"] = true
	var on := body(compiled(bp)[0])
	check("the entry's jump and the note's", on.contains("__beat_from = %d\n\t\t\t\t__beat = \"n%d\"" % [entry_of(g).id, a.id])
		and on.contains("__beat_from = %d\n\t\t\t\t__beat = \"n%d\"" % [mid.id, b.id]), on)
	check("a beat's trace line reads it", on.contains("__sc_trace(%d, %d, {}, __beat_from)" % [g.id, b.id]), on)
	check("a node inside a beat names the node before it", on.contains("__sc_trace(%d, %d, {}, %d)" % [g.id, mid.id, a.id]), on)
	var r := await played("with the trace on", bp)
	check("  it plays the same", r.said == ["a", "b"] and r.log == ["x"], str(r))
	done += 1
