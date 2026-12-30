# Schematic reference

The exact behaviour of Schematic, for looking things up. To learn it, start with the
[README](../README.md) and the [wiki](https://github.com/Framedworld/schematic-for-godot/wiki).

- [Updating and removing](#updating-and-removing)
- [The editor](#the-editor)
- [How nodes behave](#how-nodes-behave)
- [Libraries and macros](#libraries-and-macros)
- [Conversations](#conversations)
- [Interfaces](#interfaces)
- [Data Assets and Data Tables](#data-assets-and-data-tables)
- [Converting GDScript](#converting-gdscript)
- [Code changed outside the editor](#code-changed-outside-the-editor)
- [Turning repeated nodes into macros](#turning-repeated-nodes-into-macros)
- [Debugging](#debugging)

## Updating and removing

To update, replace the `addons/schematic` folder. Then open each Schematic you want to debug and save it once, because
breakpoints follow the line numbers of the saved script.

| Coming from | Also do this |
|---|---|
| 0.5.0 or earlier | Save each Schematic that has a Timeline once, to get the Timeline fixes of 0.6.0. |
| 0.3.3 or earlier | The class `DataTable` is now `SchematicDataTable`. Save each Schematic that uses it once, and change the name in scripts you wrote by hand. Table files open as before. |

To remove Schematic, disable the plugin and delete the folder. Your Schematics keep running. If you use Data Tables, keep
`addons/schematic/runtime/data_table.gd`.

## The editor

### Shortcuts

| Do this | To |
|---|---|
| Right-click the graph, or **Tab** | Open the action menu |
| Drag off a pin | Open the action menu with only what fits; the new node is wired for you |
| Right-drag or middle-drag | Move around the graph |
| **F7** or **Ctrl+S** | Compile and save |
| **F9** | Toggle a breakpoint on the selected node |
| **F10**, **F11**, **Alt+F11** | While paused: Step Over, Step Into, Step Out |
| **C** | Put a comment box around the selection |
| **Ctrl-drag**, **Alt-drag** a variable | Add a Get node, a Set node |
| **Alt+Up**, **Alt+Down** in Members | Move the member up or down |

Hold a key and click the graph to add a node: **B** Branch, **S** Sequence, **D** Delay, **F** For Each Loop, **G** Gate,
**O** Do Once, **N** Do N, **M** MultiGate, **P** Event Ready.

### Generated Code

The tab shows the script live, and it is linked to the graph:

- Select nodes to highlight their lines: strongly for lines a node wrote, softly for lines it feeds a value into.
- Click a line to select the node that wrote it. If no node wrote it, a note under the code says what it is.
- Click in the gutter to set a breakpoint on that line's node.
- While the game is paused, the tab shows the code the game is running, even if the graph has changed since.

### Floating window

**Make Floating**, at the right end of the toolbar, moves the editor to its own window. Press it again or close the window to
dock it. Its place is remembered for each project. The button is off when Godot runs in single-window mode.

## How nodes behave

- **Pure nodes** have no white pins. They are worked out again for each node that reads them. The results of other nodes are
  kept in local variables.
- **Sequence** does not wait for a Delay on an earlier output.
- **Delay** ignores new runs while it waits. **Retriggerable Delay** starts over.
- **Do Once, Do N, Flip Flop and Gate** keep their state for each node and each instance.
- **Nodes that wait** can't be used in functions. Say and Choice are the exception.
- **Event dispatchers** are Godot signals. Custom events and functions are methods.
- **`String + number`** joins them, and `%` works on floats.
- **Rotations** are in degrees on nodes with Unreal names. Nodes in radians say so.

### Settings that follow Unreal

A node you place does what the Unreal node of that name does. Each of these is a checkbox in Details. Graphs saved before 0.7.0
and converted scripts keep the behaviour they had.

| Node | Setting | What a new node does |
|---|---|---|
| Delay | Runs While Paused | Off: stands still while the game is paused |
| Spawn Scene | Add to the Scene | On: adds to the running scene, not under the spawner |
| Set, for an array or dictionary | Copy the Contents | On: stores a copy |
| Is Valid | Being Destroyed Is Not Valid | On: false as soon as Destroy Node was called |
| Cast | Destroyed Object Fails | On: runs Cast Failed instead of stopping the game |
| InputAction | Once per Press | On: one press for each squeeze of a trigger |
| A rigid body's hit event | Turn On Contact Monitor | On: turns on what Godot needs to report hits |
| Print String | Print to Screen | On: also shows on the game window, except in a release export |

## Libraries and macros

Set **Class Settings > Schematic Type** to make a library, or choose one when you create the Schematic.

| Type | What it does |
|---|---|
| **Function Library** | Every function is static and appears in all Schematics. It needs a Class Name. |
| **Macro Library** | Its macros appear in all Schematics. |

A macro is written out in each graph that uses it. It can have several white inputs and outputs and can contain nodes that wait.
Each use keeps its own Do Once, Flip Flop and Delay state.

## Conversations

**Say** shows a line and waits until it has been read. **Choice** offers options and goes on from the one picked. They compile
to code you could have written, and code like it converts back to the same nodes:

```gdscript
func talk() -> void:
	await dialogue_box().say("Alice", "I need some coffee.")
	match await dialogue_box().choose(["Here you go!", "I drank it" if honest else ""]):
		0:
			await dialogue_box().say("Alice", "Thank you!")
		1:
			await dialogue_box().say("Alice", "Shame.")
		_:
			return
	await dialogue_box().say("Alice", "Bye!")
```

**The box.** The nodes use the first node in the group `dialogue_box`. There has to be one in the scene. The **Dialogue Box**
starter is one: attach it to a PanelContainer in a CanvasLayer. Your own needs two functions:

- `say(who, text)` returns when the line has been read.
- `choose(options)` returns the number of the option picked, counted from 0, or -1 for none. An empty text is an option to
  leave out.

A Schematic with its own function called `dialogue_box` uses that to find the box.

**The code.** Where branches meet again, what follows is written once. A wire back to an earlier node becomes a `while` loop.

**Starting in the middle.** Give a node a **Beat Name** in Details and the function a `String` input called `start_beat`. The
function starts at the beat with that name.

A function with a Beat Name, or with wires that cross in a way blocks of code can't express, is written as a loop with a
`match`. It can then be edited only in the graph.

**Waiting.** A call of a function that has a conversation in it waits until it is over. **Wait Until Done** in Details turns that
off.

## Interfaces

An interface is a list of functions that different Schematics agree to have.

1. Create a **Schematic Interface**, add functions in Members and set their inputs and outputs in Details.
2. In a Schematic that should answer, use **Class Settings > Interfaces > Add Interface** and fill in the functions.
3. Call them with the nodes under **Interface Messages**.

| Case | What happens |
|---|---|
| You delete a function of the interface | An empty one that returns default values is written |
| Its inputs or outputs differ from the interface | Compile error |
| A custom event has the function's name | It counts as the function |
| A Message node's target lacks the function | Nothing runs, and the outputs keep their default values |

**Does Implement Interface** is true when the target has every function. GDScript has no interfaces, so a hand-written script with
those functions counts too, and no pin or variable can have an interface as its type.

## Data Assets and Data Tables

A **Data Asset** is a structure of fields, like an Unreal struct. Graphs get Make and Break nodes for it. A **Data Table** is a file
of named rows of one structure, edited as a grid, with CSV import and export.

- Create a table with **Create New > Data Table...** in the FileSystem dock, or **Project > Tools > New Data Table...**.
- Double-click a table to open it in a tab beside your Schematics.
- Drag the file into a graph for a **Get Data Table Row** node.

An exported game needs `addons/schematic/runtime/data_table.gd` if it uses tables. `demo/data` has a sample.

## Converting GDScript

**One script:** right-click a `.gd` file in the FileSystem dock, or a node with a script in the Scene dock, and pick
**Convert to Schematic...**.

**A project:** run this, let Godot import the project, then run it again. The second run can use the classes the first one
registered.

```
godot --headless --path <project> res://addons/schematic/tools/convert_project.tscn -- --only=scripts,scenes
```

| Option | What it does |
|---|---|
| `--dry` | Only prints the report |
| `--only=scripts,scenes` | Converts only these folders |
| `--list=res://convert_list.txt` | Converts the scripts a file names, one `res://` path a line. `#` starts a comment. With `--only`, both are converted |
| `--skip=scripts/tests` | Never converts these folders |
| `--not-extending=BTAction,Limbo*,res://addons/` | Never converts a script with one of these parents at any depth: a class, a class name that begins so, or a script in a folder |
| `--options=res://convert.options` | Reads options from a file, one a line |
| `--again` | Converts from the kept original again, **replacing changes made in the graph** |
| `--drop-originals` | Deletes the kept originals when done |
| `--no-autoload-names` | Doesn't give an autoload's script the class name `SC_<AutoloadName>` |
| `--no-reuse` | Doesn't [turn repeated nodes into macros](#turning-repeated-nodes-into-macros) |
| `--library=res://shared_macros.gd` | Where macros used by several files go |
| `--quiet` | One line per script |

**Originals.** The source is kept as `<name>.gd.orig`. An older `.orig` is moved to `.orig.1`, never overwritten. A Schematic you
have saved from the editor since it was converted is not converted again unless you pass `--again`.

### What is kept

- Signatures, signals, exports and constants. What was untyped stays untyped, and `:=` stays `:=`.
- Comments and the blank lines inside functions. Comments show as bubbles on the nodes.
- Names of parameters, locals and loop variables. One gets a suffix only when two would clash.
- `elif`, line endings, and `extends "res://base.gd"`.
- Brackets: a value written without them comes back without them wherever it means the same.

### What GDScript becomes

| GDScript | In the graph |
|---|---|
| `a and f()`, `g(x, f())` | A call node marked **runs in place**, with no white pins |
| `await f()` | The call node, marked **waits for it** |
| `await signal` | **Wait For** |
| `await get_tree().create_timer(1).timeout` | **Wait** |
| A member of a value whose type is not known | **Get / Set / Call (by name)** |
| `match` | **Switch**, with small nodes for the names an arm binds |
| `if x.has_method(m): x.call(m)` | **Call If Present** |
| `is` and `as` on built-in types | **Is** and **As** |
| `v.x = 1` on a vector | A Set node for that member |
| A lambda | A function of the Schematic, or a **Lambda** node when it is handed to `connect`. It is written back as a lambda |
| `a() and b()` as a statement | A **Branch** |

### What stays as code

These become **GDScript Code** nodes, which run as written:

- a loop over a float or a vector;
- a new value given to a loop variable;
- a call to `_input()` or another engine event by hand;
- extra arguments passed to a `...rest` parameter;
- lines the parser does not understand.

### How it is checked

- Kenney's 3D platformer starter kit converts with all 110 lines as nodes. With the same input, the original and the converted
  game render the same 560 frames, to the pixel ([video](video/schematic_convert.mp4)).
- The converter is run over 14 projects: 5,284 scripts and 694,792 lines of statements, 98.1% of them nodes. Wherever the original
  loads, the converted script loads too, with the same functions, variables, signals and constants.

## Code changed outside the editor

Schematic saves from the graph. If the code was changed by hand, by a merge or by another tool, a bar above the graph shows the
lines that differ, and nothing is overwritten until you choose.

**Re-import Code** brings the change into the graph:

- A preview says first what will be rebuilt, added or removed.
- Only the functions and events that changed are rebuilt. Inside them, only the lines you edited get new nodes.
- Everything else keeps its place and its breakpoints, and comments are kept.
- It is one step you can undo.
- A change that can't be brought in is refused with the reason and the line, and nothing is altered.

For a whole project:

```
godot --headless --path <project> res://addons/schematic/tools/reimport_project.tscn
```

A file it can't bring in is left as it is and named with the reason. It takes `--only`, `--list` and `--options` like the converter.

`-- --check` writes nothing and exits with 1 when any Schematic's code differs from its graph, for a test run or a commit hook.

## Turning repeated nodes into macros

After converting, groups of nodes that repeat become macros. To do this for Schematics you already have:

```
godot --headless --path <project> res://addons/schematic/tools/reuse_project.tscn -- --only=scripts,scenes
```

| Option | What it does |
|---|---|
| `--dry` | Only reports |
| `--only=scripts,scenes` | Looks only in these folders |
| `--library=res://shared_macros.gd` | Where macros used by several files go. A file there that this tool did not make is never written over |

- **The generated code stays the same.** A Schematic is changed only if its script comes out the same afterwards; at most, a numbered
  loop variable gets another number.
- **What differs between the places** becomes an input pin.
- **A group has to save at least 8 nodes** over all its uses, with at most 6 input pins and 2 value outputs.
- **Never grouped:** Return, Break, Continue, GDScript Code and nodes that keep state, such as Do Once and Delay.
- **Running it again is safe.** It may find a few more groups.

## Debugging

Put a breakpoint on a node with **F9**. When the game stops there, the editor shows:

- the node it stopped at, and the value on every wired input pin of that function;
- the **Call Stack**: click a function to see its graph and values, or double-click a hand-written script to open it;
- **Watches**: type a variable or an expression, or right-click a node and pick **Watch This Value**. The locals and variables of the
  selected function are listed under it.

The step buttons move one node at a time. When an error stops the game, the panel also says it in Unreal's words, such as *Accessed
None*.

**How it works.** Breakpoints add nothing to your scripts. At the first stop the editor asks the game, through Godot's Evaluate
request, to load `addons/schematic/runtime/sc_debug_probe.gd`, which then answers its questions. Expressions can't change anything:
watching `queue_free()` shows no value instead of running it.

**Show Flow and Values**, in Class Settings, lights up the wires the game follows and shows the last value on each wired input pin.
It adds trace calls to that Schematic's code, so turn it off before you ship. Exporting a release warns about each file that has it
on. Values that can't be read twice safely, such as a random number, are not shown, and static functions are not traced.

### Limits

- Each stop leaves one line in the Evaluator tab of Godot's Debugger panel. It is cleared at the next run.
- If the first stop is in a static function, the lists stay empty until a later stop. Stepping still works.
- A pin shows no value when it needs GDScript that Godot's Expression class can't read (`a if c else b`, `as`, `$Node`) or a call
  that could change something.
- The step buttons in Godot's own Debugger panel step lines of code, not nodes.
- After Step Out from `_process` or `_ready`, the game runs on and may not stop again. Use Step Over there.
