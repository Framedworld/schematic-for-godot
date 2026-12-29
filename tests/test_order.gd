extends SceneTree
## The order of variables: what may be moved where, and the @export_group lines of a converted script.
## Run: godot --headless --path . --script res://tests/test_order.gd
const Order := preload("res://addons/schematic/core/sc_order.gd")
const Importer := preload("res://addons/schematic/core/sc_importer.gd")
const Compiler := preload("res://addons/schematic/core/sc_compiler.gd")

const SOURCE := """extends Node

@export var free := 1
@export_group("Move")
@export var speed := 2.0
@export_subgroup("Air")
@export_range(0, 5) var glide := 1.0
@export var drag := 0.5
@export_group("Look")
@export var tint := Color.RED
var plain := 3
@export var size := 4
"""

# A group name with brackets in it, the only group of the script.
const BRACKETS := """extends Node

@export var free := 1
@export_group("Movement (2D)")
@export_range(0, 5) var speed := 2.0
@export var drag := 0.5
"""

# GDScript has no line that ends a category, so what stands above the first one has to stay there.
const CATEGORIES := """extends Node

@export var free := 1
@export_range(0, 5) var loose := 2
@export_storage var kept := 7
var plain := 3
@export_category("Body (3D)")
@export_range(0, 5) var speed := 2.0
@export_group("Air")
@export var drag := 0.5
@export_category("Look")
@export var tint := Color.RED
"""

var fails := 0


func check(label: String, ok: bool, detail: Variant = "") -> void:
	print("  %s  %s  %s" % ["PASS" if ok else "FAIL", label, "" if ok else str(detail)])
	fails += 0 if ok else 1


func compiled(bp: Dictionary) -> String:
	var c := Compiler.new()
	return c.compile(bp)


## Inspector place of each exported variable, as Godot reads it: name -> "group/subgroup", after "category: " when it has one.
func places(code: String) -> Dictionary:
	var s := GDScript.new()
	s.source_code = code
	if s.reload() != OK:
		return {}
	var out := {}
	var category := ""
	var group := ""
	var sub := ""
	var first := true
	for prop in s.get_script_property_list():
		if prop.usage & PROPERTY_USAGE_CATEGORY:
			category = "" if first else prop.name + ": "   # (the first one is the script itself)
			first = false
			group = ""
			sub = ""
		elif prop.usage & PROPERTY_USAGE_GROUP:
			group = prop.name
			sub = ""
		elif prop.usage & PROPERTY_USAGE_SUBGROUP:
			sub = prop.name
		elif prop.usage & PROPERTY_USAGE_EDITOR and prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[String(prop.name)] = "%s%s/%s" % [category, group, sub]
	return out


func _initialize() -> void:
	var bp: Dictionary = Importer.new().convert(SOURCE, {}).bp
	var want := places(compiled(bp))
	check("the converted script has its groups", want.get("glide") == "Move/Air" and want.get("free") == "/" and want.get("size") == "Look/", [want, compiled(bp)])
	var n: int = bp.variables.size()
	var wrong := []
	for from in n:
		for to in n:
			if from == to:
				continue
			var moved := bp.duplicate(true)
			Order.move_variable(moved.variables, from, to)
			var code := compiled(moved)
			if places(code) != want:
				wrong.append([from, to, places(code), code])
	check("wherever a variable is moved, every one stays in its group (%d moves)" % (n * (n - 1)), wrong.is_empty(), wrong.slice(0, 1))
	var same := bp.duplicate(true)
	Order.move_variable(same.variables, 2, 4)
	Order.move_variable(same.variables, 4, 2)
	check("moved there and back, the code is what it was", compiled(same) == compiled(bp), compiled(same))

	for source: String in [BRACKETS, CATEGORIES]:
		bp = Importer.new().convert(source, {}).bp
		want = places(compiled(bp))
		var original := places(source)
		check("the converted script has the places of its source", want == original and want.size() > 2, [want, original, compiled(bp)])
		n = bp.variables.size()
		wrong = []
		var refused := 0
		for from in n:
			for to in n:
				if from == to:
					continue
				var moved := bp.duplicate(true)
				var clash := Order.category_clash(moved.variables, from, to)
				Order.move_variable(moved.variables, from, to)
				if not clash.is_empty():
					refused += 1
					if places(compiled(moved)) == want:
						wrong.append(["refused for nothing", from, to, clash])
				elif places(compiled(moved)) != want:
					wrong.append([from, to, places(compiled(moved)), compiled(moved)])
		check("every move that is allowed keeps the places (%d refused of %d)" % [refused, n * (n - 1)], wrong.is_empty() and (refused > 0) == (source == CATEGORIES), wrong.slice(0, 2))

	var names: Array = bp.variables.map(func(v): return String(v.name))
	check("a variable the Inspector does not show may go anywhere", Order.category_clash(bp.variables, names.find("kept"), names.size() - 1).is_empty())

	var vars := [{"name": "a", "default": "1"}, {"name": "b", "default": "self.a * 2"}, {"name": "c", "default": "\"a\""}, {"name": "d", "default": "x.a"}]
	check("a variable can't go below one that starts from it", Order.clash(vars, 0, 1) == ["b", "a"], Order.clash(vars, 0, 1))
	check("nor that one above it", Order.clash(vars, 1, 0) == ["b", "a"])
	check("a name in a string or of another object is not in the way", Order.clash([vars[0], vars[2], vars[3]], 0, 2).is_empty())
	check("an unrelated move is allowed", Order.clash(vars, 3, 0).is_empty())
	print("fails: ", fails)
	quit(1 if fails else 0)
