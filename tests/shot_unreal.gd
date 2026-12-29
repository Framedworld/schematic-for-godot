extends RefCounted
## Editor self-test of what a person coming from Unreal meets in the editor: a placed node has the Unreal behaviour,
## names Godot has taken are refused with another to try, and an error that stops the game is said in Unreal's words.
## It plays scenes, so it needs a display (on a server: xvfb-run).
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_unreal.gd

const LOG := "res://tests/out/selftest_unreal.log"
const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")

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


## A schematic whose Event Ready does one thing, saved with a scene that runs it. Returns the scene's path.
func scene_of(name: String, vars: Array, build: Callable) -> String:
	var bp := Model.new_schematic("Node2D", "")
	var g: Dictionary = bp.graphs[0]
	g.nodes.clear()
	g.wires.clear()
	for v in vars:
		bp.variables.append({"name": v[0], "type": v[1], "default": v[2]})
	build.call(g, Model.add_node(g, "event", Vector2.ZERO, {"name": "_ready"}))
	var path := "res://tests/out/%s.gd" % name
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(Model.build_source(Model.normalize_code(Compiler.new().compile(bp)), bp))
	f.close()
	f = FileAccess.open("res://tests/out/%s.tscn" % name, FileAccess.WRITE)
	f.store_string("[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"Script\" path=\"%s\" id=\"1\"]\n\n[node name=\"Main\" type=\"Node2D\"]\nscript = ExtResource(\"1\")\n" % path)
	f.close()
	return "res://tests/out/%s.tscn" % name


func stops_with(what: String, scene: String, words: String) -> void:
	ed.debug_panel.why = ""
	EditorInterface.play_custom_scene(scene)
	var waited := 0.0
	while ed.debug_panel.why == "" and waited < 15.0:
		await tree.create_timer(0.1).timeout
		waited += 0.1
	await tree.create_timer(0.4).timeout
	check(ed.debug_panel.why.begins_with(words), "%s stops the game with '%s'" % [what, words], ed.debug_panel.why)
	check(ed.debug_panel._hint.text == ed.debug_panel.why and ed.debug_panel.visible, "and the panel says it", ed.debug_panel._hint.text)
	check(ed._paused.size() == 3 and int(ed._paused[2]) != 0, "and a node is marked", str(ed._paused))
	EditorInterface.stop_playing_scene()
	await tree.create_timer(0.8).timeout


func run(p: EditorPlugin) -> void:
	tree = p.get_tree()
	ed = p.editor
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	if FileAccess.file_exists(LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG))
	note("--- start")
	tree.create_timer(100.0).timeout.connect(func():
		note("FAIL  watchdog quit")
		tree.quit())
	await tree.create_timer(2.5).timeout

	var empty := scene_of("stop_empty", [["thing", "Node2D", ""]], func(g: Dictionary, ev: Dictionary):
		var get_it := Model.add_node(g, "var_get", Vector2(0, 100), {"name": "thing"})
		var hide := Model.add_node(g, "call", Vector2(300, 0), {"cls": "CanvasItem", "method": "hide"})
		g.wires.append([ev.id, "then", hide.id, "exec"])
		g.wires.append([get_it.id, "value", hide.id, "target"]))
	var far := scene_of("stop_index", [["items", "Array", "[1, 2]"]], func(g: Dictionary, ev: Dictionary):
		var get_it := Model.add_node(g, "var_get", Vector2(0, 100), {"name": "items"})
		var at := Model.add_node(g, "index", Vector2(150, 100), {})
		at.d["k"] = "5"
		var say := Model.add_node(g, "print", Vector2(300, 0), {})
		g.wires.append([ev.id, "then", say.id, "exec"])
		g.wires.append([get_it.id, "value", at.id, "c"])
		g.wires.append([at.id, String(ed.R.describe(at, {}, g).outs[0].id), say.id, "text"]))

	EditorInterface.set_main_screen_editor("Schematic")
	check(ed.open_schematic("res://tests/out/stop_empty.gd"), "the test schematic opens")
	await tree.create_timer(0.8).timeout
	# --- placing nodes
	for it in [["delay", {}, "pausable"], ["spawn", {"xt": "Transform2D"}, "world"], ["is_valid", {}, "live"], ["cast", {"cls": "Node2D"}, "live"],
			["input_action", {"action": "jump"}, "once"], ["var_set", {"name": "thing"}, "copy"]]:
		ed._view.spawn(it[0], it[1], Vector2(900, 400))
		await tree.process_frame
		var g: Dictionary = ed.cur_graph()
		var n: Dictionary = g.nodes[-1]
		check(String(n.kind) == it[0] and bool(n.p.get(it[2], false)), "a placed %s has the Unreal behaviour" % it[0], str(n))
		check(not it[1].has(it[2]), "the menu's own entry is left alone")
		ed._node_details(g, n)
		await tree.process_frame
	# --- names
	ed._rename_member("var", "thing", "name")
	check(not Model.find_var(ed.doc.bp, "thing").is_empty() and ed._toast.text.contains("my_name"), "a variable can't be called 'name', and another name is offered", ed._toast.text)
	ed._rename_member("var", "thing", "Target")
	check(not Model.find_var(ed.doc.bp, "Target").is_empty(), "it can be called 'Target'")
	ed.doc.dirty = false

	await stops_with("an empty reference", empty, "Accessed None")
	await stops_with("an index past the end", far, "Index out of range: the array has no item 5")
	note("UNREAL EDITOR FAILS: %d" % fails)
	for d in ed.docs:
		d.dirty = false
	tree.quit()
