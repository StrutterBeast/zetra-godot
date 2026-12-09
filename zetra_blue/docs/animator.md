# Animator (.animated), Textures, Terrain / VR

## Animator (Zetra Green tab)
A Unity / Unreal style state machine editor. Open **Zetra Green > Animator**.
- **Parameters**: bool, int, float, trigger.
- **States**: Add state, drag the boxes around, rename, pick a clip (type it, or choose from the selected AnimationPlayer).
- **Transitions**: drag from a state's right port to another state's left port. Select a transition in the list to set blend time, "wait for clip to end" and conditions (parameter, operator, value; all must be true). Drag a connection off its port or press Delete transition to remove it.
- **Files**: New / Open / Save / Save As. The format is `.animated` (JSON, documented at the top of `animator/animated_format.gd`). Saved automatically when you leave the tab if it already has a path.
- **Apply to selected AnimationTree** builds a real `AnimationNodeStateMachine` (bool conditions become `parameters/conditions/<name>`; number conditions become advance expressions).
- **Add AnimatedController** adds a node that loads the `.animated` file at run time. In your game: `$AnimatedController.set_param("speed", 3.5)`, `.set_param("grounded", true)`, `.trigger("jump")`.
- **Open AnimationTree here** (checkbox): selecting an AnimationTree in the scene jumps to this tab. Godot's own animation panel cannot be removed by a plugin, so it still exists underneath; turn the checkbox off to stop the redirect. Setting name: `zetra/animator/redirect_animation_tree` in Editor Settings.

Not done yet: layers, blend trees, sub-state machines, per-state speed at run time (speed is stored but not applied yet).

## Textures (Zetra Green tab)
- Thumbnail grid of the project; double-click a folder to enter it, double-click an image to put it in the Albedo slot. Filter box and size slider.
- **Drag a thumbnail** onto any texture slot in the Inspector (same drag data as the FileSystem dock), or onto the Albedo / Normal / Roughness / Metallic / Emission / AO slots on the right to build a StandardMaterial3D.
- **Drop image files from your computer** onto the tab to copy them into the current folder.
- Save material as .tres, or Apply to the selected node(s).

## Terrain / VR (Zetra Gray tab)
- **Terrain3D** (https://github.com/TokisanGames/Terrain3D, MIT) does the sculpting and painting. It is a compiled add-on, so it is NOT bundled (get a build made for Godot 4.7): use "Get Terrain3D", enable it, restart Godot. Then "Add Terrain3D to scene" places the node (data folder `res://terrain_data`) and jumps to the 3D view where its toolbar appears.
- **VR**: the VR button (or a **middle-click on the Terrain / VR button in the top bar**) turns Godot's built-in OpenXR on or off (Project Settings > XR > OpenXR and XR > Shaders), then restart Godot. If Godot XR Tools (https://github.com/GodotVR/godot-xr-tools) or Godot OpenXR Vendors (https://github.com/GodotVR/godot_openxr_vendors) are installed they are enabled too. "Add XR rig" adds XROrigin3D, XRCamera3D and two controllers.
