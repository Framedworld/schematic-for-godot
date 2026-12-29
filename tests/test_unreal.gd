extends SceneTree
## Nodes that carry an Unreal name do what they do in Unreal once they are placed in the editor, and nodes without the
## setting (a graph saved before it, a converted script) are written as they always were.
## Run: godot --headless --path . --script res://tests/test_unreal.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const Sync := preload("res://addons/schematic/core/sc_sync.gd")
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


## A node as the editor places it.
func place(g: Dictionary, kind: String, p := {}, d := {}) -> Dictionary:
	return add(g, kind, R.placed(kind, p), d)


func add(g: Dictionary, kind: String, p := {}, d := {}) -> Dictionary:
	var n := Model.add_node(g, kind, Vector2.ZERO, p)
	n.d = d
	return n


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into: String) -> void:
	g.wires.append([a.id, out, b.id, into])


func event(g: Dictionary, name: String, params := []) -> Dictionary:
	return add(g, "custom_event", {"name": name, "params": params})


func count(g: Dictionary, from: Dictionary, pin: String, name: String) -> void:
	wire(g, from, pin, add(g, "var_inc", {"name": name, "by": 1}), "exec")


func text_of(bp: Dictionary) -> String:
	return Compiler.new().compile(bp)


func errors_of(bp: Dictionary) -> Array:
	var c := Compiler.new()
	c.compile(bp)
	return c.errors.filter(func(e): return not e.w).map(func(e): return e.m)


func made(what: String, bp: Dictionary, into: Node = root) -> Object:
	var c := Compiler.new()
	var code := c.compile(bp)
	var errors := c.errors.filter(func(e): return not e.w)
	var gs := GDScript.new()
	gs.source_code = code
	var ok := errors.is_empty() and gs.reload() == OK
	check("%s: compiles and loads" % what, ok, "%s\n%s" % [errors, code])
	if not ok:
		return null
	check("%s: nothing in the code asks for Schematic" % what, not code.contains("addons/schematic"))
	var o: Object = gs.new()
	if o is Node and into != null:
		into.add_child(o)
	return o


func seconds(t: float) -> void:
	var until := Time.get_ticks_msec() + int(t * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func with_delay(kind: String, placed: bool) -> Dictionary:
	var bp := blank("Node", [["done", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var d := place(g, kind, {}, {"duration": "0.1"}) if placed else add(g, kind, {}, {"duration": "0.1"})
	wire(g, event(g, "go"), "then", d, "exec")
	count(g, d, "then", "done")
	return bp


func delays() -> void:
	var list := []
	for kind in ["delay", "retriggerable_delay"]:
		list.append([kind, made(kind, with_delay(kind, true)), made("saved " + kind, with_delay(kind, false))])
	var bp := blank("Node", [["done", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var w := add(g, "tpl", {"id": "wait_game"}, {"duration": "0.1"})
	wire(g, event(g, "go"), "then", w, "exec")
	count(g, w, "then", "done")
	list.append(["wait", made("wait", bp), null])
	for it in list:
		it[1].go()
		if it[2] != null:
			it[2].go()
	paused = true
	await seconds(0.3)
	for it in list:
		check("%s stands still while the game is paused" % it[0], it[1].done == 0)
		if it[2] != null:
			check("a %s saved before goes on as it did" % it[0], it[2].done == 1)
	paused = false
	await seconds(0.3)
	for it in list:
		check("%s finishes once the game goes on" % it[0], it[1].done == 1)
	done += 1


func packed(node: Node) -> PackedScene:
	var ps := PackedScene.new()
	ps.pack(node)
	node.free()
	return ps


func spawner(three: bool, placed := true, on_ready := false, with_place := false) -> Dictionary:
	var bp := blank("Node3D" if three else "Node2D", [["scene", "PackedScene", ""], ["last", "Node", ""], ["at", "Transform3D" if three else "Transform2D", ""]])
	var g: Dictionary = bp.graphs[0]
	var p := {"xt": "Transform3D" if three else "Transform2D"}
	var s := place(g, "spawn", p) if placed else add(g, "spawn", p)
	wire(g, add(g, "event", {"name": "_ready"}) if on_ready else event(g, "go"), "then", s, "exec")
	wire(g, add(g, "var_get", {"name": "scene"}), "value", s, "scene")
	if with_place:
		wire(g, add(g, "var_get", {"name": "at"}), "value", s, "xform")
	var keep := add(g, "var_set", {"name": "last"})
	wire(g, s, "then", keep, "exec")
	wire(g, s, "ret", keep, "value")
	return bp


func spawning() -> void:
	for three in [true, false]:
		var tag := "3D" if three else "2D"
		var world: Node = Node3D.new() if three else Node2D.new()
		world.position = Vector3(5, 0, 0) if three else Vector2(5, 0)
		var early: Node = made("spawn on Event Ready " + tag, spawner(three, true, true), null)
		var thing := packed(Node3D.new() if three else Node2D.new())
		early.scene = thing
		early.position = Vector3(100, 0, 0) if three else Vector2(100, 0)
		world.add_child(early)
		root.add_child(world)
		current_scene = world
		check("%s: spawned on Event Ready it is there at once" % tag, early.last != null and early.last.is_inside_tree())
		check("%s: and where the spawner is" % tag, is_equal_approx(early.last.global_position.x, 105.0), str(early.last.global_position))
		early.position.x += 50
		check("%s: and stays there when the spawner moves" % tag, is_equal_approx(early.last.global_position.x, 105.0), str(early.last.global_position))
		for with_place in [false, true]:
			var s: Node = made("spawn " + tag, spawner(three, true, false, with_place), null)
			s.scene = thing
			world.add_child(s)
			s.global_position = Vector3(100, 0, 0) if three else Vector2(100, 0)
			s.at = Transform3D(Basis(), Vector3(30, 0, 0)) if three else Transform2D(0.0, Vector2(30, 0))
			s.go()
			var x := 30.0 if with_place else 100.0
			check("%s: spawned into the scene" % tag, s.last.get_parent() == world)
			check("%s: at %s" % [tag, "its Spawn Transform, in the world" if with_place else "the spawner"], is_equal_approx(s.last.global_position.x, x), str(s.last.global_position))
			s.global_position.x += 50
			check("%s: it doesn't move with the spawner" % tag, is_equal_approx(s.last.global_position.x, x))
			var last: Node = s.last
			s.free()
			check("%s: it outlives the spawner" % tag, is_instance_valid(last))
		var old: Node = made("saved spawn " + tag, spawner(three, false), null)
		old.scene = thing
		world.add_child(old)
		old.go()
		check("%s: a Spawn Scene saved before still adds a child" % tag, old.last.get_parent() == old)
		current_scene = null
		world.free()
		# the root of the scene spawns something itself
		var top: Node = made("spawn from the root " + tag, spawner(three), null)
		top.scene = thing
		root.add_child(top)
		top.position = Vector3(10, 0, 0) if three else Vector2(10, 0)
		current_scene = top
		top.go()
		check("%s: the scene's root spawns where it is" % tag, is_equal_approx(top.last.global_position.x, 10.0), str(top.last.global_position))
		# and something in a SubViewport spawns there
		var view := SubViewport.new()
		root.add_child(view)
		var inside: Node = made("spawn in a viewport " + tag, spawner(three), null)
		inside.scene = thing
		view.add_child(inside)
		inside.position = Vector3(20, 0, 0) if three else Vector2(20, 0)
		inside.go()
		check("%s: spawned in a SubViewport it stays in it" % tag, inside.last.get_viewport() == view and inside.last.get_parent() != inside and is_equal_approx(inside.last.global_position.x, 20.0), str(inside.last.get_path()))
		current_scene = null
		view.free()
		top.free()
	# with a Parent it is attached, as before
	var bp := spawner(true)
	var g: Dictionary = bp.graphs[0]
	wire(g, add(g, "self"), "self", g.nodes[0], "parent")
	check("with a Parent wired it is added there", text_of(bp).contains("add_child(spawned_") and not text_of(bp).contains("__sc_spawn"))
	check("a schematic that is no node says so", not errors_of(spawner_of_nothing()).is_empty())
	done += 1


func spawner_of_nothing() -> Dictionary:
	var bp := blank("RefCounted", [["scene", "PackedScene", ""]])
	var g: Dictionary = bp.graphs[0]
	var s := place(g, "spawn", {"xt": "Transform3D"})
	wire(g, event(g, "go"), "then", s, "exec")
	wire(g, add(g, "var_get", {"name": "scene"}), "value", s, "scene")
	return bp


func copies() -> void:
	for type in ["Array", "Array[int]", "Dictionary", "PackedInt32Array"]:
		var bp := blank("Node", [["a", type, ""], ["b", type, ""], ["c", type, ""]])
		var g: Dictionary = bp.graphs[0]
		var ev := event(g, "go")
		var b := place(g, "var_set", {"name": "b"})
		var c := add(g, "var_set", {"name": "c"})
		wire(g, ev, "then", b, "exec")
		wire(g, b, "then", c, "exec")
		wire(g, add(g, "var_get", {"name": "a"}), "value", b, "value")
		wire(g, add(g, "var_get", {"name": "a"}), "value", c, "value")
		var o: Node = made("set %s" % type, bp)
		o.go()
		if type == "Dictionary":
			o.a["x"] = 1
		else:
			o.a.append(1)
		check("%s: Set makes a copy" % type, o.b.size() == 0)
		check("%s: a Set saved before shares it" % type, o.c.size() == 1)
	# what a function returns can be the list something else keeps
	for pure in [true, false]:
		var fb := blank("Node", [["kept", "Array", ""], ["b", "Array", ""]])
		var fg := Model.new_graph(fb, "items", "function")
		fg.pure = pure
		fg.outputs = [["result", "Array"]]
		var entry: Dictionary = fg.nodes[0]
		var ends: Dictionary = fg.nodes[1]
		wire(fg, entry, "then", ends, "exec")
		wire(fg, add(fg, "var_get", {"name": "kept"}), "value", ends, "r_result")
		var g: Dictionary = fb.graphs[0]
		var ask := add(g, "call_self", {"fn": "items"})
		var into := place(g, "var_set", {"name": "b"})
		wire(g, event(g, "go"), "then", into if pure else ask, "exec")
		if not pure:
			wire(g, ask, "then", into, "exec")
		wire(g, ask, "r_result", into, "value")
		var o: Node = made("set from a function", fb)
		o.kept.append(1)
		o.go()
		o.b.append(2)
		check("Set copies what a %s function returns" % ("pure" if pure else "plain"), o.b.size() == 2 and o.kept.size() == 1, text_of(fb))
	var plain := blank("Node", [["a", "int", "0"], ["b", "int", "0"], ["list", "Array", ""]])
	var pg: Dictionary = plain.graphs[0]
	var set_int := place(pg, "var_set", {"name": "b"})
	wire(pg, event(pg, "go"), "then", set_int, "exec")
	wire(pg, add(pg, "var_get", {"name": "a"}), "value", set_int, "value")
	var set_new := place(pg, "var_set", {"name": "list"})
	wire(pg, set_int, "then", set_new, "exec")
	wire(pg, add(pg, "make_array", {"n": 1}, {"e0": "1"}), "ret", set_new, "value")
	check("a number and a new array are not copied", not text_of(plain).contains("duplicate"), text_of(plain))
	done += 1


func with_object(kind: String, p: Dictionary, ways: Array, placed: bool) -> Dictionary:
	var vars := [["thing", "any", ""]]
	for w in ways:
		vars.append([w, "int", "0"])
	var bp := blank("Node", vars)
	var g: Dictionary = bp.graphs[0]
	var n := place(g, kind, p) if placed else add(g, kind, p)
	wire(g, event(g, "go"), "then", n, "exec")
	wire(g, add(g, "var_get", {"name": "thing"}), "value", n, "obj")
	for w in ways:
		count(g, n, w, w)
	return bp


func gone() -> void:
	var v: Node = made("Is Valid", with_object("is_valid", {}, ["valid", "invalid"], true))
	var c: Node = made("Cast", with_object("cast", {"cls": "Node2D"}, ["then", "fail"], true))
	var old: Node = made("saved Is Valid", with_object("is_valid", {}, ["valid", "invalid"], false))
	var t := Node2D.new()
	root.add_child(t)
	for n in [v, c, old]:
		n.thing = t
		n.go()
	check("a living node is valid and casts", v.valid == 1 and c.then == 1 and old.valid == 1)
	t.queue_free()
	v.go()
	old.go()
	check("a node Destroy Node was called on is not valid", v.invalid == 1 and v.valid == 1)
	check("an Is Valid saved before still says it is", old.valid == 2)
	await process_frame
	await process_frame
	v.go()
	c.go()
	check("once it is gone it is not valid, and a cast fails", v.invalid == 2 and c.fail == 1, "%d %d" % [v.invalid, c.fail])
	v.thing = null
	c.thing = null
	v.go()
	c.go()
	check("the same for nothing at all", v.invalid == 3 and c.fail == 2)
	c.thing = root
	c.go()
	check("and a cast to another class", c.fail == 3)
	# a value that is worked out, not named: worked out once
	var bp := blank("Node", [["valid", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var n := place(g, "is_valid")
	wire(g, event(g, "go"), "then", n, "exec")
	wire(g, add(g, "call", {"cls": "Node", "method": "get_parent"}), "ret", n, "obj")
	count(g, n, "valid", "valid")
	var o: Node = made("Is Valid on a call", bp)
	o.go()
	check("a call is asked once", o.valid == 1 and text_of(bp).count("get_parent()") == 1, text_of(bp))
	done += 1


func with_action(placed: bool) -> Dictionary:
	var bp := blank("Node", [["down", "int", "0"], ["up", "int", "0"]])
	var g: Dictionary = bp.graphs[0]
	var n := place(g, "input_action", {"action": "sc_fire"}) if placed else add(g, "input_action", {"action": "sc_fire"})
	count(g, n, "pressed", "down")
	count(g, n, "released", "up")
	return bp


func motion(axis: int, value: float, device := 0) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis as JoyAxis
	ev.axis_value = value
	ev.device = device
	Input.parse_input_event(ev)


func input() -> void:
	InputMap.add_action("sc_fire", 0.5)
	for axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
		var m := InputEventJoypadMotion.new()
		m.axis = axis
		m.axis_value = 1.0
		m.device = -1
		InputMap.action_add_event("sc_fire", m)
	var k := InputEventKey.new()
	k.keycode = KEY_F
	InputMap.action_add_event("sc_fire", k)
	var o: Node = made("Input Action", with_action(true))
	var old: Node = made("saved Input Action", with_action(false))
	var counts := func() -> Array: return [o.down, o.up]
	for v in [0.2, 0.6, 0.7, 0.8, 0.9, 1.0]:
		motion(JOY_AXIS_TRIGGER_RIGHT, v)
		await process_frame
	check("squeezing a trigger is one press", counts.call() == [1, 0], str(counts.call()))
	check("an Input Action saved before counts every move", old.down == 5, str(old.down))
	for v in [0.8, 0.3, 0.2, 0.1, 0.0]:
		motion(JOY_AXIS_TRIGGER_RIGHT, v)
		await process_frame
	check("letting it go is one release", counts.call() == [1, 1], str(counts.call()))
	for v in [0.6, 0.9, 1.0, 0.4, 0.1, 0.7, 0.0]:
		motion(JOY_AXIS_TRIGGER_RIGHT, v)
	Input.flush_buffered_events()
	await process_frame
	check("two quick squeezes within one frame are two", counts.call() == [3, 3], str(counts.call()))
	motion(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	motion(JOY_AXIS_TRIGGER_LEFT, 0.05)
	motion(JOY_AXIS_TRIGGER_RIGHT, 0.9)
	motion(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	Input.flush_buffered_events()
	await process_frame
	check("the other trigger moving a little changes nothing", counts.call() == [4, 4], str(counts.call()))
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_F
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame
	check("a key is as it was", counts.call() == [5, 5], str(counts.call()))
	o.free()
	old.free()
	InputMap.erase_action("sc_fire")
	done += 1


func bodies() -> void:
	for three in [true, false]:
		var hits := []
		for placed in [true, false]:
			var cls := "RigidBody3D" if three else "RigidBody2D"
			var bp := blank(cls, [["hits", "int", "0"]])
			var g: Dictionary = bp.graphs[0]
			var p := {"path": ".", "signal": "body_entered", "cls": cls, "args": [["body", "Node"]]}
			count(g, place(g, "signal_event", p) if placed else add(g, "signal_event", p), "then", "hits")
			var b: Node = made("%s hit" % cls, bp, null)
			var shape: Node = CollisionShape3D.new() if three else CollisionShape2D.new()
			shape.shape = BoxShape3D.new() if three else RectangleShape2D.new()
			b.add_child(shape)
			var floor_: Node = StaticBody3D.new() if three else StaticBody2D.new()
			floor_.add_child(shape.duplicate())
			var x := 100.0 if placed else 0.0
			floor_.position = Vector3(x, -1.2, 0) if three else Vector2(x, 24)
			b.position = Vector3(x, 0, 0) if three else Vector2(x, 0)
			root.add_child(floor_)
			root.add_child(b)
			hits.append(b)
		await seconds(1.0)
		check("a rigid body's hit event runs (%s)" % ("3D" if three else "2D"), hits[0].hits > 0, str(hits[0].hits))
		check("one saved before is written as it was", hits[1].hits == 0 and not hits[1].contact_monitor)
	check("an Area's overlap event needs nothing", not R.placed("signal_event", {"cls": "Area3D", "signal": "body_entered"}).has("contacts"))
	done += 1


func value(op: String, a: Array, b: Array, ret := "any") -> Array:
	var bp := blank("Node", [["a", a[0], ""], ["b", b[0], ""], ["r", ret, ""]])
	var g: Dictionary = bp.graphs[0]
	var m := add(g, "math", {"op": op, "n": 2})
	wire(g, add(g, "var_get", {"name": "a"}), "value", m, "a0")
	wire(g, add(g, "var_get", {"name": "b"}), "value", m, "a1")
	var s := add(g, "var_set", {"name": "r"})
	wire(g, event(g, "go"), "then", s, "exec")
	wire(g, m, "ret" if g.nodes.is_empty() else String(R.describe(m, bp, g).outs[0].id), s, "value")
	var errors := errors_of(bp)
	if not errors.is_empty():
		return errors
	var o: Node = made("%s %s %s" % [a[0], op, b[0]], bp)
	if o == null:
		return []
	o.a = a[1]
	o.b = b[1]
	o.go()
	return [o.r]


func maths() -> void:
	check("text + a whole number", value("+", ["String", "Score: "], ["int", 5]) == ["Score: 5"])
	check("a number + text", value("+", ["float", 1.5], ["String", " s"]) == ["1.5 s"])
	check("text + a vector", value("+", ["String", "at "], ["Vector2", Vector2(1, 2)]) == ["at (1.0, 2.0)"])
	check("text + text is left alone", value("+", ["String", "a"], ["String", "b"]) == ["ab"])
	check("remainder of floats", is_equal_approx(value("%", ["float", 5.5], ["float", 2.0])[0], 1.5))
	check("remainder of a float and a whole number", is_equal_approx(value("%", ["float", 5.5], ["int", 2])[0], 1.5))
	check("remainder of whole numbers", value("%", ["int", 5], ["int", 2]) == [1])
	check("text % value still fills in the text", value("%", ["String", "%.1f"], ["float", 2.0]) == ["2.0"])
	var said: Array = value("==", ["String", "5"], ["int", 5])
	check("comparing text with a number says what to do", said.size() == 1 and String(said[0]).contains("To String"), str(said))
	done += 1


## The same for the nodes whose line asks whether something is still there.
func more_edits() -> void:
	for it in [["is_valid", {}, ["valid", "invalid"]], ["cast", {"cls": "Node2D"}, ["then", "fail"]]]:
		var bp := with_object(it[0], it[1], it[2], true)
		var code := Model.normalize_code(text_of(bp))
		var changed := code.replace("\t%s += 1" % it[2][0], "\t%s += 2" % it[2][0])
		var out := Sync.new().reimport(bp, Model.build_source(changed, bp))
		check("an edit below %s comes back into the graph" % it[0], changed != code and out.ok, str(out.report.refused))
	done += 1


## One value node's result, with values typed into its pins.
func answer(id: String, d: Dictionary, of := "Node") -> Variant:
	var bp := blank(of, [["r", "any", ""]])
	var g: Dictionary = bp.graphs[0]
	var s := add(g, "var_set", {"name": "r"})
	wire(g, event(g, "go"), "then", s, "exec")
	wire(g, add(g, "tpl", {"id": id}, d), "ret", s, "value")
	var o: Node = made(id, bp)
	o.go()
	var r: Variant = o.r
	o.free()
	return r


func acted(id: String, d: Dictionary, of: String) -> Node:
	var bp := blank(of)
	var g: Dictionary = bp.graphs[0]
	wire(g, event(g, "go"), "then", add(g, "tpl", {"id": id}, d), "exec")
	return made(id, bp)


func small_nodes() -> void:
	var o: Node = acted("add_local_rotation", {"degrees": "Vector3(0, 90, 0)"}, "Node3D")
	o.scale = Vector3(2, 2, 2)
	o.go()
	check("Add Local Rotation turns by degrees", o.rotation_degrees.is_equal_approx(Vector3(0, 90, 0)) and o.scale.is_equal_approx(Vector3(2, 2, 2)), str(o.rotation_degrees))
	o = acted("add_world_rotation", {"degrees": "Vector3(0, 90, 0)"}, "Node3D")
	o.rotation_degrees = Vector3(0, 0, 90)
	o.go()
	check("Add World Rotation turns around the world's axes", o.global_basis.x.is_equal_approx(Vector3.UP) and o.global_basis.z.is_equal_approx(Vector3.RIGHT), str(o.global_basis))
	o = acted("add_rotation_2d", {"degrees": "90.0"}, "Node2D")
	o.go()
	check("Add Rotation (2D) turns by degrees", is_equal_approx(o.rotation_degrees, 90.0))
	o = acted("set_hidden", {}, "Node2D")
	o.go()
	check("Set Actor Hidden In Game hides", not o.visible)
	check("Find Look at Rotation is in degrees", answer("look_at_rotation", {"to": "Vector3(-5, 0, 0)"}).is_equal_approx(Vector3(0, 90, 0)))
	check("Find Look at Rotation (2D) is in degrees", is_equal_approx(answer("look_at_rotation_2d", {"to": "Vector2(0, 5)"}), 90.0))
	check("Map Range Clamped stays inside", answer("map_range_clamped", {"value": "5.0", "out_b": "10.0"}) == 10.0
		and answer("map_range_clamped", {"value": "0.25", "out_a": "10.0", "out_b": "0.0"}) == 7.5)
	check("Safe Divide", answer("safe_divide", {"b": "0.0"}) == 0.0 and answer("safe_divide", {"a": "3.0", "b": "2.0"}) == 1.5)
	check("Last Index", answer("last_index", {"array": "[1, 2, 3]"}) == 2)
	check("Is Valid Index", answer("is_valid_index", {"array": "[1, 2]", "index": "1"}) and not answer("is_valid_index", {"array": "[1, 2]", "index": "2"})
		and not answer("is_valid_index", {"array": "[1, 2]", "index": "-1"}))
	check("Is Valid as a value", not answer("is_valid_value", {}) and answer("is_valid_value", {"obj": "self"}))
	check("Is Falling", answer("is_falling", {}, "CharacterBody3D"))
	var walker: Node = acted("add_movement_input", {"direction": "Vector3(3, 0, 0)", "speed": "6.0"}, "CharacterBody3D")
	for i in 4:
		await physics_frame
		walker.go()
	check("Add Movement Input walks at its speed and falls", is_equal_approx(walker.velocity.x, 6.0) and walker.velocity.y < 0.0 and walker.position.x > 0.0, str(walker.velocity))
	done += 1


## Names Godot would refuse, and what Godot says when it stops the game.
func words() -> void:
	var bp := blank("Node2D")
	for bad in [["var", "name"], ["var", "position"], ["var", "class"], ["function", "rotate"], ["dispatcher", "ready"], ["local", "if"]]:
		check("%s can't be a %s" % [bad[1], bad[0]], R.name_problem(bp, bad[0], bad[1]) != "")
	for good in [["var", "Name"], ["var", "speed"], ["function", "_ready"], ["local", "position"], ["macro", "rotate"], ["var", R.free_name("name")]]:
		check("%s can be a %s" % [good[1], good[0]], R.name_problem(bp, good[0], good[1]) == "", R.name_problem(bp, good[0], good[1]))
	done += 1


## An edit in the script's text comes back into the graph with these nodes in it.
func edits() -> void:
	var bp := spawner(true, true, false, true)
	var g: Dictionary = bp.graphs[0]
	var act := place(g, "input_action", {"action": "ui_accept"})
	wire(g, act, "pressed", add(g, "print", {}, {"text": "\"a\""}), "exec")
	var code := Model.normalize_code(text_of(bp))
	var gs := GDScript.new()
	gs.source_code = code
	check("the script to edit loads", gs.reload() == OK, code)
	var changed := code.replace("\tlast = __sc_spawn(", "\tprint(\"spawned\")\n\tlast = __sc_spawn(")
	check("there is a line to edit", changed != code, code)
	var out := Sync.new().reimport(bp, Model.build_source(changed, bp))
	check("an edit beside a Spawn Scene comes back into the graph", out.ok, str(out.report.refused) + str(out.report.get("first_difference", "")))
	if out.ok:
		var spawns := []
		for n in out.bp.graphs[0].nodes:
			if n.kind == "spawn":
				spawns.append(n)
		check("it is still a Spawn Scene that adds to the scene", spawns.size() == 1 and spawns[0].p.get("world", false), str(spawns))
		check("and the code is the edited one", Model.normalize_code(text_of(out.bp)).contains("print(\"spawned\")"))
	done += 1


func _initialize() -> void:
	await process_frame
	await delays()
	await spawning()
	copies()
	await gone()
	await input()
	await bodies()
	maths()
	edits()
	more_edits()
	await small_nodes()
	words()
	check("every section ran to its end", done == 11, str(done))
	print("test_unreal: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
