extends RefCounted
## Editor self-test of the tabs and the order of Members, with real mouse events: function tabs open, close and move,
## Data Tables have tabs beside the schematics, and variables are dragged to another place.
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_tabs.gd
const Scan := preload("res://tests/editor_scan.gd")
const Model := preload("res://addons/schematic/core/sc_model.gd")

const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")

const PATH := "res://tests/tmp/tabs_probe.gd"
const PATH2 := "res://tests/tmp/tabs_probe2.gd"
const TABLE := "res://demo/data/DT_Items.tres"
const TABLE2 := "res://tests/tmp/tabs_table.tres"

var plugin: EditorPlugin
var tree: SceneTree
var ed
var passed := 0
var failed := 0


func note(msg: String) -> void:
	var path := "res://tests/out/selftest_tabs.log"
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


func titles(bar: TabBar) -> Array:
	return range(bar.tab_count).map(func(i): return bar.get_tab_title(i))


func tab_at(bar: TabBar, title: String) -> Vector2:
	bar.ensure_tab_visible(titles(bar).find(title))
	return bar.global_position + bar.get_tab_rect(titles(bar).find(title)).get_center() - Vector2(12, 0)


func names() -> Array:
	return ed.doc.bp.variables.map(func(v): return String(v.name))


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


func run(p: EditorPlugin) -> void:
	var keep = self
	plugin = p
	tree = p.get_tree()
	ed = p.editor
	note("--- start")
	tree.create_timer(110.0).timeout.connect(func():
		note("watchdog quit")
		tree.quit(1))
	await Scan.idle(tree)
	EditorInterface.set_main_screen_editor("Schematic")
	await tree.create_timer(0.8).timeout
	for path in [PATH, PATH2]:
		var bp := Model.new_schematic("Node", "")
		for f in ["Alpha", "Beta", "Gamma"]:
			Model.new_graph(bp, f, "function")
		for v in [["a", "1"], ["b", "a + 1"], ["c", "3"], ["d", "4"]]:
			bp.variables.append({"name": v[0], "type": "int", "default": v[1], "export": false, "category": "", "tooltip": ""})
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(Model.build_source(Compiler.new().compile(bp), bp))
		f.close()
	DirAccess.copy_absolute(TABLE, TABLE2)

	# 1. function tabs
	ed.open_schematic(PATH)
	await frames(6)
	var bar: TabBar = ed._graph_tabs
	check("a schematic opens with its event graph and no function tabs", titles(bar) == ["EventGraph"], str(titles(bar)))
	check("the only tab has no close button", bar.tab_close_display_policy == TabBar.CLOSE_BUTTON_SHOW_NEVER)
	for f in ["Alpha", "Beta", "Gamma"]:
		await click(row_at(f))
		await mouse_button(row_at(f), MOUSE_BUTTON_LEFT, true, true)
		await mouse_button(row_at(f), MOUSE_BUTTON_LEFT, false)
		await frames(4)
	check("a double-click in Members opens a function's tab", titles(bar) == ["EventGraph", "Alpha", "Beta", "Gamma"] and ed.cur_graph().name == "Gamma", str(titles(bar)))
	await tree.create_timer(0.3).timeout
	EditorInterface.get_base_control().get_viewport().get_texture().get_image().save_png("res://tests/out/tabs_graphs.png")
	await drag(tab_at(bar, "Gamma"), tab_at(bar, "Alpha") - Vector2(10, 0))
	check("a tab is dragged to another place", titles(bar) == ["EventGraph", "Gamma", "Alpha", "Beta"], str(titles(bar)))
	await click(tab_at(bar, "Beta"))
	check("a click shows that tab's graph", ed.cur_graph().name == "Beta" and titles(bar) == ["EventGraph", "Gamma", "Alpha", "Beta"], str(ed.cur_graph().name))
	var r := bar.get_tab_rect(3)
	await click(bar.global_position + Vector2(r.end.x - 25, r.get_center().y))
	check("the close button closes the tab and shows its neighbour", titles(bar) == ["EventGraph", "Gamma", "Alpha"] and ed.cur_graph().name == "Alpha", str(titles(bar)))
	check("the function is still there", not Model.graph_named(ed.doc.bp, "Beta").is_empty() and not ed.doc.dirty)
	var mid := tab_at(bar, "Gamma")
	await mouse_button(mid, MOUSE_BUTTON_MIDDLE, true)
	await mouse_button(mid, MOUSE_BUTTON_MIDDLE, false)
	check("a middle-click closes a tab that is not shown", titles(bar) == ["EventGraph", "Alpha"] and ed.cur_graph().name == "Alpha", str(titles(bar)))
	ed._nav_step(-1)
	await frames(3)
	check("Back opens the tab of the graph it goes to", titles(bar).has(String(ed.cur_graph().name)), str(titles(bar)))
	ed.open_schematic(PATH2)
	ed.open_schematic(PATH)
	await frames(4)
	check("the open tabs are kept while another schematic is shown", titles(bar).size() == 3, str(titles(bar)))

	# 2. variables
	var ur: UndoRedo = p.get_undo_redo().get_history_undo_redo(EditorUndoRedoManager.GLOBAL_HISTORY)
	await drag(row_at("d"), row_at("a", 0.15))
	check("a variable is dragged above another", names() == ["d", "a", "b", "c"], str(names()))
	check("the code has the new order", ed.doc.preview.find("var d") < ed.doc.preview.find("var a") and ed.doc.errors.is_empty(), str(ed.doc.errors))
	ur.undo()
	await frames(4)
	check("undo puts it back", names() == ["a", "b", "c", "d"], str(names()))
	await drag(row_at("a"), row_at("d", 0.85))
	check("a variable others start from is not moved below them", names() == ["a", "b", "c", "d"] and String(ed._toast.text).contains("b starts from"), "%s %s" % [names(), ed._toast.text])
	ed.move_member({"kind": "var", "name": "c"}, 1)
	check("Move Down", names() == ["a", "b", "d", "c"], str(names()))
	ed.move_member({"kind": "var", "name": "a"}, -1)
	check("the first one can't go up", names() == ["a", "b", "d", "c"])
	await drag(row_at("Gamma"), row_at("Alpha", 0.15))
	check("functions are dragged too", ed._member_list({"kind": "graph", "fn": true}) == ["Gamma", "Alpha", "Beta"], str(ed._member_list({"kind": "graph", "fn": true})))
	await drag(row_at("Gamma"), row_at("a", 0.15))
	check("a function is not dropped among the variables", names() == ["a", "b", "d", "c"] and ed._member_list({"kind": "graph", "fn": true})[0] == "Gamma")

	# 3. Data Tables in tabs
	var docs_bar: TabBar = ed._doc_tabs
	var before := titles(docs_bar)
	EditorInterface.edit_resource(load(TABLE))
	await frames(8)
	ed.open_table_path(TABLE2)
	await frames(8)
	check("each table gets a tab beside the schematics", titles(docs_bar) == before + ["DT_Items", "tabs_table"], str(titles(docs_bar)))
	check("the table is shown in place of the graph", p.table_editor.is_visible_in_tree() and not ed._view.is_visible_in_tree() and not ed._strip.visible and p.table_editor.table.resource_path == TABLE2)
	await tree.create_timer(0.3).timeout
	EditorInterface.get_base_control().get_viewport().get_texture().get_image().save_png("res://tests/out/tabs_tables.png")
	await click(tab_at(docs_bar, "DT_Items"))
	check("a click goes to the other table", p.table_editor.table.resource_path == TABLE and ed.table == p.table_editor.table)
	await click(tab_at(docs_bar, "tabs_probe*"))
	check("a click goes back to a schematic", ed._view.is_visible_in_tree() and ed._strip.visible and not p.table_editor.visible and ed.doc.path == PATH, str(titles(docs_bar)))
	ed._toast.text = ""   # (a long message takes room from the tabs)
	await frames(3)
	await drag(tab_at(docs_bar, "tabs_table"), tab_at(docs_bar, titles(docs_bar)[0]) - Vector2(10, 0))
	check("these tabs can be dragged too", titles(docs_bar)[0] == "tabs_table" and ed.table != null, str(titles(docs_bar)))
	p.table_editor.close_requested.emit()
	await frames(4)
	check("Close closes the table's tab", not titles(docs_bar).has("tabs_table") and ed.table == null and ed._body.visible, str(titles(docs_bar)))
	var items := []
	ed._scan("res://demo/data", items)
	check("Open lists Data Tables", items.any(func(i): return i.value == TABLE), str(items.size()))
	ed.close_table(ed._find_table(TABLE))
	ed._view.spawn("table_row", {"table": TABLE, "cls": "SC_ItemRow"}, Vector2(300, 300))
	await frames(4)
	ed._view.node_double_clicked(int(ed.cur_graph().nodes[-1].id))
	await frames(4)
	check("a double-click on Get Data Table Row opens its table", ed.table != null and ed.table.resource_path == TABLE)
	ed.open_table_path(TABLE2)
	DirAccess.remove_absolute(TABLE2)
	await Scan.rescan(tree)
	await frames(4)
	check("the tab of a deleted table goes away", not titles(docs_bar).has("tabs_table") and ed.table != null, str(titles(docs_bar)))
	for d in ed.docs:
		d.dirty = false
	for path in [PATH, PATH2]:
		DirAccess.remove_absolute(path)
	note("passed %d, failed %d" % [passed, failed])
	note("done")
	tree.quit()
