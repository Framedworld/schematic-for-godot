# Blueprint features in Schematic

Which Unreal Blueprint features Schematic has, and what Godot uses where it works differently. For the words and node names, see
[Coming from Unreal](https://github.com/Framedworld/schematic-for-godot/wiki/Coming-from-Unreal).

- [What is missing](#what-is-missing)
- [Classes](#classes)
- [Graphs](#graphs)
- [Gameplay nodes](#gameplay-nodes)
- [Editor](#editor)
- [Debugging](#debugging)

## What is missing

| Unreal | Here |
|---|---|
| Animation Blueprint | Partly. Godot's AnimationTree is the state machine and blend editor, and nodes can drive it. No pose editing in the graph |
| Structs as values | Data Assets, which are passed by reference. [Needs an engine change](ENGINE_CASE.md) |
| Interface-typed pins | [Needs an engine change](ENGINE_CASE.md) |
| Set (the container) | Godot has none. Use a dictionary |
| Distribute and Straighten | Not yet. Align Left and Align Top are there |
| Debug-object picker, Simulation | No |
| For Loop With Break, For Each With Break | Use the Break Loop node |
| Swap, Do Once MultiInput | No |
| Set Fields in Struct, Get Class Defaults, class casts, bitmask literals, enum iteration, touch events | No |
| Crouch, Event Possessed, Execute Console Command | Godot has nothing they would stand for |

Replicated events have not been tested between two machines.

## Classes

| Unreal | Here |
|---|---|
| Blueprint class | A Schematic, which is a `.gd` script that extends any engine class |
| Child Blueprints, overrides, Call Parent | Yes. The parent can be any script with a `class_name` |
| Class Defaults | Yes, in the toolbar. Values for each instance are in Godot's Inspector |
| Components | Child nodes, listed in Scene nodes |
| Construction Script | Yes. It runs at ready, in the editor too, and when an Instance Editable variable changes |
| Interfaces | Yes, with Message nodes and Does Implement Interface |
| Enumerations | Yes, as a GDScript `enum` |
| Structs, Data Assets | Data Asset, with Make and Break nodes |
| Data Tables | Yes, with a grid editor and CSV import and export |
| Function and macro libraries | Yes |
| Data-only Blueprint | An inherited scene, or a Resource |
| Level Blueprint | A Schematic on the scene's root |
| Widget Blueprint | A scene of Control nodes with a Schematic on its root |
| Game Instance | An autoload |

## Graphs

| Unreal | Here |
|---|---|
| Events, custom events, input actions, key events | Yes |
| Functions, pure functions, local variables | Yes |
| Macros with several white inputs and outputs | Yes, with their own state for each use |
| Event dispatchers: Call, Bind, Unbind, Assign | Yes, as Godot signals |
| Instance Editable, Category, Description | Yes |
| Expose on Spawn | Yes |
| RepNotify | Notify On Change, which calls `on_<name>_changed` |
| Constants | Yes, in Members |
| Promote to Variable | Yes |
| Branch, Sequence, loops, Switch, Select, Gate, Do Once, Do N, Flip Flop, MultiGate | Yes |
| Wildcard math with Add Pin | Yes |
| Format Text, Math Expression | Yes |
| Delay, Retriggerable Delay, timers | Yes |
| Timelines | Yes: float, vector, colour and event tracks. Only float tracks have a curve editor |
| Cast, pure cast, Is Valid | Yes |
| Split Struct Pin | Yes, for vectors, colours and quaternions |
| Collapse Nodes, Expand Node | Collapse to Macro or Collapse to Function |
| Wires that loop back | Yes, except across a branch that contains a node that waits |
| Replicated events | Yes, as Godot `@rpc` |
| Replicated variables | Godot's MultiplayerSynchronizer |

## Gameplay nodes

| Unreal | Here |
|---|---|
| Spawn Actor, Destroy Actor | Spawn Scene, Destroy Node |
| Get All Actors with Tag | Get All Nodes In Group |
| Get All Actors of Class | Get All Nodes of Class |
| Open Level, Quit Game, Set Game Paused | Open Scene, Quit Game, Set Game Paused |
| Line Trace, Sphere Trace, Sphere Overlap, Break Hit Result | Yes, 3D and 2D |
| Get Hit Result Under Cursor, Draw Debug Line and Sphere | Yes, 3D |
| Apply Damage, Apply Radial Damage, Event AnyDamage | Yes. They call `take_damage(amount)` |
| Play Sound, Spawn Emitter at Location | Play Sound, Play Sound at Location, Spawn Effect at Location |
| Save Game to Slot, Load Game from Slot | Yes. A slot holds a dictionary |
| Create Widget, Add to Viewport, Set Input Mode | Yes. With UI Only, keys still reach the game unless it is paused |
| Camera Shake, Set View Target with Blend | Yes. The blend is 3D only |
| Move Component To | Tween Property |
| Custom nodes from plugins | Yes, with a [kit](https://github.com/Framedworld/schematic-for-godot/wiki/Making-Your-Own-Nodes) |

Every method, property and signal of a Godot class, and of your own classes, is a node too.

## Editor

| Unreal | Here |
|---|---|
| Action menu, also when dragging off a pin | Yes. About 200 Unreal node names find the Godot node |
| My Blueprint | Members, which you can reorder |
| Details, Compiler Results | Yes |
| Graph tabs | Yes |
| Find in Blueprint, Find in All Blueprints | Find, Find in All Schematics |
| Undo, copy, paste, duplicate | Yes |
| Quick keys (B, S, D and others), C for a comment | Yes |
| Reroutes, comments, node comments, bookmarks, Hide Unrelated | Yes |
| Starter content | 15 ready-wired starters |
| Blueprint diff | `git diff`, since a Schematic is a text file |
| No equivalent | The Generated Code tab, and converting GDScript to a graph |

## Debugging

| Unreal | Here |
|---|---|
| Breakpoints on nodes | Yes, F9 |
| Step Into, Step Over, Step Out | Yes, one node at a time |
| Call Stack, Watches | Yes |
| Values on pins | Yes, while paused. With Show Flow and Values on, also while the game runs |
| Animated wires | Yes, with Show Flow and Values on |
