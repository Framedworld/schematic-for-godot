<p align="center"><img src="docs/images/logo.svg" alt="Schematic: visual scripting for Godot" width="900"></p>

**Visual scripting for Godot 4. You wire nodes; it writes the GDScript you would have written.**

[![A marble run with a trapdoor, dominoes and a cannon, beside the graph that runs it](docs/images/machine.gif)](docs/video/schematic_machine.mp4)

- **A Schematic is an ordinary `.gd` file.** It attaches to nodes, exports variables to the Inspector and can be
  called from any other script.
- **Your game runs plain GDScript.** There is no interpreter and no custom engine build. Your Schematics keep
  running if you remove the plugin; only Data Tables need one small script from it.
- **It feels familiar if you know Unreal Blueprints.** Type `BeginPlay` and you find Event Ready.
- **You can debug on the graph.** Set breakpoints on nodes, step through them and see the value on each pin.
- **You can bring your own scripts.** Convert existing GDScript to a graph, or start from a ready-made character,
  pickup, HUD or dialogue box.

![A graph beside the GDScript it compiles to](docs/images/store/gallery/02_graph_to_code.webp)

## Install

Needs **Godot 4.6 or later**.

1. Download the ZIP from the [latest release](https://github.com/Framedworld/schematic-for-godot/releases/latest)
   and extract it so that your project contains `addons/schematic`.
2. In **Project > Project Settings > Plugins**, tick **Enable** beside Schematic.
3. Open the new **Schematic** tab next to 2D, 3D and Script, and click **New Schematic**.

Then follow the [quick start](https://github.com/Framedworld/schematic-for-godot/wiki/Quick-Start), or open this repository in Godot and play the
[demos](https://github.com/Framedworld/schematic-for-godot/wiki/Demos).

## Learn more

- [Wiki](https://github.com/Framedworld/schematic-for-godot/wiki): guides and node reference
- [One-minute video tour](docs/video/schematic_tour.mp4)
- [Coming from Unreal](https://github.com/Framedworld/schematic-for-godot/wiki/Coming-from-Unreal), and [where each Blueprint feature stands](PARITY.md)
- [Reference](docs/REFERENCE.md): exact behaviour, converter options and debugger limits
- [Make nodes for your own addon](docs/KITS.md)
- [Work on Schematic itself](docs/DEVELOPMENT.md): code layout and tests

## Licence

[Apache License 2.0](LICENSE.md). You can use Schematic in commercial projects, and the scripts you make with it are
yours. The bundled Godot API data carries its [own notice](addons/schematic/NOTICE.txt).
