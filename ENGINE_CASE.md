# What would need changes to Godot

Schematic is a plugin and does not need a custom engine build. Two language features can't be added by a plugin, and three details
could be cleaner with a small engine change. None of them stops you from making a game.

## Language features

| Missing | Why | What Schematic does instead |
|---|---|---|
| Structs that are values | GDScript has no structs | [Data Assets](https://github.com/Framedworld/schematic-for-godot/wiki/Reference#data-assets-and-data-tables), which are Resources |
| Pins and variables typed as an interface | GDScript has no interfaces, so nothing can check the call when compiling | [Interfaces](https://github.com/Framedworld/schematic-for-godot/wiki/Reference#interfaces) that mean "has these functions" |

## Small details

| Today | The cause in Godot | A change that would help |
|---|---|---|
| The plugin sets its file icon on the rows of the FileSystem dock | `EditorFileSystem::_update_file_icon_path` replaces a script's own `@icon` | Keep the script's icon, or add an icon hook for each file (about 5 lines) |
| Each debugger stop leaves a line in the Evaluator tab | An Evaluate request is the only way to learn which object a function is running on | Let a request stay out of the list, or give plugins the stack frames (about 20 lines) |
| Double-clicking an entry in Debugger > Errors may open the Script editor (not tested) | Some paths don't ask the plugin first | Send them through `EditorNode::edit_resource` (about 20 lines) |
