@tool
extends EditorDebuggerPlugin
## Bridges Godot's script debugger to the graph: breakpoints, stack frames and errors land on nodes.

var editor: Node


func _has_capture(capture: String) -> bool:
	return capture == "schematic"


func _capture(message: String, data: Array, _session_id: int) -> bool:
	if editor == null:
		return false
	match message:
		"schematic:exec":
			if data.size() >= 2:
				editor.debug_flow(String(data[0]), data[1], data[2] if data.size() > 2 else {}, data[3] if data.size() > 3 else [])
			return true
		"schematic:attached":
			editor.debug_panel.attached(_session_id)
			return true
		"schematic:frames":
			editor.debug_panel.got_frames(_session_id, data)
			return true
		"schematic:values":
			editor.debug_panel.got_values(_session_id, data)
			return true
	return false


func _setup_session(session_id: int) -> void:
	var s := get_session(session_id)
	if s == null:
		return
	s.started.connect(func():
		editor.debug_panel.session_started(session_id)
		editor.debug_started(session_id))
	var dock := _debugger_of(s)
	if dock != null:
		dock.connect(&"breaked", func(stopped: bool, _can_debug: bool, reason: String, _has_stack: bool):
			if stopped:
				editor.debug_panel.stopped_because(session_id, reason))
	s.breaked.connect(func(can_debug: bool): editor.debug_panel.breaked(session_id, can_debug))
	s.continued.connect(func(): editor.debug_panel.resumed(session_id))
	s.stopped.connect(func():
		editor.debug_panel.session_stopped(session_id)
		editor.debug_resume()
		editor.debug_ended(session_id))


## The part of Godot's Debugger panel that belongs to a session: it is told why the game stopped, which the session
## itself doesn't pass on. Found from a tab put in it for a moment; null where Godot has it another way.
static func _debugger_of(s: EditorDebuggerSession) -> Node:
	var tab := Control.new()
	s.add_session_tab(tab)
	var at: Node = tab.get_parent()
	while at != null and not at.has_signal(&"breaked"):
		at = at.get_parent()
	s.remove_session_tab(tab)
	tab.queue_free()
	if at == null:
		return null
	for sig in at.get_signal_list():
		if String(sig.name) == "breaked":
			return at if sig.args.size() == 4 else null
	return null


## The debugger passes a 0-based line.
func _goto_script_line(script: Script, line: int) -> void:
	if script and editor:
		editor.debug_goto(script.resource_path, line + 1)
