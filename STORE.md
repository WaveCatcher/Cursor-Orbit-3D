# Cursor Orbit 3D

**Version** 1.0.0
**Category** 3D Tools / Editor Tools
**Minimum Godot version** 4.7
**License** MIT
**Suggested slug** cursor-orbit-3d
**Tags** editor, navigation, viewport, orbit, camera, zoom, terrain

## Short description

Zoom and orbit around the surface under your cursor in Godot's 3D editor. Pan at the picked depth without adding collision shapes.

## Description

Point at a detail in the 3D viewport. Roll the wheel to zoom toward it or press the middle mouse button to orbit around it immediately. Hold Shift and drag with the middle button to pan at the same depth.

Cursor Orbit 3D picks mesh triangles directly. A small optional ring shows the pivot. Tune orbit sensitivity and zoom in Editor Settings or turn off Enabled there to restore native navigation.

Works in perspective view with MeshInstance3D and optional Terrain3D. Orthographic navigation stays unchanged. Uses GDScript and requires no runtime components. Tested on Windows with Godot 4.7 and 4.8. MultiMesh, GridMap, CSG and shader deformation are outside the current picking support.

## Installation

Extract the ZIP into the project folder. Enable Cursor Orbit 3D in Project Settings under Plugins. Then turn on Enabled in Editor Settings > Cursor Orbit 3D > Navigation (off by default).

## Release notes

First public version. Includes surface picking, orbit, zoom, depth-aware pan, pivot marker, editor preferences, and optional Terrain3D support.
