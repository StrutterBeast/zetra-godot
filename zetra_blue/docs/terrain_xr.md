# Terrain and OpenXR (Zetra Green)

Two buttons in the **Zetra Green** tab (they used to be one page in Zetra Gray).

## Terrain
Terrain3D v1.0.2 (MIT, Tokisan Games) is bundled **unchanged** as `addons/terrain_3d`. Zetra Blue enables it for you; restart Godot once after the first install so the GDExtension loads (the page shows "loaded" when it did).
- **Enable Terrain3D**, **Add Terrain3D to scene** (data folder `res://terrain_data`), **Select Terrain3D** (jumps to the 3D view where the brush toolbar is), **Docs**.
- The sculpting tools stay in Terrain3D's own 3D-view toolbar; a Godot plugin cannot move that toolbar into another tab.
- Terrain3D's `.gdextension` lists no maximum Godot version (minimum 4.4). Binaries are included for Windows, Linux x86_64, macOS, Android, iOS and web; there are no Linux arm64 / rv64 builds in the release.

## OpenXR
Switches Godot's built-in OpenXR (XR > OpenXR, XR > Shaders) on or off, adds an XROrigin3D rig, and detects Godot XR Tools and OpenXR Vendors (not bundled). Middle-click the OpenXR button to toggle VR. Restart Godot after changing it.
