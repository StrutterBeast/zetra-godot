@tool
extends RefCounted
## Zetra bridge to three open-source add-ons. Terrain3D ships next to Zetra as its own addon
## (addons/terrain_3d, untouched); the two XR add-ons are not bundled. This file only
## detects them, links to their releases, switches on Godot's own OpenXR settings and adds nodes
## through ClassDB, so it keeps working with whatever version of them you installed.
##   Terrain3D            https://github.com/TokisanGames/Terrain3D           (MIT, GDExtension)
##   Godot XR Tools       https://github.com/GodotVR/godot-xr-tools           (MIT)
##   Godot OpenXR Vendors https://github.com/GodotVR/godot_openxr_vendors     (MIT)
## OpenXR itself is built into Godot 4; the project settings used below are the ones from the
## official XR docs (XR > OpenXR > Enabled, XR > Shaders > Enabled).

const URL_TERRAIN := "https://github.com/TokisanGames/Terrain3D/releases"
const URL_TERRAIN_DOCS := "https://terrain3d.readthedocs.io/en/stable/"
const URL_XR_TOOLS := "https://github.com/GodotVR/godot-xr-tools/releases"
const URL_VENDORS := "https://github.com/GodotVR/godot_openxr_vendors/releases"
const TERRAIN_DATA_DIR := "res://terrain_data"

## Add-on folders (what the add-ons install themselves as).
const ADDONS := {
	"terrain": "terrain_3d",
	"xr_tools": "godot-xr-tools",
	"vendors": "godotopenxrvendors",
}


static func addon_folder_exists(key: String) -> bool:
	return DirAccess.dir_exists_absolute("res://addons/%s" % String(ADDONS.get(key, "")))


static func addon_enabled(key: String) -> bool:
	return EditorInterface.is_plugin_enabled(String(ADDONS.get(key, "")))


static func terrain3d_ready() -> bool:
	# The GDExtension registers the class once Godot has loaded it (needs an editor restart after install).
	return ClassDB.class_exists("Terrain3D")


static func openxr_enabled() -> bool:
	return bool(ProjectSettings.get_setting("xr/openxr/enabled", false))


## Turns Godot's OpenXR on or off in the project settings. Needs an editor restart to take effect.
static func set_openxr(on: bool) -> Error:
	ProjectSettings.set_setting("xr/openxr/enabled", on)
	ProjectSettings.set_setting("xr/shaders/enabled", on)
	var err: Error = ProjectSettings.save()
	if on:
		# Switch on the optional XR add-ons only if they are installed (never touches missing ones).
		for key in ["vendors", "xr_tools"]:
			var folder: String = String(ADDONS[key])
			if FileAccess.file_exists("res://addons/%s/plugin.cfg" % folder) and not EditorInterface.is_plugin_enabled(folder):
				EditorInterface.set_plugin_enabled(folder, true)
	return err


## Adds a Terrain3D node to the open scene (only if the Terrain3D add-on is loaded). Returns it or null.
static func add_terrain3d() -> Node:
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null or not ClassDB.class_exists("Terrain3D"):
		return null
	var terrain: Node = ClassDB.instantiate("Terrain3D") as Node
	if terrain == null:
		return null
	terrain.name = "Terrain3D"
	root.add_child(terrain, true)
	terrain.owner = root
	if "data_directory" in terrain:
		DirAccess.make_dir_recursive_absolute(TERRAIN_DATA_DIR)
		terrain.set("data_directory", TERRAIN_DATA_DIR)
	return terrain


## Finds the first Terrain3D node in the open scene, or null.
static func find_terrain3d() -> Node:
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null:
		return null
	return _find_class(root, "Terrain3D")


static func _find_class(node: Node, cls: String) -> Node:
	if node.get_class() == cls or node.is_class(cls):
		return node
	for child in node.get_children():
		var hit: Node = _find_class(child, cls)
		if hit != null:
			return hit
	return null


## Adds XROrigin3D > XRCamera3D + left / right XRController3D to the open scene.
static func add_xr_rig() -> Node:
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null:
		return null
	var origin := XROrigin3D.new()
	origin.name = "XROrigin3D"
	root.add_child(origin, true)
	origin.owner = root
	var cam := XRCamera3D.new()
	cam.name = "XRCamera3D"
	origin.add_child(cam, true)
	cam.owner = root
	for hand in ["left_hand", "right_hand"]:
		var ctrl := XRController3D.new()
		ctrl.name = "LeftHand" if hand == "left_hand" else "RightHand"
		ctrl.tracker = hand
		origin.add_child(ctrl, true)
		ctrl.owner = root
	return origin
