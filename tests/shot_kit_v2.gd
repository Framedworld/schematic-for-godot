extends RefCounted
## Editor self-test for kit API 2 (docs/KITS.md) and the editor API: the cards of nodes with a group of pins, a text
## of several lines, a preview and a Data Table row; adding and removing an option; undo; saving the table; and what
## another plugin can ask of the editor. The nodes are those of the fake addon in tests/fake_kit_v2/.
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_kit_v2.gd   (works with --headless too; without it
## pictures of the cards and of the text box go to tests/out/kit_v2.png and kit_v2_box.png)

const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const Kits := preload("res://addons/schematic/core/sc_kits.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")
const W := preload("res://addons/schematic/editor/sc_widgets.gd")
const Table := preload("res://addons/schematic/runtime/data_table.gd")
const LOG := "res://tests/out/selftest_kit_v2.log"
const TMP := "res://tests/tmp/kit_v2"
const CAST := TMP + "/cast.tres"
const BP := "res://tests/out/kit_v2_talk.gd"
const BP2 := "res://tests/out/kit_v2_other.gd"

var plugin: EditorPlugin
var ed
var view
var tree: SceneTree
var fails := 0
var cast: Resource
var say_id := 0
var menu_id := 0
var fmt_id := 0


func note(msg: String) -> void:
	print(msg)
	var f := FileAccess.open(LOG, FileAccess.READ_WRITE if FileAccess.file_exists(LOG) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(msg)
	f.close()


func check(ok: bool, what: String, detail := "") -> void:
	if not ok:
		fails += 1
	note("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail if not ok else ""])


func frames(n := 4) -> void:
	for i in n:
		await tree.process_frame


func write(path: String, bp: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(Model.build_source(Compiler.new().compile(bp.duplicate(true)), bp))
	f.close()


func build() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TMP))
	var f := FileAccess.open(TMP + "/row.gd", FileAccess.WRITE)
	f.store_string("extends Resource\n@export var title := \"\"\n")
	f.close()
	cast = Table.new()
	cast.row_script = load(TMP + "/row.gd")
	cast.add_row(&"alice")
	cast.add_row(&"bob")
	cast.take_over_path(CAST)
	ResourceSaver.save(cast, CAST)
	var bp := Model.new_schematic("Node", "")
	bp.variables.append({"name": "talk", "type": "any", "default": ""})
	var g := Model.new_graph(bp, "play", "function")
	g["latent"] = true
	var line := Model.add_node(g, "tpl", Vector2(300, 0), {"id": "talk:say"})
	line.d = {"who": "&\"alice\"", "text": T.text_literal("I need some coffee.\nIs there any left?")}
	var menu := Model.add_node(g, "tpl", Vector2(720, 0), {"id": "talk:choice", "n": 2})
	menu.d = {"text_0": "\"Here you go!\"", "text_1": "\"Say that again?\""}
	var fmt := Model.add_node(g, "format", Vector2(300, 330), {"text": "Hello {name}"})
	say_id = line.id
	menu_id = menu.id
	fmt_id = fmt.id
	var entry: int = g.nodes.filter(func(n): return n.kind == "fn_entry")[0].id
	g.wires.append([entry, "then", line.id, "exec"])
	g.wires.append([line.id, "then", menu.id, "exec"])
	g.wires.append([menu.id, "opt_1", line.id, "exec"])
	write(BP, bp)
	write(BP2, Model.new_schematic("Node", ""))


func cleanup() -> void:
	for d in ed.docs:
		d.dirty = false
	Kits.set_kit_roots(PackedStringArray(["res://addons"]))
	for path in [BP, BP2, CAST, TMP + "/row.gd", TMP]:
		if FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func card(id: int) -> GraphNode:
	return view.get_node_or_null("n%d" % id)


func node(id: int) -> Dictionary:
	return Model.find_node(ed.cur_graph(), id)


func outs(id: int) -> Array:
	return card(id).out_pins.map(func(x): return String(x.id))


func find(root: Node, cls: String, test: Callable) -> Node:
	for c in root.find_children("*", cls, true, false):
		if test.call(c):
			return c
	return null


func text_card(id: int, start: String) -> Button:
	return find(card(id), "Button", func(b): return b.has_meta("text") and String(b.get_meta("text")).begins_with(start))


func popup_of(b: Control) -> PopupPanel:
	return find(b, "PopupPanel", func(p): return p.visible)


func type_into(b: Button, text: String, cancel := false) -> void:
	b.pressed.emit()
	await frames()
	var pop := popup_of(b)
	check(pop != null, "a click on the text opens a box")
	if pop == null:
		return
	var te: TextEdit = pop.find_children("*", "TextEdit", true, false)[0]
	te.text = text
	if DisplayServer.get_name() != "headless":
		await tree.create_timer(0.3).timeout
		pop.get_texture().get_image().save_png("res://tests/out/kit_v2_box.png")
	if cancel:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		ev.pressed = true
		pop.push_input(ev)
		if pop.visible:
			pop.window_input.emit(ev)
	pop.hide()
	await frames()


func run(p: EditorPlugin) -> void:
	plugin = p
	ed = p.editor
	view = ed._view
	tree = p.get_tree()
	# (a script error ends a test where it happens; the editor would then stay open)
	tree.create_timer(50.0).timeout.connect(func():
		note("DONE  the test did not reach its end")
		cleanup()
		tree.quit(1))
	if FileAccess.file_exists(LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG))
	while EditorInterface.get_resource_filesystem().is_scanning():
		await tree.process_frame
	await tree.create_timer(1.0).timeout
	Kits.set_kit_roots(PackedStringArray(["res://tests/fake_kit_v2"]))
	p.reload_kits()
	check(R.kit_problems.is_empty() and R.templates.has("talk:say"), "the fake kit is loaded", str(R.kit_problems))
	build()
	await api_before()
	await cards()
	await group()
	await texts()
	await rows()
	await api()
	cleanup()
	note("DONE  %d failed" % fails)
	tree.quit(1 if fails else 0)


var api_obj: RefCounted
var heard := []
var presses := []
var early := 0

func api_before() -> void:
	api_obj = load("res://addons/schematic/editor/sc_editor_api.gd").get_api()
	check(api_obj.is_on() and api_obj.open_path() == String(ed.doc.get("path", "")), "the editor API is there while the plugin is on")
	api_obj.open_changed.connect(func(path): heard.append("open " + path.get_file()))
	api_obj.edited.connect(func(path): heard.append("edited " + path.get_file()))
	check(api_obj.open(BP) and api_obj.open_path() == BP, "open() opens a Schematic")
	ed.open_member_graph("play")
	await frames()
	check(heard == ["open kit_v2_talk.gd"], "... and is heard of once", str(heard))
	check(api_obj.open_graph() == "play", "it knows the graph on screen")
	check(ed.doc.errors.is_empty(), "the Schematic has no errors", str(ed.doc.errors))


func cards() -> void:
	var line := card(say_id)
	check(line.get_theme_stylebox("titlebar").bg_color.is_equal_approx(Color("#7a4fc2")) or line.desc.color == Color("#7a4fc2"), "the header has the kit's colour")
	check(text_card(say_id, "I need") != null, "a text of several lines is a card of its own")
	check(line._preview != null and line._preview.text.begins_with("alice: I need some coffee.\nIs there"), "the preview shows the values", line._preview.text)
	check(outs(menu_id) == ["opt_0", "opt_1", "none", "pick"], "a choice has an output for each option", str(outs(menu_id)))
	check(find(card(menu_id), "Button", func(b): return b.text == "Add Option") != null, "... and a button to add one")
	for id in [say_id, menu_id, fmt_id]:
		var size: Vector2 = card(id).size
		note("      %s is %d x %d" % [card(id).title, size.x, size.y])
		check(size.x < 520 and size.y < 420, "the card has a sensible size", str(size))
	if DisplayServer.get_name() != "headless":
		view.zoom = 0.8
		view.scroll_offset = card(say_id).position_offset * view.zoom - Vector2(30, 60)
		await tree.create_timer(0.6).timeout
		view.get_viewport().get_texture().get_image().save_png("res://tests/out/kit_v2.png")


func group() -> void:
	(find(card(menu_id), "Button", func(b): return b.text == "Add Option") as Button).pressed.emit()
	await frames()
	check(outs(menu_id) == ["opt_0", "opt_1", "opt_2", "none", "pick"], "Add Option adds one", str(outs(menu_id)))
	view.pin_default_changed(menu_id, "text_2", "\"Third\"")
	ed.cur_graph().wires.append([menu_id, "opt_2", say_id, "exec"])
	ed._refresh_graph()
	view.add_pin_requested(menu_id, -1)
	await frames()
	check(outs(menu_id) == ["opt_0", "opt_1", "none", "pick"], "removing takes the last one away")
	check(not node(menu_id).d.has("text_2") and not ed.cur_graph().wires.any(func(w): return w[1] == "opt_2"), "... with its text and its wire", str(node(menu_id).d))
	check(ed.cur_graph().wires.any(func(w): return w[1] == "opt_1"), "... and no other wire")
	check(ed.doc.errors.is_empty(), "... and no errors", str(ed.doc.errors))
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	var history := ur.get_history_undo_redo(ur.get_object_history_id(ed))
	history.undo()
	await frames()
	check(outs(menu_id).has("opt_2") and node(menu_id).d.get("text_2") == "\"Third\"" and ed.cur_graph().wires.any(func(w): return w[1] == "opt_2"), "undo brings all of it back")
	history.redo()
	await frames()
	view.add_pin_requested(menu_id, -1)
	var before: int = history.get_version()
	view.add_pin_requested(menu_id, -1)
	await frames()
	check(outs(menu_id) == ["opt_0", "none", "pick"] and history.get_version() == before, "the last one can't be removed, and trying is no undo step", str(outs(menu_id)))


func texts() -> void:
	ed._select({"kind": "node", "id": say_id}, false)
	await frames()
	var b := text_card(say_id, "I need")
	await type_into(b, "Line one\nLine \"two\"")
	check(node(say_id).d.text == "\"Line one\\nLine \\\"two\\\"\"", "the text is kept as one line of code", node(say_id).d.text)
	check(String(card(say_id)._preview.text).contains("Line \"two\""), "the preview follows", card(say_id)._preview.text)
	var box: TextEdit = find(ed._details, "TextEdit", func(te): return te.text == "Line one\nLine \"two\"")
	check(box != null, "Details shows it in a box too")
	await type_into(text_card(say_id, "Line one"), "never mind", true)
	check(node(say_id).d.text.begins_with("\"Line one"), "Esc leaves the text as it was", node(say_id).d.text)
	if box:
		box = find(ed._details, "TextEdit", func(te): return te.text.begins_with("Line one"))
		box.text = "From Details"
		box.focus_exited.emit()
		await frames()
		check(text_card(say_id, "From Details") != null, "a text written in Details shows on the card")
	check(find(ed._details, "LineEdit", func(le): return le.text == "") != null, "a beat has a name to fill in")
	await type_into(text_card(fmt_id, "Hello"), "Hello {name}\nfrom {place}")
	check(node(fmt_id).p.text == "Hello {name}\nfrom {place}" and card(fmt_id).in_pins.size() == 2, "Format String is edited the same way, and gets its pins", str(node(fmt_id).p))


func rows() -> void:
	var is_list := func(o): return o.has_meta("rows")
	var list: OptionButton = find(card(say_id), "OptionButton", is_list)
	check(list != null and list.item_count == 3 and list.get_item_text(list.selected) == "alice", "a pin lists the rows of the table")
	list.select(2)
	list.item_selected.emit(2)
	await frames()
	check(node(say_id).d.who == "&\"bob\"", "picking one stores its name", str(node(say_id).d.who))
	check(String(card(say_id)._preview.text).begins_with("bob:"), "... and shows in the preview", card(say_id)._preview.text)
	plugin.table_editor._run(cast, func(): cast.rename_row(&"bob", &"robert"))
	await frames()
	list = find(card(say_id), "OptionButton", is_list)
	check(list.get_item_text(list.selected) == "bob (not in the table)" and list.item_count == 4, "after the row is renamed the pin says it is gone", list.get_item_text(list.selected))
	check(ed.doc.errors.size() == 1 and int(ed.doc.errors[0].n) == say_id, "... and the node has an error", str(ed.doc.errors))
	check(find(card(say_id), "Label", func(l): return l.text.begins_with("ERROR!")) != null, "... on its card")
	list.select(2)
	list.item_selected.emit(2)
	await frames()
	var given := []
	var with_default: OptionButton = W.make_pin_editor({"name": "", "type": "StringName", "def": "&\"alice\"", "rows": CAST}, "&\"alice\"", func(lit): given.append(lit))
	var without: OptionButton = W.make_pin_editor({"name": "", "type": "String", "rows": CAST}, "\"alice\"", func(lit): given.append(lit))
	for o in [with_default, without]:
		o.item_selected.emit(0)
		o.item_selected.emit(1)
		o.free()
	check(given == ["&\"\"", "&\"alice\"", "", "\"alice\""], "(none) is an empty name on a pin with a default, and no value on one without", str(given))
	check(ed.doc.errors.is_empty() and find(card(say_id), "Label", func(l): return l.text.begins_with("ERROR!")) == null, "picking the new name clears it", str(ed.doc.errors))


func api() -> void:
	heard.clear()
	view.pin_default_changed(say_id, "text", "\"x\"")
	await frames()
	check(heard == ["edited kit_v2_talk.gd"], "a change is heard of", str(heard))
	for c in view.get_children():
		if c is GraphNode:
			c.selected = c == card(menu_id)
	check(api_obj.selected_nodes() == PackedInt32Array([menu_id]), "the selected nodes", str(api_obj.selected_nodes()))
	var id: int = api_obj.add_toolbar_button("Preview", "Play", "Try this dialogue", func(): presses.append(api_obj.open_path()))
	var b: Button = find(ed._toolbar, "Button", func(x): return x.text == "Preview")
	check(b != null and b.get_index() < ed._bar_gap.get_index(), "a toolbar button")
	if b:
		b.pressed.emit()
	check(presses == [BP], "... calls what it was given", str(presses))
	check(api_obj.save() and not ed.doc.dirty and FileAccess.get_file_as_string(BP).contains("await talk.choose("), "save() writes the code")
	check(not api_obj.open("res://project.godot") and api_obj.open_path() == BP, "open() says no to another file")
	heard.clear()
	api_obj.open(BP2)
	await frames()
	check(heard == ["open kit_v2_other.gd"], "another Schematic in front is heard of", str(heard))
	# switched off and on: the button waits, and comes back
	var switches := []
	api_obj.on_changed.connect(func(on): switches.append(on))
	b = find(ed._toolbar, "Button", func(x): return x.text == "Preview")
	api_obj.detach()
	b.free()
	check(not api_obj.is_on() and api_obj.open_path() == "" and not api_obj.save() and api_obj.selected_nodes().is_empty(), "while Schematic is off it answers with nothing")
	api_obj.attach(plugin)
	check(switches == [false, true] and find(ed._toolbar, "Button", func(x): return x.text == "Preview") != null, "... and once it is on the button is there again")
	api_obj.remove_toolbar_button(id)
	await frames()
	check(find(ed._toolbar, "Button", func(x): return x.text == "Preview") == null, "the button can be taken away")
