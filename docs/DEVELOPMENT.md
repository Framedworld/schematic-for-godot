# Working on Schematic

The repository is a Godot project. Open it in Godot 4.6 or later to play the demos and run the tests.

## Layout

| Path | What is in it |
|---|---|
| `addons/schematic/core` | The document model, node registry, compiler and GDScript converter |
| `addons/schematic/core/sc_unreal.gd` | Nodes for things Unreal has a single node for |
| `addons/schematic/core/sc_aliases.gd` | The Unreal names the action menu knows |
| `addons/schematic/core/sc_starters.gd` | The starters in New Schematic |
| `addons/schematic/editor` | The main screen, graph, node widgets and action menu |
| `addons/schematic/runtime` | The Data Table class and the debugger's probe |
| `addons/schematic/tools` | Command line tools: convert, re-import, reuse, import from Orchestrator |
| `addons/schematic/data/api.json` | Godot's built-in types and functions, generated (see below) |
| `demo` | The demos |
| `tests` | The tests, and the scripts that build the demos |

To generate `api.json` again from stock Godot 4.6:

```
godot --headless --dump-extension-api-with-docs
python tools/gen_api.py extension_api.json addons/schematic/data/api.json
```

## Running the tests

After cloning, import the project once:

```
godot --headless --path . --import
```

Some tests in the code (`tests/kits`, `tests/rewrite`, `tests/ports`, `tests/engine`) and the `ports` folder need other projects and are
not in the repository.

### Headless tests

```
godot --headless --path . --script res://tests/test_compile.gd
```

| Test | What it checks |
|---|---|
| `test_compile` | The compiler |
| `test_generated` | What generated code does when it runs: Timelines, split pins, name clashes |
| `test_typed` | Generated code has a type wherever the graph knows it |
| `test_unreal` | New nodes do what their Unreal namesakes do, and saved ones what they always did |
| `test_unreal_nodes` | Every node of `sc_unreal.gd` compiles and runs |
| `test_convert`, `test_import` | Converted scripts behave like the originals |
| `test_fixed_point` | Converting generated code again gives the same text and graph |
| `stress_convert` | Converts any folder of scripts and checks the result. Add `-- <folder>`. It only reads |
| `test_reimport` | Hand edits are brought back into the graph |
| `test_drift` | A hand-edited file is told from one Schematic wrote |
| `test_sync` | A script is split correctly into its blocks |
| `test_code_link` | Every generated line leads to its nodes, and back |
| `test_hardening` | Damaged or newer graph data, saving, and kept originals |
| `test_order`, `test_consts` | Moving variables, and the constants of a converted script |
| `test_libraries`, `test_interfaces`, `test_data`, `test_reuse` | The feature each is named after |
| `test_beats`, `test_dialogue` | Beats, and Say and Choice |
| `test_public_kit`, `test_kit_v2`, `test_kit_missing` | Nodes from other addons, and what happens without the addon |
| `test_tools` | The command line tools |
| `test_starters`, `test_game`, `test_dialogue_demo` | Builds and plays the starters and demos |
| `test_machine` | Plays `demo/machine` to the end. Add `--fixed-fps 60` before `--path` |

### Editor tests

These run inside the editor and take screenshots:

```
godot --path . --editor -- --sc-selftest=res://tests/shot.gd
```

The other `tests/shot_*.gd` files run the same way.

- `shot_edits`, `shot_kit_v2` and `shot_dialogue` also run with `--headless`.
- `shot_beats`, `shot_unreal` and `shot_habits` play a scene, so they need a display. On a server, use `xvfb-run`.
- `shot_input` and `shot_panels` send real mouse and key events, so the editor window has to be in front with the mouse over it.

### Building the demos

`tests/make_arcade.gd`, `tests/make_machine.gd`, `tests/make_dialogue.gd` and `tests/make_game.gd` build the demos again. Run them like the
headless tests. `make_game.gd` has to run, import and run again until it prints "complete".

## Adding nodes

An addon adds nodes with a kit: one file, `schematic_kit.gd`. See [KITS.md](KITS.md).

A plugin or tool script in your own project can also register a node directly:

```gdscript
const BPRegistry := preload("res://addons/schematic/core/sc_registry.gd")
BPRegistry.register_template("heal", {"title": "Heal", "cat": "My Game",
	"ins": [["target", "Target", "Node", "self"], ["amount", "Amount", "float", "10.0"]],
	"outs": [], "lines": ["{target}.health += {amount}"]})
```

## Pictures

`tests/shot_readme.gd` takes the pictures in `docs/images`. `tests/shot_readme_gif.gd` and `tools/make_gif.py` make the Show Flow
animation. The wiki loads its pictures from `docs/images`, so don't move them.

## See also

- [PARITY.md](../PARITY.md): which Blueprint features are here
- [ENGINE_CASE.md](../ENGINE_CASE.md): what a plugin can't do without changes to Godot
