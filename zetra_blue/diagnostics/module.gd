@tool
extends RefCounted
## Zetra Blue diagnostics: two Project > Tools items.
##   Zetra Blue: Self-Check       checks the Godot version, the modules, the global classes and Python
##   Zetra Blue: About & Licenses shows docs/THIRD_PARTY.md (what is bundled, and under which terms)

const BASE := "res://addons/zetra_blue/"
const MENU_CHECK := "Zetra Blue: Self-Check"
const MENU_ABOUT := "Zetra Blue: About & Licenses"

const MODULE_SCRIPTS := [
	"avatar_importer/module.gd", "avatar_importer/avatar_builder.gd", "avatar_importer/player_controller.gd",
	"polygon_shaders/module.gd", "vrc_bridge/module.gd", "fbx_support/module.gd",
	"studio/module.gd", "studio/workspaces.gd", "studio/workspace_plugin.gd", "studio/studio_main.gd", "studio/studio_editor.gd", "studio/overview_editor.gd",
	"studio/compat.gd", "xr/xr_bridge.gd", "xr/terrain_editor.gd", "xr/openxr_editor.gd", "godoban/godoban_editor.gd", "godoban/godoban_main_screen.gd", "anticraft/anticraft.gd", "anticraft/anticraft_editor.gd", "sps/module.gd", "sps/sps_plug.gd", "sps/sps_socket.gd", "animator/animated_format.gd", "animator/animated_controller.gd", "animator/animator_editor.gd", "textures/texture_editor.gd",
	"vn/vn_story.gd", "vn/vn_player.gd", "vn/vn_builder_editor.gd", "vn/vn_styles.gd", "vn/vn_styles_page.gd",
	"effectcraft/ec_ui.gd", "effectcraft/ec_icons.gd", "effectcraft/ec_doc.gd", "effectcraft/ec_fx.gd", "effectcraft/ec_geom.gd", "effectcraft/ec_text.gd", "effectcraft/ec_shapes.gd", "effectcraft/ec_render.gd", "effectcraft/ec_sample.gd", "effectcraft/ec_props.gd", "effectcraft/ec_viewer.gd", "effectcraft/ec_timeline.gd", "effectcraft/ec_project.gd", "effectcraft/ec_preview.gd", "effectcraft/ec_properties.gd", "effectcraft/ec_queue.gd", "effectcraft/effectcraft_editor.gd", "photocraft/photocraft_editor.gd", "photocraft/photocraft_newdoc.gd", "vectorcraft/vectorcraft_editor.gd", "vectorcraft/vc_math.gd", "vectorcraft/vc_doc.gd", "vectorcraft/vc_geo.gd", "vectorcraft/vc_render.gd", "vectorcraft/vc_svg.gd", "vectorcraft/vc_icons.gd", "vectorcraft/vc_widgets.gd", "vectorcraft/vc_cmds.gd", "vectorcraft/vc_canvas.gd", "vectorcraft/vc_panels.gd", "effectcraft/effectcraft_editor.gd", "zia/zia_editor.gd", "sound/sc_engine.gd", "sound/soundcraft_editor.gd", "lightcraft/lightcraft_editor.gd", "fexcraft/fexcraft_editor.gd", "fexcraft/fexcraft_modules.gd",
]
const SHADERS := [
	"avatar_importer/toon.gdshader", "sps/shaders/sps.gdshader",
	"polygon_shaders/shaders/wave.gdshader", "polygon_shaders/shaders/gradient.gdshader",
	"polygon_shaders/shaders/dissolve.gdshader", "polygon_shaders/shaders/scanlines.gdshader",
	"polygon_shaders/shaders/poiyomi_toon.gdshader",
]
const GLOBAL_CLASSES := [
	"DynamicBone", "DynamicBoneCollider", "ShaderPolygon2D", "UnityShaderConverter",
	"VRCBridge", "VRCManifest", "VRCRig", "VRCAvatarValidator", "VRCMenuHud", "VRCFury",
	"GogoLoco", "GogoLocoMenu", "GogoMenu", "GogoMenuItem", "GogoParams", "GogoInput",
	"VNStory", "VNPlayer", "AntiCraft", "AnimatedController", "SpsPlug", "SpsSocket", "SpsMaterials", "SpsAxis", "SpsUnityPackage", "SpsUnityMaterial",
]

var _p: EditorPlugin


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	_p.add_tool_menu_item(MENU_CHECK, _self_check)
	_p.add_tool_menu_item(MENU_ABOUT, _about)


func exit() -> void:
	_p.remove_tool_menu_item(MENU_CHECK)
	_p.remove_tool_menu_item(MENU_ABOUT)


## Builds the self-check report as text. Static so it can be called from your own tools.
static func build_report() -> String:
	var lines: Array[String] = []
	lines.append("%s SpringBoneSimulator3D (Avatar Importer's built-in spring bones)" % ("[ok]" if ClassDB.class_exists("SpringBoneSimulator3D") else "[--] missing: tail/ear physics use Dynamic Bones"))
	lines.append("%s FBXDocument (built-in FBX importer)" % ("[ok]" if ClassDB.class_exists("FBXDocument") else "[--] missing: FBX import unavailable in this build"))

	lines.append("")
	var compat := load(BASE + "studio/compat.gd") as GDScript
	if compat != null:
		lines.append("%s %s" % ["[ok]" if compat.is_target() else "[!!]", compat.message()])
		lines.append("")
	lines.append("Scripts:")
	for rel in MODULE_SCRIPTS:
		var s := load(BASE + rel) as GDScript
		# Scripts without @tool cannot be instantiated inside the editor, so only require that they compiled.
		var loaded := s != null and (not s.is_tool() or s.can_instantiate())
		lines.append("%s %s" % ["[ok]" if loaded else "[!!] failed to load:", rel])

	lines.append("")
	lines.append("Workspace tabs (Red, Green, White, Gray, Black):")
	for addon in ["zetra_red", "zetra_green", "zetra_white", "zetra_gray", "zetra_black"]:
		if not FileAccess.file_exists("res://addons/%s/plugin.cfg" % addon):
			lines.append("[!!] addons/%s is missing: copy it next to addons/zetra_blue" % addon)
		elif not EditorInterface.is_plugin_enabled(addon):
			lines.append("[--] %s is installed but not enabled (Project Settings > Plugins)" % addon)
		else:
			lines.append("[ok] %s" % addon)

	lines.append("")
	lines.append("Shaders:")
	for rel in SHADERS:
		lines.append("%s %s" % ["[ok]" if load(BASE + rel) is Shader else "[!!] failed to load:", rel])

	lines.append("")
	lines.append("Global classes (Add Node / Create Resource):")
	var registered := {}
	for entry in ProjectSettings.get_global_class_list():
		registered[String(entry.get("class", ""))] = true
	var missing := 0
	for cls in GLOBAL_CLASSES:
		if not registered.has(cls):
			missing += 1
			lines.append("[!!] not registered: %s" % cls)
	if missing == 0:
		lines.append("[ok] all %d registered" % GLOBAL_CLASSES.size())
	else:
		lines.append("If these are missing, let the editor finish scanning, or restart it.")

	lines.append("")
	lines.append("%s Terrain3D addon (addons/terrain_3d), class %s" % ["[ok]" if FileAccess.file_exists("res://addons/terrain_3d/plugin.cfg") else "[--] not installed:", "loaded" if ClassDB.class_exists("Terrain3D") else "not loaded (restart Godot after enabling)"])
	lines.append("")
	var py := _find_python()
	lines.append("%s Python 3 for the .unitypackage importer%s" % ["[ok]" if py != "" else "[--] not found on PATH:", (" (" + py + ")") if py != "" else ""])
	return "\n".join(lines)


static func _find_python() -> String:
	for exe in ["python3", "python", "py"]:
		var out: Array = []
		if OS.execute(exe, ["--version"], out, true) == 0:
			return String(" ".join(PackedStringArray(out))).strip_edges()
	return ""


func _self_check() -> void:
	_show("Zetra Blue Self-Check", build_report(), Vector2i(640, 520))


func _about() -> void:
	var text := FileAccess.get_file_as_string(BASE + "docs/THIRD_PARTY.md")
	if text == "":
		text = "docs/THIRD_PARTY.md is missing. Reinstall Zetra Blue."
	_show("Zetra Blue: About & Licenses", text, Vector2i(700, 560))


func _show(title: String, text: String, size: Vector2i) -> void:
	print("[Zetra Blue] ", title, "\n", text)
	var d := AcceptDialog.new()
	d.title = title
	d.dialog_text = text
	d.dialog_autowrap = true
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	EditorInterface.get_base_control().add_child(d)
	d.popup_centered(size)
