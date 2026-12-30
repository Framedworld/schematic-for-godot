extends RefCounted
## Editor self-test: edits that have to reach everything they touch, or leave everything as it was. Renames, undo
## after a file was loaded again, saving with a field still being typed in, collapsing nodes that use local
## variables, split pins, values the fields can't show, the Data Table grid under real mouse clicks, and the operators
## offered for a wire.
## Run: godot --headless --path . --editor -- --sc-selftest=res://tests/shot_edits.gd
const Model := preload("res://addons/schematic/core/sc_model.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const TableScript := preload("res://addons/schematic/runtime/data_table.gd")
const TableEditor := preload("res://addons/schematic/editor/sc_table_editor.gd")
const CurveEdit := preload("res://addons/schematic/editor/sc_curve_edit.gd")
const W := preload("res://addons/schematic/editor/sc_widgets.gd")

const LOG := "res://tests/out/selftest_edits.log"

var dir := "res://tests/tmp/edits_%d/" % OS.get_process_id()
var passed := 0
var failed := 0
var done := 0
var tree: SceneTree
var ed
var plugin


func note(msg: String) -> void:
	var f := FileAccess.open(LOG, FileAccess.READ_WRITE)
	f.seek_end()
	f.store_line(msg)
	f.close()


func check(label: String, ok: bool, detail: Variant = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	note("%s  %s%s" % ["PASS" if ok else "FAIL", label, "" if ok else "  " + str(detail)])


func frames(n: int) -> void:
	for i in n:
		await tree.process_frame


## Writes a schematic and opens it.
func fresh(name: String, bp: Dictionary) -> Dictionary:
	Model.write_text(dir + name + ".gd", Model.build_source(Compiler.new().compile(bp.duplicate(true)), bp))
	ed.open_schematic(dir + name + ".gd")
	return ed.doc


func wire(g: Dictionary, a: Dictionary, out: String, b: Dictionary, into: String) -> void:
	g.wires.append([a.id, out, b.id, into])


func undo() -> void:
	var ur = plugin.get_undo_redo()
	ur.get_history_undo_redo(ur.get_object_history_id(ed)).undo()


func errors() -> Array:
	ed.compile_doc(ed.doc, false)
	return ed.doc.errors.map(func(e): return String(e.m))


func code() -> String:
	ed.compile_doc(ed.doc, false)
	return String(ed.doc.preview).get_slice("\n#region", 0)


func run(p: EditorPlugin) -> void:
	plugin = p
	ed = p.editor
	tree = p.get_tree()
	p.set_meta("edits_test", self)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	FileAccess.open(LOG, FileAccess.WRITE).close()
	tree.create_timer(90.0, true, false, true).timeout.connect(func():
		note("FAIL  watchdog: the test did not end")
		OS.kill(OS.get_process_id()))
	await frames(20)
	while EditorInterface.get_resource_filesystem().is_scanning():
		await tree.process_frame
	await frames(20)
	EditorInterface.set_main_screen_editor("Schematic")
	await frames(5)
	var parts := [renames, enums, collapsing, splitting, expanding, typing, reloading, new_over_open, last_graph, fields, curves, table_grid, table_structure, operators]
	for part in parts:
		await part.call()
	check("every section ran to its end", done == parts.size(), "%d of %d" % [done, parts.size()])
	note("EDITS: %d passed, %d failed" % [passed, failed])
	for d in ed.docs:
		d.dirty = false
	ed.docs.clear()
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + f)
	DirAccess.remove_absolute(dir.trim_suffix("/"))
	tree.quit(1 if failed else 0)


func renames() -> void:
	var bp := Model.new_schematic("Node", "")
	bp.variables.append({"name": "hits", "type": "int", "default": "0", "notify": true})
	bp.variables.append({"name": "best", "type": "int", "default": "0"})
	bp.dispatchers.append({"name": "scored", "params": []})
	Model.new_graph(bp, "on_hits_changed", "function")
	var own := Model.new_graph(bp, "Own", "function")   # has a parameter of the same name
	own.inputs = [["hits", "int"]]
	var typed := Model.add_node(own, "code", Vector2(300, 80), {"code": "print(hits)\nself.hits = hits", "ins": []})
	wire(own, own.nodes[0], "then", typed, "exec")
	var g: Dictionary = bp.graphs[0]
	var inc := Model.add_node(g, "var_inc", Vector2(300, 80), {"name": "hits", "by": 1})
	var put := Model.add_node(g, "var_set", Vector2(500, 80), {"name": "best"})
	put.d["value"] = "maxi(hits, 3)"
	var say := Model.add_node(g, "code", Vector2(700, 80), {"code": "print(hits, \"hits\")\nscored.emit()", "ins": []})
	wire(g, g.nodes[0], "then", inc, "exec")
	wire(g, inc, "then", put, "exec")
	wire(g, put, "then", say, "exec")
	fresh("renames", bp)
	check("the schematic compiles before it is changed", errors().is_empty(), errors())
	ed._rename_member("var", "hits", "score")
	await frames(2)
	var now := code()
	check("a renamed variable: Increment, typed code and Notify On Change follow", errors().is_empty() and now.contains("score += 1") and now.contains("best = maxi(score, 3)")
		and now.contains("print(score, \"hits\")") and now.contains("\ton_score_changed()") and now.contains("func on_score_changed()"), [errors(), now])
	check("a parameter of the same name stays", now.contains("func Own(hits: int)") and now.contains("\tprint(hits)\n") and now.contains("\tself.score = hits\n"), now)
	ed._rename_member("dispatcher", "scored", "won")
	check("a renamed dispatcher: typed code follows", errors().is_empty() and code().contains("won.emit()"), code())
	undo()
	undo()
	check("and both can be undone", code().contains("hits += 1") and code().contains("scored.emit()") and code().contains("func on_hits_changed()"), code())
	done += 1


func enums() -> void:
	var bp := Model.new_schematic("Node", "")
	bp["enums"] = [{"name": "Mood", "values": ["Calm", "Angry"]}]
	bp.variables.append({"name": "mood", "type": "int", "default": "", "enum": "Mood"})
	var g: Dictionary = bp.graphs[0]
	var angry := Model.add_node(g, "const", Vector2(200, 80), {"expr": "Mood.Angry", "t": "int", "label": "Mood.Angry"})
	var put := Model.add_node(g, "var_set", Vector2(400, 80), {"name": "mood"})
	wire(g, g.nodes[0], "then", put, "exec")
	wire(g, angry, "value", put, "value")
	fresh("enums", bp)
	for which in ["name", "value"]:
		ed._select({"kind": "enum", "name": "Mood"})
		await frames(2)
		var lines: Array = ed._details.find_children("*", "LineEdit", true, false)
		var line: LineEdit = lines[0] if which == "name" else lines[2]
		line.text = "Temper" if which == "name" else "Furious"
		line.focus_exited.emit()
		await frames(2)
		check("a renamed enum %s: constants follow" % which, errors().is_empty() and code().contains("mood = " + ("Temper.Angry" if which == "name" else "Mood.Furious")), [errors(), code()])
		undo()
		await frames(2)
	done += 1


## A function `Work` with a local `n`: set, then printed.
func with_local() -> Array:
	var bp := Model.new_schematic("Node", "")
	var f := Model.new_graph(bp, "Work", "function")
	f.locals.append({"name": "n", "type": "int", "default": "4"})
	var put := Model.add_node(f, "local_set", Vector2(300, 80), {"name": "n"})
	put.d["value"] = "7"
	var show := Model.add_node(f, "print", Vector2(600, 80), {})
	var read := Model.add_node(f, "local_get", Vector2(400, 200), {"name": "n"})
	wire(f, f.nodes[0], "then", put, "exec")
	wire(f, put, "then", show, "exec")
	wire(f, read, "value", show, "text")
	wire(f, show, "then", f.nodes[1], "exec")
	return [bp, f, put, show, read]


func collapse(f: Dictionary, picked: Array, as_function: bool) -> Dictionary:
	ed.doc.graph_id = f.id
	ed._refresh_all()
	await frames(3)
	var ids := picked.map(func(n): return "n%d" % n.id)
	for c in ed._view.get_children():
		if c is GraphElement:
			c.selected = String(c.name) in ids
	var before: int = ed.doc.bp.graphs.size()
	ed._view.collapse_selection(as_function)
	await frames(3)
	return ed.doc.bp.graphs[-1] if ed.doc.bp.graphs.size() > before else {}


func collapsing() -> void:
	var parts := with_local()
	var f: Dictionary = parts[1]
	fresh("collapsing", parts[0])
	var plain := code()
	var made := await collapse(f, [parts[3], parts[4]], true)
	check("collapsed to a function, a local that is only read is given to it", not made.is_empty() and made.inputs.size() == 1 and made.locals.is_empty() and errors().is_empty(), [made, errors()])
	undo()
	await frames(2)
	made = await collapse(f, [parts[2]], true)
	check("a local that is set there and read here is not collapsed to a function", made.is_empty() and String(ed._toast.text).contains("'n'") and code() == plain, ed._toast.text)
	made = await collapse(f, [parts[2], parts[3], parts[4]], true)
	check("a local only the selection uses moves with it", not made.is_empty() and made.locals.size() == 1 and ed.cur_graph().locals.is_empty() and errors().is_empty(), [made, errors()])
	undo()
	await frames(2)
	made = await collapse(f, [parts[2]], false)
	check("collapsed to a macro, the code stays the same", not made.is_empty() and errors().is_empty() and code() == plain, [errors(), code()])
	for n in ed.cur_graph().nodes:
		if n.kind == "macro":
			ed._view.expand_macro(int(n.id))
			break
	check("and expanded again too", errors().is_empty() and code() == plain, [errors(), code()])
	# a count kept over the rounds of a loop
	parts = with_local()
	f = parts[1]
	f.wires.clear()
	var loop := Model.add_node(f, "for", Vector2(150, 80), {})
	var more := Model.add_node(f, "local_set", Vector2(300, 80), {"name": "n", "op": "+"})
	more.d["value"] = "1"
	f.nodes.erase(parts[2])
	wire(f, f.nodes[0], "then", loop, "exec")
	wire(f, loop, "body", more, "exec")
	wire(f, more, "then", parts[3], "exec")
	wire(f, parts[4], "value", parts[3], "text")
	fresh("counting", parts[0])
	check("the loop compiles", errors().is_empty(), errors())
	made = await collapse(f, [more, parts[3], parts[4]], true)
	check("a local that counts over a loop is not collapsed to a function", made.is_empty() and String(ed._toast.text).contains("Collapse to Macro"), [made, ed._toast.text])
	done += 1


func splitting() -> void:
	var bp := Model.new_schematic("Node2D", "")
	bp.variables.append({"name": "start", "type": "Vector2", "default": "Vector2(1, 2)"})
	var g: Dictionary = bp.graphs[0]
	var put := Model.add_node(g, "set_prop", Vector2(400, 80), {"cls": "Node2D", "prop": "position"})
	wire(g, g.nodes[0], "then", put, "exec")
	fresh("splitting", bp)
	for case in [["Vector2(3, 4)", ["3.0", "4.0"]], ["start", ["(start).x", "(start).y"]], ["3", ["3.0", "3.0"]], ["Vector2(start.x, 2)", ["(Vector2(start.x, 2)).x", "(Vector2(start.x, 2)).y"]]]:
		var pin := func() -> Dictionary: return Model.find_node(ed.cur_graph(), put.id)
		ed._view.pin_default_changed(put.id, "value", case[0])
		ed._view.toggle_split(put.id, "value")
		var apart: Dictionary = pin.call().d.duplicate()
		ed._view.toggle_split(put.id, "value")
		var whole := String(pin.call().d.get("value", ""))
		check("split and recombined: %s" % case[0], [apart.get("value~x"), apart.get("value~y")] == case[1] and whole == ("Vector2(3, 3)" if case[0] == "3" else case[0]) and not pin.call().has("split"), [apart, whole])
	ed._view.toggle_split(put.id, "value")
	ed._view.pin_default_changed(put.id, "value~x", "start.y")
	ed._view.toggle_split(put.id, "value")
	check("a part changed in between is in the whole", code().contains("position = Vector2(start.y, "), code())
	done += 1


func expanding() -> void:
	var bp := Model.new_schematic("Node2D", "")
	var g: Dictionary = bp.graphs[0]
	var m := Model.new_graph(bp, "Move", "macro")
	m.inputs = [["in", "exec"], ["at", "Vector2"]]
	m.outputs = [["out", "exec"], ["was", "Vector2"]]
	var get_old := Model.add_node(m, "get_prop", Vector2(300, 200), {"cls": "Node2D", "prop": "global_position"})
	var put := Model.add_node(m, "set_prop", Vector2(300, 80), {"cls": "Node2D", "prop": "position"})
	wire(m, m.nodes[0], "i_in", put, "exec")
	wire(m, m.nodes[0], "i_at", put, "value")
	wire(m, put, "then", m.nodes[1], "o_out")
	wire(m, get_old, "value", m.nodes[1], "o_was")
	var call := Model.add_node(g, "macro", Vector2(300, 80), {"name": "Move"})
	call["split"] = {"i_at": true, "o_was": true}
	call.d["i_at~x"] = "2.5"
	call.d["i_at~y"] = "4.5"
	var turn := Model.add_node(g, "set_prop", Vector2(600, 80), {"cls": "Node2D", "prop": "rotation"})
	wire(g, g.nodes[0], "then", call, "i_in")
	wire(g, call, "o_out", turn, "exec")
	wire(g, call, "o_was~x", turn, "value")
	fresh("expanding", bp)
	var before := code()
	ed._view.expand_macro(int(call.id))
	await frames(2)
	check("a macro node with split pins, expanded: the same code", before.contains("position = Vector2(2.5, 4.5)") and before.contains("rotation = global_position.x") and errors().is_empty() and code() == before, [errors(), before, code()])
	done += 1


func typing() -> void:
	var bp := Model.new_schematic("Node", "")
	var g: Dictionary = bp.graphs[0]
	var typed := Model.add_node(g, "code", Vector2(400, 80), {"code": "print(1)", "ins": []})
	wire(g, g.nodes[0], "then", typed, "exec")
	fresh("typing", bp)
	var on_disk := func(text: String) -> bool: return FileAccess.get_file_as_string(dir + "typing.gd").get_slice("\n#region", 0).contains(text)
	var ways := {"F7": func():
			var key := InputEventKey.new()
			key.keycode = KEY_F7
			key.pressed = true
			ed.get_viewport().push_input(key),
		"the Compile button": func(): ed._compile_btn.pressed.emit(),
		"Save All": func(): plugin._save_external_data(),
		"Run": func(): plugin._apply_changes()}
	var k := 1
	for way in ways:
		k += 1
		await frames(3)
		ed._select({"kind": "node", "id": typed.id})
		await frames(3)
		var box: TextEdit = ed._details.find_children("*", "TextEdit", true, false)[0]
		box.grab_focus()
		await frames(1)
		box.text = "print(%d)" % k
		ways[way].call()
		await frames(3)
		check("%s saves what is still being typed" % way, on_disk.call("print(%d)" % k), FileAccess.get_file_as_string(dir + "typing.gd").get_slice("\n#region", 0))
	done += 1


func reloading() -> void:
	var path := dir + "reloading.gd"
	fresh("reloading", Model.new_schematic("Node", ""))
	var names := func() -> Array: return ed.doc.bp.variables.map(func(v): return v.name)
	for nm in ["mine_a", "mine_b"]:
		ed.mutate("Edit", func(): ed.doc.bp.variables.append({"name": nm, "type": "int", "default": "1"}))
	ed.compile_doc(ed.doc, true)
	var theirs := Model.parse_source(FileAccess.get_file_as_string(path))
	theirs.variables.append({"name": "from_git", "type": "int", "default": "9"})
	Model.write_text(path, Model.build_source(Compiler.new().compile(theirs), theirs))
	ed._drift_check(ed.doc, true)
	ed.drift_reload(ed.doc)
	undo()
	check("undo after Reload From Disk leaves the newer file's graph alone", names.call() == ["mine_a", "mine_b", "from_git"], names.call())
	ed.mutate("Edit", func(): ed.doc.bp.variables.append({"name": "later", "type": "int", "default": "1"}))
	undo()
	check("an edit made after the reload can be undone", names.call() == ["mine_a", "mine_b", "from_git"], names.call())
	ed.save_all()
	check("and saving keeps what the newer file brought", FileAccess.get_file_as_string(path).contains("var from_git"))
	done += 1


func new_over_open() -> void:
	var path := dir + "over.gd"
	fresh("over", Model.new_schematic("Node", ""))
	ed.mutate("Edit", func(): ed.doc.bp.variables.append({"name": "old_one", "type": "int", "default": "1"}))
	ed.compile_doc(ed.doc, true)
	ed.create_schematic(path, "Node")
	await frames(3)
	var open: Array = ed.docs.filter(func(d): return d.path == path)
	check("New Schematic over an open file leaves one document for it", open.size() == 1 and ed.doc.path == path and ed.doc.bp.variables.is_empty(), open.size())
	undo()
	check("undo does not bring the replaced graph back into it", ed.doc.bp.variables.is_empty(), ed.doc.bp.variables)
	done += 1


func last_graph() -> void:
	var bp := Model.new_schematic("Node", "")
	bp["library"] = "macro"
	bp.graphs = []
	var g := Model.new_graph(bp, "Only", "macro")
	fresh("library", bp)
	ed._delete_member({"kind": "graph", "fn": true, "macro": true, "id": g.id, "name": "Only"})
	await frames(2)
	check("the only macro of a library stays", ed.doc.bp.graphs.size() == 1 and String(ed._toast.text).contains("only macro"), [ed.doc.bp.graphs.size(), ed._toast.text])
	done += 1


func fields() -> void:
	for case in [["bool", "DEBUG"], ["String", "TITLE"], ["String", "\"a\" + NAME"], ["StringName", "KEY"], ["NodePath", "PATH"], ["Texture2D", "ICON"], ["float", "2 * SPEED"]]:
		var got := []
		var field := W.make_value_editor(case[0], "", case[1], func(lit): got.append(lit))
		check("a %s set to `%s` is shown as that" % case, field is LineEdit and (field as LineEdit).text == case[1] and got.is_empty(), field)
		field.free()
	for case in [["bool", "true"], ["String", "\"a\""], ["StringName", "&\"a\""], ["NodePath", "^\"A/B\""], ["String", ""], ["Texture2D", ""]]:
		var field := W.make_value_editor(case[0], "", case[1], func(_lit): pass)
		var ok: bool = field.button_pressed if case[0] == "bool" else (field is EditorResourcePicker if case[0] == "Texture2D" else field.text == {"\"a\"": "a", "&\"a\"": "a", "^\"A/B\"": "A/B", "": ""}[case[1]])
		check("a %s set to `%s` has its own field" % case, ok, field)
		field.free()
	done += 1


func curves() -> void:
	var got := []
	var curve := CurveEdit.new()
	curve.size = Vector2(400, 150)
	curve.setup([[0.0, "START"], [1.0, "2 * PI"], [2.0, "5.0"]], 2.0, false, func(keys): got.append(keys))
	check("a key that is a sum is drawn at its value", is_equal_approx(curve.keys[1][1], TAU), curve.keys)
	curve.remove_key(2)
	check("removing a key leaves the others as written", got[-1] == [[0.0, "START"], [1.0, "2 * PI"]], got)
	var drag := func(from: Vector2, to: Vector2):
		for step in [[from, true], [to, false]]:
			if not step[1]:
				var move := InputEventMouseMotion.new()
				move.position = to
				curve._gui_input(move)
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = step[1]
			press.position = step[0]
			curve._gui_input(press)
	var at: Vector2 = curve.to_point(1.0, TAU)
	drag.call(at, at + Vector2(-60, 1))
	check("a key dragged in time only keeps its value", got[-1][1][1] == "2 * PI" and got[-1][1][0] < 0.95, got[-1])
	at = curve.to_point(curve.keys[1][0], TAU)
	drag.call(at, at + Vector2(0, 40))
	check("a key dragged up or down gets the new one", String(got[-1][1][1]).is_valid_float() and got[-1][0] == [0.0, "START"], got[-1])
	curve.free()
	done += 1


func row_script(source: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Resource\n" + source
	s.reload()
	return s


var _vp: SubViewport

func shown_table(source: String) -> Array:
	var table = TableScript.new()
	table.row_script = row_script(source)
	table.add_row(&"One")
	table.add_row(&"Two")
	var te = TableEditor.new()
	_vp.add_child(te)
	te.build_ui()
	te.size = Vector2(_vp.size)
	te.edit(table)
	await frames(6)
	return [te, table]


func click(t: Tree, item: TreeItem, col: int) -> void:
	var rect := t.get_item_area_rect(item, col)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = t.get_global_transform_with_canvas() * (rect.position + Vector2(12, rect.size.y * 0.5))
		ev.global_position = ev.position
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		_vp.push_input(ev, true)
		await frames(1)


## Types into a cell the way the grid's own text box does it.
func type_in(te, row: int, col: int, text: String) -> void:
	var t: Tree = te._tree
	t.set_selected(t.get_root().get_child(row), col)
	t.edit_selected(true)
	await frames(1)
	for box in t.find_children("*", "LineEdit", true, false):
		if box.is_visible_in_tree():
			box.text = text
			box.text_submitted.emit(text)
			break
	await frames(3)


func table_grid() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(1400, 700)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(_vp)
	var made := await shown_table("@export var flag := false\n@export var label := \"\"\n@export var speed := 0.5\n@export var steps: Array[int] = []\n")
	var te = made[0]
	var table = made[1]
	var seen := []
	for i in 3:
		await click(te._tree, te._tree.get_root().get_child(0), 1)
		seen.append(table.get_row(&"One").flag)
	check("each click on a check box changes the table", seen == [true, false, true] and not te._filling and te._tree.get_root().get_child_count() == 2, seen)
	await type_in(te, 1, 2, "typed")
	check("a text typed after that is stored", table.get_row(&"Two").label == "typed" and te._tree.get_root().get_child(1).get_text(2) == "typed", table.get_row(&"Two").label)
	await type_in(te, 0, 3, "0.0004")
	check("a small decimal is kept", table.get_row(&"One").speed == 0.0004 and te._tree.get_root().get_child(0).get_text(3) == "0.0004", table.get_row(&"One").speed)
	await type_in(te, 0, 3, "fast")
	check("a text is not taken for a number", table.get_row(&"One").speed == 0.0004 and te._tree.get_root().get_child(0).get_text(3) == "0.0004", te._tree.get_root().get_child(0).get_text(3))
	await type_in(te, 1, 0, "Second")
	check("a row can be renamed", table.get_row_names() == [&"One", &"Second"] and te.selected_row() == &"Second", [table.get_row_names(), te.selected_row()])
	await type_in(te, 1, 0, "One")
	check("but not to a name that is taken", table.get_row_names() == [&"One", &"Second"] and te._tree.get_root().get_child(1).get_text(0) == "Second", table.get_row_names())
	table.from_csv("Name,speed,steps\nOne,1e-20,\"[1, 2]\"\n")
	var steps: Array = table.get_row(&"One").steps
	check("a CSV list fills a typed list, and a tiny number survives", steps == [1, 2] and steps.get_typed_builtin() == TYPE_INT and table.get_row(&"One").speed == 1e-20 and table.to_csv().contains("1e-20"), [steps, table.to_csv()])
	te.free()
	done += 1


func table_structure() -> void:
	var made := await shown_table("@export var hp := 1\n@export var title := \"\"\n@export var tint := 3\n")
	var te = made[0]
	var table = made[1]
	table.get_row(&"One").hp = 42
	table.get_row(&"One").title = "Kept"
	var other := row_script("@export var hp := 1.5\n@export var title := &\"\"\n@export var tint: Color\n@export var power := 7\n")
	te.set_structure(other)
	await frames(2)
	var one = table.get_row(&"One")
	check("rows get the new structure and keep the fields both have", table.get_rows().all(func(r): return r.get_script() == other) and one.hp == 42.0 and one.title == &"Kept" and one.tint is Color and one.power == 7,
		[one.get("hp"), one.get("title"), one.get("tint"), one.get("power")])
	te.set_cell(&"One", &"power", 9)
	check("and take values", table.get_row(&"One").power == 9)
	# a table left with rows of another structure by an earlier version
	table.rows[&"Two"] = _loose_row()
	te.refresh()
	var item: TreeItem = te._tree.get_root().get_child(1)
	check("a row made for another structure shows the defaults", item.get_text(4) == "7" or item.get_range(4) == 7.0, item.get_text(4))
	te.set_cell(&"Two", &"power", 5)
	check("and becomes one of this structure when it is edited", table.get_row(&"Two").get("power") == 5 and table.get_row(&"Two").get("hp") == 6.0, [table.get_row(&"Two").get("power"), table.get_row(&"Two").get("hp")])
	te.free()
	_vp.queue_free()
	done += 1


func _loose_row() -> Resource:
	var row := Resource.new()
	row.set_script(row_script("@export var hp := 1\n"))
	row.set("hp", 6)
	return row


## What the action menu lists for a wire dragged off `pin` of `node` (off an output, or an input), best first.
func offered(node: Dictionary, pin_id: String, out: bool, query: String) -> Array:
	var d := R.describe(node, ed.doc.bp, ed.cur_graph())
	var pin: Dictionary = (d.outs if out else d.ins).filter(func(x): return x.id == pin_id)[0]
	ed._view._open_palette(Vector2(400, 200), {"type": pin.type, "out": out, "node": int(node.id), "pin": pin})
	await frames(3)
	ed._palette._search.text = query
	ed._palette._fill()
	var labels := []
	var it: TreeItem = ed._palette.first_leaf()
	while it:
		if it.get_metadata(0) != null:
			labels.append(it.get_text(0))
		it = it.get_next_visible()
	return labels


## An operator node takes whatever is wired to it, so a wire of a type it works on has to offer it.
func operators() -> void:
	var bp := Model.new_schematic("Node", "")
	bp.variables.append({"name": "speed", "type": "float", "default": "4.0"})
	bp.variables.append({"name": "tint", "type": "Color", "default": "Color(1, 1, 1, 1)"})
	bp.variables.append({"name": "bag", "type": "Dictionary", "default": "{}"})
	bp.variables.append({"name": "marks", "type": "Array[int]", "default": "[]"})
	var g: Dictionary = bp.graphs[0]
	var speed := Model.add_node(g, "var_get", Vector2(100, 200), {"name": "speed"})
	var tint := Model.add_node(g, "var_get", Vector2(100, 300), {"name": "tint"})
	var bag := Model.add_node(g, "var_get", Vector2(100, 400), {"name": "bag"})
	var marks := Model.add_node(g, "var_get", Vector2(100, 450), {"name": "marks"})
	var put := Model.add_node(g, "var_set", Vector2(500, 80), {"name": "speed"})
	wire(g, g.nodes[0], "then", put, "exec")
	fresh("operators", bp)
	var pin := String(R.describe(speed, bp, g).outs[0].id)
	var want := {"multiply": "Multiply (*)", "add": "Add (+)", "divide": "Divide (/)"}
	for q in want:
		var got: Array = await offered(speed, pin, true, q)
		check("a float offers %s first" % want[q], not got.is_empty() and got[0] == want[q], got.slice(0, 5))
	check("a Color offers Multiply", (await offered(tint, String(R.describe(tint, bp, g).outs[0].id), true, "multiply")).has("Multiply (*)"))
	var for_marks: Array = await offered(marks, String(R.describe(marks, bp, g).outs[0].id), true, "add")
	check("a typed array offers Add too, after adding an element", for_marks.has("Add (+)") and for_marks[0] == "Append", for_marks.slice(0, 5))
	var for_bag: Array = await offered(bag, String(R.describe(bag, bp, g).outs[0].id), true, "multiply")
	check("a Dictionary, which can't be multiplied, doesn't", not for_bag.has("Multiply (*)"), for_bag.slice(0, 5))
	var into: Array = await offered(put, "value", false, "multiply")
	check("a float input offers Multiply too", into.has("Multiply (*)"), into.slice(0, 5))
	var none: Array = await offered(put, "value", false, "less")
	check("but not a comparison", not none.has("Less (<)"), none.slice(0, 5))
	await offered(speed, pin, true, "multiply")
	ed._palette.first_leaf().select(0)
	ed._palette._activate()
	await frames(3)
	var now: Dictionary = ed.cur_graph()
	var times: Array = now.nodes.filter(func(n): return n.kind == "math")
	check("the picked one is wired", times.size() == 1 and times[0].p.op == "*" and now.wires.any(func(w): return int(w[0]) == int(speed.id) and int(w[2]) == int(times[0].id) and w[3] == "a0"), [times, now.wires])
	if times.size() == 1:
		times[0].d["a1"] = "2.0"
		now.wires.append([times[0].id, "ret", put.id, "value"])
		check("and compiles", errors().is_empty() and code().contains("speed * 2.0"), [errors(), code()])
	ed._palette.hide()
	done += 1
