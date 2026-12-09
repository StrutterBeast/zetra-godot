@tool
extends EditorPlugin
## Zetra Blue: one plugin that hosts every module below.
## Node/resource classes (DynamicBone, ShaderPolygon2D, VRCFury, GogoLoco, VRCRig, VNPlayer, ...)
## register themselves through class_name. Only the editor menu items need wiring here.
## The "Zetra Blue" main-screen tab (next to 2D / 3D / Script) also has to be answered by this
## EditorPlugin itself; the _has_main_screen block below forwards it to studio/module.gd.

const BASE := "res://addons/zetra_blue/"
const Workspaces := preload("res://addons/zetra_blue/studio/workspaces.gd")
const MODULES := [
	"avatar_importer/module.gd",   # Project > Tools > Build Playable Avatar...
	"polygon_shaders/module.gd",   # Project > Tools > Convert Unity/VRChat Shader...
	"vrc_bridge/module.gd",        # Project > Tools > VRC Bridge: ...
	"fbx_support/module.gd",       # popup on new .fbx: convert to .glb or keep default
	"diagnostics/module.gd",       # Tools > Zetra Blue: Self-Check / About & Licenses
	"sps/module.gd",              # Project > Tools > SPS: Import Unity Package (.unitypackage)...
	"studio/module.gd",            # the "Zetra Blue" tab: PhotoCraft, VectorCraft, EffectCraft, Zia
]

var _active: Array = []
var _studio  # the studio module (owns the main-screen tab), set in _enter_tree
var _fallback: Control  # shown in the tab if the studio could not load, so the tab is never blank
var _fallback_notes: PackedStringArray = []


func _enter_tree() -> void:
	var compat := load(BASE + "studio/compat.gd") as GDScript
	if compat != null and compat.can_instantiate():
		compat.warn_once()
	for rel in MODULES:
		var script := load(BASE + rel) as GDScript
		if script == null or not script.can_instantiate():
			push_warning("Zetra Blue: could not load %s" % rel)
			_fallback_notes.append("Could not load %s (script has an error; see the Output panel)." % rel)
			continue
		var module = script.new()
		module.enter(self)
		_active.append(module)
		if module.has_method("set_main_screen_visible"):
			_studio = module


	if _studio == null:
		_make_fallback()
	# Link to other add-ons in the project (Controller Icons, AT Icons) so they work with no setup.
	var links := load(BASE + "studio/addon_links.gd") as GDScript
	if links != null and links.can_instantiate():
		links.connect_all.call_deferred()


func _make_fallback() -> void:
	var label := Label.new()
	label.text = "Zetra Blue could not start its tab.\n\n%s\n\nClose Godot, delete the project's .godot folder, make sure the plugin is at res://addons/zetra_blue/, and reopen. If this stays, copy the red errors from the Output panel." % "\n".join(_fallback_notes)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var box := PanelContainer.new()
	box.name = "ZetraBlueFallback"
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(label)
	EditorInterface.get_editor_main_screen().add_child(box)
	box.hide()
	_fallback = box


func _exit_tree() -> void:
	if is_instance_valid(_fallback):
		_fallback.get_parent().remove_child(_fallback)
		_fallback.queue_free()
	_fallback = null
	for module in _active:
		module.exit()
	_active.clear()
	_studio = null


# --- Main-screen tab (same hooks Dialogic 2 uses) ---------------------------------------------

func _has_main_screen() -> bool:
	return true


func _get_plugin_name() -> String:
	return "Zetra B"  # compact top-bar label (plugin.cfg keeps the full name)


func _get_plugin_icon() -> Texture2D:
	if _studio != null:
		return _studio.get_tab_icon()
	return EditorInterface.get_editor_theme().get_icon("Script", "EditorIcons")


func _make_visible(visible: bool) -> void:
	if _studio != null:
		_studio.set_main_screen_visible(visible)
	elif is_instance_valid(_fallback):
		_fallback.visible = visible


func _save_external_data() -> void:
	if _studio != null:
		_studio.save_external_data()


func _enable_plugin() -> void:
	# Gogo Loco default key bindings (rebind them in the Input Map).
	var gl := load(BASE + "gogo_loco/module.gd") as GDScript
	if gl != null:
		gl.install_default_inputs()
	# Turn on the other workspace tabs, in tab order: Red, Green, White, Gray, Black.
	for addon in Workspaces.EXTRA_ADDONS:
		if FileAccess.file_exists("res://addons/%s/plugin.cfg" % addon) and not EditorInterface.is_plugin_enabled(addon):
			EditorInterface.set_plugin_enabled(addon, true)
	# Terrain3D ships next to Zetra; its Terrain tab (Zetra Green) needs it enabled.
	if FileAccess.file_exists("res://addons/terrain_3d/plugin.cfg") and not EditorInterface.is_plugin_enabled("terrain_3d"):
		EditorInterface.set_plugin_enabled("terrain_3d", true)


func _disable_plugin() -> void:
	for addon in Workspaces.EXTRA_ADDONS:
		if EditorInterface.is_plugin_enabled(addon):
			EditorInterface.set_plugin_enabled(addon, false)
