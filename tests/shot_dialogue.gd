extends RefCounted
## Editor self-test for the Say and Choice nodes: their cards, adding an option, the Beat Name in Details, and the
## Dialogue Box starter as it looks on screen.
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_dialogue.gd   (works with --headless too; without it
## pictures go to tests/out/dialogue.png and dialogue_box.png)

const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const Starters := preload("res://addons/schematic/core/sc_starters.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")
const LOG := "res://tests/out/selftest_dialogue.log"
const BP := "res://tests/out/dialogue_talk.gd"

var ed
var view
var tree: SceneTree
var fails := 0
var done := 0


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


func card(id: int) -> GraphNode:
	return view.get_node_or_null("n%d" % id)


func find(root: Node, cls: String, test: Callable) -> Node:
	for c in root.find_children("*", cls, true, false):
		if test.call(c):
			return c
	return null


func add(g: Dictionary, x: float, y: float, p: Dictionary, d: Dictionary) -> int:
	var n := Model.add_node(g, "tpl", Vector2(x, y), p)
	n.d = d
	return n.id


func run(p: EditorPlugin) -> void:
	ed = p.editor
	view = ed._view
	tree = p.get_tree()
	# (a script error ends a test where it happens; the editor would then stay open)
	tree.create_timer(50.0).timeout.connect(func():
		note("DONE  the test did not reach its end")
		tree.quit(1))
	if FileAccess.file_exists(LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG))
	while EditorInterface.get_resource_filesystem().is_scanning():
		await tree.process_frame
	await tree.create_timer(1.0).timeout
	await cards()
	await box()
	check(done == 2, "both parts ran to their end")
	for d in ed.docs:
		d.dirty = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(BP))
	note("DONE  %d failed" % fails)
	tree.quit(1 if fails else 0)


func cards() -> void:
	# (a function as the editor makes one: nothing about waiting is set on it)
	var bp := Model.new_schematic("Node", "")
	var g := Model.new_graph(bp, "talk", "function")
	g.nodes = g.nodes.filter(func(n): return n.kind == "fn_entry")
	g.wires.clear()
	g.nodes[0].x = 0.0
	g.nodes[0].y = 60.0
	var first := add(g, 220, 0, {"id": "say"}, {"who": "\"Alice\"", "text": "\"I need some coffee.\\nIs there any left?\""})
	var menu := add(g, 640, 0, {"id": "choice", "n": 2}, {"text_0": "\"Here you go!\"", "text_1": "\"Say that again?\""})
	var thanks := add(g, 1080, 0, {"id": "say"}, {"who": "\"Alice\"", "text": "\"Thank you!\""})
	g.wires = [[int(g.nodes[0].id), "then", first, "exec"], [first, "then", menu, "exec"], [menu, "pick_0", thanks, "exec"], [menu, "pick_1", first, "exec"]]
	var f := FileAccess.open(BP, FileAccess.WRITE)
	f.store_string(Model.build_source(Compiler.new().compile(bp.duplicate(true)), bp))
	f.close()
	load("res://addons/schematic/editor/sc_editor_api.gd").get_api().open(BP)
	ed.open_member_graph("talk")
	await frames()
	check(ed.doc.errors.is_empty(), "a talk in a new function has no errors", str(ed.doc.errors))
	check(find(card(first), "Button", func(b): return b.has_meta("text") and String(b.get_meta("text")).begins_with("I need")) != null, "a Say shows its text on several lines")
	check(card(menu).out_pins.map(func(x): return String(x.id)) == ["pick_0", "pick_1", "none"], "a Choice has a way out for each option")
	for id in [first, menu]:
		var size: Vector2 = card(id).size
		check(size.x < 520 and size.y < 420, "%s has a sensible size" % card(id).title, str(size))
	for title in ["Say", "Choice"]:
		check(R.schematic_actions(ed.doc.bp, ed.cur_graph()).any(func(a): return a.l == title and String(a.c) == "Dialogue"), "%s is in the action menu, under Dialogue" % title)
	if DisplayServer.get_name() != "headless":
		view.zoom = 0.8
		view.scroll_offset = card(first).position_offset * view.zoom - Vector2(200, 60)
		await tree.create_timer(0.6).timeout
		view.get_viewport().get_texture().get_image().save_png("res://tests/out/dialogue.png")
	(find(card(menu), "Button", func(b): return b.text == "Add Option") as Button).pressed.emit()
	await frames()
	check(card(menu).out_pins.size() == 4, "Add Option adds one")
	ed._select({"kind": "node", "id": first}, false)
	await frames()
	var label := find(ed._details, "Label", func(l): return l.text == "Beat Name")
	check(label != null, "a Say can be given a name to start at")
	done += 1


func box() -> void:
	var script := GDScript.new()
	script.source_code = Compiler.new().compile(Starters.build("dialogue_box", ""))
	check(script.reload() == OK, "the Dialogue Box starter loads")
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(vp)
	var b: Control = script.new()
	vp.add_child(b)
	await frames()
	b.say("Alice", "I need some coffee. This line is long enough that it has to go on to a second line of the box, whatever the size of the window is.")
	await frames()
	check(is_equal_approx(b.size.x, 640) and b.get_rect().end.y <= 361 and b.position.y > 100, "it lies along the bottom of the screen", str(b.get_rect()))
	b.line_read.emit()
	b.choose(["Here you go!", "", "Say that again?"])
	await frames()
	check(b.get_rect().end.y <= 361 and b.position.y >= 0, "it stays there with options in it", str(b.get_rect()))
	if DisplayServer.get_name() != "headless":
		await tree.create_timer(0.4).timeout
		vp.get_texture().get_image().save_png("res://tests/out/dialogue_box.png")
	b.picked.emit(0)
	b.say("Alice", "Thank you!")
	await frames()
	check(b.get_rect().end.y <= 361 and b.size.y < 120, "and is small again for a short line", str(b.get_rect()))
	vp.queue_free()
	done += 1
