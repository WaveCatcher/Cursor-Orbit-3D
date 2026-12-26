# Cursor Orbit 3D

Zoom toward a surface, orbit around a detail and pan at the same depth in Godot's perspective editor. No collision shapes or game scripts are required.

![Zoom, orbit and pan in Godot](media/demo.gif)

## Installation

1. Extract the release ZIP into the project folder so that `res://addons/cursor_orbit/plugin.cfg` exists.
2. Open **Project > Project Settings > Plugins** and enable **Cursor Orbit 3D**.
3. Open **Editor Settings > Cursor Orbit 3D > Navigation** and turn on **Enabled**. Navigation is off by default.

## Controls

| Gesture | Result |
| --- | --- |
| Wheel up / down | Pick the nearest supported surface and zoom toward or away from it. |
| Middle drag | Pick a fresh pivot on press, even before zooming. Keep that point under its original screen position while orbiting. |
| Shift + middle drag | Move the camera and active pivot together. A nearby pivot gives finer panning. |

Hold or release Shift during a drag to change modes. A miss returns control to Godot and clears the active pivot. Without a pivot, Shift + middle drag uses native panning. Orthographic views keep their usual controls.

## Preferences

Open **Editor Settings** and search for **Cursor Orbit**. These preferences belong to the editor.

| Setting | Default | Effect |
| --- | --- | --- |
| Enabled | Off | Turn on cursor navigation in perspective views. |
| Orbit Sensitivity | 0.003 | Radians per pixel. Halve it for slower rotation. |
| Zoom Step | 1.15 | Distance multiplier per wheel notch. Values closer to 1 give finer steps. |
| Show Pivot | On | Draw a turquoise ring at the active pivot. |

## Compatibility

Tested on Windows with Godot 4.7 and 4.8 standard builds. Written in GDScript. Terrain3D is optional and is never bundled. Flat terrain picking was checked with Terrain3D 1.1.0 in Godot 4.8.

- Picking uses visible MeshInstance3D geometry and the optional Terrain3D height field. It ignores shader displacement, alpha masks and skeletal deformation. MultiMeshInstance3D, CSG and GridMap are not pick targets.
- Terrain hits are approximate near holes and sharp slopes. First use of a dense mesh can take longer while Godot builds its triangle data.
- One active pivot is tracked at a time. Changing views or moving the camera externally can clear it.
- Mouse bindings are fixed. Turn off Enabled in Editor Settings when another tool needs these gestures.

## License

MIT. See [LICENSE](LICENSE).
