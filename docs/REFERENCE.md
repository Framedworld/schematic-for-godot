# Schematic reference

How Schematic behaves in detail. New here? Start with the [README](../README.md) or the
[wiki](https://github.com/Framedworld/schematic-for-godot/wiki).

- [Updating and removing](#updating-and-removing)
- [Using it](#using-it)
- [Editor](#editor)
- [Semantics that match Blueprints](#semantics-that-match-blueprints)
- [Code changed outside the editor](#code-changed-outside-the-editor)
- [How the converter is checked](#how-the-converter-is-checked)
- [Interfaces](#interfaces)
- [Debugging](#debugging)

## Updating and removing

To update, replace the `addons/schematic` folder with the new one, then open each Schematic you want to debug
and save it once (breakpoints follow the line numbers of the saved script).

Coming from 0.5.0 or earlier: a Schematic with a Timeline keeps the code it was saved with. Save it once to get the
Timeline fixes of 0.6.0 (event keys that fire once, a Timeline that can be started again safely).

Coming from 0.3.3 or earlier: the Data Table class is now called `SchematicDataTable` (it was `DataTable`, a name
your project may want for itself). Table files open as before. A Schematic that names the class is marked as
changed when you open it: save it once. In scripts you wrote by hand, change `DataTable` to `SchematicDataTable`.

To remove it, disable the plugin and delete the folder. Your Schematics stay ordinary `.gd` scripts that run
without it; only `addons/schematic/runtime/data_table.gd` is needed at run time, and only if you use Data Tables.

## Using it

1. Open this repository as a project (the plugin is already enabled), or copy `addons/schematic` into your project
   and enable it in Project Settings > Plugins.
2. A **Schematic** tab appears next to 2D / 3D / Script.
3. Create one: **New Schematic** in the toolbar, FileSystem right-click > Create New > **Schematic Class...**,
   or Scene tree right-click > **Attach New Schematic...**. Pick a starter (or Empty and a parent class), pick a file name.
   Starters are ready-wired graphs: Top-Down / Platformer / 3D Character, Pickup, Trigger Volume, Projectile, Spawner,
   Health Component, Game State, Score HUD and Dialogue Box. They work alone and together (characters join the `player` group,
   the Game State joins `game_state`); pickups and triggers need a CollisionShape child, the Spawner a scene.
4. Double-clicking a Schematic `.gd` in the FileSystem opens it in the graph editor.
5. `demo/demo.tscn` + `demo/SC_Demo.gd` is a working example (press Space while it runs).
6. `demo/arcade/arcade.tscn` is the coin-collecting game from the video: five starters (character, pickup, spawner,
   game state, score HUD) drive the game, and five more Schematics in `demo/arcade/art` draw the ship, the pickups, the
   docks, the score panel and fit the camera. No script in it is written by hand. Arrow keys to fly.
7. `demo/game/main.tscn` is a smaller game built node by node in a test (player, coins, HUD): arrow keys to move.
8. `demo/machine/machine.tscn` is a chain reaction in 3D: a marble, a trapdoor, a launcher, dominoes, and a cannon
   that knocks a tower down. One schematic on the scene's root runs all of it, one frame of the graph per part.
   Open `SC_Machine.gd`, turn on Show Flow and Values, and play the scene to watch each part light up as it runs
   ([video](video/schematic_machine.mp4)).
9. `demo/dialogue/cafe.tscn` is a short talk made with Say and Choice ([picture](images/dialogue_demo.png)): the
   answers meet again in one last line, and one of them is only offered the second time you talk. Keyboard or mouse.

## Editor

| Unreal | Here |
|---|---|
| Right-click graph / Tab | Action menu (search, categories, Context Sensitive toggle) |
| Right-drag / middle-drag | Move around the graph |
| Play | The play button in the Schematic toolbar compiles, saves the scene and plays it |
| Drag off a pin | Context-filtered action menu; new node is auto-wired |
| My Blueprint | **Members** lists graphs, Functions (+ Override), Variables, Constants, Event Dispatchers, Local Variables. Drag a row to another place in its section, or use Move Up / Move Down (Alt+Up / Alt+Down), to change the order |
| Graph tabs | A schematic opens with its event graph; double-click a function in Members to give it a tab. Close tabs you are done with (middle-click works too), drag them to reorder them |
| Components | **Scene nodes** lists the nodes under the schematic's node: drag in for a reference, right-click for signal events |
| Details | Variable / function / node / class settings |
| Compile | Compile button, F7, or Ctrl+S (also runs before Play). Errors appear on nodes and in Compiler Results |
| B / S / D / F / G / O / N / M / P + click | Branch / Sequence / Delay / ForEach / Gate / DoOnce / DoN / MultiGate / Event Ready (BeginPlay) |
| C | Comment box around selection |
| F9 | Toggle a breakpoint on the selected node; the game pauses on that node and the graph jumps to it |
| F10 / F11 / Alt+F11 while paused | Step Over / Step Into / Step Out, one node at a time |
| Ctrl-drag / Alt-drag variable | Get / Set |
| Eye beside a variable | Toggles Instance Editable |
| Typing an Unreal name (BeginPlay, GetActorLocation...) | Finds the Godot node; the row shows the Unreal name it matched |
| Watch values | Class Settings > Show Flow and Values: wired input pins show their last value while the game runs. A value is shown only where reading it a second time changes nothing (not a random number, not a call that runs in place); static functions are not traced. Turn it off before shipping: exporting a release warns about each file that still has it on |
| Animated wires | With Show Flow and Values on, dots run along each exec wire the game follows; a node step at a breakpoint animates the wire it took |
| Drag from Scene dock or FileSystem | Node reference / preloaded resource |

The button at the right end of the toolbar (**Make Floating**) opens the Schematic editor in its own window, so the
graph can sit on a second monitor while the 2D or 3D view stays in the main one. Close the window, or press the
button again, to dock it back. Where the window was, and that it was floating, is remembered per project. The
button is off when Godot runs in single-window mode.

The **Generated Code** tab shows the GDScript live, and the two sides are linked. Select nodes and their lines are
highlighted: strongly for the lines a node wrote, softly for the lines it only feeds a value into. Click a line and
the node that wrote it is selected and centred, in whichever function it is; the nodes feeding that line get an
outline. A line no node wrote (a declaration, a helper) says what it is under the code. While the game is stopped
at a breakpoint the line it stopped on is marked and followed step by step, and the tab shows the code the game is
running even if the graph has changed since. A click in the code's gutter sets a breakpoint on the node that wrote
that line.

## Semantics that match Blueprints

- Pure nodes (no exec pins) are re-evaluated by each consumer; impure outputs are cached in locals.
- `Sequence` does not wait for latent work started by an earlier pin.
- `Delay` ignores re-triggers while pending; `Retriggerable Delay` restarts.
- `Do Once`, `Do N`, `Flip Flop`, `Gate` keep state per instance and per node.
- Nodes placed in the editor do what the Unreal node of that name does, in plain GDScript that needs no addon: `Delay`
  stands still while the game is paused, `Spawn Scene` adds to the running scene instead of under the spawner, `Set` copies
  an array or dictionary, `Is Valid` is false as soon as `Destroy Node` was called, casting something destroyed runs
  `Cast Failed`, an `InputAction` counts one press per squeeze of a trigger, and a rigid body's hit event turns on its
  contact monitor. Each is a checkbox in Details. Graphs saved before, and converted scripts, keep the behaviour they had.
- What Unreal has one node for and Godot a few lines is one node here too, under its Unreal name: line and sphere traces
  with Break Hit Result, Draw Debug Line / Sphere, Apply Damage and Event AnyDamage, Play Sound and Spawn Effect at
  Location, Save / Load Game, Set Input Mode, Play Camera Shake, Set View Target with Blend, Set Life Span, Sin (Degrees)
  and more (`core/sc_unreal.gd`). They are written into your script as plain GDScript.
- `String + number` joins them, and `%` works on floats. Rotations come in degrees under their Unreal names; the ones in
  radians say so.
- An error that stops the game is also said in Unreal's words in the debug panel (*Accessed None*, *Index out of range*).
- Latent nodes are rejected inside function graphs.
- **Data**: a Schematic of type **Data Asset** (New Schematic > Data Asset, or Class Settings > Schematic Type) is a
  structure of fields, like an Unreal struct; graphs get Make and Break nodes for it. A **Data Table** (FileSystem >
  Create New > Data Table, or Project > Tools > New Data Table) is a file of named rows of one structure. Double-click it
  to edit it as a grid in a tab beside your schematics (File > Open and the Get Data Table Row node open it too), with
  the selected row's full editor beside it; CSV import and export are in its toolbar. In a
  graph, drag the table file in to get a **Get Data Table Row** node, or use the Data Table nodes (Get Rows, Find Rows...).
  `demo/data` has a sample. Tables need `addons/schematic/runtime/data_table.gd` in the exported game.
- **Convert an existing script**: right-click a `.gd` in the FileSystem dock (or a node with a script in the Scene dock)
  > **Convert to Schematic...**. Statements become nodes and the result behaves like the source. The original is kept
  as `<name>.gd.orig` (an `.orig` already there from an earlier version of the script is moved to `.orig.1`, never
  overwritten). A whole project converts with
  `godot --headless --path <project> res://addons/schematic/tools/convert_project.tscn -- --only=scripts,scenes`
  (run it, import, run it again; `--only` keeps it to the folders named, so a project's own tests and tools stay scripts).
  To convert part of a project and leave the rest as GDScript, say which part:
  - `--list=res://convert_list.txt` converts the scripts a text file names, one `res://` path a line (`#` starts a
    comment); with `--only`, both are converted;
  - `--skip=scripts/tests,scripts/tools` never converts the scripts in those folders;
  - `--not-extending=BTAction,Limbo*,res://addons/` never converts a script whose parent, at any depth, is one of
    those: a class, every class whose name begins so, or any script in a folder. It keeps scripts that plug into
    another addon as that addon expects them;
  - `--options=res://convert.options` reads options from a file, one a line, so a project keeps its scope in one place.

  A Schematic that was saved from the editor since it was converted is not converted again from its kept original
  (that would write over what was changed in its graph); `--again` converts it anyway. `--drop-originals` removes the
  kept originals when the run is done, for a project whose history is in version control.
  An autoload is called with typed nodes whether or not its script has a class name. The converter gives the script of
  an autoload it converts the class name `SC_<AutoloadName>` if it has none; `--no-autoload-names` leaves it without.
- **Code edited outside the editor**: a Schematic's code can be edited as text, by hand, by a merge or by another
  tool. The editor notices and offers **Re-import Code** for the file that is open. For a whole project,
  `godot --headless --path <project> res://addons/schematic/tools/reimport_project.tscn` brings every such edit back
  into its graph and writes the files; a file it cannot bring in is left as it is and named with the reason.
  `-- --check` writes nothing and exits with 1 when any Schematic's code is not its graph's, which a test run or a
  commit hook can use. It takes `--only`, `--list` and `--options` like the converter.
  What GDScript can say and a plain Schematic could not is covered by node forms rather than code blocks:
  - a call that must run where its value is read (`a and f()`, `g(x, f())`, `f() if c else h()`) is a call node marked
    **runs in place**: it has no exec pins and is written into the line that reads it;
  - `await f()` is the call node marked **waits for it**; `await signal` is **Wait For**; the usual timer wait is **Wait**.
    A function that waits is marked as one, and its Sequence and loop nodes are the kind that wait for each step;
  - a value whose type is not known (an untyped variable, a helper script loaded by path) is read, set and called
    **by name** (*Get / Set / Call (by name)*), which is what the script does;
  - `match` is a **Switch**; `if x.has_method(m): x.call(m, ...)` is **Call If Present**; `is` / `as` on built-in types are
    **Is / As** nodes; `v.x = ...` on a vector held in a variable or property is a Set node for that member;
  - a lambda becomes a function of the schematic, with what it captured bound to the reference; handed to `connect`
    (or with optional parameters and captured values) it is a **Lambda** node, which makes a separate Callable each time.
    In the generated code it is written back as the lambda it was, in the place it stood, so calling it costs what it
    cost before;
  - comments are kept where they were written: above a statement, at the end of a line (an `elif` or `else:` line
    included), at the end of a block, above a function or a variable. They sit on the node as a bubble you can edit
    in the Details panel, and are written back into the code; blank lines inside a function are kept too;
  - an `elif` is written back as an `elif`, and a value written without brackets comes back without them wherever
    it means the same: a whole right-hand side or condition, an argument, an operator that binds tighter than the
    one around it (`a == b and c`, `x * 2 + y`). A graph made in the editor is written with every bracket, as before;
  - an event keeps the parameter names the script gave it (`func _process(dt)` stays `dt`, on the pin and in the code);
    its locals and every loop variable keep their names too (`var speed`, `for y in range(h)`), and get a suffix or
    a number only where two of them would otherwise clash;
  - a statement that is only an expression still runs what is in it: `a() and b()` is a Branch, `x() if c else y()` is
    a Branch with a call on each side;
  - a `match` arm that binds names (`[var a, var b]`, `{"hp": var hp}`, `var x when x > 3`) is a Switch case; the
    names it binds are read through small nodes that carry the name;
  - `len`, `range` as a value, `assert`, `ord`, `char`, `is_instance_of`, `type_exists` and `print_stack` have nodes
    of their own; a function of the script named like one of GDScript's (`log`, `range`) is called through `self`, as
    GDScript requires;
  - a parameter read far from where the event or function begins gets a small node with its name beside the reader,
    instead of a wire across the graph;
  - an execution wire that drops to a lower row (what follows an `if`, an `else`, a `match` case, the end of a loop)
    goes through a reroute node, so it runs down and then along the row instead of across the nodes in between.

  What still stays as a GDScript node: a loop over a float or a vector, a new value given to a loop variable, a call
  to `_input()` or another event by hand, a call that passes extra arguments to a `...rest` parameter, and lines the
  parser does not understand. A script that extends another by its path (`extends "res://base.gd"`) keeps doing so.
  Windows line endings are kept (a string that runs over several lines holds its file's line breaks).
- **Reuse**: groups of nodes that repeat, inside one Schematic or across a project's Schematics, become macros that
  every place then uses. `convert_project.tscn` does this after converting (`--no-reuse` skips it), and
  `godot --headless --path <project> res://addons/schematic/tools/reuse_project.tscn -- --only=scripts,scenes`
  does it for Schematics that exist already (`--dry` only reports). Macros used by more than one file go to a macro
  library, `res://shared_macros.gd` (`--library=` names another place); the rest stay in the file that uses them.
  What differs between the places (a number, a text, a variable, a value from outside) is an input pin; a local
  variable the group sets is a local of the macro, and each use says which of its own locals that is. A macro is
  expanded where it is used, so the generated scripts are unchanged and nothing is added at run time. The tool
  checks exactly that: a Schematic is only changed when the script generated from it afterwards is the script
  generated before (a loop variable that had to be numbered may get another number); otherwise it is put back.
  Never grouped: Return, Break, Continue, GDScript nodes and nodes that keep state (Do Once, Delay...). A group has
  to save at least 8 nodes over all its uses, with at most 6 input pins and 2 value outputs. A file at the
  library's path that reuse did not make is never written over. Running the tool again is safe; it may find a few
  more groups, since a macro node can itself be part of a group.
- Libraries: set Class Settings > Schematic Type to **Function Library** (every function becomes static and shows up in
  every schematic under Function Libraries; needs a Class Name) or **Macro Library** (its macros show up in every
  schematic under Macros). Both are also offered as starters by New Schematic.
- Macros (Members > MACROS) are expanded into each graph that uses them: several exec inputs/outputs,
  latent nodes allowed, and every use keeps its own Do Once / Flip Flop / Delay state.
- Timelines (action menu > Add Timeline...) have float / Vector2 / Vector3 / Color tracks edited in Details,
  with Play, Play from Start, Stop, Reverse, Reverse from End and Set New Time inputs, Update and Finished outputs,
  looping and auto play.
- Event Dispatchers are real Godot signals; custom events and functions are real methods.
- **Conversations**: **Say** shows a line and waits until it has been read, **Choice** offers options and goes on from
  the one picked (Add Option for more; an option whose Show is false is left out; Nothing Picked is for a player who
  walks away). They are written as the code a person would write, and code like it is read back as the same nodes:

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

  What shows them is yours: the first node in the group `dialogue_box`, with the functions `say(who, text)` and
  `choose(options)`, which returns the number of the option picked counted from 0, or -1 for none (an empty text is an
  option to leave out). The **Dialogue Box** starter is one: attach it to a PanelContainer in a CanvasLayer. There has
  to be one in the scene. A schematic with a function of its own called `dialogue_box` uses that to find the box.
  Where the branches of a Choice, Branch or Switch meet again, what follows is written once, after them; a wire back is
  a `while` loop. A Beat Name (Details) lets a function start at that node: give it a String input `start_beat`. A
  function with a Beat Name in it, or whose wires cross in a way blocks of code can't say, is written as a loop with a
  `match` instead, and is then edited in the graph only. A call of a function with a conversation in it waits until it
  is over (Wait Until Done in its Details).

## Code changed outside the editor

The graph is what Schematic saves from, so a change made to the code by hand (or by a pull, or another tool) is
not in the graph. Schematic notices: a bar above the graph says the file changed outside it, shows the differing
lines, and nothing writes over the file until you choose. **Re-import Code** brings the change into the graph:
only the functions and events that changed are rebuilt, everything else stays as it was down to where each node
sits, and it is one step you can undo. Inside a function that did change, the nodes of the lines you did not touch
stay where they are too, with their breakpoints; only the lines you edited get new nodes, placed beside them. A preview says first what will be rebuilt, added or removed. An edit that
cannot be brought in (a change to a line Schematic writes for its own use, code that does not parse) is refused
with the reason and the line, and nothing changes. Comments written by hand are kept.

## How the converter is checked

Right-click a `.gd` file and pick Convert to Schematic, or convert a whole project from the command line. The
original is kept beside it, and the converted script is declared the way the source was: what was untyped stays
untyped, `:=` stays `:=`, signatures, signals, exports and constants are the same, so every other script sees the
script it saw before.

Kenney's 3D platformer starter kit converts with all 110 lines as nodes. Rendered with the same input, the original
and the converted game are the same in all 560 frames, to the pixel. The converter is also run over every script of
14 projects (5,284 scripts, 694,792 lines of statements, 98.1% of them nodes): wherever the original
loads, the converted script loads too and offers the same functions, variables, signals and constants.

## Interfaces

A Schematic Interface is a list of functions that different schematics agree to have, so one schematic can
talk to another without knowing its class (a player that calls Interact on whatever it is looking at).

1. New Schematic Class > Schematic Interface. Add functions in Members and give each its inputs and outputs
   in the Details panel. An interface has no code.
2. In a schematic that should answer, Class Settings > Interfaces > Add Interface. The interface's functions
   are added to Members to fill in. One you delete is written as an empty function that returns default
   values; one whose inputs or outputs differ from the interface is a compile error. A custom event with the
   function's name also counts.
3. To call, use the nodes under Interface Messages in the action menu. A Message node calls the function if the
   target has it and does nothing otherwise (its outputs then keep their default values). Does Implement
   Interface is true when the target has every function of the interface.

A Message node compiles to what a person would write:

    if is_instance_valid(target) and target.has_method(&"interact"):
        target.interact(self)

GDScript has no interfaces, so "implements" means "has those functions". A hand-written script that defines
them counts as implementing the interface, and there is no interface type for pins or variables.

## Debugging

Set a breakpoint on a node with F9. When the game stops there, the Schematic editor shows:

- the node it stopped at, and on every wired input pin of that function the value it has now;
- Resume, Step Into, Step Over and Step Out in the toolbar. They move one node at a time: generated lines that
  belong to the same node, or to no node, are passed over;
- a Call Stack list (click a function to see its graph and values; double-click a hand-written script to open it);
- a Watches list: type a variable or an expression, or right-click a node and pick Watch This Value for one of
  its pins. The locals and variables of the selected function are listed under it.

How it works: nothing is added to the generated scripts. The first time the game stops, the editor asks it
(through Godot's own Evaluate request) to load `addons/schematic/runtime/sc_debug_probe.gd`, which then answers
the editor's questions over the debugger connection. Expressions are worked out with calls that cannot change
anything, so a watch such as `queue_free()` shows no value instead of running.

Schematic files have their own icon in the FileSystem dock. The plugin sets it on the dock's rows; nothing is
written into the scripts for it.

Limits:

- Each stop leaves one line in the Evaluator tab of Godot's Debugger panel (that request is the only way to
  learn which object a function is running on). The tab is cleared at the next run.
- The probe is loaded at the first stop inside a function that has a `self`. If the first stop of a run is in a
  static function (a function library), the lists stay empty until a later stop; stepping still works.
- A pin whose value needs GDScript that Godot's Expression class cannot read (`a if c else b`, `as`, `$Node`,
  a call that could change something) shows no value.
- The step buttons in Godot's own Debugger panel still step generated lines.
- Step Out from a function the engine calls itself (`_process`, `_ready`) lets the game run on; in one test on a
  large converted project it did not stop again. Use Step Over there.

**Print String** shows its text on the game window for a few seconds, as in Unreal, and in the Output panel. The code
for it is in the generated script, so it works without the plugin too, and a release export leaves the window alone.
Untick Print to Screen in Details to print to the Output panel only.
