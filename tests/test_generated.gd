extends SceneTree
## What the generated code does when it runs, for the cases where the text looks right and the result is not:
## Timelines that are started again, event keys at an end of a Timeline, split pins, inputs of a Code node that
## carry each other's names, a loop's last index, and the events of two nodes with the same name.
## Run: godot --headless --path . --script res://tests/test_generated.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const Sync := preload("res://addons/schematic/core/sc_sync.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")
const Importer := preload("res://addons/schematic/core/sc_importer.gd")
var fails := 0
var done := 0   # sections that ran to their last line


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", label, detail if not ok else ""])
	if not ok:
		fails += 1


func blank(parent := "Node", vars := []) -> Dictionary:
	var bp := Model.new_schematic(parent, "")
	bp.graphs[0].nodes.clear()
	bp.graphs[0].wires.clear()
	for v in vars:
		bp.variables.append({"name": v[0], "type": v[1], "default": v[2]})
	return bp


func add(g: Dictionary, kind: String, p := {}, d := {}) -> Dictionary:
	var n := Model.add_node(g, kind, Vector2.ZERO, p)
	n.d = d
	return n


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into: String) -> void:
	g.wires.append([a.id, out, b.id, into])


## The compiled text; fails the check when the compiler has a message or Godot does not take the script.
func compiled(what: String, bp: Dictionary) -> String:
	var c := Compiler.new()
	var code := c.compile(bp)
	var errors := c.errors.filter(func(e): return not e.w)
	var gs := GDScript.new()
	gs.source_code = code
	check("%s: compiles and loads" % what, errors.is_empty() and gs.reload() == OK, "%s\n%s" % [errors, code])
	return code


## An object of the schematic; a Node goes into the tree, where its _ready runs.
func made(what: String, bp: Dictionary) -> Object:
	var gs := GDScript.new()
	gs.source_code = compiled(what, bp)
	if gs.reload() != OK:
		return null
	var o: Object = gs.new()
	if o is Node:
		root.add_child(o)
	return o


## A schematic with a Timeline of 0.4 s that counts its updates, its finishes and the times its event key fires.
func with_timeline(key: float, looping := false, again := "") -> Dictionary:
	var bp := blank("Node", [["updates", "int", "0"], ["fired", "int", "0"], ["ends", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var tl := add(g, "timeline", {"name": "T", "length": 0.4, "loop": looping, "tracks": [
		{"name": "a", "type": "float", "keys": [[0.0, "0.0"], [0.4, "1.0"]]}, {"name": "hit", "type": "event", "keys": [[key, ""]]}]})
	for pin in ["play", "play_start", "stop", "reverse", "reverse_end"]:
		wire(g, add(g, "custom_event", {"name": "do_" + pin}), "then", tl, pin)
	for pair in [["update", "updates"], ["e_hit", "fired"], ["finished", "ends"]]:
		var inc := add(g, "var_inc", {"name": pair[1], "by": 1})
		wire(g, tl, pair[0], inc, "exec")
		if again != "" and pair[0] == "finished":
			wire(g, inc, "then", tl, again)
	return bp


func seconds(t: float) -> void:
	var until := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func timelines() -> void:
	# every one of them runs at the same time, so the whole section takes as long as the longest
	var once: Node = made("a timeline", with_timeline(0.2))
	var at_start: Node = made("a timeline with a key at 0", with_timeline(0.0))
	var at_end: Node = made("a timeline with a key at its end", with_timeline(0.4))
	var loop: Node = made("a looping timeline with an early key", with_timeline(0.001, true))
	var loop_start: Node = made("a looping timeline with a key at 0", with_timeline(0.0, true))
	var loop_end: Node = made("a looping timeline with a key at its end", with_timeline(0.4, true))
	var again: Node = made("a timeline started again when it finishes", with_timeline(0.2, false, "play_start"))
	var restarted: Node = made("a timeline stopped and started in one frame", with_timeline(0.2))
	var back: Node = made("a timeline played backwards", with_timeline(0.4))
	var back_loop: Node = made("a loop played backwards", with_timeline(0.399, true))
	var paused: Node = made("a timeline stopped and played on", with_timeline(0.0))
	await process_frame
	for n in [once, at_start, at_end, loop, loop_start, loop_end, again]:
		n.do_play_start()
	back.do_reverse_end()
	back_loop.do_reverse_end()
	for i in 5:
		restarted.do_play_start()
		restarted.do_stop()
	restarted.do_play_start()
	paused.do_play()
	var frames := Engine.get_process_frames()
	await seconds(0.1)
	paused.do_stop()
	await process_frame
	paused.do_play()
	await seconds(1.55)
	frames = Engine.get_process_frames() - frames
	check("it finishes once and its key fires once", once.ends == 1 and once.fired == 1, "%d %d" % [once.ends, once.fired])
	check("a key at 0 fires at the start, once", at_start.fired == 1, str(at_start.fired))
	check("a key at the end fires, once", at_end.fired == 1, str(at_end.fired))
	var rounds: int = again.ends
	check("played again from Finished it runs once at a time", rounds >= 2 and again.fired in [rounds, rounds + 1] and again.updates <= frames + 1, "%d rounds, %d keys, %d updates in %d frames" % [rounds, again.fired, again.updates, frames])
	check("stopped and played in one frame it runs once", restarted.ends == 1 and restarted.fired == 1 and restarted.updates <= once.updates + 2, "%d %d %d of %d" % [restarted.ends, restarted.fired, restarted.updates, once.updates])
	check("in a loop an early key fires every time round", loop.fired >= 4, str(loop.fired))
	check("so do a key at 0 and one at the end", loop_start.fired == loop.fired and loop_end.fired in [loop.fired, loop.fired - 1], "%d %d %d" % [loop.fired, loop_start.fired, loop_end.fired])
	check("backwards, a key at the end fires at the start, once", back.fired == 1 and back.ends == 1, "%d %d" % [back.fired, back.ends])
	check("and in a loop every time round", back_loop.fired >= 4, str(back_loop.fired))
	check("a key at 0 does not fire again when it is played on from the middle", paused.fired == 1 and paused.ends == 1, "%d %d" % [paused.fired, paused.ends])
	for n in [once, at_start, at_end, loop, loop_start, loop_end, again, restarted, back, back_loop, paused]:
		n.free()
	done += 1


## Versions up to 0.5.0 wrote the machinery of a Timeline another way. Their files are not files edited by hand.
func older_files() -> void:
	var bp := with_timeline(0.2)
	var g: Dictionary = bp.graphs[0]
	var ready := add(g, "event", {"name": "_ready"})
	var pr := add(g, "print", {}, {"text": "\"hello\""})
	wire(g, ready, "then", pr, "exec")
	var was := Compiler.new()
	was.old_timelines = true
	var old := Model.normalize_code(was.compile(bp.duplicate(true)))
	var now := Model.normalize_code(Compiler.new().compile(bp.duplicate(true)))
	check("the older form is another text", old != now and old.contains("prev < key_time") and not old.contains("_runs") and now.contains("_runs"), old)
	for form in [["an older", old], ["a new", now]]:
		var same := Sync.new().reimport(bp, form[1], {})
		check("%s file's own code is no edit" % form[0], same.ok and same.report.functions.all(func(f): return f.action == "kept"), str(same.report))
		var edited: String = form[1].replace("print(\"hello\")", "print(\"changed\")")
		var r := Sync.new().reimport(bp, edited, {})
		check("%s file edited by hand is taken in" % form[0], edited != form[1] and r.ok and Compiler.new().compile(r.bp).contains("print(\"changed\")"), str(r.report))
		var broken := Sync.new().reimport(bp, form[1].replace("if tl_done", "if not tl_done"), {})
		check("%s file with the Timeline itself edited is refused" % form[0], not broken.ok and str(broken.report.refused).contains("machinery of a Timeline"), str(broken.report))
	done += 1


func split_pins() -> void:
	var bp := blank("Node2D", [["got", "Vector2", ""], ["sent", "Vector2", ""], ["mac", "Vector2", ""], ["part", "float", "0.0"], ["through", "Vector2", ""]])
	bp.dispatchers.append({"name": "moved", "params": [["by", "Vector2"]]})
	var g: Dictionary = bp.graphs[0]
	# a function with a vector input, one that returns a vector
	var go := Model.new_graph(bp, "Go", "function")
	go["inputs"] = [["at", "Vector2"]]
	go["outputs"] = [["out", "Vector2"]]
	go.nodes.clear()
	go.wires.clear()
	var entry := add(go, "fn_entry")
	var keep := add(go, "var_set", {"name": "got"})
	var give := add(go, "fn_return", {}, {"r_out~x": "5.0", "r_out~y": "6.0"})
	give["split"] = {"r_out": true}
	wire(go, entry, "then", keep, "exec")
	wire(go, entry, "p_at", keep, "value")
	wire(go, keep, "then", give, "exec")
	# a macro that takes a vector and hands one on
	var mg := Model.new_graph(bp, "Mac", "macro")
	mg["inputs"] = [["exec", "exec"], ["v", "Vector2"]]
	mg["outputs"] = [["then", "exec"], ["w", "Vector2"], ["same", "Vector2"]]
	mg.nodes.clear()
	mg.wires.clear()
	var min_ := add(mg, "macro_in")
	var mout := add(mg, "macro_out")
	var mset := add(mg, "var_set", {"name": "mac"})
	var mins: Array = R.describe(min_, bp, mg).outs.map(func(p): return p.id)
	var mouts: Array = R.describe(mout, bp, mg).ins.map(func(p): return p.id)
	wire(mg, min_, mins[0], mset, "exec")
	wire(mg, min_, mins[1], mset, "value")
	wire(mg, mset, "then", mout, mouts[0])
	wire(mg, mset, "value", mout, mouts[1])
	wire(mg, min_, mins[1], mout, mouts[2])

	var ready := add(g, "event", {"name": "_ready"})
	var one := add(g, "const", {"t": "float", "v": "1.5"})
	var call_go := add(g, "call_self", {"fn": "Go"})
	var in_pin: Dictionary = R.describe(call_go, bp, g).ins.filter(func(p): return p.type == "Vector2")[0]
	call_go["split"] = {in_pin.id: true}
	call_go.d = {in_pin.id + "~x": "1.0", in_pin.id + "~y": "2.0"}
	var emit := add(g, "emit", {"name": "moved"}, {"a_by~x": "3.0", "a_by~y": "4.0"})
	emit["split"] = {"a_by": true}
	var mac := add(g, "macro", {"name": "Mac"})
	var mac_d := R.describe(mac, bp, g)
	var v_in: String = mac_d.ins.filter(func(p): return p.type == "Vector2")[0].id
	var v_outs: Array = mac_d.outs.filter(func(p): return p.type == "Vector2").map(func(p): return p.id)
	mac["split"] = {v_in: true, v_outs[0]: true}
	mac.d = {v_in + "~x": "7.0", v_in + "~y": "8.0"}
	var part := add(g, "var_set", {"name": "part"})
	var through := add(g, "var_set", {"name": "through"})
	wire(g, ready, "then", call_go, "exec")
	wire(g, call_go, "then", emit, "exec")
	wire(g, emit, "then", mac, mac_d.ins[0].id)
	wire(g, mac, mac_d.outs[0].id, part, "exec")
	wire(g, mac, v_outs[0] + "~y", part, "value")
	wire(g, part, "then", through, "exec")
	wire(g, mac, v_outs[1], through, "value")
	var code := compiled("split pins", bp)
	check("a call of an own function gets one vector", code.contains("Go(Vector2(1.0, 2.0))"), code)
	check("a return gives one", code.contains("return Vector2(5.0, 6.0)"), code)
	check("a dispatcher sends one", code.contains("moved.emit(Vector2(3.0, 4.0))"), code)
	var gs := GDScript.new()
	gs.source_code = code
	gs.reload()
	var n: Node = gs.new()
	var heard := []
	n.connect("moved", func(by): heard.append(by))
	root.add_child(n)
	await process_frame
	check("and at run time they all arrive", n.got == Vector2(1, 2) and heard == [Vector2(3, 4)], "%s %s" % [n.got, heard])
	check("a macro gets the vector of a split pin", n.mac == Vector2(7, 8), str(n.mac))
	check("and a split output gives its part", n.part == 8.0 and n.through == Vector2(7, 8), "%s %s" % [n.part, n.through])
	n.free()
	# a trailing argument with a default of its own is not left out when it is split
	bp = blank("Node2D")
	g = bp.graphs[0]
	ready = add(g, "event", {"name": "_draw"})
	var drawn := add(g, "call", {"cls": "CanvasItem", "method": "draw_string"})
	var pin: Dictionary = R.describe(drawn, bp, g).ins.filter(func(p): return p.type == "Color")[-1]
	drawn["split"] = {pin.id: true}
	for m in ["r", "g", "b", "a"]:
		drawn.d["%s~%s" % [pin.id, m]] = "0.25"
	wire(g, ready, "then", drawn, "exec")
	var text := Compiler.new().compile(bp)
	check("a split argument with a default is written, as one value", text.contains("Color(0.25, 0.25, 0.25, 0.25)") and text.count("0.25") == 4, text)
	done += 1


func names_and_loops() -> void:
	var bp := blank("Node", [["a", "int", "10"], ["b", "int", "3"], ["r", "int", "0"], ["s", "int", "0"], ["turns", "int", "0"], ["more", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var ready := add(g, "event", {"name": "_ready"})
	var a := add(g, "var_get", {"name": "a"})
	var b := add(g, "var_get", {"name": "b"})
	var ex := add(g, "expr", {"code": "a - b", "ins": ["a", "b"], "t": "int"})
	wire(g, b, "value", ex, "x_a")
	wire(g, a, "value", ex, "x_b")
	var set_r := add(g, "var_set", {"name": "r"})
	wire(g, ready, "then", set_r, "exec")
	wire(g, ex, "ret", set_r, "value")
	var co := add(g, "code", {"code": "s = a - b   # a, b\nprint(\"a b\", $\"a\" if a > 100 else null)", "ins": ["a", "b"]})
	wire(g, b, "value", co, "x_a")
	wire(g, a, "value", co, "x_b")
	wire(g, set_r, "then", co, "exec")
	var last := co
	for turn in [["turns", "7 if true else 5 - 1"], ["more", "b - 1"]]:
		var loop := add(g, "for")
		var e2 := add(g, "expr", {"code": turn[1], "ins": [], "t": "int"})
		wire(g, e2, "ret", loop, "last")
		wire(g, last, "then" if last == co else "completed", loop, "exec")
		var inc := add(g, "var_inc", {"name": turn[0], "by": 1})
		wire(g, loop, "body", inc, "exec")
		last = loop
	var code := compiled("names and loops", bp)
	var n: Node = made("names and loops", bp)
	await process_frame
	check("two inputs that carry each other's names keep apart", n.r == -7 and n.s == -7, "%s %s" % [n.r, n.s])
	check("text and comments in the code stay as written", code.contains("# a, b") and code.contains("print(\"a b\", $\"a\" if b > 100 else null)"), code)
	check("a loop's last index can be any expression", n.turns == 8 and n.more == 3, "%s %s" % [n.turns, n.more])
	check("a plain count is still written as one", code.contains("in range(b):"), code)
	n.free()
	for case in [["a.b + b", "a.b + 1"], ["b.b", "1.b"], ["%b.x + 5 % b", "%b.x + 5 % 1"], ["$b/b + $\"b\" + b", "$b/b + $\"b\" + 1"], ["\"\"\"b \"b\" b\"\"\" + b", "\"\"\"b \"b\" b\"\"\" + 1"],
			["größe + b", "größe + 1"], ["bö + b", "bö + 1"], ["foo(b)\n%b.x = b", "foo(1)\n%b.x = 1"], ["\"%s\" %b", "\"%s\" %1"], ["x if y else %b", "x if y else %b"], ["r\"b\" + b", "r\"b\" + 1"]]:
		var out := Compiler._replace_word(case[0], "b", "1")
		check("a name is replaced in  %s" % case[0].c_escape(), out == case[1], out)
	done += 1


func events() -> void:
	var bp := blank("Control")
	var g: Dictionary = bp.graphs[0]
	bp.variables.append({"name": "heard", "type": "Array", "default": "[]"})
	for path in ["Left/Button", "Right/Button", "Right/Deep/Button", "."]:
		var e := add(g, "signal_event", {"path": path, "signal": "pressed" if path != "." else "resized", "cls": "Button" if path != "." else "Control"})
		var co := add(g, "code", {"code": "heard.append(\"%s\")" % path, "ins": []})
		wire(g, e, "then", co, "exec")
	var code := compiled("events of nodes with the same name", bp)
	check("the first keeps the short name, the others say where they are", code.contains("func _on_Button_pressed()") and code.contains("func _on_Right_Button_pressed()")
		and code.contains("func _on_Right_Deep_Button_pressed()") and code.contains("func _on_self_resized()"), code)
	var gs := GDScript.new()
	gs.source_code = code
	gs.reload()
	var n: Control = gs.new()
	for path in ["Left/Button", "Right/Button", "Right/Deep/Button"]:
		var at: Node = n
		for step in path.split("/"):
			if at.get_node_or_null(NodePath(step)) == null:
				var made_node: Node = Button.new() if step == "Button" else Control.new()
				made_node.name = step
				at.add_child(made_node)
			at = at.get_node(NodePath(step))
	root.add_child(n)
	await process_frame
	n.heard.clear()
	for path in ["Left/Button", "Right/Button", "Right/Deep/Button"]:
		n.get_node(path).pressed.emit()
	check("each button reaches its own event", n.heard == ["Left/Button", "Right/Button", "Right/Deep/Button"], str(n.heard))
	n.free()
	done += 1


## A macro's Inputs and Outputs nodes with a pin split, or a value typed on Outputs.
func macro_ends() -> void:
	var made := func(fill: Callable) -> String:
		var bp := blank("Node2D")
		var g: Dictionary = bp.graphs[0]
		var ev := add(g, "event", {"name": "_ready"})
		var call := add(g, "macro", {"name": "Mac"})
		wire(g, ev, "then", call, "i_in")
		var m := Model.new_graph(bp, "Mac", "macro")
		m.inputs = [["in", "exec"], ["pos", "Vector2"]]
		m.outputs = [["out", "exec"], ["res", "Vector2"]]
		var put := add(g, "set_prop", {"cls": "Node2D", "prop": "position"})
		wire(g, call, "o_out", put, "exec")
		wire(g, call, "o_res", put, "value")
		fill.call(m, m.nodes[0], m.nodes[1], call)
		return Compiler.new().compile(bp)
	var code: String = made.call(func(m, m_in, m_out, call):
		m_in["split"] = {"i_pos": true}
		var show := add(m, "print")
		wire(m, m_in, "i_in", show, "exec")
		wire(m, m_in, "i_pos~x", show, "text")
		wire(m, show, "then", m_out, "o_out")
		call.d["i_pos"] = "Vector2(5, 6)")
	check("a macro that reads one part of its input", code.contains("print(str(Vector2(5, 6).x))"), code)
	code = made.call(func(m, m_in, m_out, _call):
		m_out["split"] = {"o_res": true}
		m_out.d = {"o_res~y": "9.0"}
		var x := add(m, "const", {"expr": "4.0", "t": "float", "label": "4"})
		wire(m, m_in, "i_in", m_out, "o_out")
		wire(m, x, "value", m_out, "o_res~x"))
	check("a macro that gives its output in parts", code.contains("position = Vector2(4.0, 9.0)"), code)
	code = made.call(func(m, m_in, m_out, _call):
		m_out.d = {"o_res": "Vector2(7, 8)"}
		wire(m, m_in, "i_in", m_out, "o_out"))
	check("a value typed on a macro's Outputs node", code.contains("position = Vector2(7, 8)"), code)
	done += 1


## What is written on a pin, read back: a text the plugin can't tell the value of is not half of it.
func literals() -> void:
	for lit in ["\"a\" + NAME", "\"a\" \"b\"", "NAME", "2 * PI", "&\"a\" + b", "\"a"]:
		check("%s is code, not a value" % lit, T.parse_literal(lit, null) == null, str(T.parse_literal(lit, null)))
	for pair in [["\"q\\\"z\"", "q\"z"], ["\"\"", ""], ["&\"x\"", &"x"], ["^\"A/B\"", ^"A/B"], ["\"a\\\\\"", "a\\"]]:
		check("%s is the text in it" % pair[0], T.parse_literal(pair[0], null) == pair[1], str(T.parse_literal(pair[0], null)))
	check("a number without end is written as GDScript names it", [T.to_literal(INF), T.to_literal(-INF), T.to_literal(NAN)] == ["INF", "-INF", "NAN"])
	done += 1


## Converted text that says something else when it is written out in full, or not at all.
func converted_text() -> void:
	for body in ["print()", "prints()", "self.hp = hp", "var d := {&\"a\": 1}"]:
		var out: Dictionary = Importer.new().convert("extends Node\nvar hp := 10\n\nfunc run(hp: int) -> void:\n\t%s\n" % body, {})
		var code := Compiler.new().compile(out.bp)
		check("`%s` converts to itself" % body, code.contains("\n\t%s\n" % body), code)
	# a loop variable called like a member the loop uses is written with a name of its own
	var source := "extends RefCounted\nvar hp := 10\n\nfunc run() -> Array:\n\tvar seen := []\n\tfor hp in 3:\n\t\tseen.append([hp, self.hp])\n\t\tself.hp += hp\n\tseen.append(hp)\n\treturn seen\n"
	var seen := []
	for text in [source, Compiler.new().compile(Importer.new().convert(source, {}).bp)]:
		var gs := GDScript.new()
		gs.source_code = text
		seen.append(gs.new().run() if gs.reload() == OK else text)
	check("a loop variable called like a member", str(seen[0]) == str(seen[1]) and str(seen[0]) == "[[0, 10], [1, 10], [2, 11], 13]", str(seen))
	done += 1


## Print String with Print to Screen on: the words are on the game window, put there by the script itself.
func on_screen() -> void:
	var bp := blank("Node", [["times", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var ready := add(g, "event", {"name": "_ready"})
	var shown := add(g, "print", {"screen": true}, {"text": "\"on screen\""})
	var logged := add(g, "print", {}, {"text": "\"in the log\""})
	wire(g, ready, "then", shown, "exec")
	wire(g, shown, "then", logged, "exec")
	# the same from a static function, where there is no object
	var still := Model.new_graph(bp, "still", "function")
	still["static"] = true
	still.nodes = still.nodes.filter(func(n): return n.kind == "fn_entry")
	still.wires.clear()
	var from_static := add(still, "print", {"screen": true}, {"text": "\"from a static function\""})
	wire(still, still.nodes[0], "then", from_static, "exec")
	var code := compiled("Print to Screen", bp.duplicate(true))
	check("only a node with it on calls the helper", code.contains("\t__sc_print(\"on screen\")\n\tprint(\"in the log\")\n"), code)
	check("the helper needs nothing of Schematic", code.count("static func __sc_print(text: Variant) -> void:") == 1 and not code.contains("addons/schematic"), code)
	var first := made("Print to Screen", bp.duplicate(true))
	var second := made("a second one", bp.duplicate(true))   # (another script: it shares the list)
	first.call("still")
	await process_frame
	await process_frame
	var words := root.find_children("*", "Label", true, false).map(func(l): return l.text)
	check("what is printed is on the window, newest first", words == ["from a static function", "on screen", "on screen"], str(words))
	for i in 40:
		first.call("still")
	check("only so many lines are kept", root.find_children("*", "Label", true, false).size() == 12)
	await create_timer(6.3).timeout
	check("and they go again", root.find_children("*", "Label", true, false).is_empty())
	var off := blank("Node")
	var plain := add(off.graphs[0], "print", {}, {"text": "\"x\""})
	wire(off.graphs[0], add(off.graphs[0], "event", {"name": "_ready"}), "then", plain, "exec")
	check("without it the code is a plain print()", not Compiler.new().compile(off).contains("__sc_print"))
	# a schematic that extends one with the helper has the helper too
	var parent := "extends Node\n\n" + code.substr(code.find("static func __sc_print"))
	DirAccess.make_dir_recursive_absolute("user://on_screen")
	FileAccess.open("user://on_screen/parent.gd", FileAccess.WRITE).store_string(parent)
	var child := GDScript.new()
	child.source_code = parent.replace("extends Node\n", "extends \"user://on_screen/parent.gd\"\n")
	check("a child of a script with the helper loads", child.reload() == OK, child.source_code)
	# a hand-edited file: the changed text comes back as the same kind of node
	var file := Model.normalize_code(code)
	var same := Sync.new().reimport(bp, file, {})
	check("the file's own code is no edit", same.ok and same.report.functions.all(func(f): return f.action == "kept"), str(same.report))
	var r := Sync.new().reimport(bp, file.replace("__sc_print(\"on screen\")", "__sc_print(\"changed\")\n\t__sc_print(str(times))"), {})
	var back: Array = r.bp.graphs[0].nodes.filter(func(n): return n.kind == "print" and n.p.get("screen", false)) if r.ok else []
	check("edited by hand it is still Print to Screen", back.size() == 2 and Compiler.new().compile(r.bp).contains("\t__sc_print(\"changed\")\n"), str(r.report))
	for n in [first, second]:
		n.free()
	done += 1


func _initialize() -> void:
	T.refresh_globals()
	R.ensure_api()
	var ended := []   # (a script error ends a section early, and says nothing here)
	for part in [names_and_loops, split_pins, macro_ends, literals, converted_text, events, older_files, on_screen, timelines]:
		await part.call()
		ended.append(String(part.get_method()))
	check("every section ran to its end", done == ended.size(), "%d of %d" % [done, ended.size()])
	print("GENERATED FAILS: ", fails)
	quit(1 if fails else 0)
