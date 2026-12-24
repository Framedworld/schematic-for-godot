## Schematic nodes for a fake "talk" addon: what a kit can do from kit API 2 on (see docs/KITS.md, which shows parts of
## this file). The nodes talk to a variable `talk` of the schematic they are in.

const KIT_API := 2
const KIT_NAME := "Talk"
const KIT_VERSION := "0.1.0"
const CAST := "row:res://tests/tmp/kit_v2/cast.tres"


static func register(kit) -> void:
	# a beat with a text of several lines, and a name picked from a Data Table
	kit.template("say", {
		"title": "Say",
		"cat": "Talk",
		"beat": true,
		"latent": true,
		"color": "#7a4fc2",
		"preview": "{who}: {text}",
		"ins": [["who", "Who", "StringName", "", CAST], ["text", "Text", "String", "\"\"", "multiline"]],
		"lines": ["await talk.say({beat}, {who}, {text})"],
	})
	# a beat with as many options as its user adds, each with an execution output
	kit.template("choice", {
		"title": "Choice",
		"cat": "Talk",
		"beat": true,
		"latent": true,
		"repeat": {"min": 1, "label": "Add Option",
			"ins": [["text_{i}", "Option {n}", "String", "\"\"", "multiline"], ["if_{i}", "Show {n}", "bool", "true"]],
			"exec_outs": [["opt_{i}", "Option {n}"]]},
		"exec_outs": [["none", "No Options"]],
		"outs": [["pick", "Picked", "int"]],
		"exprs": {"pick": "__pick_{id}"},
		"lines": [
			"var __opts_{id}: Array[Dictionary] = []",
			"@each if {if_{i}}:",
			"@each \t__opts_{id}.append({\"id\": {i}, \"text\": {text_{i}}})",
			"var __pick_{id}: int = await talk.choose({beat}, __opts_{id})",
			"match __pick_{id}:",
			"@each \t{i}:",
			"@each \t\t@exec opt_{i}",
			"\t_:",
			"\t\t@exec none",
		],
	})
	# no beat, not latent: two ways on, and a value both can read
	kit.template("ask_mood", {
		"title": "Ask Mood",
		"cat": "Talk",
		"exec_outs": [["good", "Good"], ["bad", "Bad"]],
		"outs": [["mood", "Mood", "int"]],
		"exprs": {"mood": "__mood_{id}"},
		"lines": ["var __mood_{id}: int = talk.mood()", "if __mood_{id} > 0:", "\t@exec good", "else:", "\t@exec bad"],
	})
	# a body that runs again and again, and what comes after it
	kit.template("each_guest", {
		"title": "For Each Guest",
		"cat": "Talk",
		"exec_outs": [["body", "Body"], ["then", "Completed"]],
		"outs": [["guest", "Guest", "String"]],
		"exprs": {"guest": "__guest_{id}"},
		"lines": ["var __guest_{id}: String = \"\"", "for __g_{id} in talk.guests():", "\t__guest_{id} = __g_{id}", "\t@exec body", "@exec then"],
	})
