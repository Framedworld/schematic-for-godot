# Kits: nodes for Schematic from your addon

A **kit** is one GDScript file that an addon ships so that Schematic users get nodes for that addon. A
user who has your addon and Schematic installed finds your nodes in Schematic's action menu. They wire them
like any other node. Each node turns into a few lines of plain GDScript that call your addon. Schematic is
not needed when the game runs.

This page is for addon authors. You do not need to know how Schematic works inside.

- [Where the file goes](#where-the-file-goes)
- [The kit script](#the-kit-script)
- [Node ids are namespaced](#node-ids-are-namespaced)
- [The template](#the-template)
- [A worked example: a health addon](#a-worked-example-a-health-addon)
- [Starters and actions (optional)](#starters-and-actions-optional)
- [Working with the editor](#working-with-the-editor)
- [When something is wrong](#when-something-is-wrong)
- [When your addon is missing](#when-your-addon-is-missing)
- [Testing your kit](#testing-your-kit)
- [Stability](#stability)
- [Security](#security)

## Where the file goes

Put a file named exactly `schematic_kit.gd` at the root of your addon folder:

    res://addons/<your_addon>/schematic_kit.gd

That is all. Nothing calls a registration function. Load order does not matter. Your addon does not depend
on Schematic: if Schematic is not installed, nothing ever loads this file.

Schematic loads a kit when:

- the addon folder is there, **and**
- the addon has no `plugin.cfg` (a plain library of scripts), **or** its plugin is enabled in
  *Project > Project Settings > Plugins*.

When a user enables or disables a plugin, adds or removes an addon folder, or edits a kit file, Schematic
loads all kits again. Open graphs are updated straight away.

## The kit script

A kit script has no base class. It has constants and static functions only.

```gdscript
const KIT_API := 1                 # required: the kit API this file is written for (1 or 2)
const KIT_NAME := "Health"         # optional: shown in messages; default palette category
const KIT_VERSION := "1.0.0"       # optional

static func register(kit) -> void:                                  # required
	kit.template("heal", { ... })

static func starters() -> Array:                                    # optional
static func build_starter(id: String, cls: String) -> Variant:      # optional
static func actions(self_cls: String) -> Array:                     # optional
```

`register` receives a small object, `kit`. It has these members and nothing else:

| Member | What it does |
|---|---|
| `kit.template(id, t)` | Adds a node. `id` is your own name for it: letters, digits and `_`. `t` is the template, described below. |
| `kit.full_id(id)` | The id the node is stored under in graphs: `"<addon folder>:<id>"`. |
| `kit.addon` | Your addon's folder name. |
| `kit.kit_name` | `KIT_NAME`, or the folder name. |

## Node ids are namespaced

Inside your kit you write `kit.template("heal", ...)`. Schematic stores the node as `health:heal`, with
your addon's folder name, a colon, then your id. Two addons can both have a `heal` node and the two never
mix. A kit cannot replace one of Schematic's own nodes, or a node from another addon.

Graphs save the full id. **Do not rename a node id once people use it.** A graph that refers to an id that
no longer exists shows that node as a placeholder (see below).

## The template

A template is a dictionary. These are all the keys. Any other key is reported as a mistake.

| Key | Type | Meaning |
|---|---|---|
| `title` | text, **required** | The text on the node and in the action menu. |
| `cat` | text | The action-menu category. Use `\|` to nest: `"Health\|Advanced"`. Default: `KIT_NAME`. |
| `tip` | text | The tooltip. |
| `search` | text | Extra words the action menu search matches. |
| `ins` | list of input pins | See *Pins*. |
| `outs` | list of output pins | See *Pins*. |
| `lines` | list of text | The GDScript statements the node turns into. Not allowed on a pure node. |
| `exprs` | dictionary | For each output pin id, the GDScript expression that gives its value. Every output needs one. |
| `pure` | true/false | A value with no execution pins. Its expression is written wherever the value is used, each time it is used. |
| `latent` | true/false | The node waits (a line has `await`). Its execution output is labelled *Completed*. |
| `node` | true/false | The code uses something only a Node has (`get_tree()`, `$Child`, ...). Compiling it in a schematic that is not a Node is an error. |
| `always` | true/false | Write the node's expressions even when nothing reads its outputs. Use this when the expression does something, such as a call that changes state. |
| `for` | list of class names | Offer the node only in schematics of these classes or their subclasses, for example `["Node"]` or `["CharacterBody3D"]`. |
| `helper` | list | A helper function added once to every script that uses the node. See *Helpers*. |

These need `const KIT_API := 2`:

| Key | Type | Meaning |
|---|---|---|
| `exec_outs` | list of `[id, label]` | Execution outputs of your own, in place of the one `then`. See *Nodes with several ways on*. |
| `repeat` | dictionary | A group of pins the user can add to. See *Groups of pins*. |
| `beat` | true/false | The node starts a beat. See *Beats*. |
| `color` | text | The colour of the node's header, such as `"#7a4fc2"`. |
| `preview` | text | A line of text on the node, with `{pin_id}` for the value of an input: `"{who}: {text}"`. A wired input shows its label in brackets. |

A node that is not `pure` gets an execution input (`exec`) and an execution output (`then`) by itself.

### Pins

An input pin is `[id, label, type, default]`. An output pin is `[id, label, type]`. All four parts are text.

- **id**: a name (letters, digits, `_`, not starting with a digit), unique on the node. `exec`, `then` and
  `id` are taken.
- **label**: the text next to the pin. If it is empty, the id is used.
- **type**: one of
  - `"any"`: takes anything;
  - a built-in type: `bool`, `int`, `float`, `String`, `StringName`, `NodePath`, `Vector2`, `Vector2i`,
    `Vector3`, `Vector3i`, `Vector4`, `Vector4i`, `Color`, `Rect2`, `Rect2i`, `Transform2D`, `Transform3D`,
    `Basis`, `Quaternion`, `Plane`, `AABB`, `Projection`, `RID`, `Callable`, `Signal`, `Dictionary`,
    `Array`, and the `Packed...Array` types;
  - `Array[T]`, where `T` is any of these types except `any`;
  - a class: an engine class (`Node`, `Node3D`, `Resource`, ...) or a script's `class_name`.
- **default** (inputs only): a GDScript literal used when nothing is wired in, such as `"10"`, `"\"hello\""`
  or `"Vector3.UP"`. Write `"self"` for "this object". Leave it empty or out for no default.

From kit API 2 an input pin can have a fifth part that says how its value is edited:

- `"multiline"` (a `String` pin): a text of several lines. The node shows it wrapped, and a click opens a box to
  write in.
- `"row:<table>"` (a `StringName` or `String` pin): a list of the row names of a Schematic Data Table. A name the
  table does not have is an error on the node, and the list follows when the table is saved. `<table>` is one of
  - the table's path: `"row:res://data/cast.tres"`;
  - a project setting that holds the path: `"row:my_addon/cast_table"` (it has a `/` in it);
  - the id of an input pin of the same node where the table is chosen: `"row:table"`.

  While it is not known which table it is, the pin is an ordinary text field.

```gdscript
"ins": [["who", "Who", "StringName", "", "row:res://data/cast.tres"],
	["text", "Text", "String", "\"\"", "multiline"]],
```

### Placeholders in `lines` and `exprs`

`{pin_id}` is replaced by the GDScript of whatever is wired into that input: a variable name, an expression,
or the pin's default. `{id}` is replaced by the node's own number. Use it to give a local variable a name
that no other node uses, such as `var __hits_{id} := ...`.

Only input pins and `{id}` can be named. A placeholder that names anything else is reported. Braces that do
not hold a plain name stay as they are, so dictionary literals such as `{"key": {value}}` work.

Start a line with tab characters (`"\t"`) to indent it under the line before. That is how you write an `if`
or a `for` block.

For a node that is not pure, the lines run first, then each wired output gets its own variable, set to its
expression. An output expression can therefore read a variable that the lines declared.

### Nodes with several ways on

*Kit API 2.* `exec_outs` lists the execution outputs, and a line `@exec <id>` stands for what is wired to that
output. It is written there, as deep as the `@exec` is. Every output needs its `@exec`. If nothing is wired to
one, it is a `pass`.

```gdscript
kit.template("ask_mood", {
	"title": "Ask Mood",
	"exec_outs": [["good", "Good"], ["bad", "Bad"]],
	"outs": [["mood", "Mood", "int"]],
	"exprs": {"mood": "__mood_{id}"},
	"lines": ["var __mood_{id}: int = talk.mood()", "if __mood_{id} > 0:", "\t@exec good", "else:", "\t@exec bad"],
})
```

The node's outputs get their variables just before the first `@exec` of each branch, so what is wired there can
read them. The lines above it have run by then; the lines below it have not.

An `@exec` can be in a loop, and there can be lines after it. An `@exec` can't be in a `func` of its own.

### Groups of pins

*Kit API 2.* `repeat` is a group of pins the user can have more of, such as the options of a menu:

| Key | Meaning |
|---|---|
| `min` | How many there are at first, and at least. Default 1. |
| `label` | The text on the button that adds one, such as `"Add Option"`. Default "Add Pin". |
| `ins`, `exec_outs` | The pins of one item. Each id has `{i}` in it, the item's number from 0. A label can have `{i}`, or `{n}`, which counts from 1. |

A run of `lines` that start with `@each ` is written once for each item, with `{i}` filled in. Tabs before and
after the `@each` both count. `{i}` means nothing anywhere else.

```gdscript
kit.template("choice", {
	"title": "Choice",
	"latent": true,
	"repeat": {"min": 1, "label": "Add Option",
		"ins": [["text_{i}", "Option {n}", "String", "\"\"", "multiline"], ["if_{i}", "Show {n}", "bool", "true"]],
		"exec_outs": [["opt_{i}", "Option {n}"]]},
	"exec_outs": [["none", "No Options"]],
	"lines": [
		"var __opts_{id}: Array[Dictionary] = []",
		"@each if {if_{i}}:",
		"@each \t__opts_{id}.append({\"id\": {i}, \"text\": {text_{i}}})",
		"match await talk.choose(__opts_{id}):",
		"@each \t{i}:",
		"@each \t\t@exec opt_{i}",
		"\t_:",
		"\t\t@exec none",
	],
})
```

The two runs of `@each` lines are separate: first the `if` of every option, then the arm of every option. On the
node, the pins of the group come after the node's other inputs and before its other execution outputs. The user
adds an item with the button, and takes the last one away in the node's right-click menu.

### Beats

*Kit API 2.* A function with nodes that start a **beat** is written as a loop with one block for each beat, and a
wire to such a node is a jump to its block. That is what conversations need: wires can lead back to an earlier line,
many paths can meet, and none of it is written twice. Say `"beat": true` on a node that stops and waits for
something. It has to be `latent`.

In its lines, `{beat}` is the name of the beat, as text: the name the user gave it in the Details panel, or `n` and
the node's number. If the function has a `String` input called `start_beat`, it starts at the beat with that name,
which is how a saved conversation goes on. Save only names the user gave: the numbers change when a node is made again.

```gdscript
"beat": true, "latent": true,
"lines": ["await talk.say({beat}, {who}, {text})"],
```

Beats work in functions, not in event graphs. A beat can't be reached from inside a loop, or from an `@exec` that has
more of its node's lines after it: those would have to finish first. Schematic says so on the node.

### Helpers

Some nodes need a function of their own. `helper` is
`[name, "func name(args) -> Type:", [[indent, "line"], ...]]`. The function is added once to each script
that uses the node, however many of those nodes it has. Indent 1 is the function body.

Start the name with your addon's name, for example `health_clamp`. Names that start with `__sc_` belong to
Schematic. If two nodes have helpers with the same name but different bodies, the second node is skipped.

```gdscript
"helper": ["health_percent", "func health_percent(node: Node) -> float:", [
	[1, "return 100.0 * node.hp / maxf(node.max_hp, 1)"]]],
"exprs": {"ret": "health_percent({target})"},
```

## A worked example: a health addon

The addon `res://addons/health/` has one script, `health.gd`:

```gdscript
extends Node

signal died

@export var max_hp := 100
var hp := 100

func heal(amount: int) -> void:
	hp = mini(hp + amount, max_hp)

func damage(amount: int) -> void:
	if hp <= 0:
		return
	hp = maxi(hp - amount, 0)
	if hp == 0:
		died.emit()
```

It ships `res://addons/health/schematic_kit.gd` with three nodes:

```gdscript
const KIT_API := 1
const KIT_NAME := "Health"
const KIT_VERSION := "1.0.0"


static func register(kit) -> void:
	# a node that runs a statement: calls a method of the health node
	kit.template("heal", {
		"title": "Heal",
		"cat": "Health",
		"tip": "Gives the target back some health points (never more than its maximum).",
		"search": "health hp restore cure",
		"ins": [["target", "Target", "Node", ""], ["amount", "Amount", "int", "10"]],
		"lines": ["{target}.heal({amount})"],
	})
	# a pure node: a value, written out where it is used
	kit.template("is_alive", {
		"title": "Is Alive",
		"cat": "Health",
		"pure": true,
		"search": "health hp dead living",
		"ins": [["target", "Target", "Node", ""]],
		"outs": [["ret", "Alive", "bool"]],
		"exprs": {"ret": "({target}.hp > 0)"},
	})
	# a latent node: waits for a signal, only in schematics that are nodes
	kit.template("wait_until_dead", {
		"title": "Wait Until Dead",
		"cat": "Health",
		"latent": true,
		"for": ["Node"],
		"search": "health died death await signal",
		"ins": [["target", "Target", "Node", ""]],
		"lines": ["if {target}.hp > 0:", "\tawait {target}.died"],
	})
```

A user builds a schematic with three functions. Each function takes a node `who`:

- **heal_twice**: Heal with Amount set to 5, then Heal with the default amount.
- **alive**: returns the value of Is Alive.
- **wait_dead**: a function marked as one that waits. Wait Until Dead, then *Set saw_death* to true.

Schematic writes this script:

```gdscript
extends Node
var saw_death: bool = false
func heal_twice(who: Node) -> void:
	who.heal(5)
	who.heal(10)
	return
func alive(who: Node) -> bool:
	return (who.hp > 0)
func wait_dead(who: Node) -> void:
	if who.hp > 0:
		await who.died
	saw_death = true
	return
```

(The first line of a generated file is a `# @schematic` comment. The graph itself is saved at the end of the
file as comment lines. Both are left out here.)

- **Heal**: `{target}` became `who` (the wire from the function's input) and `{amount}` became `5`. The
  second Heal has nothing wired into Amount, so it used the default, `10`.
- **Is Alive** has no execution pins. Its expression went straight into the `return`.
- **Wait Until Dead** became the `if` and the indented `await`. The node after it runs when the signal
  comes.

In an event graph, with `target` an exported variable, the same nodes give:

```gdscript
func _ready() -> void:
	target.heal(10)
	alive = (target.hp > 0)
	if target.hp > 0:
		await target.died
```

The example is a real test: `tests/fake_kit/health/` in the Schematic repository is this addon, and
`tests/test_public_kit.gd` builds this graph, compiles it, runs the script and checks the results.

## Starters and actions (optional)

**Starters** are ready-made schematics offered in Schematic's *New Schematic* dialog.

```gdscript
static func starters() -> Array:
	return [{"id": "regen", "name": "Regenerating Health (Health kit)", "parent": "Node",
		"file": "Regen", "desc": "Heals its parent a little every second."}]

static func build_starter(id: String, _cls: String) -> Variant:
	if id == "regen":
		return "extends Node\n\n@export var per_second := 5\n\nfunc _process(delta: float) -> void:\n\tget_parent().heal(int(per_second * delta))\n"
	return ""
```

A starter has `id`, `name` and `parent` (required), and `desc` and `file` (the suggested file name,
optional). Its id is namespaced like node ids. `build_starter` returns GDScript source, and Schematic turns
it into nodes. `cls` is the class name the user chose, or `""`.

**Actions** are extra entries in the action menu that depend on the schematic being edited, or on what is in
the project. `self_cls` is the class of the schematic.

```gdscript
static func actions(self_cls: String) -> Array:
	return [{"value": "100", "type": "int", "title": "Full Health", "cat": "Health",
		"tip": "The health a new health node starts with."}]
```

Each entry is one of:

- `{"value": "<GDScript expression>", "type": ..., "title": ..., "cat": ..., "tip": ..., "search": ...}`: a
  value node;
- `{"template": {...}}`: a node made for one thing in the project, such as one particular data file. The
  template is written into the graph itself, so it does not need an id.

To offer a node only in some classes, `for` in its template is usually simpler than `actions`.

## Working with the editor

An addon that has an editor plugin of its own can talk to the Schematic editor, for instance to add a button that
tries out the Schematic on screen:

```gdscript
const API_PATH := "res://addons/schematic/editor/sc_editor_api.gd"
var api: RefCounted
var button := 0

func _enter_tree() -> void:
	if ResourceLoader.exists(API_PATH):
		api = load(API_PATH).get_api()
		button = api.add_toolbar_button("Preview", "Play", "Try this dialogue", _preview)

func _exit_tree() -> void:
	if api:
		api.remove_toolbar_button(button)
```

The object is there whether or not Schematic is switched on, so it does not matter which plugin starts first.

| Member | What it does |
|---|---|
| `is_on()` | Whether the Schematic plugin is on. While it is off, everything below gives `""`, nothing or `false`. |
| `open_path()` | The path of the Schematic on screen, or `""`. |
| `open_graph()` | The name of the graph on screen. |
| `selected_nodes()` | The ids of the selected nodes in that graph. |
| `open(path)` | Opens a Schematic and shows the editor. `false` when the file is not one. |
| `save()` | Compiles and saves the Schematic on screen. `false` when it has errors or was not written. |
| `add_toolbar_button(text, icon, tooltip, on_press)` | Adds a button and gives its id. `icon` is a texture or the name of an editor icon. While Schematic is off the button waits. |
| `remove_toolbar_button(id)` | Takes it away. |
| signal `on_changed(on)` | Schematic was switched on or off. |
| signal `open_changed(path)` | Another Schematic is on screen. |
| signal `edited(path)` | A graph was changed, or a change undone. It may not be saved yet. |
| `VERSION` | Goes up when something is added. |

## When something is wrong

Schematic checks everything a kit gives it. Each problem is reported **once**, as a warning in Godot's
Output panel, like this:

    Schematic kit 'health' (res://addons/health/schematic_kit.gd), node 'heal': pin 'amount': unknown type 'Intt' (...); that node is skipped, the kit's other nodes are loaded

A message names the addon, the file, the node and the problem, and says what was skipped. The same list is in
the Schematic editor: **File > Kits...** shows every kit it found, how many nodes each added, whether it is
active (and why not, if it is not), and each kit's problems under it. **Reload Kits** in that window loads all
kits again.

| Problem | What happens |
|---|---|
| unknown key, missing `title`, a pin with no id or an unknown type, a placeholder naming no input pin, an output with no expression, a pure node with `lines`, a latent node with no `await`, an execution output with no `@exec`, `{i}` outside an `@each` line, a key that needs kit API 2 in a kit that says 1 | that node is skipped; the rest of the kit loads |
| no `KIT_API`, or not a whole number | the kit is skipped |
| `KIT_API` newer than this Schematic understands | the kit is skipped; the message says which kit API it needs and which Schematic version is installed |
| the script has a parse error | the kit is skipped; Godot prints the error with its line; fixing and saving the file loads it |
| `register` stops with an error | Godot prints the error; the nodes added before it are kept; other kits are not affected |

## When your addon is missing

A user might open a graph that uses your nodes in a project where your addon is not installed or not
enabled. Each of those nodes shows as a red placeholder titled *(missing)*. It keeps all its wires, and
compiling reports that the addon is missing. When the addon comes back, the nodes are normal nodes again,
with the same wires and the same code.

## Testing your kit

1. Put the addon and Schematic in a project. Open the Schematic editor, right-click the graph and search for
   your node's title or search words.
2. Open **File > Kits...** in the Schematic editor (or watch the Output panel for messages that start with
   `Schematic kit`). Your kit should be listed as active, with the number of nodes you expect and no problems.
3. Look at the *Generated Code* tab to see what your nodes write.
4. For an automated test, follow `tests/test_public_kit.gd` in the Schematic repository (or, for what kit API 2
   adds, `tests/test_kit_v2.gd` with the kit in `tests/fake_kit_v2/`). It points the kit
   scan at a folder (`Kits.set_kit_roots`), loads the kits (`R.reload_kits()`), builds a graph with
   `sc_model.gd`, compiles it with `sc_compiler.gd`, loads the generated script and calls it.

## Stability

`KIT_API` is the version of this contract: the file name, the constants, the four functions, the `kit`
object, the template keys, the pin format and the placeholder syntax. Schematic loads every kit written for
its kit API or an older one. If the contract ever changes in a way old kits could not handle, `KIT_API` goes
up, and older Schematic versions skip the new kits with a clear message. A kit never changes the code of
graphs that do not use its nodes.

| Kit API | New |
|---|---|
| 1 | |
| 2 | `exec_outs`, `repeat`, `beat`, `color`, `preview`, `@exec` and `@each` in `lines`, and the fifth part of an input pin |

A kit that says 1 works as it always did, and gives the same code. Say 2 only when you use something from it:
versions of Schematic that know only kit API 1 skip a kit that says 2.

The members listed under *Working with the editor* stay as well. Only what this page describes is covered. Other parts of Schematic's source can change in any release.

## Security

A kit script is code from an addon the user installed. It runs in the editor like any other addon code,
with the same access.
