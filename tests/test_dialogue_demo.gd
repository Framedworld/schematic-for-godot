extends SceneTree
## Plays demo/dialogue with real key presses and mouse clicks, once for every answer, and checks what is on screen.
## The scene shows a picture, so on a fresh checkout import the project first: godot --headless --path . --import
## Run: godot --headless --path . --script res://tests/test_dialogue_demo.gd
const SCENE := "res://demo/dialogue/cafe.tscn"
const COFFEE := "A coffee, please."
const TRAIN := "Nothing, I'm just waiting for my train."
const USUAL := "The usual, please."
const LAST := "The seat by the window is free."

var fails := 0
var cafe: Control
var box: Control
var talk: Button


func check(label: String, ok: bool, detail := "") -> void:
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", label, "" if ok else detail])
	if not ok:
		fails += 1


func frames(count := 3) -> void:
	for i in count:
		await process_frame


func press(key: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.pressed = down
		Input.parse_input_event(ev)
		await frames()


func click(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		root.push_input(ev, true)
		await frames()


func line() -> String:
	return box.text_label.text if box.visible else ""


func options() -> Array:
	return box.options_box.get_children().map(func(b): return b.text)


func open() -> void:
	cafe = (load(SCENE) as PackedScene).instantiate()
	root.add_child(cafe)
	box = cafe.get_node("UI/Margin/DialogueBox")
	talk = cafe.get_node("Talk")
	await frames()


## One whole talk, from the button to the button.
func visit(offered: Array, pick: String, reply: String, mouse: bool) -> void:
	var how := "%s, %s" % [pick, "mouse" if mouse else "keyboard"]
	check(how + ": the button is there, with the focus", talk.visible and talk.has_focus() and not box.visible)
	if mouse:
		await click(talk.get_global_rect().get_center())
	else:
		await press(KEY_SPACE)
	check(how + ": Mira greets", line() == "Evening! What can I get you?" and not talk.visible, line())
	await next(mouse)
	check(how + ": the options are the ones that apply", options() == offered, str(options()))
	var at := options().find(pick)
	if at < 0:
		return
	var screen := root.get_visible_rect()
	check(how + ": the box is inside the window", screen.encloses(box.get_global_rect()), str(box.get_global_rect()))
	if mouse:
		await click((box.options_box.get_child(at) as Button).get_global_rect().get_center())
	else:
		for i in at:
			await press(KEY_DOWN)
		await press(KEY_ENTER)
	check(how + ": the reply to it", line() == reply, line())
	await next(mouse)
	check(how + ": then the line all of them lead to", line() == LAST, line())
	await next(mouse)
	check(how + ": and it is over", not box.visible and talk.visible and cafe.been_here)


func next(mouse: bool) -> void:
	if mouse:
		await click(Vector2(300, 200))
	else:
		await press(KEY_SPACE)


func _initialize() -> void:
	run()


func run() -> void:
	await process_frame
	root.size = Vector2i(1152, 648)   # without a window it is 64 x 64
	if load(SCENE) == null:
		print("FAIL %s did not load. If its picture is not imported yet, run: godot --headless --path . --import" % SCENE)
		quit(1)
		return
	var replies := {COFFEE: "One coffee, coming up.", TRAIN: "Then wait where it's warm. This one is on the house.",
		USUAL: "Extra cinnamon. See, I remember."}
	for mouse in [false, true]:
		for first in [COFFEE, TRAIN]:
			await open()
			await visit([COFFEE, TRAIN], first, replies[first], mouse)
			for again in replies:
				await visit([COFFEE, TRAIN, USUAL], again, replies[again], mouse)
			cafe.free()
	for file in ["SC_Cafe.gd", "SC_CafeDialogueBox.gd", "cafe.tscn"]:
		var text := FileAccess.get_file_as_string("res://demo/dialogue/" + file).get_slice("#region", 0)
		check(file + " needs nothing of Schematic to run", text != "" and not text.contains("addons/"))
	print("DIALOGUE DEMO RUN FAILS: ", fails)
	quit(1 if fails else 0)
