extends RefCounted
## Editor self-test of clicks in Members: a click always shows the row in Details.
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_members.gd
const Scan := preload("res://tests/editor_scan.gd")
const Model := preload("res://addons/schematic/core/sc_model.gd")

const PATH := "res://tests/tmp/members_probe.gd"
const SOURCE := "extends Node\n\nsignal rang\n\nconst LIMIT := 3\n\nvar way := 0.0\n\n\nfunc _process(delta: float) -> void:\n\tway += delta\n\n\nfunc greet() -> void:\n\tvar loc := 1\n\tprint(loc)\n"

var plugin: EditorPlugin
var tree: SceneTree
var ed
var passed := 0
var failed := 0


func note(msg: String) -> void:
	var path := "res://tests/out/selftest_members.log"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(msg)
	f.close()


func check(label: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	note("%s  %s  %s" % ["PASS" if ok else "FAIL", label, detail])


func frames(n := 3) -> void:
	for i in n:
		await tree.process_frame


func mouse_button(pos: Vector2, button: int, pressed: bool, double := false, alt := false) -> void:
	var ev := InputEventMouseButton.new()
	ev.alt_pressed = alt
	ev.position = pos
	ev.global_position = pos
	ev.button_index = button
	ev.pressed = pressed
	ev.double_click = double
	ev.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if pressed else 0
	Input.parse_input_event(ev)
	await frames(2)


func mouse_move(from: Vector2, to: Vector2, held := true) -> void:
	# A popup closing makes the window believe the mouse left; while the real cursor is elsewhere nothing
	# tells it otherwise, and then no hover (and so no click-to-focus) is tracked.
	if ed.get_viewport().gui_get_hovered_control() == null:
		ed.get_viewport().notification(Node.NOTIFICATION_VP_MOUSE_ENTER)
	for i in range(1, 9):
		var ev := InputEventMouseMotion.new()
		var p := from.lerp(to, i / 8.0)
		ev.position = p
		ev.global_position = p
		ev.relative = (to - from) / 8.0
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		Input.parse_input_event(ev)
		await frames(1)
	Input.warp_mouse(to)   # (what is dragged is dropped where the system says the cursor is)
	await frames(3)


func click(pos: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await mouse_move(pos - Vector2(4, 4), pos, false)
	await mouse_button(pos, button, true)
	await mouse_button(pos, button, false)


func row(name: String) -> TreeItem:
	var it: TreeItem = ed._members.get_root()
	while it:
		if it.get_text(0) == name:
			return it
		it = it.get_next_in_tree()
	return null


func row_at(name: String, part := 0.5) -> Vector2:
	var r: Rect2 = ed._members.get_item_area_rect(row(name), 0)
	return ed._members.global_position + r.position - ed._members.get_scroll() + Vector2(60, r.size.y * part)


func shown(name: String) -> bool:
	return ed._sel.get("name", "") == name and ed._right_tabs.current_tab == 0


func state() -> String:
	return "%s, tab %d" % [str(ed._sel), ed._right_tabs.current_tab]


## Selects the current graph's first node the way a click on it does.
func pick_node() -> void:
	for c in ed._view.get_children():
		if c is GraphNode:
			c.selected = false
	await frames(3)
	for c in ed._view.get_children():
		if c is GraphNode:
			c.selected = true
			break
	await frames(4)


func run(p: EditorPlugin) -> void:
	var keep = self
	plugin = p
	tree = p.get_tree()
	ed = p.editor
	note("--- start")
	tree.create_timer(60.0).timeout.connect(func():
		note("watchdog quit")
		tree.quit(1))
	await Scan.idle(tree)
	EditorInterface.set_main_screen_editor("Schematic")
	await tree.create_timer(0.8).timeout
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(SOURCE)
	f.close()
	var out: Dictionary = ed.convert_script(PATH)
	check("the script converts", out.ok, str(out.errors))
	f = FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(out.text)
	f.close()
	ed.open_schematic(PATH)
	await frames(6)
	ed._on_member_button(null, 0, ed.SEC_MACROS, 0)
	ed._on_member_button(null, 0, ed.SEC_ENUMS, 0)
	await frames(3)
	var event_graph := int(ed.doc.graph_id)
	for g in ed.doc.bp.graphs:
		if g.kind == "event":
			event_graph = int(g.id)
		if g.kind == "function":
			ed.doc.graph_id = int(g.id)   # (its local variable is listed while it is open)
	ed._refresh_all()
	await frames(6)
	for nm in ["way", "LIMIT", String(ed.doc.bp.enums[0].name), "rang", "greet", "NewMacro", "loc"]:
		if row(nm) == null:
			check(nm + " is listed", false)
			continue
		ed._members.scroll_to_item(row(nm))
		await frames(2)
		await click(row_at(nm))
		check(nm + ": a click shows it in Details", shown(nm), state())
		await pick_node()
		check(nm + ": then a node is shown", ed._sel.kind == "node", state())
		await click(row_at(nm))
		check(nm + ": clicking it again brings it back", shown(nm), state())
		ed._right_tabs.current_tab = 1
		await frames(3)
		ed._refresh_members()
		await frames(3)
		check(nm + ": refreshing the list stays on Generated Code", ed._right_tabs.current_tab == 1)
		await click(row_at(nm))
		check(nm + ": a click leaves Generated Code for Details", shown(nm), state())
	ed.doc.graph_id = event_graph
	ed._refresh_all()
	await frames(4)
	ed._members.scroll_to_item(row("greet"))
	await frames(2)
	await click(row_at("greet"))
	await mouse_button(row_at("greet"), MOUSE_BUTTON_LEFT, true, true)
	await mouse_button(row_at("greet"), MOUSE_BUTTON_LEFT, false)
	await frames(4)
	check("a double-click still opens the function", ed.cur_graph().name == "greet", str(ed.cur_graph().name))
	ed.doc.dirty = false
	DirAccess.remove_absolute(PATH)
	note("passed %d, failed %d" % [passed, failed])
	tree.quit()
