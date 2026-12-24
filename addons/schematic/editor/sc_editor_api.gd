@tool
extends RefCounted
## What another editor plugin may use of the Schematic editor (docs/KITS.md, "Working with the editor"). Everything
## else in this folder can change from one version to the next; what is here only gains things.
##
##   var api = load("res://addons/schematic/editor/sc_editor_api.gd").get_api()
##
## There is one of these, and it is there whether or not the Schematic plugin is on, so it does not matter which of
## the two plugins starts first. While Schematic is off, is_on() is false, asking for something gives nothing, and
## a toolbar button waits until it is on.

## Goes up when something is added here.
const VERSION := 1

## Schematic was switched on or off.
signal on_changed(on: bool)
## Another Schematic is in front in the editor ("" when none is open).
signal open_changed(path: String)
## The graph of an open Schematic was changed, or a change was undone. It may not be saved yet.
signal edited(path: String)

static var _api: RefCounted

var _plugin: EditorPlugin
var _open := ""
var _buttons: Array = []   # [{id, text, icon, tip, call, button}]
var _next_id := 1


static func get_api() -> RefCounted:
	if _api == null:
		_api = (load("res://addons/schematic/editor/sc_editor_api.gd") as GDScript).new()
	return _api


func is_on() -> bool:
	return is_instance_valid(_plugin) and _plugin.get("editor") != null


## The path of the Schematic in front ("" when there is none).
func open_path() -> String:
	return String(_plugin.editor.doc.get("path", "")) if is_on() else ""


## The name of the graph on screen, such as "EventGraph" or a function's name ("" when there is none).
func open_graph() -> String:
	return String(_plugin.editor.cur_graph().get("name", "")) if is_on() else ""


## The ids of the selected nodes, in the graph on screen.
func selected_nodes() -> PackedInt32Array:
	return PackedInt32Array(_plugin.editor._view.selected_ids()) if open_path() != "" else PackedInt32Array()


## Opens a Schematic and shows the editor. False when the file is not one.
func open(path: String) -> bool:
	if not is_on() or not _plugin.editor.open_schematic(path):
		return false
	_plugin.show_editor()
	return true


## Compiles and saves the Schematic in front, as the Compile button does. False when it has errors or was not written.
func save() -> bool:
	if open_path() == "":
		return false
	_plugin.editor.commit_typing()
	return _plugin.editor.compile_doc(_plugin.editor.doc, true)


## Adds a button to the editor's toolbar and gives its id. `icon` is a texture, or the name of an editor icon.
## Take it away with remove_toolbar_button() when your plugin is switched off.
func add_toolbar_button(text: String, icon: Variant, tooltip: String, on_press: Callable) -> int:
	var b := {"id": _next_id, "text": text, "icon": icon, "tip": tooltip, "call": on_press, "button": null}
	_next_id += 1
	_buttons.append(b)
	if is_on():
		_make_button(b)
	return b.id


func remove_toolbar_button(id: int) -> void:
	for b in _buttons.duplicate():
		if b.id == id:
			_buttons.erase(b)
			if is_instance_valid(b.button):
				b.button.queue_free()


# ---------------------------------------------------------------- for Schematic itself

func attach(plugin: EditorPlugin) -> void:
	_plugin = plugin
	for b in _buttons:
		_make_button(b)
	on_changed.emit(true)


func detach() -> void:
	for b in _buttons:
		b.button = null   # (it goes with the toolbar)
	_plugin = null
	_open = ""
	on_changed.emit(false)


## (Both are told at the end of the frame: a listener may open or save something, which has to wait until the editor
## is done with what it is doing.)
func tell_open(path: String) -> void:
	if path != _open:
		_open = path
		_emit_open.call_deferred(path)


func tell_edited(path: String) -> void:
	_emit_edited.call_deferred(path)


func _emit_open(path: String) -> void:
	if path == _open:
		open_changed.emit(path)


func _emit_edited(path: String) -> void:
	edited.emit(path)


func _make_button(b: Dictionary) -> void:
	var press: Callable = b.call
	var button: Button = _plugin.editor._tool(b.text, b.icon if b.icon is String else "", b.tip, func():
		if press.is_valid():
			press.call())
	if b.icon is Texture2D:
		button.icon = b.icon
	b.button = button
	var bar: Control = _plugin.editor._toolbar
	bar.add_child(button)
	bar.move_child(button, _plugin.editor._bar_gap.get_index())
