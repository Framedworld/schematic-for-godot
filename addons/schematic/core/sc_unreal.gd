@tool
extends RefCounted
## Nodes for what Unreal has a single node for and Godot takes a few lines: traces, sounds and effects at a place, save
## slots, mouse and input modes, timers, trigonometry in degrees... Template nodes like those in sc_registry.gd, and
## like them written into the script as plain GDScript, with nothing left that needs the addon.
## Their Unreal names are in sc_aliases.gd. Rotations are in degrees throughout.

const V3 := "Vector3(0, 0, 0)"
const V2 := "Vector2(0, 0)"


## id -> template, in the order the menu's categories list them.
static func templates() -> Dictionary:
	var out := {}
	_actors(out)
	_tracing(out)
	_effects(out)
	_screen(out)
	_game(out)
	_maths(out)
	return out


## A node that gives a value and does nothing else.
static func _value(title: String, cat: String, tip: String, ins: Array, type: String, code: String, more := {}) -> Dictionary:
	var t := {"title": title, "cat": cat, "pure": true, "tip": tip, "ins": ins, "outs": [["ret", "Return Value", type]], "exprs": {"ret": code}}
	t.merge(more, true)
	return t


## A node that does something.
static func _do(title: String, cat: String, tip: String, ins: Array, lines: Array, more := {}) -> Dictionary:
	var t := {"title": title, "cat": cat, "tip": tip, "ins": ins, "outs": [], "lines": lines}
	t.merge(more, true)
	return t


## A function the script gets once, however many nodes call it: "func ...:" and its lines, indented with tabs.
static func _helper(header: String, lines: Array) -> Dictionary:
	return {"node": true, "helper": [header.get_slice("(", 0).trim_prefix("func "), header,
		lines.map(func(l): return [String(l).length() - String(l).lstrip("\t").length() + 1, String(l).lstrip("\t")])]}


static func _actors(out: Dictionary) -> void:
	var place := "Transform"
	out["set_place_3d"] = _do("Set Location and Rotation (3D)", place, "Moves and turns a 3D node, in the world. The rotation is in degrees.",
		[["target", "Target", "Node3D", "self"], ["location", "New Location", "Vector3", V3], ["degrees", "New Rotation (degrees)", "Vector3", V3]],
		["{target}.global_position = {location}", "{target}.global_rotation_degrees = {degrees}"])
	out["set_place_2d"] = _do("Set Location and Rotation (2D)", place, "Moves and turns a 2D node, in the world. The rotation is in degrees.",
		[["target", "Target", "Node2D", "self"], ["location", "New Location", "Vector2", V2], ["degrees", "New Rotation (degrees)", "float", "0.0"]],
		["{target}.global_position = {location}", "{target}.global_rotation_degrees = {degrees}"])
	out["all_of_class"] = _value("Get All Nodes of Class", "Game", "Every node of the running game that is of a class: a class name such as Node2D, or one of your own.",
		[["type", "Class", "any", "Node2D"]], "Array[Node]", "__sc_all_of_class({type})",
		_helper("func __sc_all_of_class(type: Variant) -> Array[Node]:", [
			"var found: Array[Node] = []",
			"for node in get_tree().root.find_children(\"*\", \"\", true, false):",
			"\tif is_instance_of(node, type):", "\t\tfound.append(node)", "return found"]))
	out["apply_damage"] = _do("Apply Damage", "Game|Damage", "Calls take_damage on something, if it has that function: the Health starter does, and Event AnyDamage makes one.",
		[["target", "Damaged Actor", "Node", ""], ["amount", "Base Damage", "float", "10.0"]], ["__sc_damage({target}, {amount})"],
		_helper("func __sc_damage(target: Node, amount: float) -> void:", [
			"if is_instance_valid(target) and target.has_method(&\"take_damage\"):", "\ttarget.call(&\"take_damage\", amount)"]))
	for dim in ["3", "2"]:
		var v: String = "Vector" + dim
		out["radial_damage_%sd" % dim] = _do("Apply Radial Damage (%sD)" % dim, "Game|Damage",
			"Calls take_damage on every body and area within a radius that has that function.",
			[["origin", "Origin", v, V3 if dim == "3" else V2], ["radius", "Damage Radius", "float", "5.0" if dim == "3" else "100.0"], ["amount", "Base Damage", "float", "10.0"]],
			["__sc_radial_damage_%sd({origin}, {radius}, {amount})" % dim],
			_helper("func __sc_radial_damage_%sd(origin: %s, radius: float, amount: float) -> void:" % [dim, v], _shape_query(dim) + _all_hits(dim) + [
				"var done: Array = []",
				"for hit in hits:",
				"\tif not done.has(hit.collider) and hit.collider.has_method(&\"take_damage\"):",
				"\t\tdone.append(hit.collider)",
				"\t\thit.collider.call(&\"take_damage\", amount)"]))
	out["set_collision"] = _do("Set Actor Enable Collision", "Game", "Turns all collision shapes under a node off or on.",
		[["target", "Target", "Node", "self"], ["enabled", "New Actor Enable Collision", "bool", "true"]], ["__sc_set_collision({target}, {enabled})"],
		_helper("func __sc_set_collision(target: Node, enabled: bool) -> void:", [
			"for shape in target.find_children(\"*\", \"\", true, false):",
			"\tif shape is CollisionShape3D or shape is CollisionShape2D or shape is CollisionPolygon3D or shape is CollisionPolygon2D:",
			"\t\tshape.set_deferred(&\"disabled\", not enabled)"]))
	out["set_gravity"] = _do("Set Enable Gravity", "Game|Physics", "Whether a rigid body falls.",
		[["target", "Target (rigid body)", "any", "self"], ["enabled", "Gravity Enabled", "bool", "true"]], ["{target}.gravity_scale = 1.0 if {enabled} else 0.0"])
	out["set_simulate"] = _do("Set Simulate Physics", "Game|Physics", "Whether a rigid body moves by physics, or stays where it is put.",
		[["target", "Target (rigid body)", "any", "self"], ["simulate", "Simulate", "bool", "true"]], ["{target}.freeze = not {simulate}"])
	out["life_span"] = _do("Set Life Span", "Game", "Destroys a node after this many seconds. The time stands still while the game is paused.",
		[["target", "Target", "Node", "self"], ["seconds", "In Lifespan", "float", "5.0"]],
		["get_tree().create_timer({seconds}, false).timeout.connect({target}.queue_free)"], {"node": true})
	out["look_yaw"] = _do("Add Controller Yaw Input", "Game|Character", "Turns a character left or right by degrees: positive is to the right, as the mouse moves.",
		[["target", "Target", "Node3D", "self"], ["value", "Val (degrees)", "float", "0.0"]], ["{target}.rotation_degrees.y -= {value}"])
	out["look_pitch"] = _do("Add Controller Pitch Input", "Game|Character", "Tilts a camera (or the arm it is on) by degrees, no further than straight up or down: positive is down, as the mouse moves.",
		[["target", "Camera", "Node3D", ""], ["value", "Val (degrees)", "float", "0.0"]],
		["{target}.rotation_degrees.x = clampf({target}.rotation_degrees.x - {value}, -89.0, 89.0)"])
	out["random_reachable"] = _value("Get Random Reachable Point", "Game|Navigation", "A random point of the navigation mesh of the 3D world, for a Navigation Agent's Target Position.",
		[], "Vector3", "NavigationServer3D.map_get_random_point(get_viewport().find_world_3d().navigation_map, 1, true)", {"node": true})


## The lines that make `query`, for everything a sphere (circle) at `origin` touches.
static func _shape_query(dim: String) -> Array:
	return ["var shape := %s.new()" % ("SphereShape3D" if dim == "3" else "CircleShape2D"), "shape.radius = radius",
		"var query := PhysicsShapeQueryParameters%sD.new()" % dim, "query.shape = shape",
		"query.transform.origin = origin", "query.collide_with_areas = true"]


## The lines that make `hits`, everything `query` touches. (Godot stops at a number it is given: asked again with a
## higher one until there is room left.)
static func _all_hits(dim: String) -> Array:
	return ["var space := get_viewport().find_world_%sd().direct_space_state" % dim, "var most := 32",
		"var hits := space.intersect_shape(query, most)",
		"while hits.size() >= most:", "\tmost *= 2", "\thits = space.intersect_shape(query, most)"]


static func _tracing(out: Dictionary) -> void:
	for dim in ["3", "2"]:
		var v: String = "Vector" + dim
		var zero := V3 if dim == "3" else V2
		var end := "Vector3(0, 0, -10)" if dim == "3" else "Vector2(100, 0)"
		var space: String = "get_viewport().find_world_%sd().direct_space_state" % dim
		var ins := [["from", "Start", v, zero], ["to", "End", v, end], ["mask", "Collision Mask", "int", "1"], ["ignore", "Actor to Ignore", "Node", "self"]]
		var ignore := ["if ignore is CollisionObject%sD:" % dim, "\tquery.exclude = [ignore.get_rid()]"]
		var tip: String = "Gives the Hit Result: put a Break Hit Result (%sD) on it to see whether something was hit, what and where. Best used from Event Physics Tick." % dim
		out["line_trace_%sd" % dim] = {"title": "Line Trace (%sD)" % dim, "cat": "Game|Collision", "search": "raycast ray cast hit", "always": true,
			"tip": "Looks along a line for the first body in the way. " + tip, "ins": ins, "outs": [["hit", "Out Hit", "Dictionary"]],
			"exprs": {"hit": "__sc_line_trace_%sd({from}, {to}, {mask}, {ignore})" % dim}}
		out["line_trace_%sd" % dim].merge(_helper("func __sc_line_trace_%sd(from: %s, to: %s, mask: int, ignore: Node) -> Dictionary:" % [dim, v, v],
			["var query := PhysicsRayQueryParameters%sD.create(from, to, mask)" % dim] + ignore + ["return %s.intersect_ray(query)" % space]))
		var ball: String = "Sphere" if dim == "3" else "Circle"
		out["sphere_trace_%sd" % dim] = {"title": "%s Trace (%sD)" % [ball, dim], "cat": "Game|Collision", "search": "shape cast sweep sphere hit", "always": true,
			"tip": "Looks along a line for the first body a %s would touch. %s" % [ball.to_lower(), tip],
			"ins": ins.slice(0, 2) + [["radius", "Radius", "float", "0.5" if dim == "3" else "16.0"]] + ins.slice(2), "outs": [["hit", "Out Hit", "Dictionary"]],
			"exprs": {"hit": "__sc_sphere_trace_%sd({from}, {to}, {radius}, {mask}, {ignore})" % dim}}
		out["sphere_trace_%sd" % dim].merge(_helper("func __sc_sphere_trace_%sd(origin: %s, to: %s, radius: float, mask: int, ignore: Node) -> Dictionary:" % [dim, v, v],
			_shape_query(dim).slice(0, -1) + ["query.collision_mask = mask", "query.motion = to - origin"] + ignore + [
			"var space := " + space,
			"var reach := space.cast_motion(query)",
			"if reach[1] >= 1.0:", "\treturn {}",
			"query.transform.origin = origin + (to - origin) * reach[1]", "query.motion = %s.ZERO" % v,
			"var rest := space.get_rest_info(query)",
			"if rest.is_empty():", "\treturn {}",
			"return {\"collider\": instance_from_id(rest.collider_id), \"position\": rest.point, \"normal\": rest.normal}"]))
		out["sphere_overlap_%sd" % dim] = _value("%s Overlap Actors (%sD)" % [ball, dim], "Game|Collision", "Every body and area a %s here touches." % ball.to_lower(),
			[["origin", "Position", v, zero], ["radius", "Radius", "float", "5.0" if dim == "3" else "100.0"], ["mask", "Collision Mask", "int", "1"], ["ignore", "Actor to Ignore", "Node", "self"]],
			"Array[Node]", "__sc_sphere_overlap_%sd({origin}, {radius}, {mask}, {ignore})" % dim,
			_helper("func __sc_sphere_overlap_%sd(origin: %s, radius: float, mask: int, ignore: Node) -> Array[Node]:" % [dim, v],
				_shape_query(dim) + ["query.collision_mask = mask"] + ignore + _all_hits(dim) + ["var found: Array[Node] = []",
				"for hit in hits:",
				"\tif not found.has(hit.collider):", "\t\tfound.append(hit.collider)", "return found"]))
		out["break_hit_%sd" % dim] = {"title": "Break Hit Result (%sD)" % dim, "cat": "Game|Collision", "pure": true, "search": "raycast trace hit actor",
			"tip": "What a trace found.", "ins": [["hit", "Hit", "Dictionary", ""]],
			"outs": [["blocking", "Blocking Hit", "bool"], ["actor", "Hit Actor", "Node"], ["location", "Location", v], ["normal", "Normal", v]],
			"exprs": {"blocking": "(not {hit}.is_empty())", "actor": "({hit}.get(\"collider\") as Node)",
				"location": "({hit}.get(\"position\", %s.ZERO) as %s)" % [v, v], "normal": "({hit}.get(\"normal\", %s.ZERO) as %s)" % [v, v]}}
	out["hit_under_cursor"] = {"title": "Get Hit Result Under Cursor", "cat": "Game|Collision", "search": "mouse click pick raycast", "always": true,
		"tip": "The 3D body under the mouse, seen from the current camera. Put a Break Hit Result (3D) on it.",
		"ins": [["mask", "Collision Mask", "int", "1"]], "outs": [["hit", "Hit Result", "Dictionary"]], "exprs": {"hit": "__sc_hit_under_cursor({mask})"}}
	out["hit_under_cursor"].merge(_helper("func __sc_hit_under_cursor(mask: int) -> Dictionary:", [
		"var camera := get_viewport().get_camera_3d()", "if camera == null:", "\treturn {}",
		"var mouse := get_viewport().get_mouse_position()", "var from := camera.project_ray_origin(mouse)",
		"var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(mouse) * camera.far, mask)",
		"return camera.get_world_3d().direct_space_state.intersect_ray(query)"]))
	var draw := _helper("func __sc_draw_debug(from: Vector3, to: Vector3, radius: float, color: Color, seconds: float) -> void:", [
		"var points := PackedVector3Array([from, to])",
		"if radius > 0.0:",
		"\tpoints.clear()",
		"\tfor i in 24:",
		"\t\tfor step: int in [i, i + 1]:",
		"\t\t\tvar round_ := Vector2.from_angle(TAU * step / 24.0) * radius",
		"\t\t\tpoints.append(from + Vector3(round_.x, round_.y, 0.0))",
		"\t\tfor step: int in [i, i + 1]:",
		"\t\t\tvar flat := Vector2.from_angle(TAU * step / 24.0) * radius",
		"\t\t\tpoints.append(from + Vector3(flat.x, 0.0, flat.y))",
		"var mesh := ImmediateMesh.new()",
		"mesh.surface_begin(Mesh.PRIMITIVE_LINES)",
		"for point in points:",
		"\tmesh.surface_add_vertex(point)",
		"mesh.surface_end()",
		"var paint := StandardMaterial3D.new()",
		"paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED",
		"paint.no_depth_test = true",
		"paint.albedo_color = color",
		"var drawn := MeshInstance3D.new()",
		"drawn.mesh = mesh",
		"drawn.material_override = paint",
		"get_viewport().add_child.call_deferred(drawn)",
		"get_tree().create_timer(seconds).timeout.connect(drawn.queue_free)"])
	out["debug_line"] = _do("Draw Debug Line (3D)", "Utilities|Debug", "Draws a line in the world for a while (0 seconds: about one frame).",
		[["from", "Line Start", "Vector3", V3], ["to", "Line End", "Vector3", "Vector3(0, 1, 0)"], ["color", "Line Color", "Color", "Color(1, 0, 0, 1)"], ["seconds", "Duration", "float", "0.0"]],
		["__sc_draw_debug({from}, {to}, 0.0, {color}, {seconds})"], draw)
	out["debug_sphere"] = _do("Draw Debug Sphere (3D)", "Utilities|Debug", "Draws the outline of a sphere in the world for a while (0 seconds: about one frame).",
		[["center", "Center", "Vector3", V3], ["radius", "Radius", "float", "1.0"], ["color", "Line Color", "Color", "Color(1, 0, 0, 1)"], ["seconds", "Duration", "float", "0.0"]],
		["__sc_draw_debug({center}, {center}, {radius}, {color}, {seconds})"], draw)


static func _effects(out: Dictionary) -> void:
	var sound := _helper("func __sc_play_sound(sound: AudioStream, at: Variant, volume: float) -> void:", [
		"var player: Node = AudioStreamPlayer.new()",
		"if at is Vector3:", "\tplayer.free()", "\tplayer = AudioStreamPlayer3D.new()", "\tplayer.position = at",
		"elif at is Vector2:", "\tplayer.free()", "\tplayer = AudioStreamPlayer2D.new()", "\tplayer.position = at",
		"player.stream = sound", "player.volume_db = linear_to_db(volume)", "player.autoplay = true",
		"player.finished.connect(player.queue_free)",
		"get_viewport().add_child.call_deferred(player)"])
	var stream := ["sound", "Sound", "AudioStream", ""]
	var volume := ["volume", "Volume Multiplier", "float", "1.0"]
	out["play_sound"] = _do("Play Sound", "Audio", "Plays a sound once, as loud everywhere (Unreal's Play Sound 2D). No player node is needed.",
		[stream, volume], ["__sc_play_sound({sound}, null, {volume})"], sound)
	out["play_sound_3d"] = _do("Play Sound at Location (3D)", "Audio", "Plays a sound once at a place in the 3D world.",
		[stream, ["at", "Location", "Vector3", V3], volume], ["__sc_play_sound({sound}, {at}, {volume})"], sound)
	out["play_sound_2d"] = _do("Play Sound at Location (2D)", "Audio", "Plays a sound once at a place in the 2D world.",
		[stream, ["at", "Location", "Vector2", V2], volume], ["__sc_play_sound({sound}, {at}, {volume})"], sound)
	var effect := _helper("func __sc_spawn_effect(scene: PackedScene, at: Variant) -> void:", [
		"var made := scene.instantiate()", "made.set(&\"position\", at)",
		"var going: Array[Node] = [made]", "going.append_array(made.find_children(\"*\", \"\", true, false))",
		"going = going.filter(func(node: Node) -> bool: return node is GPUParticles3D or node is GPUParticles2D or node is CPUParticles3D or node is CPUParticles2D)",
		"for particles in going.duplicate():",
		"\tparticles.set(&\"one_shot\", true)",
		"\tparticles.set(&\"emitting\", true)",
		"\tparticles.connect(&\"finished\", func() -> void:",
		"\t\tgoing.erase(particles)",
		"\t\tif going.is_empty():",
		"\t\t\tmade.queue_free())",
		"get_viewport().add_child.call_deferred(made)"])
	for dim in ["3", "2"]:
		out["spawn_effect_%sd" % dim] = _do("Spawn Effect at Location (%sD)" % dim, "Effects",
			"Plays a scene of particles once at a place, and removes it when they are done.",
			[["scene", "Effect Scene", "PackedScene", ""], ["at", "Location", "Vector" + dim, V3 if dim == "3" else V2]], ["__sc_spawn_effect({scene}, {at})"], effect)
	out["dynamic_material"] = {"title": "Create Dynamic Material Instance", "cat": "Rendering", "search": "material color shader own", "always": true,
		"tip": "Gives a mesh a copy of its material, so that changing it changes this mesh only. Set Shader Parameter or Set Albedo Color goes on the copy.",
		"ins": [["target", "Target", "MeshInstance3D", ""], ["index", "Element Index", "int", "0"]], "outs": [["ret", "Return Value", "Material"]],
		"exprs": {"ret": "__sc_dynamic_material({target}, {index})"}}
	out["dynamic_material"].merge(_helper("func __sc_dynamic_material(target: MeshInstance3D, index: int) -> Material:", [
		"var material := target.get_active_material(index)",
		"material = StandardMaterial3D.new() if material == null else material.duplicate()",
		"target.set_surface_override_material(index, material)", "return material"]))
	out["dynamic_material"].erase("node")
	out["camera_shake"] = _do("Play Camera Shake", "Camera", "Shakes the current camera, 3D or 2D, less and less until it is still. Strength is in the units of the world: about 0.1 in 3D, 10 in 2D.",
		[["strength", "Strength", "float", "0.1"], ["seconds", "Duration", "float", "0.4"]], ["__sc_camera_shake({strength}, {seconds})"],
		_helper("func __sc_camera_shake(strength: float, seconds: float) -> void:", [
			"var flat := get_viewport().get_camera_2d()", "var deep := get_viewport().get_camera_3d()",
			"var camera: Node = flat if flat != null else deep", "if camera == null:", "\treturn",
			"if not camera.has_meta(&\"still\"):",
			"\tcamera.set_meta(&\"still\", flat.offset if flat != null else Vector2(deep.h_offset, deep.v_offset))",
			"var still: Vector2 = camera.get_meta(&\"still\")",
			"var shake := func(left: float) -> void:",
			"\tvar moved := still + Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * strength * left",
			"\tif flat != null:", "\t\tflat.offset = moved", "\telse:", "\t\tdeep.h_offset = moved.x", "\t\tdeep.v_offset = moved.y",
			"camera.create_tween().tween_method(shake, 1.0, 0.0, seconds)"]))
	out["view_target"] = _do("Set View Target with Blend (3D)", "Camera", "Makes another camera the current one, gliding over to it first (0 seconds: at once).",
		[["camera", "New View Target", "Camera3D", ""], ["seconds", "Blend Time", "float", "1.0"]], ["__sc_view_target({camera}, {seconds})"],
		_helper("func __sc_view_target(to: Camera3D, seconds: float) -> void:", [
			"var from := to.get_viewport().get_camera_3d()",
			"if from == null or from == to or seconds <= 0.0:", "\tto.make_current()", "\treturn",
			"var start := from.global_transform", "var start_fov := from.fov",
			"var between := from.duplicate(0) as Camera3D",
			"for child in between.get_children():", "\tchild.free()",
			"to.get_viewport().add_child(between)", "between.global_transform = start", "between.make_current()",
			"var glide := func(at: float) -> void:",
			"\tif is_instance_valid(to):",
			"\t\tbetween.global_transform = start.interpolate_with(to.global_transform, at)",
			"\t\tbetween.fov = lerpf(start_fov, to.fov, at)",
			"var arrive := func() -> void:",
			"\tif is_instance_valid(to):", "\t\tto.make_current()",
			"\tbetween.queue_free()",
			"var tween := between.create_tween()",
			"tween.tween_method(glide, 0.0, 1.0, seconds)",
			"tween.finished.connect(arrive)"]))
	out["camera_3d"] = _value("Get Player Camera (3D)", "Camera", "The camera the 3D world is seen through now.", [], "Camera3D", "get_viewport().get_camera_3d()", {"node": true})
	out["camera_2d"] = _value("Get Player Camera (2D)", "Camera", "The camera the 2D world is seen through now.", [], "Camera2D", "get_viewport().get_camera_2d()", {"node": true})
	out["control_rotation"] = _value("Get Control Rotation", "Camera", "Where the current 3D camera looks, in degrees.", [], "Vector3",
		"get_viewport().get_camera_3d().global_rotation_degrees", {"node": true})


static func _screen(out: Dictionary) -> void:
	out["create_widget"] = {"title": "Create Widget", "cat": "User Interface", "search": "ui hud menu control", "always": true,
		"tip": "Makes a user interface from its scene. Add to Viewport shows it.",
		"ins": [["scene", "Scene", "PackedScene", ""]], "outs": [["ret", "Return Value", "Control"]], "exprs": {"ret": "({scene}.instantiate() as Control)"}}
	out["add_to_viewport"] = _do("Add to Viewport", "User Interface", "Shows a user interface on the screen, above the game. Destroy Node takes it away again.",
		[["widget", "Widget", "Control", ""]], ["__sc_add_to_viewport({widget})"],
		_helper("func __sc_add_to_viewport(widget: Control) -> void:", [
			"var layer := CanvasLayer.new()", "layer.add_child(widget)", "widget.tree_exited.connect(layer.queue_free)",
			"var scene := get_tree().current_scene",
			"(scene if scene != null else get_tree().root).add_child.call_deferred(layer)"]))
	out["show_mouse"] = _do("Set Show Mouse Cursor", "Input|Mouse", "Shows the mouse, or hides it and holds it in the window, for looking around.",
		[["show", "Show Mouse Cursor", "bool", "true"]], ["Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if {show} else Input.MOUSE_MODE_CAPTURED"])
	out["input_mode_game"] = _do("Set Input Mode Game Only", "Input|Mouse", "Hides the mouse and holds it in the window.", [], ["Input.mouse_mode = Input.MOUSE_MODE_CAPTURED"])
	out["input_mode_ui"] = _do("Set Input Mode UI Only", "Input|Mouse", "Shows the mouse, for a menu. Keys still reach the game: pause it with Set Game Paused if it shouldn't go on.", [],
		["Input.mouse_mode = Input.MOUSE_MODE_VISIBLE"])
	out["input_mode_both"] = _do("Set Input Mode Game and UI", "Input|Mouse", "Shows the mouse and keeps it inside the window.", [], ["Input.mouse_mode = Input.MOUSE_MODE_CONFINED"])
	out["mouse_position"] = _value("Get Mouse Position on Viewport", "Input|Mouse", "Where the mouse is on the screen of the game.", [], "Vector2", "get_viewport().get_mouse_position()", {"node": true})
	out["viewport_size"] = _value("Get Viewport Size", "User Interface", "The size of the game's screen.", [], "Vector2", "get_viewport().get_visible_rect().size", {"node": true})


static func _game(out: Dictionary) -> void:
	var slot := ["slot", "Slot Name", "String", "\"save\""]
	var saves := "Game|Save"
	var path := "\"user://%s.save\" % {slot}"
	out["save_game"] = {"title": "Save Game to Slot", "cat": saves, "search": "save file store", "always": true,
		"tip": "Writes a dictionary (Make Dictionary) to the player's own folder. False when it could not. Numbers, texts, vectors, arrays and dictionaries are kept; nodes are not.",
		"ins": [["data", "Save Game Data", "Dictionary", "{}"], slot], "outs": [["ret", "Return Value", "bool"]], "exprs": {"ret": "__sc_save_game({slot}, {data})"}}
	out["save_game"].merge(_helper("func __sc_save_game(slot: String, data: Dictionary) -> bool:", [
		"var file := FileAccess.open(\"user://%s.save\" % slot, FileAccess.WRITE)", "if file == null:", "\treturn false", "return file.store_var(data)"]))
	out["load_game"] = {"title": "Load Game from Slot", "cat": saves, "search": "save file read", "always": true,
		"tip": "The dictionary Save Game to Slot wrote, or an empty one when there is none.",
		"ins": [slot], "outs": [["ret", "Return Value", "Dictionary"]], "exprs": {"ret": "__sc_load_game({slot})"}}
	out["load_game"].merge(_helper("func __sc_load_game(slot: String) -> Dictionary:", [
		"var file := FileAccess.open(\"user://%s.save\" % slot, FileAccess.READ)",
		"var data: Variant = file.get_var() if file != null else null", "return data if data is Dictionary else {}"]))
	for id in ["save_game", "load_game"]:
		out[id].erase("node")
	out["save_exists"] = _value("Does Save Game Exist", saves, "Whether something was saved in this slot.", [slot], "bool", "FileAccess.file_exists(%s)" % path)
	out["delete_save"] = _do("Delete Game in Slot", saves, "Removes what was saved in this slot.", [slot], ["DirAccess.remove_absolute(%s)" % path])
	out["time_dilation"] = _do("Set Global Time Dilation", "Game|Time", "How fast the game runs: 0.5 is half speed.", [["scale", "Time Dilation", "float", "1.0"]], ["Engine.time_scale = {scale}"])
	var timer := ["timer", "Timer", "Timer", ""]
	out["pause_timer"] = _do("Pause Timer", "Game|Time", "Holds a timer where it is.", [timer], ["{timer}.paused = true"])
	out["unpause_timer"] = _do("Unpause Timer", "Game|Time", "Lets a paused timer go on.", [timer], ["{timer}.paused = false"])
	out["timer_active"] = _value("Is Timer Active", "Game|Time", "Whether a timer is running (not stopped, paused or cleared).", [timer], "bool",
		"(is_instance_valid({timer}) and not {timer}.is_stopped() and not {timer}.paused)")
	out["platform_name"] = _value("Get Platform Name", "Utilities", "Windows, macOS, Linux, Android, iOS or Web.", [], "String", "OS.get_name()")


static func _maths(out: Dictionary) -> void:
	var trig := "Math|Trig"
	for fn in ["sin", "cos", "tan"]:
		out[fn + "_deg"] = _value("%s (Degrees)" % fn.capitalize(), trig, "The %s of an angle in degrees." % {"sin": "sine", "cos": "cosine", "tan": "tangent"}[fn],
			[["a", "A (degrees)", "float", "0.0"]], "float", "%s(deg_to_rad({a}))" % fn)
	out["atan2_deg"] = _value("Atan2 (Degrees)", trig, "The angle of the direction (X, Y), in degrees.", [["y", "Y", "float", "0.0"], ["x", "X", "float", "1.0"]], "float", "rad_to_deg(atan2({y}, {x}))")
	for fn in ["asin", "acos"]:
		out[fn + "_deg"] = _value("%s (Degrees)" % fn.capitalize(), trig, "The angle, in degrees.", [["a", "A", "float", "0.0"]], "float", "rad_to_deg(%s({a}))" % fn)
	var rnd := "Math|Random"
	out["random_bool"] = _value("Random Bool", rnd, "True half of the time.", [], "bool", "(randf() < 0.5)")
	out["random_bool_weight"] = _value("Random Bool with Weight", rnd, "True this often: 0 never, 1 always.", [["weight", "Weight", "float", "0.5"]], "bool", "(randf() < {weight})")
	out["random_unit_3d"] = _value("Random Unit Vector (3D)", rnd, "A random direction, of length 1.", [], "Vector3",
		"Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()")
	out["random_unit_2d"] = _value("Random Unit Vector (2D)", rnd, "A random direction, of length 1.", [], "Vector2", "Vector2.from_angle(randf() * TAU)")
	out["random_in_box"] = _value("Random Point in Bounding Box", rnd, "A random point in a box, given its middle and the distance from there to its sides.",
		[["center", "Center", "Vector3", V3], ["extent", "Half Size", "Vector3", "Vector3(1, 1, 1)"]], "Vector3",
		"({center} + {extent} * Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)))")
	out["truncate"] = _value("Truncate", "Math", "The whole part of a number.", [["value", "A", "float", "0.0"]], "int", "int({value})")
	var rot := "Math|Rotation"
	out["make_rotator"] = _value("Make Rotator", rot, "A rotation in degrees. Godot keeps it as a Vector3: X is the pitch, Y the yaw, Z the roll.",
		[["roll", "Roll", "float", "0.0"], ["pitch", "Pitch", "float", "0.0"], ["yaw", "Yaw", "float", "0.0"]], "Vector3", "Vector3({pitch}, {yaw}, {roll})")
	out["break_rotator"] = {"title": "Break Rotator", "cat": rot, "pure": true, "tip": "The roll, pitch and yaw of a rotation, as they are in it (degrees from a rotation in degrees).",
		"ins": [["r", "Rotation", "Vector3", V3]], "outs": [["roll", "Roll", "float"], ["pitch", "Pitch", "float"], ["yaw", "Yaw", "float"]],
		"exprs": {"roll": "{r}.z", "pitch": "{r}.x", "yaw": "{r}.y"}}
	out["lerp_rotation"] = _value("Lerp (Rotation)", rot, "A rotation part of the way from A to B, in degrees, the short way round.",
		[["a", "A (degrees)", "Vector3", V3], ["b", "B (degrees)", "Vector3", V3], ["alpha", "Alpha", "float", "0.5"]], "Vector3", "__sc_lerp_rotation({a}, {b}, {alpha})",
		_helper("func __sc_lerp_rotation(a: Vector3, b: Vector3, alpha: float) -> Vector3:", [
			"var from := Quaternion.from_euler(a * PI / 180.0)", "var to := Quaternion.from_euler(b * PI / 180.0)", "return from.slerp(to, alpha).get_euler() * 180.0 / PI"]))
	out["lerp_rotation"].erase("node")
	for it in [["string", "String", "\"\""], ["int", "int", "0"], ["float", "float", "0.0"], ["bool", "bool", "false"], ["name", "StringName", "&\"\""]]:
		out["literal_" + it[0]] = _value("Make Literal " + String(it[0]).capitalize(), "Utilities|Literal", "A value typed in here, to wire to several places.",
			[["value", "Value", it[1], it[2]]], it[1], "{value}")
