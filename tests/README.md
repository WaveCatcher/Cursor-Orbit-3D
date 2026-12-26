# Release checks

Use a fresh project for each Godot version. Extract the add-on ZIP into the project and enable it. Check that the toolbar has no Cursor Orbit button and navigation defaults to off. Turn on Enabled in Editor Settings > Cursor Orbit 3D > Navigation. Open the included scout.tscn by copying it from this folder to the project root.

1. In perspective, middle-drag on one eye without zooming. The marker must stay on the original pixel. Repeat on the other eye and verify a new pivot.
2. Zoom both ways, then Shift + middle-drag. The original surface point should follow the mouse without changing the camera orientation.
3. Turn off Enabled in Editor Settings. The marker disappears and the editor handles input. Turn it back on and test with Show Pivot disabled.
4. Halve Orbit Sensitivity, compare two equal drags and reset the preference. Check Zoom Step at 1.05 and 1.15.
5. Check native behavior over empty space, in orthographic view and after disabling the plugin. Verify that navigation leaves scene transforms unchanged.
6. Add, move, hide and remove a mesh. Confirm the nearest visible mesh wins, even with no collider.
7. Optional Terrain3D 1.1.0 check in Godot 4.8. Create a flat region and aim near its center. The first middle press should place the marker at ground level. Put a box in front and repeat.

The release ZIP contains only the add-on. The scene and media are available in the repository.
