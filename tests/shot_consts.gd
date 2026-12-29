extends RefCounted
## Editor self-test of Members > CONSTANTS, on a converted script.
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_consts.gd
const Scan := preload("res://tests/editor_scan.gd")
const Model := preload("res://addons/schematic/core/sc_model.gd")

const PATH := "res://tests/tmp/consts_probe.gd"
const SOURCE := "extends Node\n\nconst SPEED = 5.0\nconst UNUSED := 3\n\nvar way := 0.0\n\n\nfunc _process(delta: float) -> void:\n\tway += SPEED * delta\n"

var plugin: EditorPlugin
var tree: SceneTree
var ed
var passed := 0
var failed := 0


func note(msg: String) -> void:
	var path := "res://tests/out/selftest_consts.log"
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


func drag(from: Vector2, to: Vector2) -> void:
	await mouse_move(from - Vector2(4, 4), from, false)
	await mouse_button(from, MOUSE_BUTTON_LEFT, true)
	await mouse_move(from, to, true)
	await mouse_button(to, MOUSE_BUTTON_LEFT, false)
	await frames(3)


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


func names() -> Array:
	return ed.Consts.names(ed.doc.bp)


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
	check("its constants are listed", names() == ["SPEED", "UNUSED"] and row("SPEED") != null, str(names()))
	await click(row_at("UNUSED"))
	check("a click shows it in Details", ed._sel.get("kind") == "const" and ed._sel.name == "UNUSED")
	await tree.create_timer(0.3).timeout
	EditorInterface.get_base_control().get_viewport().get_texture().get_image().save_png("res://tests/out/consts.png")
	ed._delete_member({"kind": "const", "name": "UNUSED"})
	await frames(3)
	check("one that is not used is deleted", names() == ["SPEED"] and not ed.doc.preview.contains("UNUSED") and ed.doc.errors.is_empty(), str(ed.doc.errors))
	var ur: UndoRedo = p.get_undo_redo().get_history_undo_redo(EditorUndoRedoManager.GLOBAL_HISTORY)
	ur.undo()
	await frames(3)
	check("undo brings it back", names() == ["SPEED", "UNUSED"] and ed.doc.preview.contains("const UNUSED := 3"))
	ed._change_const("SPEED", "7.5")
	check("its value is changed", ed.doc.preview.contains("const SPEED = 7.5") and ed.doc.errors.is_empty(), str(ed.doc.errors))
	check("a value that is no expression is refused", not ed._change_const("SPEED", "(") and ed.doc.preview.contains("const SPEED = 7.5"))
	ed._rename_member("const", "SPEED", "PACE")
	check("a new name reaches the nodes", ed.doc.preview.contains("const PACE = 7.5") and ed.doc.preview.contains("PACE * delta") and not ed.doc.preview.contains("SPEED") and ed.doc.errors.is_empty(), ed.doc.preview)
	ed._rename_member("const", "PACE", "way")
	check("a name in use is refused", names().has("PACE"))
	ed._on_member_button(null, 0, ed.SEC_CONSTS, 0)
	await frames(3)
	check("Add makes a constant", names().has("NEW_CONSTANT") and ed.doc.errors.is_empty(), str(ed.doc.errors))
	var before: int = ed.cur_graph().nodes.size()
	await drag(row_at("NEW_CONSTANT"), ed._view.global_position + Vector2(200, 300))
	check("dragging one into the graph makes a node that reads it", ed.cur_graph().nodes.size() == before + 1 and ed.cur_graph().nodes[-1].kind == "const" and ed.cur_graph().nodes[-1].p.expr == "NEW_CONSTANT")
	check("it saves", ed.compile_doc(ed.doc, true) and load(PATH) != null and ed.doc.drift == "", str(ed.doc.errors))
	ed._delete_member({"kind": "const", "name": "PACE"})
	check("deleting one that is used says so", String(ed._toast.text).contains("still used"), ed._toast.text)
	ed.compile_doc(ed.doc, false)
	check("and Compile marks the node that reads it", ed.doc.errors.any(func(e): return int(e.n) != 0 and String(e.m).contains("PACE")), str(ed.doc.errors))
	ed.doc.dirty = false
	DirAccess.remove_absolute(PATH)
	note("passed %d, failed %d" % [passed, failed])
	tree.quit()
