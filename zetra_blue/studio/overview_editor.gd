@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Overview page, in the Zetra White (miscellaneous) tab: what the plugin contains, its docs, and the self-check.

const BASE := "res://addons/zetra_blue/"
const Diagnostics := preload("res://addons/zetra_blue/diagnostics/module.gd")

## [title, where to find it, doc file in docs/ ("" = none)]
const MODULES := [
	["Visual Novel Builder", "Zetra Green tab, VN Builder button. Scenes, characters, dialogue, choices. Play with VNPlayer.", "visual_novel.md"],
	["PhotoCraft", "Zetra Blue tab, PhotoCraft button. Layered painting: brush, eraser, fill, blend modes, PNG export.", "craft.md"],
	["LightCraft", "Zetra Blue tab, LightCraft button. Lightroom-style photo editor: filmstrip, ratings and flags, histogram, Light / Color / Effects / Detail / Optics / Calibration sliders, crop, presets, history, non-destructive edits, export.", "craft.md"],
	["VectorCraft", "Zetra Blue tab, VectorCraft button. Bezier pen, shapes, text, gradients, Pathfinder, blends, repeat, perspective, 3D revolve, SVG import / export.", "craft.md"],
	["FilmCraft", "Zetra Blue tab, FilmCraft button. Video editor in the Premiere style: monitors, timeline, tools, titles, fades, colour, audio mixer, export (video import and export need ffmpeg).", "filmcraft.md"],
	["EffectCraft", "Zetra Blue tab, EffectCraft button. Motion graphics and compositing: compositions, layers, keyframes, text animators, effects, RAM preview and a render queue.", "craft.md"],
	["FexCraft", "Zetra Green tab, FexCraft button. Build your own shader by stacking effects (wave, glitch, toon, outline, dissolve...), preview it live, keyframe any parameter on the timeline, export a .gdshader or PNG frames. One tool: shader maker and animator together.", "fexcraft.md"],
	["Animator, Textures", "Zetra Green: Animator (.animated) and Textures.", "animator.md"],
	["Terrain and OpenXR", "Zetra Green, Terrain and OpenXR buttons. Terrain3D (bundled) node tools and the OpenXR / XR rig switch.", "terrain_xr.md"],
	["Blecraft", "Zetra Blue tab, Blecraft button (only when blecraft/blecraft_editor.gd exists). A Blender-style workspace (menu and workspace tabs, 3D viewport, Outliner, Properties, Timeline, status bar) with a Blender Bridge in the File menu: open, convert .blend to glTF, model to .blend, auto-convert.", "blecraft.md"],
	["PaintCraft", "Zetra Blue tab, PaintCraft button (only when paintcraft/paintcraft_editor.gd exists). Paint PBR textures (colour, roughness, metallic, height, emission) on a 3D model with layers, symmetry, undo and export presets.", "paintcraft.md"],
	["LogoCraft", "Zetra Green tab, LogoCraft button (only when logocraft/logocraft_editor.gd exists). Design your game's startup screens: logo, text and credits cards with fades, sound effects and music; builds a scene and can make it the startup scene.", "logocraft.md"],
	["AvatarC", "Zetra Green tab, AvatarC button (only when avatarc/avatarc_editor.gd exists). Avatar construction for VRChat: dynamic bones, squish bones, colliders, VRCFury toggles, Gogo Loco, SPS plugs and sockets, Unity package import, VRC rig / validate / export, all from one window.", "avatarc.md"],
	["Godoban","Zetra White, Godoban button. Kanban task boards, epics, tags, due dates, overview.", "godoban.md"],
	["SPS (plug and socket)", "SpsPlug / SpsSocket nodes and Project > Tools > SPS: Import Unity Package.", "sps.md"],
	["SoundCraft", "Zetra Blue tab, SoundCraft button. Tiled layout: browser, channel rack, playlist, piano roll with velocity lane, mixer with effect slots, wave editor. Opens blank.", "soundcraft.md"],
	["Zia", "Zetra Blue tab, Zia button (was PdfCraft). Acrobat-style PDF layout plus Word-style writing tools: styles, lists, tables, headers / footers, find and replace, contents page, extract / split / combine, export PDF or .docx.", "zia.md"],
	["Zetra tabs", "The six colour workspaces (Blue, Red, Green, White, Gray, Black), how they work, and how to add your own editor.", "studio.md"],
	["Avatar Importer", "Project > Tools > Build Playable Avatar...", "avatar_importer.md"],
	["Dynamic Bones", "DynamicBone and DynamicBoneCollider nodes.", "dynamic_bones.md"],
	["Polygon Shaders", "ShaderPolygon2D node, Poiyomi Toon port, Unity shader converter.", "polygon_shaders.md"],
	["VRC Bridge", "Add Rig / Validate / Export for Unity / Import .unitypackage.", "vrc_bridge.md"],
	["Gogo Loco", "GogoLoco and GogoLocoMenu for CharacterBody3D.", "gogo_loco.md"],
	["FBX Support", "Popup on new .fbx files: convert to .glb or keep.", "fbx_support.md"],
	["Licenses", "What is bundled, and under which terms.", "THIRD_PARTY.md"],
]

var _list: ItemList
var _info: Label
var _viewer: RichTextLabel


func _get_id() -> String:
	return "overview"


func _get_title() -> String:
	return "Overview"


func _get_icon_name() -> String:
	return "Help"


func _register() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	var open_vn := Button.new()
	open_vn.text = "Open Visual Novel Builder"
	open_vn.pressed.connect(_open_vn)
	top.add_child(open_vn)
	var check := Button.new()
	check.text = "Run Self-Check"
	check.pressed.connect(_run_check)
	top.add_child(check)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 300
	split.add_child(left)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for m in MODULES:
		_list.add_item(String(m[0]))
	_list.item_selected.connect(_on_selected)
	left.add_child(_list)
	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.y = 56
	left.add_child(_info)

	_viewer = RichTextLabel.new()
	_viewer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewer.selection_enabled = true
	_viewer.text = "Pick a module on the left to read its docs, or run the self-check."
	split.add_child(_viewer)


func _open_vn() -> void:
	studio.open_editor("vn_builder")


func _on_selected(index: int) -> void:
	var m: Array = MODULES[index]
	_info.text = String(m[1])
	var doc := String(m[2])
	if doc == "":
		_viewer.text = ""
		return
	var text := FileAccess.get_file_as_string(BASE + "docs/" + doc)
	_viewer.text = text if text != "" else "docs/%s is missing. Reinstall Zetra Blue." % doc


func _run_check() -> void:
	_list.deselect_all()
	_info.text = "Self-Check"
	_viewer.text = Diagnostics.build_report()
