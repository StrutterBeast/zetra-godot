# Terrain3D + Sky + Ocean (merged)

This folder sits inside Terrain3D: `addons/terrain_3d/simple_sky_terrain/`. It adds one node, **Terrain3DSky**, which is a
Terrain3D with the volumetric sky, sun, infinite ocean and underwater optics built in
(from godot-simple-sky, MIT, see LICENSE_simple_sky.txt).

## Install
Unzip over your project so the folder lands at `addons/terrain_3d/simple_sky_terrain/`. Nothing to enable.

## Use
- New scene: Add Node > **Terrain3DSky** (it is a Terrain3D). Sky and ocean appear at once.
- Existing Terrain3D node: Attach Script > `res://addons/terrain_3d/simple_sky_terrain/terrain_3d_sky.gd`.
- Demo: open `addons/terrain_3d/simple_sky_terrain/scenes/terrain_sky_demo.tscn` and press F6. With no regions it builds a
  procedural island at startup. Keys: Tab tuning panel, WASD / Q / E / right-mouse fly, `[` `]` time of day,
  F1-F4 ocean state, 1-5 weather, 6-9 quality.

Do not put your own WorldEnvironment or sun in the same scene.

## Sea level
World Y = 0 is sea level. Sculpt below 0 for sea floor, above 0 for land. Shorelines get shallow colour and foam
automatically from the depth buffer.

## Inspector
Sky & Ocean (time of day, cloud coverage / density, ocean on/off), Atmosphere on Terrain (haze, shadow distance,
world background) and Demo Island. Other sky and ocean settings: select `SkyRig` in the Remote tab while running,
or use `sky_atmosphere_controller` / `sky_ocean_controller` from code. `ground_height_at()` and `is_underwater()` are
on the node.

## Notes
- The rig is created at runtime as internal children, so it is not saved into your scene or your terrain data.
- This adds files to Terrain3D's addon folder. Updating Terrain3D by replacing the folder removes `simple_sky_terrain/`.
- Not run in Godot here. Written against the Terrain3D v1.0.2 scripts and the original project.
- Land beyond ~3.8 km is outside the ocean mesh and fades into the sky's distant sea; keep the sea floor deep near
  the edge of your regions. Clouds do not shadow the terrain.
