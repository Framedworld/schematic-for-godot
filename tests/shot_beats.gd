extends RefCounted
## Editor self-test for debugging a function with beats (BEATS in core/sc_compiler.gd): a breakpoint in a beat,
## stepping from beat to beat (over a line that waits, and to a beat with many before it), and Show Flow and Values.
## Run: godot --path . --editor -- --sc-selftest=res://tests/shot_beats.gd   (works with --headless too)

const Model := preload("res://addons/schematic/core/sc_model.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const LOG := "res://tests/out/selftest_beats.log"
const FILES := "res://tests/out/beats_talk_"
const COUNT := 40       # beats in the function
const WAITS := [3, 39]  # the ones that wait, for longer than the panel gives an ordinary step

var plugin: EditorPlugin
var ed
var panel
var tree: SceneTree
var fails := 0
var BP := ""            # (each run has a file of its own: the editor keeps the first one open)
var SCENE := ""
var says := {}          # number of the beat -> its node id
var after_third := 0    # the ordinary node in the third beat


func note(msg: String) -> void:
	print(msg)
	var f := FileAccess.open(LOG, FileAccess.READ_WRITE if FileAccess.file_exists(LOG) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(msg)
	f.close()


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	note("%s  %s" % ["PASS" if ok else "FAIL", what])


## play(): entry -> beat 1 -> ... -> beat COUNT, with an ordinary node between the third and the fourth.
func build(trace: bool) -> void:
	BP = FILES + ("on.gd" if trace else "off.gd")
	SCENE = BP.get_basename() + ".tscn"
	var bp := Model.new_schematic("Node", "")
	bp["trace"] = trace
	var eg: Dictionary = bp.graphs[0]
	eg.nodes.clear()
	eg.wires.clear()
	var ready := Model.add_node(eg, "event", Vector2.ZERO, {"name": "_ready"})
	var start := Model.add_node(eg, "code", Vector2(300, 0), {"code": "play()", "ins": []})
	eg.wires.append([ready.id, "then", start.id, "exec"])
	var g := Model.new_graph(bp, "play", "function")
	g["latent"] = true
	var from: int = g.nodes.filter(func(n): return n.kind == "fn_entry")[0].id
	for i in range(1, COUNT + 1):
		var lines := ["print(\"said \", {beat})"]
		if WAITS.has(i):
			lines = ["await get_tree().create_timer(0.8).timeout"]
		var n := Model.add_node(g, "tpl", Vector2(300 * i, 0), {"t": {"title": "Say", "latent": true, "beat": true, "ins": [], "outs": [], "lines": lines}})
		g.wires.append([from, "then", n.id, "exec"])
		says[i] = int(n.id)
		from = n.id
		if i == 3:
			var plain := Model.add_node(g, "code", Vector2(300 * i + 150, 200), {"code": "print(\"in the third beat\")", "ins": []})
			g.wires.append([from, "then", plain.id, "exec"])
			after_third = int(plain.id)
			from = plain.id
	var c := Compiler.new()
	var code := c.compile(bp.duplicate(true))
	check(c.errors.is_empty(), "the function compiles: %s" % [c.errors])
	var f := FileAccess.open(BP, FileAccess.WRITE)
	f.store_string(Model.build_source(code, bp))
	f.close()
	f = FileAccess.open(SCENE, FileAccess.WRITE)
	f.store_string("[gd_scene load_steps=2 format=3]\n\n[ext_resource type=\"Script\" path=\"%s\" id=\"1\"]\n\n[node name=\"Talk\" type=\"Node\"]\nscript = ExtResource(\"1\")\n" % BP)
	f.close()


func cleanup() -> void:
	EditorInterface.get_editor_settings().set_project_metadata("schematics", "breakpoints", {})
	if EditorInterface.is_playing_scene():
		EditorInterface.stop_playing_scene()
	if not ed.doc.is_empty():
		ed.doc.dirty = false
	for path in [FILES + "on.gd", FILES + "on.tscn", FILES + "off.gd", FILES + "off.tscn"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Waits until the game is stopped and no step is under way.
func settle(limit := 15.0) -> bool:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < limit * 1000.0:
		await tree.create_timer(0.05).timeout
		if panel.paused and not panel.frames.is_empty() and panel.stepping.is_empty() and panel._attached.has(panel.session_id) \
				and String(panel.frames[0][2]) != "" and panel._pending.is_empty():
			await tree.create_timer(0.2).timeout
			if panel.paused and panel.stepping.is_empty():
				return true
	return false


## The node the game is stopped at, as the graph marks it.
func at() -> int:
	return int(ed._paused[2]) if ed._paused.size() == 3 else -1


func step_to(cmd: String, node: int, what: String) -> void:
	await tree.create_timer(1.0).timeout   # (the wire of the step before has faded)
	var from := Time.get_ticks_msec()
	panel.step(cmd)
	var stopped := await settle()
	check(stopped and at() == node, "%s: at node %d (wanted %d), %d debugger steps, %d ms, %s" % [what, at(), node, panel.steps_sent, Time.get_ticks_msec() - from, panel.frames.slice(0, 1)])
	check(panel.steps_sent <= 4, "  without stopping at the beats on the way (%d steps)" % panel.steps_sent)
	check(panel._run_to.is_empty(), "  and no breakpoint is left behind")


func open(breaks: Array) -> void:
	EditorInterface.get_editor_settings().set_project_metadata("schematics", "breakpoints", {})
	check(ed.open_schematic(BP), "the schematic opens")
	EditorInterface.set_main_screen_editor("Schematic")
	await tree.create_timer(0.5).timeout
	for g in ed.doc.bp.graphs:
		if g.name == "play":
			ed.doc.graph_id = int(g.id)
	ed._refresh_graph()
	ed.toggle_breakpoints(breaks)


func run(p: EditorPlugin) -> void:
	plugin = p
	tree = p.get_tree()
	ed = p.editor
	panel = ed.debug_panel
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/out"))
	if FileAccess.file_exists(LOG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(LOG))
	note("--- start")
	tree.create_timer(120.0).timeout.connect(func():
		note("FAIL  watchdog quit")
		cleanup()
		tree.quit())
	await tree.create_timer(2.5).timeout
	for trace in [false, true]:
		note("==== Show Flow and Values %s" % ("on" if trace else "off"))
		build(trace)
		await open([says[3], says[38]])
		var edges: int = ed.flow_edges
		EditorInterface.play_custom_scene(SCENE)
		check(await settle(), "the game stopped")
		check(at() == says[3], "at the breakpoint, the Say of the third beat: node %d (wanted %d)" % [at(), says[3]])
		await step_to("next", after_third, "over a line that waits, to the node after it")
		await step_to("next", says[4], "across the jump into the fourth beat")
		var lit: int = ed._view.flow_overlay.count()
		check(lit == 1 or (trace and lit == 2), "  the wire the step followed is animated: %d" % lit)   # (Show Flow lights it too)
		await step_to("next", says[5], "and into the fifth")
		ed.debug_continue()
		await tree.create_timer(0.6).timeout
		check(await settle() and at() == says[38], "Resume stops at the next breakpoint, beat 38: node %d (wanted %d)" % [at(), says[38]])
		await step_to("step", says[39], "step into, to a beat with 38 before it")
		await step_to("next", says[40], "over a beat that only waits, into the one after")
		ed.debug_continue()
		await tree.create_timer(1.0).timeout
		check(not panel.paused, "Resume: the game runs on")
		if trace:
			# each wire once: the entry's in both graphs, the one between each pair of beats and the ordinary node's
			var wires := 0
			for g in ed.doc.bp.graphs:
				wires += g.wires.size()
			check(ed.flow_edges - edges == wires, "Show Flow lit every wire once: %d of %d" % [ed.flow_edges - edges, wires])
		EditorInterface.stop_playing_scene()
		await tree.create_timer(1.0).timeout
	cleanup()
	note("done: %d failed" % fails)
	tree.quit()
