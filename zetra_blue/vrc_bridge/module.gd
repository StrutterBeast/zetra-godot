@tool
extends RefCounted

var _p: EditorPlugin

const ITEM_ADD := "VRC Bridge: Add Rig to Open Avatar"
const ITEM_VALIDATE := "VRC Bridge: Validate Open Avatar"
const ITEM_EXPORT := "VRC Bridge: Export for Unity"
const ITEM_IMPORT := "VRC Bridge: Import .unitypackage..."
const TOOL_PATH := "res://addons/zetra_blue/vrc_bridge/tools/unity2godot.py"

var _pkg_dialog: EditorFileDialog


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	_p.add_tool_menu_item(ITEM_ADD, _add_rig)
	_p.add_tool_menu_item(ITEM_VALIDATE, _validate)
	_p.add_tool_menu_item(ITEM_EXPORT, _export_unity)
	_p.add_tool_menu_item(ITEM_IMPORT, _pick_package)

	_pkg_dialog = EditorFileDialog.new()
	_pkg_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_pkg_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_pkg_dialog.title = "Pick a Unity package (.unitypackage)"
	_pkg_dialog.add_filter("*.unitypackage", "Unity packages")
	_pkg_dialog.file_selected.connect(_import_package)
	EditorInterface.get_base_control().add_child(_pkg_dialog)


func exit() -> void:
	_p.remove_tool_menu_item(ITEM_ADD)
	_p.remove_tool_menu_item(ITEM_VALIDATE)
	_p.remove_tool_menu_item(ITEM_EXPORT)
	_p.remove_tool_menu_item(ITEM_IMPORT)
	if is_instance_valid(_pkg_dialog):
		_pkg_dialog.queue_free()


func _open_avatar() -> Node:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		_msg("Open your avatar scene first (for example <name>_player.tscn from Avatar Importer).")
		return null
	if root.scene_file_path == "":
		_msg("Save the scene first, so the manifest can be placed next to it.")
		return null
	return root


func _manifest_path(root: Node) -> String:
	return root.scene_file_path.get_basename() + ".vrcbridge.json"


func _add_rig() -> void:
	var root := _open_avatar()
	if root == null:
		return
	if root.find_child("VRCRig", true, false) != null:
		_msg("This scene already has a VRCRig.\n\nEdit %s to change what it does." % _manifest_path(root))
		return

	var path := _manifest_path(root)
	var notes: Array[String] = []
	var manifest: Dictionary
	if FileAccess.file_exists(path):
		manifest = VRCManifest.load_file(path)
		notes.append("Used your existing manifest.")
	else:
		manifest = VRCManifest.template(String(root.name))
		var skel := VRCBridge.find_skeleton(root)
		var chains := VRCBridge.suggest_chains(root, skel)
		var entries: Array = manifest["dynamic_bones"]
		for c in chains:
			entries.append({
				"m_Root": c["root"],
				"m_Damping": 0.1,
				"m_Elasticity": 0.1,
				"m_Stiffness": 0.1,
				"m_Inert": 0.0,
				"m_Radius": 0.02,
				"m_Gravity": [0, -0.2, 0],
			})
		notes.append("Created a manifest with %d suggested chain(s) (tail/ear/hair/wing/ribbon bones)." % chains.size())

	var warns := VRCBridge.bake_shaders(manifest, root.scene_file_path.get_base_dir())
	VRCManifest.save(path, manifest)

	var rig := VRCRig.new()
	rig.name = "VRCRig"
	rig.manifest_path = path
	root.add_child(rig)
	rig.owner = root
	EditorInterface.get_resource_filesystem().scan()

	var text := "Added VRCRig to '%s'.\n\nManifest: %s\n%s\n\nPlugin status:\n%s" % [root.name, path, "\n".join(notes), VRCBridge.status_text()]
	if not warns.is_empty():
		text += "\n\nShader notes:\n- " + "\n- ".join(warns)
	text += "\n\nSave the scene, then run it (F6)."
	_msg(text)


func _validate() -> void:
	var root := _open_avatar()
	if root == null:
		return
	var manifest := VRCManifest.load_file(_manifest_path(root))
	var report := VRCAvatarValidator.validate(root, manifest)
	_msg(VRCAvatarValidator.format(report) + "\n\nPlugin status:\n" + VRCBridge.status_text(), Vector2i(560, 480))


func _export_unity() -> void:
	var root := _open_avatar()
	if root == null:
		return
	var manifest := VRCManifest.load_file(_manifest_path(root))
	var report := VRCAvatarValidator.validate(root, manifest)

	# Export just the model, not the collision shapes and camera Avatar Importer adds.
	var source: Node = root
	var holder := root.get_node_or_null("Model")
	if holder != null and holder.get_child_count() > 0:
		source = holder.get_child(0)

	var base := root.scene_file_path.get_basename()
	var glb_path := base + "_vrc.glb"
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(source, state)
	if err == OK:
		err = doc.write_to_filesystem(state, glb_path)
	if err != OK:
		_msg("glTF export failed (error %d). The manifest was not written." % err)
		return

	var unity_path := base + ".vrc_unity.json"
	var data := VRCManifest.export_for_unity(manifest, report, glb_path)
	if VRCManifest.save(unity_path, data) != OK:
		_msg("The glTF was saved to %s, but the Unity manifest couldn't be written." % glb_path)
		return
	EditorInterface.get_resource_filesystem().scan()
	_msg("Exported:\n%s\n%s\n\nOverall rank (PC): %s\n\nNext: open both in a Unity project that has the VRChat SDK. The Unity-side importer isn't part of this plugin yet." % [glb_path, unity_path, report["overall"]], Vector2i(560, 320))


func _pick_package() -> void:
	_pkg_dialog.popup_centered_ratio(0.7)


## Runs addons/vrc_bridge/tools/unity2godot.py (needs Python 3 on PATH; no Unity needed).
## It copies the package's assets into res://unity_import, converts materials, and writes
## <model>_player.vrcbridge.json, which "Add Rig" then picks up as an existing manifest.
func _import_package(pkg: String) -> void:
	var script := ProjectSettings.globalize_path(TOOL_PATH)
	var project := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var out: Array = []
	var code := -1
	for exe in ["python3", "python", "py"]:
		out.clear()
		code = OS.execute(exe, [script, pkg, project], out, true)
		if code == 0:
			break
	var text := "\n".join(PackedStringArray(out))
	if code != 0:
		_msg("The Unity package converter didn't run (exit code %d). It needs Python 3 on your PATH.\n\n%s\n\nYou can also run it by hand:\npython \"%s\" \"%s\" \"%s\"" % [code, text, script, pkg, project], Vector2i(620, 400))
		return
	var json_start := text.find("{")
	var report: Variant = JSON.parse_string(text.substr(json_start)) if json_start >= 0 else null
	EditorInterface.get_resource_filesystem().scan()
	if not report is Dictionary:
		_msg("Converted, but the report couldn't be read:\n" + text, Vector2i(620, 400))
		return
	var warns: Array = report.get("warnings", [])
	var msg := "Imported %s file(s), %s material(s).\nDynamic bones: %s, PhysBones: %s, visemes: %s.\n\nModel: %s\nManifest: %s\n\nNext: let Godot finish importing, run Project > Tools > Build Playable Avatar... on the model, then VRC Bridge: Add Rig to Open Avatar (it will use this manifest)." % [report.get("files", 0), report.get("materials", 0), report.get("dynamic_bones", 0), report.get("physbones", 0), report.get("visemes", 0), report.get("model", "(none found)"), report.get("manifest", "")]
	if not warns.is_empty():
		msg += "\n\nNotes:\n- " + "\n- ".join(PackedStringArray(warns))
	_msg(msg, Vector2i(620, 440))


func _msg(text: String, size := Vector2i(560, 360)) -> void:
	print("[VRC Bridge] ", text)
	var dialog := AcceptDialog.new()
	dialog.title = "VRC Bridge"
	dialog.dialog_text = text
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	EditorInterface.get_base_control().add_child(dialog)
	dialog.popup_centered(size)
