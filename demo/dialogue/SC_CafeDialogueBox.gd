# @schematic v1 - generated from a Schematic graph. Edit it in the Schematic editor, not by hand.
class_name SC_CafeDialogueBox
extends PanelContainer
## Shows what Say and Choice nodes tell it: a name, a line and buttons for the options. Joins the 'dialogue_box' group. Put one in a CanvasLayer and make it look the way you like.

## Sent when the player has read a line.
signal line_read()
## Sent when the player picks an option.
signal picked(index: int)

var who_label: Label
var text_label: Label
var options_box: VBoxContainer


func _ready() -> void:
	# Say and Choice nodes find the box through this group
	add_to_group("dialogue_box")
	# along the bottom of the screen, growing upwards
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# the name, the line and the options, one below the other
	var rows := VBoxContainer.new()
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	who_label = Label.new()
	rows.add_child(who_label)
	text_label = Label.new()
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(text_label)
	options_box = VBoxContainer.new()
	options_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(options_box)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or options_box.get_child_count() > 0:
		return
	var clicked: bool = (event is InputEventMouseButton) and event.is_pressed()
	if clicked or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		line_read.emit()


## A Say node calls this and goes on when it is done.
func say(who: String, text: String) -> void:
	who_label.text = who
	text_label.text = text
	show()
	await line_read
	hide()


## A Choice node calls this. Gives back the number of the option picked, counted from 0, or -1 when there is none.
func choose(options: Array) -> int:
	for i in range(options.size()):
		# an option that is not to be shown is empty
		if options[i] != "":
			var button := Button.new()
			button.text = options[i]
			button.pressed.connect(picked.emit.bind(i))
			options_box.add_child(button)
	if options_box.get_child_count() == 0:
		return -1
	show()
	options_box.get_child(0).grab_focus()
	var index: int = await picked
	for old: Node in options_box.get_children():
		options_box.remove_child(old)
		old.queue_free()
	hide()
	return index


#region Schematic graph data (machine-written; edit this file in the Schematic editor)
#~code 7e94b77b026b8b053fdc2378f020eb63
#~hash-v2
#~ {"class_name":"SC_CafeDialogueBox","description":"Shows what Say and Choice nodes tell it: a name, a line and buttons for the options. Joins the 'dialogue_box' group. Put one in a CanvasLayer and make it look the way you like.","dispatchers":[{"name":"line_read","note":["## Sent when the player has read a line."],"params":[]},{"name":"picked","note":["## Sent when the player picks an option."],"params":[["index","int"]]}],"enums":[],"parent":"PanelContainer","tool":false,"variables":[{"category":"","default":"","export":false,"name":"who_label","tooltip":"","type":"Label","written":"bare"},{"category":"","default":"","export":false,"name":"text_label","tooltip":"","type":"Label","written":"bare"},{"category":"","default":"","export":false,"name":"options_box","tooltip":"","type":"VBoxContainer","written":"bare"}],"version":1.0,"graphs":[
#~ {"id":1,"inputs":[],"kind":"event","locals":[{"default":"","infer":true,"name":"rows","type":"VBoxContainer"},{"default":"","name":"clicked","type":"bool"}],"name":"EventGraph","next_id":57,"outputs":[],"pure":false,"sx":0.0,"sy":0.0,"zoom":1.0,"nodes":[
#~ {"d":{},"id":1,"kind":"event","p":{"name":"_ready"},"x":80.0,"y":80.0},
#~ {"d":{"a0":"\"dialogue_box\""},"id":2,"kind":"call","p":{"cls":"PanelContainer","method":"add_to_group","note":["# Say and Choice nodes find the box through this group"]},"x":400.0,"y":80.0},
#~ {"d":{"a0":"Control.PRESET_BOTTOM_WIDE"},"id":3,"kind":"call","p":{"cls":"PanelContainer","method":"set_anchors_and_offsets_preset","note":["# along the bottom of the screen, growing upwards"]},"x":730.0,"y":80.0},
#~ {"d":{"value":"Control.GROW_DIRECTION_BEGIN"},"id":4,"kind":"set_prop","p":{"cls":"PanelContainer","prop":"grow_vertical"},"x":1060.0,"y":80.0},
#~ {"d":{"value":"Control.MOUSE_FILTER_IGNORE"},"id":5,"kind":"set_prop","p":{"cls":"PanelContainer","prop":"mouse_filter"},"x":1390.0,"y":80.0},
#~ {"d":{},"id":6,"kind":"new","p":{"cls":"VBoxContainer","note":["# the name, the line and the options, one below the other"]},"x":1720.0,"y":80.0},
#~ {"d":{},"id":7,"kind":"local_set","p":{"name":"rows"},"x":2050.0,"y":80.0},
#~ {"d":{},"id":8,"kind":"local_get","p":{"name":"rows"},"x":2380.0,"y":230.0},
#~ {"d":{"value":"Control.MOUSE_FILTER_IGNORE"},"id":9,"kind":"set_prop","p":{"cls":"VBoxContainer","prop":"mouse_filter"},"x":2670.0,"y":80.0},
#~ {"d":{},"id":10,"kind":"call","p":{"cls":"PanelContainer","method":"add_child"},"x":3290.0,"y":80.0},
#~ {"d":{},"id":11,"kind":"local_get","p":{"name":"rows"},"x":3000.0,"y":230.0},
#~ {"d":{},"id":12,"kind":"new","p":{"cls":"Label"},"x":3620.0,"y":80.0},
#~ {"d":{},"id":13,"kind":"var_set","p":{"name":"who_label"},"x":3950.0,"y":80.0},
#~ {"d":{},"id":14,"kind":"local_get","p":{"name":"rows"},"x":4280.0,"y":230.0},
#~ {"d":{},"id":15,"kind":"call","p":{"cls":"VBoxContainer","method":"add_child"},"x":4570.0,"y":80.0},
#~ {"d":{},"id":16,"kind":"var_get","p":{"name":"who_label"},"x":4280.0,"y":365.0},
#~ {"d":{},"id":17,"kind":"new","p":{"cls":"Label"},"x":4900.0,"y":80.0},
#~ {"d":{},"id":18,"kind":"var_set","p":{"name":"text_label"},"x":5230.0,"y":80.0},
#~ {"d":{},"id":19,"kind":"var_get","p":{"name":"text_label"},"x":5560.0,"y":230.0},
#~ {"d":{"value":"TextServer.AUTOWRAP_WORD_SMART"},"id":20,"kind":"set_prop","p":{"cls":"Label","prop":"autowrap_mode"},"x":5850.0,"y":80.0},
#~ {"d":{},"id":21,"kind":"local_get","p":{"name":"rows"},"x":6180.0,"y":230.0},
#~ {"d":{},"id":22,"kind":"call","p":{"cls":"VBoxContainer","method":"add_child"},"x":6470.0,"y":80.0},
#~ {"d":{},"id":23,"kind":"var_get","p":{"name":"text_label"},"x":6180.0,"y":365.0},
#~ {"d":{},"id":24,"kind":"new","p":{"cls":"VBoxContainer"},"x":6800.0,"y":80.0},
#~ {"d":{},"id":25,"kind":"var_set","p":{"name":"options_box"},"x":7130.0,"y":80.0},
#~ {"d":{},"id":26,"kind":"var_get","p":{"name":"options_box"},"x":7460.0,"y":230.0},
#~ {"d":{"value":"Control.MOUSE_FILTER_IGNORE"},"id":27,"kind":"set_prop","p":{"cls":"VBoxContainer","prop":"mouse_filter"},"x":7750.0,"y":80.0},
#~ {"d":{},"id":28,"kind":"local_get","p":{"name":"rows"},"x":8080.0,"y":230.0},
#~ {"d":{},"id":29,"kind":"call","p":{"cls":"VBoxContainer","method":"add_child"},"x":8370.0,"y":80.0},
#~ {"d":{},"id":30,"kind":"var_get","p":{"name":"options_box"},"x":8080.0,"y":365.0},
#~ {"d":{},"id":31,"kind":"call","p":{"cls":"PanelContainer","method":"hide"},"x":8700.0,"y":80.0},
#~ {"d":{},"id":32,"kind":"event","p":{"name":"_unhandled_input"},"x":80.0,"y":640.0},
#~ {"d":{},"id":33,"kind":"sequence","p":{"n":2.0},"x":400.0,"y":640.0},
#~ {"d":{},"id":34,"kind":"get_prop","p":{"cls":"PanelContainer","prop":"visible"},"x":940.0,"y":790.0},
#~ {"d":{},"id":35,"kind":"math","p":{"n":1.0,"op":"not","unbracketed":true},"x":1230.0,"y":790.0},
#~ {"d":{},"id":36,"kind":"var_get","p":{"name":"options_box"},"x":650.0,"y":790.0},
#~ {"d":{},"id":37,"kind":"call","p":{"cls":"VBoxContainer","method":"get_child_count"},"x":940.0,"y":925.0},
#~ {"d":{"a1":"0"},"id":38,"kind":"math","p":{"n":2.0,"op":">","unbracketed":true},"x":1230.0,"y":925.0},
#~ {"d":{},"id":39,"kind":"math","p":{"n":2.0,"op":"or","unbracketed":true},"x":1520.0,"y":790.0},
#~ {"d":{},"id":40,"kind":"branch","p":{},"x":1810.0,"y":640.0},
#~ {"d":{},"id":41,"kind":"fn_return","p":{},"x":2110.0,"y":640.0},
#~ {"d":{},"id":42,"kind":"const","p":{"expr":"event","in":1.0,"label":"event","of":32.0,"t":"InputEvent"},"x":650.0,"y":1280.0},
#~ {"d":{},"id":43,"kind":"is_type","p":{"type":"InputEventMouseButton"},"x":940.0,"y":1280.0},
#~ {"d":{},"id":44,"kind":"const","p":{"expr":"event","in":1.0,"label":"event","of":32.0,"t":"InputEvent"},"x":650.0,"y":1415.0},
#~ {"d":{},"id":45,"kind":"call","p":{"cls":"InputEvent","method":"is_pressed"},"x":940.0,"y":1415.0},
#~ {"d":{},"id":46,"kind":"math","p":{"n":2.0,"op":"and","unbracketed":true},"x":1230.0,"y":1280.0},
#~ {"d":{},"id":47,"kind":"local_set","p":{"name":"clicked"},"x":1520.0,"y":1130.0},
#~ {"d":{},"id":48,"kind":"local_get","p":{"name":"clicked"},"x":2140.0,"y":1280.0},
#~ {"d":{},"id":49,"kind":"const","p":{"expr":"event","in":1.0,"label":"event","of":32.0,"t":"InputEvent"},"x":1850.0,"y":1280.0},
#~ {"d":{"a0":"\"ui_accept\""},"id":50,"kind":"call","p":{"cls":"InputEvent","method":"is_action_pressed"},"x":2140.0,"y":1415.0},
#~ {"d":{},"id":51,"kind":"math","p":{"n":2.0,"op":"or","unbracketed":true},"x":2430.0,"y":1280.0},
#~ {"d":{},"id":52,"kind":"branch","p":{},"x":2720.0,"y":1130.0},
#~ {"d":{},"id":53,"kind":"call","p":{"cls":"PanelContainer","method":"get_viewport"},"x":3020.0,"y":1280.0},
#~ {"d":{},"id":54,"kind":"call","p":{"cls":"Viewport","method":"set_input_as_handled"},"x":3310.0,"y":1130.0},
#~ {"d":{},"id":55,"kind":"emit","p":{"name":"line_read"},"x":3640.0,"y":1130.0},
#~ {"d":{},"id":56,"kind":"reroute","p":{"t":"exec"},"x":635.0,"y":1171.0}
#~ ],"wires":[
#~ [1,"then",2,"exec"],[2,"then",3,"exec"],[3,"then",4,"exec"],[4,"then",5,"exec"],[5,"then",6,"exec"],[6,"then",7,"exec"],[6,"ret",7,"value"],[7,"then",9,"exec"],
#~ [8,"value",9,"target"],[11,"value",10,"a0"],[9,"then",10,"exec"],[10,"then",12,"exec"],[12,"then",13,"exec"],[12,"ret",13,"value"],[14,"value",15,"target"],[16,"value",15,"a0"],
#~ [13,"then",15,"exec"],[15,"then",17,"exec"],[17,"then",18,"exec"],[17,"ret",18,"value"],[18,"then",20,"exec"],[19,"value",20,"target"],[21,"value",22,"target"],[23,"value",22,"a0"],
#~ [20,"then",22,"exec"],[22,"then",24,"exec"],[24,"then",25,"exec"],[24,"ret",25,"value"],[25,"then",27,"exec"],[26,"value",27,"target"],[28,"value",29,"target"],[30,"value",29,"a0"],
#~ [27,"then",29,"exec"],[29,"then",31,"exec"],[32,"then",33,"exec"],[34,"value",35,"a0"],[36,"value",37,"target"],[37,"ret",38,"a0"],[35,"ret",39,"a0"],[38,"ret",39,"a1"],
#~ [33,"then_0",40,"exec"],[39,"ret",40,"cond"],[40,"true",41,"exec"],[42,"value",43,"v"],[44,"value",45,"target"],[43,"ret",46,"a0"],[45,"ret",46,"a1"],[33,"then_1",56,"i"],
#~ [46,"ret",47,"value"],[49,"value",50,"target"],[48,"value",51,"a0"],[50,"ret",51,"a1"],[47,"then",52,"exec"],[51,"ret",52,"cond"],[53,"ret",54,"target"],[52,"true",54,"exec"],
#~ [54,"then",55,"exec"],[56,"o",47,"exec"]
#~ ]},
#~ {"id":2,"inputs":[["who","String"],["text","String"]],"kind":"function","latent":true,"locals":[],"name":"say","next_id":12,"outputs":[],"pure":false,"sx":0.0,"sy":0.0,"zoom":1.0,"nodes":[
#~ {"d":{},"id":1,"kind":"fn_entry","p":{"note":["## A Say node calls this and goes on when it is done."]},"x":80.0,"y":120.0},
#~ {"d":{},"id":3,"kind":"var_get","p":{"name":"who_label"},"x":400.0,"y":270.0},
#~ {"d":{},"id":4,"kind":"set_prop","p":{"cls":"Label","prop":"text"},"x":690.0,"y":120.0},
#~ {"d":{},"id":5,"kind":"const","p":{"expr":"text","in":2.0,"label":"text","of":1.0,"t":"String"},"x":1020.0,"y":270.0},
#~ {"d":{},"id":6,"kind":"var_get","p":{"name":"text_label"},"x":1020.0,"y":405.0},
#~ {"d":{},"id":7,"kind":"set_prop","p":{"cls":"Label","prop":"text"},"x":1310.0,"y":120.0},
#~ {"d":{},"id":8,"kind":"call","p":{"cls":"PanelContainer","method":"show"},"x":1640.0,"y":120.0},
#~ {"d":{},"id":9,"kind":"const","p":{"expr":"line_read","label":"line_read","t":"Signal"},"x":1970.0,"y":270.0},
#~ {"d":{},"id":10,"kind":"await_value","p":{},"x":2260.0,"y":120.0},
#~ {"d":{},"id":11,"kind":"call","p":{"cls":"PanelContainer","method":"hide"},"x":2590.0,"y":120.0}
#~ ],"wires":[
#~ [1,"then",4,"exec"],[3,"value",4,"target"],[1,"p_who",4,"value"],[4,"then",7,"exec"],[6,"value",7,"target"],[5,"value",7,"value"],[7,"then",8,"exec"],[8,"then",10,"exec"],
#~ [9,"value",10,"v"],[10,"then",11,"exec"]
#~ ]},
#~ {"id":3,"inputs":[["options","Array"]],"kind":"function","latent":true,"locals":[{"default":"","infer":true,"name":"button","type":"Button"},{"default":"","name":"index","type":"int"}],"name":"choose","next_id":47,"outputs":[["result","int"]],"pure":false,"sx":0.0,"sy":0.0,"zoom":1.0,"nodes":[
#~ {"d":{},"id":1,"kind":"fn_entry","p":{"note":["## A Choice node calls this. Gives back the number of the option picked, counted from 0, or -1 when there is none."]},"x":80.0,"y":120.0},
#~ {"d":{},"id":3,"kind":"bcall","p":{"method":"size","type":"Array"},"x":400.0,"y":270.0},
#~ {"d":{"a1":"1"},"id":4,"kind":"math","p":{"n":2.0,"op":"-"},"x":690.0,"y":270.0},
#~ {"d":{"first":"0"},"id":5,"kind":"for","p":{"var":"i","wait":true},"x":980.0,"y":120.0},
#~ {"d":{},"id":6,"kind":"const","p":{"expr":"options","in":3.0,"label":"options","of":1.0,"t":"Array"},"x":1300.0,"y":270.0},
#~ {"d":{},"id":7,"kind":"index","p":{},"x":1590.0,"y":270.0},
#~ {"d":{"a1":"\"\""},"id":8,"kind":"math","p":{"n":2.0,"op":"!=","unbracketed":true},"x":1880.0,"y":270.0},
#~ {"d":{},"id":9,"kind":"branch","p":{"note":["# an option that is not to be shown is empty"]},"x":2170.0,"y":120.0},
#~ {"d":{},"id":10,"kind":"new","p":{"cls":"Button"},"x":2470.0,"y":120.0},
#~ {"d":{},"id":11,"kind":"local_set","p":{"name":"button"},"x":2800.0,"y":120.0},
#~ {"d":{},"id":12,"kind":"const","p":{"expr":"options","in":3.0,"label":"options","of":1.0,"t":"Array"},"x":3130.0,"y":270.0},
#~ {"d":{},"id":13,"kind":"index","p":{},"x":3420.0,"y":270.0},
#~ {"d":{},"id":14,"kind":"local_get","p":{"name":"button"},"x":3420.0,"y":405.0},
#~ {"d":{},"id":15,"kind":"set_prop","p":{"cls":"Button","prop":"text"},"x":3710.0,"y":120.0},
#~ {"d":{},"id":16,"kind":"local_get","p":{"name":"button"},"x":4330.0,"y":270.0},
#~ {"d":{},"id":17,"kind":"dyn_get","p":{"name":"pressed","t":"Signal"},"x":4620.0,"y":270.0},
#~ {"d":{},"id":18,"kind":"dyn_call","p":{"method":"connect","n":1.0},"x":4910.0,"y":120.0},
#~ {"d":{},"id":19,"kind":"const","p":{"expr":"picked","label":"picked","t":"Signal"},"x":4040.0,"y":270.0},
#~ {"d":{},"id":20,"kind":"dyn_get","p":{"name":"emit"},"x":4330.0,"y":405.0},
#~ {"d":{},"id":21,"kind":"dyn_call","p":{"inline":true,"method":"bind","n":1.0},"x":4620.0,"y":405.0},
#~ {"d":{},"id":22,"kind":"var_get","p":{"name":"options_box"},"x":5240.0,"y":270.0},
#~ {"d":{},"id":23,"kind":"call","p":{"cls":"VBoxContainer","method":"add_child"},"x":5530.0,"y":120.0},
#~ {"d":{},"id":24,"kind":"local_get","p":{"name":"button"},"x":5240.0,"y":405.0},
#~ {"d":{},"id":25,"kind":"sequence","p":{"n":2.0,"wait":true},"x":1300.0,"y":610.0},
#~ {"d":{},"id":26,"kind":"var_get","p":{"name":"options_box"},"x":1550.0,"y":760.0},
#~ {"d":{},"id":27,"kind":"call","p":{"cls":"VBoxContainer","method":"get_child_count"},"x":1840.0,"y":760.0},
#~ {"d":{"a1":"0"},"id":28,"kind":"math","p":{"n":2.0,"op":"==","unbracketed":true},"x":2130.0,"y":760.0},
#~ {"d":{},"id":29,"kind":"branch","p":{},"x":2420.0,"y":610.0},
#~ {"d":{"r_result":"-1"},"id":30,"kind":"fn_return","p":{},"x":2720.0,"y":610.0},
#~ {"d":{},"id":31,"kind":"call","p":{"cls":"PanelContainer","method":"show"},"x":1550.0,"y":965.0},
#~ {"d":{},"id":32,"kind":"var_get","p":{"name":"options_box"},"x":1880.0,"y":1115.0},
#~ {"d":{"a0":"0"},"id":33,"kind":"call","p":{"cls":"VBoxContainer","method":"get_child"},"x":2170.0,"y":1115.0},
#~ {"d":{},"id":34,"kind":"dyn_call","p":{"method":"grab_focus","n":0.0},"x":2460.0,"y":965.0},
#~ {"d":{},"id":35,"kind":"const","p":{"expr":"picked","label":"picked","t":"Signal"},"x":2790.0,"y":1115.0},
#~ {"d":{},"id":36,"kind":"await_value","p":{},"x":3080.0,"y":965.0},
#~ {"d":{},"id":37,"kind":"local_set","p":{"name":"index"},"x":3410.0,"y":965.0},
#~ {"d":{},"id":38,"kind":"var_get","p":{"name":"options_box"},"x":3740.0,"y":1115.0},
#~ {"d":{},"id":39,"kind":"call","p":{"cls":"VBoxContainer","method":"get_children"},"x":4030.0,"y":1115.0},
#~ {"d":{},"id":40,"kind":"for_each","p":{"t":"Node","var":"old","wait":true},"x":4320.0,"y":965.0},
#~ {"d":{},"id":41,"kind":"var_get","p":{"name":"options_box"},"x":4640.0,"y":1115.0},
#~ {"d":{},"id":42,"kind":"call","p":{"cls":"VBoxContainer","method":"remove_child"},"x":4930.0,"y":965.0},
#~ {"d":{},"id":43,"kind":"call","p":{"cls":"Node","method":"queue_free"},"x":5260.0,"y":965.0},
#~ {"d":{},"id":44,"kind":"call","p":{"cls":"PanelContainer","method":"hide"},"x":4640.0,"y":1320.0},
#~ {"d":{},"id":45,"kind":"local_get","p":{"name":"index"},"x":4970.0,"y":1470.0},
#~ {"d":{},"id":46,"kind":"fn_return","p":{},"x":5260.0,"y":1320.0}
#~ ],"wires":[
#~ [1,"p_options",3,"target"],[3,"ret",4,"a0"],[1,"then",5,"exec"],[4,"ret",5,"last"],[6,"value",7,"c"],[5,"index",7,"k"],[7,"ret",8,"a0"],[5,"body",9,"exec"],
#~ [8,"ret",9,"cond"],[9,"true",10,"exec"],[10,"then",11,"exec"],[10,"ret",11,"value"],[12,"value",13,"c"],[5,"index",13,"k"],[11,"then",15,"exec"],[14,"value",15,"target"],
#~ [13,"ret",15,"value"],[16,"value",17,"target"],[17,"value",18,"target"],[19,"value",20,"target"],[20,"value",21,"target"],[5,"index",21,"v0"],[21,"ret",18,"v0"],[15,"then",18,"exec"],
#~ [22,"value",23,"target"],[24,"value",23,"a0"],[18,"then",23,"exec"],[5,"completed",25,"exec"],[26,"value",27,"target"],[27,"ret",28,"a0"],[25,"then_0",29,"exec"],[28,"ret",29,"cond"],
#~ [29,"true",30,"exec"],[25,"then_1",31,"exec"],[32,"value",33,"target"],[33,"ret",34,"target"],[31,"then",34,"exec"],[34,"then",36,"exec"],[35,"value",36,"v"],[36,"then",37,"exec"],
#~ [36,"ret",37,"value"],[38,"value",39,"target"],[37,"then",40,"exec"],[39,"ret",40,"array"],[41,"value",42,"target"],[40,"element",42,"a0"],[40,"body",42,"exec"],[40,"element",43,"target"],
#~ [42,"then",43,"exec"],[40,"completed",44,"exec"],[44,"then",46,"exec"],[45,"value",46,"r_result"]
#~ ]}
#~ ]}
#endregion
