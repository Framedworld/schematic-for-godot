extends SceneTree
## The constants of a converted script: read from the text they are kept in, and changed in it one at a time.
## Run: godot --headless --path . --script res://tests/test_consts.gd
const Consts := preload("res://addons/schematic/core/sc_consts.gd")
const Importer := preload("res://addons/schematic/core/sc_importer.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")
const Rename := preload("res://addons/schematic/core/sc_rename.gd")

const SOURCE := """extends Node

enum Mood {
	HAPPY,
	SAD = 4,
}

# How fast it goes.
const SPEED = 5.0 # metres
const NAMES: Array[String] = ["const FAKE = 1", "b"]
const TABLE := {
	"a": 1,
	"b": [2, 3],
}
@warning_ignore("unused_private_class_variable")
const _LIMIT: int = 3

class Inner:
	const DEEP = 2

const TWICE = SPEED * 2.0

func total() -> float:
	return SPEED + TWICE + TABLE.b[1]
"""

var fails := 0


func check(label: String, ok: bool, detail: Variant = "") -> void:
	print("  %s  %s  %s" % ["PASS" if ok else "FAIL", label, "" if ok else str(detail)])
	fails += 0 if ok else 1


func code(bp: Dictionary) -> String:
	return Compiler.new().compile(bp)


func result(bp: Dictionary) -> Variant:
	var s := GDScript.new()
	s.source_code = code(bp)
	if s.reload() != OK:
		return null
	var n: Node = s.new()
	var r: Variant = n.total()
	n.free()
	return r


func _initialize() -> void:
	var bp: Dictionary = Importer.new().convert(SOURCE, {}).bp
	var before := code(bp)
	check("every constant of the script itself is found", Consts.names(bp) == ["SPEED", "NAMES", "TABLE", "_LIMIT", "TWICE"], Consts.names(bp))
	check("types", Consts.list(bp).map(func(c): return c.type) == ["float", "Array[String]", "Dictionary", "int", "any"], Consts.list(bp).map(func(c): return c.type))
	check("reading changes nothing", code(bp) == before)
	check("the script runs", result(bp) == 18.0, result(bp))
	for nm in Consts.names(bp):
		var same := bp.duplicate(true)
		if nm != "TABLE":   # (one over several lines is written on one)
			check("%s written with its own value is the same text" % nm, Consts.change(same, nm, Consts.find(bp, nm).value) and code(same) == before, code(same))
	var b := bp.duplicate(true)
	check("a value over several lines is replaced whole", Consts.change(b, "TABLE", "{\"b\": [0, 9]}") and result(b) == 24.0, code(b))
	check("a new type is written", Consts.change(b, "SPEED", "2", "int") and code(b).contains("const SPEED: int = 2 # metres") and result(b) == 15.0, code(b))
	for bad in ["(", "\"", "[1", "", "1\nconst X = 2"]:
		var kept := String(b.extra_code)
		check("refused: %s" % [bad], not Consts.change(b, "SPEED", bad) and b.extra_code == kept, b.extra_code)
	b = bp.duplicate(true)
	check("removed with the comment above it", Consts.remove(b, "_LIMIT") and Consts.remove(b, "NAMES") and not code(b).contains("warning_ignore") and result(b) == 18.0, code(b))
	Consts.remove(b, "SPEED")
	check("and only that comment", not code(b).contains("How fast") and code(b).contains("SAD = 4") and code(b).contains("const DEEP = 2"), code(b))
	b = bp.duplicate(true)
	Rename.member(b, "const", "SPEED", "PACE")
	check("renamed everywhere", result(b) == 18.0 and not code(b).contains("SPEED"), code(b))
	b = bp.duplicate(true)
	Consts.add(b, "EXTRA", "int", "0")
	check("added", Consts.names(b)[-1] == "EXTRA" and result(b) == 18.0, code(b))
	b = {"extra_code": "const A = 1"}
	check("the last one leaves nothing behind", Consts.remove(b, "A") and not b.has("extra_code"), b)
	print("CONSTS FAILS: ", fails)
	quit(1 if fails else 0)
