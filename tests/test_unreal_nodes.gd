extends SceneTree
## The nodes of core/sc_unreal.gd: each one is accepted by Godot with everything wired, and the ones that do more than
## a line are run.
## Run: godot --headless --path . --script res://tests/test_unreal_nodes.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const Unreal := preload("res://addons/schematic/core/sc_unreal.gd")
var fails := 0
var done := 0


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", label, detail if not ok else ""])
	if not ok:
		fails += 1


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into: String) -> void:
	g.wires.append([a.id, out, b.id, into])


## An object with one of these nodes in it: `go()` runs it, each input is a variable in_<pin>, each output out_<pin>.
func holder(id: String, self_class: String) -> Object:
	var bp := Model.new_schematic(self_class, "")
	var g: Dictionary = bp.graphs[0]
	g.nodes.clear()
	g.wires.clear()
	var t := R.template_of({"id": id})
	var n := Model.add_node(g, "tpl", Vector2.ZERO, {"id": id})
	var last := Model.add_node(g, "custom_event", Vector2.ZERO, {"name": "go", "params": []})
	if not t.get("pure", false):
		wire(g, last, "then", n, "exec")
		last = n
	for pin in t.ins:
		var type := String(pin[2])
		if String(pin[3]) == "self" or type == "any":
			continue
		bp.variables.append({"name": "in_" + pin[0], "type": type, "default": pin[3]})
		wire(g, Model.add_node(g, "var_get", Vector2.ZERO, {"name": "in_" + pin[0]}), "value", n, pin[0])
	for pin in t.outs:
		bp.variables.append({"name": "out_" + pin[0], "type": pin[2], "default": ""})
		var s := Model.add_node(g, "var_set", Vector2.ZERO, {"name": "out_" + pin[0]})
		wire(g, last, "then", s, "exec")
		wire(g, n, pin[0], s, "value")
		last = s
	var c := Compiler.new()
	var code := c.compile(bp)
	var gs := GDScript.new()
	gs.source_code = code
	var errors := c.errors.filter(func(e): return not e.w)
	var ok := errors.is_empty() and gs.reload() == OK
	check("%s: Godot takes it" % t.title, ok and not code.contains("addons/"), "%s\n%s" % [errors, code])
	return gs.new() if ok else null


## Its outputs after one run, with these inputs. `at`: where the object is put.
func run(id: String, inputs := {}, self_class := "Node3D", under: Node = null) -> Dictionary:
	var o := holder(id, self_class)
	if o == null:
		return {}
	if o is Node:
		(under if under != null else current_scene as Node).add_child(o)
	for k in inputs:
		o.set("in_" + k, inputs[k])
	o.call("go")
	var out := {}
	for p in o.get_property_list():
		if String(p.name).begins_with("out_"):
			out[String(p.name).substr(4)] = o.get(p.name)
	out["self"] = o
	return out


func frames(n: int) -> void:
	for i in n:
		await process_frame


func near(a: Variant, b: Variant) -> bool:
	return a.is_equal_approx(b) if a is Vector3 or a is Vector2 else is_equal_approx(a, b)


func every() -> void:
	var needs := {"set_place_2d": "Node2D", "set_gravity": "RigidBody3D", "set_simulate": "RigidBody2D"}
	for id in Unreal.templates():
		var o := holder(id, needs.get(id, "Node3D"))
		if o is Node:
			o.free()
	done += 1


func body(three: bool, at: Variant, hurt := false) -> Node:
	var b: Node = StaticBody3D.new() if three else StaticBody2D.new()
	var s: Node = CollisionShape3D.new() if three else CollisionShape2D.new()
	s.shape = BoxShape3D.new() if three else RectangleShape2D.new()   # 1 x 1 x 1, and 20 x 20
	b.add_child(s)
	if hurt:
		var gs := GDScript.new()
		gs.source_code = "extends %s\nvar hurt := 0.0\nfunc take_damage(amount: float) -> void:\n\thurt += amount\n" % b.get_class()
		gs.reload()
		b.set_script(gs)
	b.position = at
	current_scene.add_child(b)
	return b


func traces() -> void:
	for three in [true, false]:
		var d := "3d" if three else "2d"
		var at: Variant = Vector3(5, 0, 0) if three else Vector2(100, 0)
		var target := body(three, at, true)
		var side: Variant = Vector3(5, 0.8, 0) if three else Vector2(100, 15)
		var radius := 0.5 if three else 10.0
		await physics_frame
		await physics_frame
		var hit: Dictionary = run("line_trace_" + d, {"to": at * 2}).hit
		check("Line Trace %s finds the body" % d, hit.get("collider") == target, str(hit))
		var b := run("break_hit_" + d, {"hit": hit})
		check("Break Hit Result %s" % d, b.blocking and b.actor == target and near(b.location, at - at.normalized() * (0.5 if three else 10.0)) and near(b.normal, -at.normalized()), str(b))
		b = run("break_hit_" + d, {"hit": {}})
		check("... of nothing", not b.blocking and b.actor == null)
		var up: Variant = side - at
		check("a line beside it misses", run("line_trace_" + d, {"from": up, "to": at * 2 + up}).hit.is_empty())
		hit = run("sphere_trace_" + d, {"from": up, "to": at * 2 + up, "radius": radius}).hit
		check("a sphere there touches it (%s)" % d, hit.get("collider") == target and hit.has("position"), str(hit))
		check("and one further off doesn't", run("sphere_trace_" + d, {"from": up * 3, "to": at * 2 + up * 3, "radius": radius}).hit.is_empty())
		check("Sphere Overlap %s" % d, run("sphere_overlap_" + d, {"origin": side, "radius": radius}).ret == [target] and run("sphere_overlap_" + d, {"radius": radius}).ret.is_empty())
		run("radial_damage_" + d, {"origin": side, "radius": radius, "amount": 3.0})
		run("apply_damage", {"target": target, "amount": 4.0})
		run("apply_damage", {"target": current_scene})
		run("apply_damage", {"target": null})
		check("damage arrives (%s)" % d, target.hurt == 7.0, str(target.hurt))
		var crowd := []
		for i in 70:
			crowd.append(body(three, at * 20, true))
		await physics_frame
		await physics_frame
		check("Sphere Overlap %s finds all of a crowd" % d, run("sphere_overlap_" + d, {"origin": at * 20, "radius": radius}).ret.size() == 70)
		run("radial_damage_" + d, {"origin": at * 20, "radius": radius, "amount": 1.0})
		check("Apply Radial Damage %s reaches all of them" % d, crowd.all(func(c): return c.hurt == 1.0))
		for c in crowd:
			c.free()
		var from: Object = holder("set_collision", target.get_class())
		target.add_sibling(from)
		target.reparent(from)
		from.in_enabled = false
		from.go()
		await physics_frame
		await physics_frame
		check("Set Actor Enable Collision off (%s)" % d, run("line_trace_" + d, {"to": at * 2}).hit.is_empty())
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	cam.position = Vector3(0, 50, 0)
	cam.make_current()
	var under := body(true, Vector3(0, 50, -10))
	under.scale = Vector3(100, 100, 1)
	await physics_frame
	await physics_frame
	var seen: Dictionary = run("hit_under_cursor").hit
	check("Get Hit Result Under Cursor", seen.get("collider") == under, str(seen))
	done += 1


func particles_left() -> int:
	return root.find_children("*", "CPUParticles3D", true, false).size() + root.find_children("*", "AudioStreamPlayer3D", true, false).size() \
		+ root.find_children("*", "MeshInstance3D", true, false).size()


func effects() -> void:
	var p := CPUParticles3D.new()
	p.lifetime = 0.5   # (long enough that a slow first frame does not finish it)
	p.emitting = false
	var ps := PackedScene.new()
	ps.pack(p)
	p.free()
	run("spawn_effect_3d", {"scene": ps, "at": Vector3(1, 2, 3)})
	var wav := AudioStreamWAV.new()
	var data := PackedByteArray()
	data.resize(2000)
	wav.data = data
	run("play_sound_3d", {"sound": wav, "at": Vector3(4, 5, 6)})
	run("play_sound", {"sound": wav})
	run("debug_sphere", {"radius": 2.0, "seconds": 0.1})
	run("debug_line")
	await frames(1)
	var found := root.find_children("*", "CPUParticles3D", true, false)
	check("Spawn Effect at Location is there and plays", found.size() == 1 and found[0].global_position == Vector3(1, 2, 3) and found[0].emitting, str(found.map(func(f): return [f.global_position, f.emitting])))
	found = root.find_children("*", "AudioStreamPlayer3D", true, false)
	check("Play Sound at Location is there and plays", found.size() == 1 and found[0].global_position == Vector3(4, 5, 6) and found[0].playing)
	check("the debug shapes are drawn", root.find_children("*", "MeshInstance3D", true, false).size() >= 1)
	var until := Time.get_ticks_msec() + 4000
	while particles_left() > 0 and Time.get_ticks_msec() < until:
		await process_frame
	check("all of them are gone afterwards", particles_left() == 0, str(particles_left()))

	# from inside a SubViewport they belong to that one
	var view := SubViewport.new()
	view.own_world_3d = true
	root.add_child(view)
	var main := current_scene
	var inner := Node3D.new()
	view.add_child(inner)
	for it in [["spawn_effect_3d", {"scene": ps}, "CPUParticles3D"], ["play_sound_3d", {"sound": wav}, "AudioStreamPlayer3D"], ["debug_line", {"seconds": 5.0}, "MeshInstance3D"]]:
		run(it[0], it[1], "Node3D", inner)
		await frames(1)
		check("%s in a SubViewport stays in it" % it[0], view.find_children("*", it[2], true, false).size() == 1)
	view.free()
	check("(the scene is still the same)", current_scene == main)

	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var shared := StandardMaterial3D.new()
	mesh.mesh.material = shared
	current_scene.add_child(mesh)
	var own: Material = run("dynamic_material", {"target": mesh}).ret
	check("Create Dynamic Material Instance", own != shared and mesh.get_active_material(0) == own)

	var a := Camera3D.new()
	var b := Camera3D.new()
	current_scene.add_child(a)
	current_scene.add_child(b)
	b.position = Vector3(10, 0, 0)
	a.make_current()
	run("view_target", {"camera": b, "seconds": 0.3})
	await frames(2)
	var mid := root.get_camera_3d()
	check("Set View Target with Blend glides", mid != a and mid != b)
	await create_timer(0.5).timeout
	check("and arrives", root.get_camera_3d() == b and not is_instance_valid(mid))
	run("camera_shake", {"strength": 1.0, "seconds": 0.3})
	await frames(2)
	var moved := b.h_offset != 0.0
	run("camera_shake", {"strength": 1.0, "seconds": 0.3})
	await create_timer(0.5).timeout
	check("Play Camera Shake shakes and ends where it was", moved and is_zero_approx(b.h_offset) and is_zero_approx(b.v_offset))
	done += 1


func game() -> void:
	var data := {"level": 3, "at": Vector3(1, 2, 3), "names": ["a"]}
	check("Does Save Game Exist: no", not run("save_exists", {"slot": "sc_test"}).ret)
	check("Load Game without one is empty", run("load_game", {"slot": "sc_test"}).ret == {})
	check("Save Game", run("save_game", {"slot": "sc_test", "data": data}).ret)
	check("Load Game gives it back", run("load_game", {"slot": "sc_test"}).ret == data and run("save_exists", {"slot": "sc_test"}).ret)
	run("delete_save", {"slot": "sc_test"})
	check("Delete Game in Slot", not run("save_exists", {"slot": "sc_test"}).ret)

	var brief: Node = run("life_span", {"seconds": 0.1}).self
	await create_timer(0.3).timeout
	check("Set Life Span", not is_instance_valid(brief))
	var timer := Timer.new()
	current_scene.add_child(timer)
	timer.start(5.0)
	check("Is Timer Active", run("timer_active", {"timer": timer}).ret)
	run("pause_timer", {"timer": timer})
	check("not when paused", timer.paused and not run("timer_active", {"timer": timer}).ret)
	run("unpause_timer", {"timer": timer})
	check("and again after", run("timer_active", {"timer": timer}).ret)
	check("Get All Nodes of Class", run("all_of_class").ret.all(func(n): return n is Node2D))

	var panel := Label.new()
	var ps := PackedScene.new()
	ps.pack(panel)
	panel.free()
	var made: Control = run("create_widget", {"scene": ps}).ret
	run("add_to_viewport", {"widget": made})
	await frames(2)
	var layer := made.get_parent()
	check("Create Widget, Add to Viewport", made.is_inside_tree() and layer is CanvasLayer)
	made.queue_free()
	await frames(3)
	check("destroying it leaves nothing behind", not is_instance_valid(layer))

	var o: Node3D = run("look_yaw", {"value": 10.0}).self
	check("Add Controller Yaw Input", near(o.rotation_degrees, Vector3(0, -10, 0)))
	var head := Node3D.new()
	current_scene.add_child(head)
	run("look_pitch", {"target": head, "value": 200.0})
	check("Add Controller Pitch Input stops at straight down", near(head.rotation_degrees.x, -89.0))
	o = run("set_place_3d", {"location": Vector3(1, 2, 3), "degrees": Vector3(0, 90, 0)}).self
	check("Set Location and Rotation", near(o.global_position, Vector3(1, 2, 3)) and near(o.global_rotation_degrees, Vector3(0, 90, 0)))
	done += 1


func maths() -> void:
	check("Sin (Degrees)", near(run("sin_deg", {"a": 90.0}).ret, 1.0) and near(run("atan2_deg", {"y": 1.0, "x": 0.0}).ret, 90.0) and near(run("acos_deg", {"a": 0.0}).ret, 90.0))
	check("Truncate", run("truncate", {"value": -2.7}).ret == -2)
	check("Random Unit Vector", near(run("random_unit_3d").ret.length(), 1.0) and near(run("random_unit_2d").ret.length(), 1.0))
	check("Random Bool with Weight", run("random_bool_weight", {"weight": 1.0}).ret and not run("random_bool_weight", {"weight": 0.0}).ret)
	check("Make Rotator", run("make_rotator", {"roll": 1.0, "pitch": 2.0, "yaw": 3.0}).ret == Vector3(2, 3, 1))
	var b := run("break_rotator", {"r": Vector3(2, 3, 1)})
	check("Break Rotator", b.roll == 1.0 and b.pitch == 2.0 and b.yaw == 3.0)
	var half: Vector3 = run("lerp_rotation", {"a": Vector3(0, 170, 0), "b": Vector3(0, -170, 0)}).ret
	check("Lerp (Rotation) goes the short way", near(absf(half.y), 180.0), str(half))
	done += 1


func _initialize() -> void:
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	R.ensure_api()   # (the nodes are registered with it)
	every()
	await traces()
	await effects()
	await game()
	maths()
	check("every section ran to its end", done == 5, str(done))
	print("UNREAL NODES FAILS: %d" % fails)
	quit(1 if fails else 0)
