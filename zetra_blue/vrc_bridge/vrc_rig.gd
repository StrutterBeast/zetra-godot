@tool
class_name VRCRig
extends Node
## Add as a child of the avatar root (the plugin menu does this for you). When the
## scene runs it reads the manifest and wires up Dynamic Bones, colliders, custom
## shaders and the toggle menu on the avatar it's attached to.

@export_file("*.json") var manifest_path := ""
@export var apply_dynamic_bones := true
@export var apply_shaders := true
@export var build_menu := true
@export var menu_key: Key = KEY_TAB


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var root := get_parent()
	if root == null:
		return
	var manifest := VRCManifest.load_file(manifest_path)
	var result := VRCBridge.apply(root, manifest, {
		"dynamic_bones": apply_dynamic_bones,
		"shaders": apply_shaders,
	})
	for line in result["log"]:
		print("[VRC Bridge] ", line)
	for line in result["warnings"]:
		push_warning("[VRC Bridge] " + String(line))

	var toggles: Array = manifest.get("toggles", [])
	if build_menu and not toggles.is_empty():
		var hud := VRCMenuHud.new()
		hud.name = "VRCMenuHud"
		add_child(hud)
		hud.setup(root, toggles, menu_key)
