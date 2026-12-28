# @schematic v1 - generated from a Schematic graph. Edit it in the Schematic editor, not by hand.
class_name SC_Cafe
extends Control
## A short talk with Mira. The conversation is the function talk; the event graph starts it.

## True once the player has talked to Mira.
var been_here: bool = false


func _ready() -> void:
	get_node(^"Talk").pressed.connect(_on_Talk_pressed)
	(get_node(^"Talk") as Button).grab_focus()


func _on_Talk_pressed() -> void:
	(get_node(^"Talk") as Button).hide()
	await talk()
	(get_node(^"Talk") as Button).show()
	(get_node(^"Talk") as Button).grab_focus()


func talk() -> void:
	await dialogue_box().say("Mira", "Evening! What can I get you?")
	match await dialogue_box().choose(["A coffee, please.", "Nothing, I'm just waiting for my train.", "The usual, please." if been_here else ""]):
		0:
			await dialogue_box().say("Mira", "One coffee, coming up.")
		1:
			await dialogue_box().say("Mira", "Then wait where it's warm. This one is on the house.")
		2:
			await dialogue_box().say("Mira", "Extra cinnamon. See, I remember.")
		_:
			return
	await dialogue_box().say("Mira", "The seat by the window is free.")
	been_here = true


func dialogue_box() -> Node:
	return get_tree().get_first_node_in_group(&"dialogue_box")


#region Schematic graph data (machine-written; edit this file in the Schematic editor)
#~code 3f95d119e68d7a76546a91e2fcc7196c
#~hash-v2
#~ {"class_name":"SC_Cafe","description":"A short talk with Mira. The conversation is the function talk; the event graph starts it.","dispatchers":[],"parent":"Control","tool":false,"variables":[{"category":"","default":"false","export":false,"name":"been_here","tooltip":"True once the player has talked to Mira.","type":"bool"}],"version":1,"graphs":[
#~ {"id":1,"inputs":[],"kind":"event","locals":[],"name":"EventGraph","next_id":12,"outputs":[],"pure":false,"sx":0.0,"sy":0.0,"zoom":1.0,"nodes":[
#~ {"d":{},"id":1,"kind":"event","p":{"name":"_ready"},"x":80.0,"y":90.0},
#~ {"d":{},"id":2,"kind":"get_node","p":{"cls":"Button","path":"Talk"},"x":80.0,"y":240.0},
#~ {"d":{},"id":3,"kind":"call","p":{"cls":"Control","method":"grab_focus"},"x":420.0,"y":90.0},
#~ {"d":{},"id":4,"kind":"comment","p":{"h":330,"text":"The button can be pressed with the keyboard too","w":700},"x":40.0,"y":20.0},
#~ {"d":{},"id":5,"kind":"signal_event","p":{"args":[],"cls":"Button","path":"Talk","signal":"pressed"},"x":80.0,"y":460.0},
#~ {"d":{},"id":6,"kind":"get_node","p":{"cls":"Button","path":"Talk"},"x":80.0,"y":610.0},
#~ {"d":{},"id":7,"kind":"call","p":{"cls":"CanvasItem","method":"hide"},"x":420.0,"y":460.0},
#~ {"d":{},"id":8,"kind":"call_self","p":{"await":true,"fn":"talk"},"x":720.0,"y":460.0},
#~ {"d":{},"id":9,"kind":"call","p":{"cls":"CanvasItem","method":"show"},"x":1020.0,"y":460.0},
#~ {"d":{},"id":10,"kind":"call","p":{"cls":"Control","method":"grab_focus"},"x":1320.0,"y":460.0},
#~ {"d":{},"id":11,"kind":"comment","p":{"h":330,"text":"Talk, and offer it again when the talk is over","w":1600},"x":40.0,"y":390.0}
#~ ],"wires":[
#~ [1,"then",3,"exec"],[2,"node",3,"target"],[5,"then",7,"exec"],[7,"then",8,"exec"],[8,"then",9,"exec"],[9,"then",10,"exec"],[6,"node",7,"target"],[6,"node",9,"target"],
#~ [6,"node",10,"target"]
#~ ]},
#~ {"id":2,"inputs":[],"kind":"function","locals":[],"name":"talk","next_id":11,"outputs":[],"pure":false,"sx":0.0,"sy":0.0,"zoom":1.0,"nodes":[
#~ {"d":{},"id":1,"kind":"fn_entry","p":{},"x":80.0,"y":340.0},
#~ {"d":{"text":"\"Evening! What can I get you?\"","who":"\"Mira\""},"id":3,"kind":"tpl","p":{"id":"say"},"x":240.0,"y":340.0},
#~ {"d":{"text_0":"\"A coffee, please.\"","text_1":"\"Nothing, I'm just waiting for my train.\"","text_2":"\"The usual, please.\""},"id":4,"kind":"tpl","p":{"id":"choice","n":3},"x":620.0,"y":340.0},
#~ {"d":{},"id":5,"kind":"var_get","p":{"name":"been_here"},"x":400.0,"y":660.0},
#~ {"d":{"text":"\"One coffee, coming up.\"","who":"\"Mira\""},"id":6,"kind":"tpl","p":{"id":"say"},"x":1110.0,"y":100.0},
#~ {"d":{"text":"\"Then wait where it's warm. This one is on the house.\"","who":"\"Mira\""},"id":7,"kind":"tpl","p":{"id":"say"},"x":1110.0,"y":360.0},
#~ {"d":{"text":"\"Extra cinnamon. See, I remember.\"","who":"\"Mira\""},"id":8,"kind":"tpl","p":{"id":"say"},"x":1110.0,"y":620.0},
#~ {"d":{"text":"\"The seat by the window is free.\"","who":"\"Mira\""},"id":9,"kind":"tpl","p":{"id":"say"},"x":1510.0,"y":360.0},
#~ {"d":{"value":"true"},"id":10,"kind":"var_set","p":{"name":"been_here"},"x":1910.0,"y":360.0}
#~ ],"wires":[
#~ [1,"then",3,"exec"],[3,"then",4,"exec"],[5,"value",4,"show_2"],[4,"pick_0",6,"exec"],[4,"pick_1",7,"exec"],[4,"pick_2",8,"exec"],[6,"then",9,"exec"],[7,"then",9,"exec"],
#~ [8,"then",9,"exec"],[9,"then",10,"exec"]
#~ ]}
#~ ]}
#endregion
