extends SceneTree
## Builds demo/dialogue: a short talk in a cafe, made with Say and Choice. The three answers lead back to the same last
## line, and "The usual" is only offered to someone who has been here before.
## SC_CafeDialogueBox is the Dialogue Box starter as it comes; how it looks is a Theme in the scene.
## The picture (cafe.svg) has to be imported before this runs: godot --headless --path . --import
## Run: godot --headless --path . --script res://tests/make_dialogue.gd
const Starters := preload("res://addons/schematic/core/sc_starters.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const Model := preload("res://addons/schematic/core/sc_model.gd")
const T := preload("res://addons/schematic/core/sc_types.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")

const DIR := "res://demo/dialogue/"
const CREAM := Color("#f4ecd8")
const DARK := Color("#1d2829")
const TEAL := Color("#27716b")
const ORANGE := Color("#e7a32f")

var fails := 0


func n(g: Dictionary, kind: String, x: float, y: float, p := {}, d := {}) -> Dictionary:
	var node := Model.add_node(g, kind, Vector2(x, y), p)
	node.d = d
	return node


func w(g: Dictionary, a: Dictionary, a_pin: String, b: Dictionary, b_pin: String) -> void:
	g.wires.append([int(a.id), a_pin, int(b.id), b_pin])


func say(g: Dictionary, x: float, y: float, text: String) -> Dictionary:
	return n(g, "tpl", x, y, {"id": "say"}, {"who": "\"Mira\"", "text": T.text_literal(text)})


# ---------------------------------------------------------------- the graphs

func build_cafe() -> Dictionary:
	var bp := Model.new_schematic("Control", "SC_Cafe")
	bp.description = "A short talk with Mira. The conversation is the function talk; the event graph starts it."
	bp.variables.append({"name": "been_here", "type": "bool", "default": "false", "export": false, "category": "", "tooltip": "True once the player has talked to Mira."})

	# the conversation
	var t := Model.new_graph(bp, "talk", "function")
	t.nodes.remove_at(1)   # no outputs: the Return node is not needed
	var entry: Dictionary = t.nodes[0]
	entry.x = 80.0
	entry.y = 340.0
	var hello := say(t, 240, 340, "Evening! What can I get you?")
	var ask := n(t, "tpl", 620, 340, {"id": "choice", "n": 3}, {"text_0": "\"A coffee, please.\"",
		"text_1": "\"Nothing, I'm just waiting for my train.\"", "text_2": "\"The usual, please.\""})
	var known := n(t, "var_get", 400, 660, {"name": "been_here"})
	var coffee := say(t, 1110, 100, "One coffee, coming up.")
	var train := say(t, 1110, 360, "Then wait where it's warm. This one is on the house.")
	var usual := say(t, 1110, 620, "Extra cinnamon. See, I remember.")
	var seat := say(t, 1510, 360, "The seat by the window is free.")
	var remember := n(t, "var_set", 1910, 360, {"name": "been_here"}, {"value": "true"})
	w(t, entry, "then", hello, "exec")
	w(t, hello, "then", ask, "exec")
	w(t, known, "value", ask, "show_2")
	w(t, ask, "pick_0", coffee, "exec")
	w(t, ask, "pick_1", train, "exec")
	w(t, ask, "pick_2", usual, "exec")
	for answer in [coffee, train, usual]:
		w(t, answer, "then", seat, "exec")
	w(t, seat, "then", remember, "exec")

	# what starts it
	var g: Dictionary = bp.graphs[0]
	g.nodes.clear()
	g.next_id = 1
	var ready := n(g, "event", 80, 90, {"name": "_ready"})
	var button0 := n(g, "get_node", 80, 240, {"path": "Talk", "cls": "Button"})
	var focus0 := n(g, "call", 420, 90, {"cls": "Control", "method": "grab_focus"})
	w(g, ready, "then", focus0, "exec")
	w(g, button0, "node", focus0, "target")
	n(g, "comment", 40, 20, {"text": "The button can be pressed with the keyboard too", "w": 700, "h": 330})
	var pressed := n(g, "signal_event", 80, 460, {"path": "Talk", "signal": "pressed", "cls": "Button", "args": []})
	var button := n(g, "get_node", 80, 610, {"path": "Talk", "cls": "Button"})
	var hide := n(g, "call", 420, 460, {"cls": "CanvasItem", "method": "hide"})
	var talk := n(g, "call_self", 720, 460, R.call_params(t))
	var show := n(g, "call", 1020, 460, {"cls": "CanvasItem", "method": "show"})
	var focus := n(g, "call", 1320, 460, {"cls": "Control", "method": "grab_focus"})
	w(g, pressed, "then", hide, "exec")
	w(g, hide, "then", talk, "exec")
	w(g, talk, "then", show, "exec")
	w(g, show, "then", focus, "exec")
	for call in [hide, show, focus]:
		w(g, button, "node", call, "target")
	n(g, "comment", 40, 390, {"text": "Talk, and offer it again when the talk is over", "w": 1600, "h": 330})
	return bp


func save_script(bp: Dictionary, file: String) -> Script:
	var c := Compiler.new()
	var code := c.compile(bp)
	for e in c.errors:
		print("  ", file, " warning " if e.w else " ERROR ", e.m)
		if not e.w:
			fails += 1
	var f := FileAccess.open(DIR + file, FileAccess.WRITE)
	f.store_string(Model.build_source(code, bp))
	f.close()
	return ResourceLoader.load(DIR + file, "", ResourceLoader.CACHE_MODE_IGNORE) as Script


# ---------------------------------------------------------------- the scene

func flat(color: Color, border := Color.TRANSPARENT, edge := 0, pad := Vector2(18, 6)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(edge)
	s.set_corner_radius_all(8)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


func build_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 22
	th.set_stylebox("panel", "PanelContainer", flat(Color(DARK, 0.95), ORANGE, 2, Vector2(26, 14)))
	th.set_constant("separation", "VBoxContainer", 8)
	th.set_color("font_color", "Label", CREAM)
	th.set_stylebox("normal", "Button", flat(TEAL))
	th.set_stylebox("hover", "Button", flat(TEAL.lightened(0.12)))
	th.set_stylebox("pressed", "Button", flat(TEAL.darkened(0.2)))
	var ring := flat(Color.TRANSPARENT, ORANGE, 3)
	ring.draw_center = false
	th.set_stylebox("focus", "Button", ring)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		th.set_color(state, "Button", CREAM)
	return th


func add(top: Node, parent: Node, node: Node, node_name: String) -> void:
	node.name = node_name
	parent.add_child(node)
	node.owner = top


func build_scene(cafe: Script, box_script: Script) -> bool:
	var th := build_theme()
	var top := Control.new()
	top.name = "Cafe"
	top.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.theme = th
	var picture := TextureRect.new()
	picture.texture = load(DIR + "cafe.svg")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add(top, top, picture, "Picture")
	var button := Button.new()
	button.text = "Talk to Mira"
	button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	button.offset_top = -48.0
	button.offset_bottom = -48.0
	add(top, top, button, "Talk")

	# the box, with a margin around it
	var layer := CanvasLayer.new()
	add(top, top, layer, "UI")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.theme = th   # a CanvasLayer does not hand on the theme above it
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add(top, layer, margin, "Margin")
	var box := PanelContainer.new()
	box.size_flags_vertical = Control.SIZE_SHRINK_END
	box.set_script(box_script)
	add(top, margin, box, "DialogueBox")

	top.set_script(cafe)
	var ps := PackedScene.new()
	var ok := ps.pack(top) == OK and ResourceSaver.save(ps, DIR + "cafe.tscn") == OK
	top.free()
	return ok


func _init() -> void:
	T.refresh_globals()
	R.ensure_api()
	if not ResourceLoader.exists(DIR + "cafe.svg"):
		print("FAIL cafe.svg did not load. Import the project once, then run this again: godot --headless --path . --import")
		print("DIALOGUE DEMO FAILS: 1")
		quit(1)
		return
	var box := save_script(Starters.build("dialogue_box", "SC_CafeDialogueBox"), "SC_CafeDialogueBox.gd")
	var cafe := save_script(build_cafe(), "SC_Cafe.gd")
	if box == null or cafe == null or not build_scene(cafe, box):
		fails += 1
		print("FAIL cafe.tscn was not saved")
	print("DIALOGUE DEMO FAILS: %d" % fails)
	quit(1 if fails else 0)
