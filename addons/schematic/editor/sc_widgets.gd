@tool
extends RefCounted
## Small reusable editor widgets: inline value editors for pins/defaults, type picker, parameter lists.

const T := preload("res://addons/schematic/core/sc_types.gd")
const R := preload("res://addons/schematic/core/sc_registry.gd")

# Shared surfaces and interaction colours for the Schematic workspace.
const CANVAS := Color("#373330")
const CHROME := Color("#2c2926")
const INSET := Color("#23211f")
const EDGE := Color("#504a44")
const ACCENT := Color("#81d8c3")
const ACTIVE := Color("#24554e")
const TEXT := Color("#ebe7e2")
const MUTED := Color("#bbb3ab")

# ---------------------------------------------------------------- the editor's display scale
# The plugin's own pixel sizes are written for an editor at 100%. In the panels they go through s() / si() / sv(),
# so text and spacing follow the scale the rest of the editor is drawn at (Editor Settings > Display Scale). On the
# graph canvas sizes stay as written: the canvas is zoomed by the scale instead (sc_graph_view.gd), which scales
# nodes, wires and positions alike. At 100% every helper returns exactly what it is given.

static var _scale := 0.0
## Above 0 while a control that goes inside a graph node is being built: its sizes stay as written.
static var logical := 0


static func scale() -> float:
	if _scale <= 0.0:
		_scale = EditorInterface.get_editor_scale() if Engine.is_editor_hint() else 1.0
		if _scale <= 0.0:
			_scale = 1.0
	return _scale


static func s(v: float) -> float:
	return v if (logical > 0 or scale() == 1.0) else v * scale()


## A whole number of pixels; something that is there at 100% (a 1 pixel line) never rounds away to nothing.
static func si(v: int) -> int:
	if logical > 0 or scale() == 1.0 or v == 0:
		return v
	var scaled := roundi(v * scale())
	return scaled if scaled != 0 else signi(v)


static func sv(v: Vector2) -> Vector2:
	return v if (logical > 0 or scale() == 1.0) else v * scale()


static var _swatches: Dictionary = {}
static var _exec_icon: Texture2D
static var _exec_icon_hollow: Texture2D


static func icon(name: String) -> Texture2D:
	var th := EditorInterface.get_editor_theme()
	var found: Texture2D = th.get_icon(name, "EditorIcons") if th and th.has_icon(name, "EditorIcons") else null
	if found == null or logical <= 0 or scale() == 1.0:
		return found
	# for a graph node: the editor's icons are drawn for its display scale, and the canvas zoom applies that again
	if not _canvas_icons.has(name):
		_canvas_icons[name] = _at_100(found)
	return _canvas_icons[name]


static var _canvas_icons: Dictionary = {}


## A picture the editor's theme made for its display scale, at the size it has at 100%.
static func _at_100(tex: Texture2D) -> Texture2D:
	var img := tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		return tex
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.resize(maxi(1, roundi(img.get_width() / scale())), maxi(1, roundi(img.get_height() / scale())), Image.INTERPOLATE_LANCZOS)
	return ImageTexture.create_from_image(img)


## The kinds of control found inside graph nodes and frames.
const CANVAS_TYPES := ["Label", "LineEdit", "Button", "OptionButton", "CheckBox", "CheckButton", "MenuButton", "TextEdit", "CodeEdit", "RichTextLabel",
	"ColorPickerButton", "SpinBox", "HBoxContainer", "VBoxContainer", "GraphNode", "GraphNodeTitleLabel", "GraphFrame", "GraphFrameTitleLabel"]


## The theme of the graph canvas in an editor that is not at 100% (null at 100%): what the editor's theme gives the
## kinds of control found inside nodes, at the sizes it would give them at 100%. The canvas zoom carries the display
## scale, so anything the editor's theme has already scaled would be scaled twice (node titles came out half as
## large again as the text under them). Menus that open from a node are windows of their own, not on the canvas,
## and are not among these kinds: they keep the editor's sizes.
static func canvas_theme() -> Theme:
	var src := EditorInterface.get_editor_theme() if Engine.is_editor_hint() else null
	if src == null or scale() == 1.0:
		return null
	var k := 1.0 / scale()
	var out := Theme.new()
	for type: String in CANVAS_TYPES:
		out.set_font_size("font_size", type, maxi(1, roundi(src.get_font_size("font_size", type) * k)))
		for item in src.get_font_size_list(type):
			out.set_font_size(item, type, maxi(1, roundi(src.get_font_size(item, type) * k)))
		for item in src.get_constant_list(type):
			var value := src.get_constant(item, type)
			out.set_constant(item, type, roundi(value * k) if absi(value) > 1 else value)   # (0 and 1 are often switches, not sizes)
		for item in src.get_icon_list(type):
			out.set_icon(item, type, _at_100(src.get_icon(item, type)))
		for item in src.get_stylebox_list(type):
			var box := src.get_stylebox(item, type).duplicate() as StyleBox
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				if box.get_content_margin(side) >= 0.0:
					box.set_content_margin(side, box.get_content_margin(side) * k)
			var flat := box as StyleBoxFlat
			if flat != null:
				for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
					var border := flat.get_border_width(side)
					flat.set_border_width(side, maxi(1, roundi(border * k)) if border > 0 else 0)
					flat.set_expand_margin(side, flat.get_expand_margin(side) * k)
				for corner in [CORNER_TOP_LEFT, CORNER_TOP_RIGHT, CORNER_BOTTOM_LEFT, CORNER_BOTTOM_RIGHT]:
					flat.set_corner_radius(corner, roundi(flat.get_corner_radius(corner) * k))
				flat.shadow_size = roundi(flat.shadow_size * k)
			out.set_stylebox(item, type, box)
	return out


static func class_icon(cls: String) -> Texture2D:
	var guard := 0
	while cls != "" and guard < 64:
		var ic := icon(cls)
		if ic:
			return ic
		cls = T.parent_of(cls)
		guard += 1
	return icon("Object")


## Small rounded colour chip used for variable types in lists.
static func swatch(color: Color) -> Texture2D:
	var key := color.to_html()
	if _swatches.has(key):
		return _swatches[key]
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(5, 11):
		for x in range(1, 15):
			var edge := (x == 1 or x == 14) and (y == 5 or y == 10)
			if not edge:
				img.set_pixel(x, y, color)
	var tex := ImageTexture.create_from_image(img)
	_swatches[key] = tex
	return tex


static func dot(color: Color) -> Texture2D:
	var key := "dot" + color.to_html()
	if _swatches.has(key):
		return _swatches[key]
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 14:
		for x in 14:
			var dist := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(7, 7))
			if dist <= 6.0:
				img.set_pixel(x, y, color if dist <= 4.6 else Color(1, 1, 1, 0.9))
	var tex := ImageTexture.create_from_image(img)
	_swatches[key] = tex
	return tex


## Unreal-style execution pin arrow.
static func exec_icon(filled := true) -> Texture2D:
	if filled and _exec_icon:
		return _exec_icon
	if not filled and _exec_icon_hollow:
		return _exec_icon_hollow
	var s := 16
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var poly := PackedVector2Array([Vector2(2, 2), Vector2(8, 2), Vector2(14, 8), Vector2(8, 14), Vector2(2, 14)])
	for y in s:
		for x in s:
			var pt := Vector2(x + 0.5, y + 0.5)
			if Geometry2D.is_point_in_polygon(pt, poly):
				var inner := Geometry2D.is_point_in_polygon(pt, PackedVector2Array([Vector2(4, 4), Vector2(7.2, 4), Vector2(11.2, 8), Vector2(7.2, 12), Vector2(4, 12)]))
				if filled or not inner:
					img.set_pixel(x, y, Color.WHITE)
	var tex := ImageTexture.create_from_image(img)
	if filled:
		_exec_icon = tex
	else:
		_exec_icon_hollow = tex
	return tex


static func _small_line(text: String, width: float) -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.custom_minimum_size.x = s(width)
	le.add_theme_font_size_override("font_size", si(12))
	le.select_all_on_focus = true
	le.context_menu_enabled = false
	# Keep the focused pin field visible against both the card and its category tint.
	for state in ["normal", "focus", "read_only"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("#1d1a18")
		box.set_border_width_all(si(1))
		box.border_color = EDGE if state != "focus" else ACCENT
		box.border_width_top = 2 if state != "focus" else 1
		box.set_corner_radius_all(si(4))
		box.content_margin_left = si(6)
		box.content_margin_right = si(6)
		box.content_margin_top = si(1)
		box.content_margin_bottom = si(1)
		le.add_theme_stylebox_override(state, box)
	return le


static func _commit_line(le: LineEdit, fn: Callable) -> void:
	var original := [le.text]
	le.focus_entered.connect(func(): original[0] = le.text)
	le.text_submitted.connect(func(_t): le.release_focus())
	le.focus_exited.connect(func():
		if le.text != original[0]:
			fn.call())


static func _fmt(v: float) -> String:
	return T.to_literal(v).trim_suffix(".0")


## For what a type's own field cannot show, such as a constant of the script or a sum: its code. The field would
## show some other value, and save that over it.
static func _code_field(literal: String, on_change: Callable, compact: bool) -> Control:
	return make_value_editor("any", "", literal, on_change, compact)


## The editor of a pin: for text of several lines, for the name of a table's row, or the one its type has.
static func make_pin_editor(pin: Dictionary, literal: String, on_change: Callable) -> Control:
	if pin.get("multiline", false):
		var text: Variant = T.parse_literal(literal, "" if literal == "" else null)
		if typeof(text) == TYPE_STRING:
			return make_text_card(String(text), String(pin.name), func(now: String): on_change.call(T.text_literal(now)))
	if String(pin.get("rows", "")) != "":
		var row: Variant = R.row_named(literal)
		var rows: Variant = R.table_rows(String(pin.rows))
		if row != null and rows != null:
			return _row_list(rows, String(row), pin, on_change)
	return make_value_editor(String(pin.get("ed", pin.type)), pin.get("enum", ""), literal, on_change)


## The rows of a Data Table to pick from. A name the table does not have stays in the list, marked.
static func _row_list(rows: Array, row: String, pin: Dictionary, on_change: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.add_theme_font_size_override("font_size", si(12))
	ob.fit_to_longest_item = false
	ob.set_meta("rows", true)
	var names := [""] + rows
	if not names.has(row):
		names.append(row)
		ob.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
		ob.tooltip_text = "The table has no row '%s'" % row
	for nm in names:
		ob.add_item("(none)" if nm == "" else (nm if rows.has(nm) else "%s (not in the table)" % nm))
	ob.select(names.find(row))
	ob.item_selected.connect(func(i: int):
		# (no row is an empty name where the pin would otherwise go back to a default of its own)
		var none: bool = i == 0 and String(pin.get("def", "")) == ""
		on_change.call("" if none else ("&" if pin.type == "StringName" else "") + T.text_literal(names[i])))
	return ob


const TEXT_CARD_W := 210.0
const TEXT_CARD_CHARS := 180

## A text of any length on a card: wrapped, cut off when it is long, and edited in a box that opens on a click.
static func make_text_card(text: String, title: String, on_change: Callable) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size.x = s(TEXT_CARD_W)
	b.add_theme_font_size_override("font_size", si(12))
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("#1d1a18")
		box.set_border_width_all(si(1))
		box.border_color = EDGE if state in ["normal", "pressed"] else ACCENT
		box.set_corner_radius_all(si(4))
		box.content_margin_left = si(6)
		box.content_margin_right = si(6)
		box.content_margin_top = si(3)
		box.content_margin_bottom = si(3)
		b.add_theme_stylebox_override(state, box)
	set_text_card(b, text)
	b.pressed.connect(func():
		popup_text(b, String(b.get_meta("text")), title, func(now: String):
			if is_instance_valid(b):
				set_text_card(b, now)
			on_change.call(now)))
	return b


static func set_text_card(b: Button, text: String) -> void:
	b.set_meta("text", text)
	b.text = short_text(text, TEXT_CARD_CHARS) if text.strip_edges() != "" else "Click to write..."
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.9 if text.strip_edges() != "" else 0.4))


## At most `most` characters and five lines of a text.
static func short_text(text: String, most: int) -> String:
	var lines := text.strip_edges().split("\n")
	var out := "\n".join(lines.slice(0, 5))
	return out.left(most).strip_edges() + "..." if out.length() > most or lines.size() > 5 else out


## A box to write a longer text in, under `anchor`. Clicking outside it or Ctrl+Enter keeps the text, Esc does not.
static func popup_text(anchor: Control, text: String, title: String, on_commit: Callable) -> PopupPanel:
	var pop := PopupPanel.new()
	var vb := VBoxContainer.new()
	pop.add_child(vb)
	if title != "":
		var tl := Label.new()
		tl.text = title
		vb.add_child(tl)
	var te := TextEdit.new()
	te.text = text
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = sv(Vector2(420, 150))
	te.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(te)
	var hint := Label.new()
	hint.text = "Click outside or press Ctrl+Enter to keep the text, Esc to cancel"
	hint.add_theme_font_size_override("font_size", si(11))
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	vb.add_child(hint)
	var cancelled := [false]
	pop.window_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			cancelled[0] = true)
	te.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and ev.is_command_or_control_pressed():
			te.accept_event()
			pop.hide())
	# (at the end of the frame: the key that closes the box is seen by the box first, and keeping the text can
	# rebuild the node the box belongs to)
	var finish := func():
		if not cancelled[0] and te.text != text:
			on_commit.call(te.text)
		pop.queue_free()
	pop.popup_hide.connect(func(): finish.call_deferred())
	anchor.add_child(pop)
	pop.popup(Rect2i(Vector2i(anchor.get_screen_position() + Vector2(0, anchor.size.y)), Vector2i(sv(Vector2(440, 210)))))
	te.grab_focus()
	te.set_caret_line(te.get_line_count() - 1)
	te.set_caret_column(te.get_line(te.get_line_count() - 1).length())
	return pop


## Builds an editor for a literal of the given pin type, or null when the type has no inline editor.
## `on_change` receives the new literal (GDScript source text).
static func make_value_editor(type: String, enum_name: String, literal: String, on_change: Callable, compact := true) -> Control:
	if enum_name != "":
		var values := R.enum_values(enum_name)
		if not values.is_empty():
			var ob := OptionButton.new()
			ob.add_theme_font_size_override("font_size", si(12))
			ob.fit_to_longest_item = false
			var cur: Variant = T.parse_literal(literal, values[0][1] if literal == "" else null)
			var at := -1
			for i in values.size():
				ob.add_item(String(values[i][0]).capitalize(), i)
				# (a script says which one by its name: Node.PROCESS_MODE_ALWAYS)
				if (int(values[i][1]) == int(cur)) if cur != null else (literal.get_slice(".", literal.count(".")) == String(values[i][0])):
					at = i
			ob.select(at)
			if at == -1:
				ob.text = literal
			ob.item_selected.connect(func(i): on_change.call(str(int(values[i][1]))))
			return ob
	match type:
		"bool":
			if not literal in ["", "true", "false"]:
				return _code_field(literal, on_change, compact)
			var cb := CheckBox.new()
			cb.button_pressed = literal == "true"
			cb.toggled.connect(func(on): on_change.call("true" if on else "false"))
			return cb
		"int":
			if literal != "" and not literal.is_valid_int():
				return _code_field(literal, func(lit: String): on_change.call(str(int(lit.to_float())) if lit.is_valid_float() else lit), compact)
			var le := _small_line(literal if literal != "" else "0", 44)
			_commit_line(le, func():
				var v := le.text.to_int() if le.text.is_valid_int() else int(le.text.to_float())
				le.text = str(v)
				on_change.call(str(v)))
			return le
		"float":
			var number: Variant = T.parse_literal(literal, 0.0 if literal == "" else null)
			if not typeof(number) in [TYPE_FLOAT, TYPE_INT]:
				return _code_field(literal, func(lit: String): on_change.call(T.to_literal(lit.to_float()) if lit.is_valid_float() else lit), compact)
			var le := _small_line(_fmt(float(number)), 44)
			_commit_line(le, func():
				var v := le.text.to_float() if le.text.is_valid_float() else 0.0
				le.text = _fmt(v)
				on_change.call(T.to_literal(v)))
			return le
		"String", "StringName", "NodePath":
			var text: Variant = T.parse_literal(literal, "" if literal == "" else null)
			if not typeof(text) in [TYPE_STRING, TYPE_STRING_NAME, TYPE_NODE_PATH]:
				return _code_field(literal, on_change, compact)
			var le := _small_line(String(text), 70 if compact else 140)
			if compact:
				le.custom_minimum_size.x = clampf(le.get_theme_font("font").get_string_size(le.text, HORIZONTAL_ALIGNMENT_LEFT, -1, si(12)).x + s(18), s(70), s(148))
			var prefix := "" if type == "String" else ("&" if type == "StringName" else "^")
			_commit_line(le, func(): on_change.call(prefix + var_to_str(le.text)))
			return le
		"Vector2", "Vector3", "Vector4", "Vector2i", "Vector3i", "Vector4i", "Quaternion":
			var n := 2 if type.begins_with("Vector2") else (3 if type.begins_with("Vector3") else 4)
			var is_int := type.ends_with("i")
			var cur: Variant = T.parse_literal(literal, null)
			if literal != "" and not typeof(cur) in [TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4, TYPE_VECTOR2I, TYPE_VECTOR3I, TYPE_VECTOR4I, TYPE_QUATERNION]:
				# (or a plain number beside a vector, `direction * 3.0`)
				return _code_field(literal, on_change, compact)
			var box := HBoxContainer.new()
			box.add_theme_constant_override("separation", si(2))
			var edits: Array[LineEdit] = []
			var commit := func():
				var parts := PackedStringArray()
				for e in edits:
					var v := e.text.to_float() if e.text.is_valid_float() else 0.0
					e.text = _fmt(v)
					parts.append(str(int(v)) if is_int else T.to_literal(v))
				on_change.call("%s(%s)" % [type, ", ".join(parts)])
			for i in n:
				var lab := Label.new()
				lab.text = "XYZW"[i]
				lab.add_theme_font_size_override("font_size", si(10))
				lab.add_theme_color_override("font_color", [Color(0.9, 0.35, 0.35), Color(0.45, 0.85, 0.35), Color(0.4, 0.6, 1.0), Color(0.8, 0.8, 0.8)][i])
				box.add_child(lab)
				var le := _small_line(_fmt(float(cur[i])) if cur != null else ("1" if (type == "Quaternion" and i == 3) else "0"), 34)
				edits.append(le)
				_commit_line(le, commit)
				box.add_child(le)
			return box
		"Color":
			# (a pin with nothing on it compiles to Color(), which is black)
			var c: Variant = T.parse_literal(literal, Color() if literal == "" else null)
			if typeof(c) != TYPE_COLOR:
				return _code_field(literal, on_change, compact)
			var cp := ColorPickerButton.new()
			cp.custom_minimum_size = sv(Vector2(48, 20))
			cp.color = c
			var saved := [cp.color]
			cp.popup_closed.connect(func():
				if cp.color != saved[0]:   # (having a look is no change)
					saved[0] = cp.color
					on_change.call(var_to_str(cp.color)))
			return cp
		"any":
			var le := _small_line(literal, 50)
			le.placeholder_text = "value"
			le.expand_to_text_length = true
			le.tooltip_text = "Any GDScript literal or expression, e.g. 3, \"text\", Vector2(1, 2)"
			_commit_line(le, func(): on_change.call(le.text.strip_edges()))
			return le
	if T.is_object(type) and T.is_a(type, "Resource") and ClassDB.class_exists(T.native_of(type)):
		if not literal in ["", "null"] and not (literal.begins_with("preload(\"") and ResourceLoader.exists(literal.trim_prefix("preload(\"").trim_suffix("\")"))):
			return _code_field(literal, on_change, compact)
		var picker := EditorResourcePicker.new()
		picker.base_type = T.native_of(type)
		picker.custom_minimum_size.x = s(130)
		if literal.begins_with("preload(\""):
			picker.edited_resource = load(literal.trim_prefix("preload(\"").trim_suffix("\")"))
		picker.resource_changed.connect(func(res: Resource):
			if res == null or res.resource_path == "" or res.resource_path.contains("::"):
				if res != null:
					push_warning("Schematics: only saved resource files can be used as pin defaults.")
					picker.edited_resource = null
				on_change.call("")
			else:
				on_change.call("preload(\"%s\")" % res.resource_path))
		return picker
	return null


# ---------------------------------------------------------------- type picker

static func all_types() -> Array:
	var out: Array = T.COMMON.duplicate()
	for t in T.BUILTIN:
		if not out.has(t):
			out.append(t)
	var g := T.globals().keys()
	g.sort()
	for t in g:
		if not out.has(t):
			out.append(t)
	var cl := Array(ClassDB.get_class_list())
	cl.sort()
	for t in cl:
		if not out.has(String(t)):
			out.append(String(t))
	return out


## A button that shows a pin type and opens a searchable list of every type when pressed.
static func make_type_button(type: String, on_change: Callable, allow_array := true, allow_exec := false) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.custom_minimum_size.x = s(110)
	var apply := func(t: String):
		b.text = "Wildcard" if t == "any" else ("Exec" if t == "exec" else t)
		b.icon = swatch(T.color(t))
		b.set_meta("type", t)
	apply.call(type)
	b.pressed.connect(func():
		var items := []
		for t in all_types():
			items.append({"label": "Wildcard (any)" if t == "any" else t, "value": t, "icon": swatch(T.color(t))})
		if allow_array:
			var cur := String(b.get_meta("type"))
			var elem := T.element_type(cur) if cur.begins_with("Array[") else cur
			if elem != "any" and not elem.begins_with("Array") and not cur.begins_with("Array["):
				items.push_front({"label": "Array of %s" % elem, "value": "Array[%s]" % elem, "icon": swatch(T.COLORS["Array"])})
		if allow_exec:
			items.push_front({"label": "Exec (execution pin)", "value": "exec", "icon": exec_icon(true)})
		popup_search(b, items, func(v):
			apply.call(v)
			on_change.call(v)))
	return b


## Generic searchable list popup anchored under `anchor`.
## Items are {label, value, icon?, tip?}. With `wide` the list is roomier and opens centred on the anchor.
static func popup_search(anchor: Control, items: Array, on_pick: Callable, title := "", wide := false) -> void:
	var pop := PopupPanel.new()
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = sv(Vector2(440, 420) if wide else Vector2(280, 360))
	pop.add_child(vb)
	if title != "":
		var tl := Label.new()
		tl.text = title
		vb.add_child(tl)
	var search := LineEdit.new()
	search.placeholder_text = "Search"
	search.right_icon = icon("Search")
	search.clear_button_enabled = true
	vb.add_child(search)
	var list := ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(list)
	var fill := func(q: String):
		list.clear()
		q = q.to_lower()
		var starts := []
		var rest := []
		for it in items:
			var l := String(it.label).to_lower()
			if q == "" or l.begins_with(q):
				starts.append(it)
			elif l.contains(q):
				rest.append(it)
		for it in (starts + rest).slice(0, 400):
			var idx := list.add_item(it.label, it.get("icon"))
			list.set_item_metadata(idx, it.value)
			if String(it.get("tip", "")) != "":
				list.set_item_tooltip(idx, String(it.tip))
		if list.item_count > 0:
			list.select(0)
	fill.call("")
	var pick := func(idx: int):
		if idx < 0 or idx >= list.item_count:
			return
		var v: Variant = list.get_item_metadata(idx)
		pop.hide()
		# Deferred: picking often rebuilds the panel that owns this popup, which must not happen mid-input-event.
		on_pick.call_deferred(v)
	search.text_changed.connect(fill)
	search.text_submitted.connect(func(_t):
		var sel := list.get_selected_items()
		pick.call(sel[0] if not sel.is_empty() else 0))
	search.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and (ev.keycode == KEY_DOWN or ev.keycode == KEY_UP) and list.item_count > 0:
			var sel := list.get_selected_items()
			var i := clampi((sel[0] if not sel.is_empty() else -1) + (1 if ev.keycode == KEY_DOWN else -1), 0, list.item_count - 1)
			list.select(i)
			list.ensure_current_is_visible()
			search.accept_event())
	list.item_activated.connect(pick)
	list.item_clicked.connect(func(idx, _pos, btn):
		if btn == MOUSE_BUTTON_LEFT:
			pick.call(idx))
	pop.popup_hide.connect(pop.queue_free)
	anchor.add_child(pop)
	if wide:
		pop.popup(Rect2i(Vector2i(anchor.get_screen_position() + (anchor.size - sv(Vector2(440, 440))) / 2.0), Vector2i(sv(Vector2(440, 440)))))
	else:
		var r := anchor.get_screen_position() + Vector2(0, anchor.size.y)
		pop.popup(Rect2i(Vector2i(r), Vector2i(sv(Vector2(280, 380)))))
	search.grab_focus()


## Editable list of [name, type] pairs. `on_change` receives the new Array.
static func make_param_list(params: Array, on_change: Callable, add_label := "Add Parameter", allow_exec := false) -> Control:
	var vb := VBoxContainer.new()
	var data: Array = params.duplicate(true)
	for i in data.size():
		var row := HBoxContainer.new()
		var name_edit := LineEdit.new()
		name_edit.text = String(data[i][0])
		name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		_commit_line(name_edit, func():
			var nn := T.ident(name_edit.text.strip_edges())
			if nn != String(data[idx][0]) and nn != "_":
				data[idx][0] = nn
				on_change.call(data))
		row.add_child(name_edit)
		row.add_child(make_type_button(String(data[i][1]), func(t):
			data[idx][1] = t
			on_change.call(data), true, allow_exec))
		var del := Button.new()
		del.icon = icon("Remove")
		del.flat = true
		del.tooltip_text = "Remove"
		del.pressed.connect(func():
			data.remove_at(idx)
			on_change.call(data))
		row.add_child(del)
		vb.add_child(row)
	var add := Button.new()
	add.text = add_label
	add.icon = icon("Add")
	add.pressed.connect(func():
		var names := []
		for prm in data:
			names.append(prm[0])
		var nm := "param"
		var k := 1
		while names.has(nm):
			nm = "param_%d" % k
			k += 1
		data.append([nm, "bool"])
		on_change.call(data))
	vb.add_child(add)
	return vb
