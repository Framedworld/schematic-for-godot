extends RefCounted
## Editor self-test of habits brought from Unreal: dragging with the right button moves the graph and clicking opens the
## menu, the quick keys place Unreal's nodes, and Play saves the scene first.
## It plays a scene, so it needs a display (on a server: xvfb-run).
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_habits.gd

const LOG := "res://tests/out/selftest_habits.log"
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const SCENE := "res://tests/out/habits.tscn"
const SCRIPT := "res://tests/out/habits.gd"

var tree: SceneTree
var ed
var fails := 0


func note(msg: String) -> void:
	var f := FileAccess.open(LOG, FileAccess.READ_WRITE if FileAccess.file_exists(LOG) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(msg)
	f.close()


func check(ok: bool, what: String, detail := "") -> void:
	if not ok:
		fails += 1
	note("%s  %s  %s" % ["PASS" if ok else "FAIL", what, "" if ok else detail])


func frames(n := 3) -> void:
	for i in n:
		await tree.process_frame


func button(pos: Vector2, which: int, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = which
	ev.pressed = down
	ev.button_mask = (1 << (which - 1)) if down else 0
	Input.parse_input_event(ev)
	await frames(2)


func move(from: Vector2, to: Vector2, mask: int) -> void:
	for i in range(1, 6):
		var ev := InputEventMouseMotion.new()
		ev.position = from.lerp(to, i / 5.0)
		ev.global_position = ev.position
		ev.relative = (to - from) / 5.0
		ev.button_mask = mask
		Input.parse_input_event(ev)
		await frames(1)


func right_drag(from: Vector2, by: Vector2) -> Vector2:
	var before: Vector2 = ed._view.scroll_offset
	await move(from - Vector2(3, 0), from, 0)
	await button(from, MOUSE_BUTTON_RIGHT, true)
	check(not menu_open(), "no menu while the right button is down")
	await move(from, from + by, MOUSE_BUTTON_MASK_RIGHT)
	await button(from + by, MOUSE_BUTTON_RIGHT, false)
	await frames(4)
	return before - ed._view.scroll_offset


func menu_open() -> bool:
	return ed._palette.visible or ed._view._node_menu.visible


func key(code: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	await frames(1)


func write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func run(p: EditorPlugin) -> void:
	tree = p.get_tree()
	ed = p.editor
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	if FileAccess.file_exists(LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG))
	note("--- start")
	tree.create_timer(140.0).timeout.connect(func():
		note("FAIL  watchdog quit")
		tree.quit())
	var bp := Model.new_schematic("Node2D", "")
	bp.graphs[0].nodes.clear()
	bp.graphs[0].wires.clear()
	var far := Model.add_node(bp.graphs[0], "print", Vector2(80, 80), {})
	write(SCRIPT, Model.build_source(Model.normalize_code(Compiler.new().compile(bp)), bp))
	write(SCENE, "[gd_scene format=3]\n\n[node name=\"Main\" type=\"Node2D\"]\n")
	await tree.create_timer(2.5).timeout
	EditorInterface.open_scene_from_path(SCENE)
	await tree.create_timer(0.5).timeout
	check(ed.open_schematic(SCRIPT), "the test schematic opens")
	EditorInterface.set_main_screen_editor("Schematic")
	await tree.create_timer(1.0).timeout
	var view: GraphEdit = ed._view
	view.scroll_offset = Vector2.ZERO
	await frames(3)
	var empty := view.global_position + view.size * Vector2(0.6, 0.7)

	# (a project opened for the first time imports its files first, with a window over the graph)
	for i in 120:
		await move(empty - Vector2(3, 0), empty, 0)
		if tree.root.gui_get_hovered_control() == view:
			break
		await tree.create_timer(0.5).timeout
		EditorInterface.set_main_screen_editor("Schematic")   # (the scene, opened late, shows its own screen)
		empty = view.global_position + view.size * Vector2(0.6, 0.7)
	check(tree.root.gui_get_hovered_control() == view, "the mouse is over the graph", str(tree.root.gui_get_hovered_control()))

	# --- the right button
	var by := Vector2(-90, -40)
	var went: Vector2 = await right_drag(empty, by)
	check(went.is_equal_approx(by), "right-drag moves the graph with the mouse", str(went))
	check(not menu_open(), "and opens no menu when it ends")
	var g: Dictionary = ed.cur_graph()
	check(is_equal_approx(float(g.sx), -by.x) and is_equal_approx(float(g.sy), -by.y), "and the graph remembers where it was moved to", str([g.sx, g.sy]))
	view.scroll_offset = Vector2.ZERO
	await frames(3)
	var node := view.get_node("n%d" % int(far.id)) as GraphNode
	var on_node := node.global_position + Vector2(40, 10)
	went = await right_drag(on_node, Vector2(60, 50))
	check(went.is_equal_approx(Vector2(60, 50)), "also when it starts on a node", str(went))
	check(not menu_open(), "without that node's menu")
	view.scroll_offset = Vector2.ZERO
	await frames(3)
	await button(empty, MOUSE_BUTTON_RIGHT, true)
	await move(empty, empty + Vector2(2, 1), MOUSE_BUTTON_MASK_RIGHT)
	await button(empty + Vector2(2, 1), MOUSE_BUTTON_RIGHT, false)
	await frames(4)
	check(ed._palette.visible and view.scroll_offset == Vector2.ZERO, "a right-click opens the action menu, also when the hand slips a little")
	ed._palette.hide()
	await frames(3)
	on_node = node.global_position + Vector2(40, 10)
	await move(on_node - Vector2(3, 0), on_node, 0)
	await button(on_node, MOUSE_BUTTON_RIGHT, true)
	await button(on_node, MOUSE_BUTTON_RIGHT, false)
	await frames(4)
	check(view._node_menu.visible, "a right-click on a node opens its menu")
	view._node_menu.hide()
	await frames(3)

	# --- the quick keys
	for it in [[KEY_N, "do_n"], [KEY_M, "multigate"], [KEY_P, "event"], [KEY_D, "delay"]]:
		var had: int = ed.cur_graph().nodes.size()
		await key(it[0], true)
		await move(empty - Vector2(3, 0), empty, 0)
		await button(empty, MOUSE_BUTTON_LEFT, true)
		await button(empty, MOUSE_BUTTON_LEFT, false)
		await key(it[0], false)
		var now: Array = ed.cur_graph().nodes
		check(now.size() == had + 1 and String(now[-1].kind) == it[1], "%s + click places %s" % [OS.get_keycode_string(it[0]), it[1]], str(now[-1]))
		empty.y -= 90
	check(ed.cur_graph().nodes.any(func(n): return n.kind == "event" and n.p.name == "_ready"), "P is Event Ready")

	# --- Play
	var scene := EditorInterface.get_edited_scene_root()
	check(scene != null and scene.scene_file_path == SCENE, "the test scene is open")
	scene.set_script(load(SCRIPT))
	EditorInterface.mark_scene_as_unsaved()
	await frames(2)
	check(not FileAccess.get_file_as_string(SCENE).contains("habits.gd"), "the scene on disk doesn't have the schematic yet")
	ed.play_scene()
	await tree.create_timer(1.5).timeout
	check(FileAccess.get_file_as_string(SCENE).contains("habits.gd"), "Play saves the scene with the schematic on it")
	check(EditorInterface.is_playing_scene(), "and the game runs")
	EditorInterface.stop_playing_scene()
	await tree.create_timer(0.5).timeout
	note("HABITS FAILS: %d" % fails)
	for d in ed.docs:
		d.dirty = false
	tree.quit()
