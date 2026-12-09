@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## BakeCraft (Zetra Green > Worlds): a lighting checklist for 3D scenes with one-click presets.
## It prepares the scene for lightmap baking; the bake itself is the LightmapGI node's Bake button.

var _path: LineEdit
var _save: CheckBox
var _report: TextEdit


func _get_id() -> String:
	return "bakecraft"


func _get_title() -> String:
	return "BakeCraft"


func _get_icon_name() -> String:
	return "LightmapGI"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Scene")
	_path = _edit(r1, "", "res://levels/level_3d.tscn")
	_btn(r1, "Check", _run.bind("scan"))
	var r2 := _hflow()
	_btn(r2, "Make meshes static", _run.bind("static"))
	_btn(r2, "Add LightmapGI", _run.bind("add"))
	_btn(r2, "Preset: Low", _run.bind("low"))
	_btn(r2, "Preset: Medium", _run.bind("medium"))
	_btn(r2, "Preset: High", _run.bind("high"))
	_save = CheckBox.new()
	_save.text = "Save changes into the scene"
	_save.button_pressed = true
	add_child(_save)
	_report = TextEdit.new()
	_report.editable = false
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_report)
	_make_status()
	_say("Back up the scene first (or use version control): the buttons other than Check rewrite it.")


func _run(mode: String) -> void:
	if not ResourceLoader.exists(_path.text):
		_say("That scene does not exist.")
		return
	var ps := load(_path.text) as PackedScene
	if ps == null:
		_say("That is not a scene.")
		return
	var root := ps.instantiate()
	var lines := PackedStringArray()
	var changed := false
	var maps := root.find_children("*", "LightmapGI", true, false)
	if mode == "add" and maps.is_empty():
		var gi := LightmapGI.new()
		gi.name = "LightmapGI"
		root.add_child(gi)
		gi.owner = root
		maps.append(gi)
		changed = true
		lines.append("Added a LightmapGI node.")
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if mode == "static":
		for m in meshes:
			var mi := m as MeshInstance3D
			if mi.gi_mode != GeometryInstance3D.GI_MODE_STATIC:
				mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
				changed = true
		lines.append("All meshes set to static lighting.")
	if mode == "low" or mode == "medium" or mode == "high":
		for g in maps:
			var gm := g as LightmapGI
			gm.quality = LightmapGI.BAKE_QUALITY_LOW if mode == "low" else (LightmapGI.BAKE_QUALITY_MEDIUM if mode == "medium" else LightmapGI.BAKE_QUALITY_HIGH)
			gm.bounces = 1 if mode == "low" else (3 if mode == "medium" else 4)
			gm.use_denoiser = true
			changed = true
		lines.append("Applied the %s preset to %d LightmapGI node(s)." % [mode, maps.size()] if not maps.is_empty() else "There is no LightmapGI node. Press Add LightmapGI first.")
	var lights := root.find_children("*", "Light3D", true, false)
	var static_count := 0
	for m in meshes:
		if (m as MeshInstance3D).gi_mode == GeometryInstance3D.GI_MODE_STATIC:
			static_count += 1
	lines.append("")
	lines.append("Checklist")
	lines.append("%s  LightmapGI node (%d)" % ["[ok]" if not maps.is_empty() else "[ ]", maps.size()])
	lines.append("%s  Lights in the scene (%d)" % ["[ok]" if not lights.is_empty() else "[ ]", lights.size()])
	lines.append("%s  Meshes set to static lighting (%d of %d)" % ["[ok]" if static_count == meshes.size() and not meshes.is_empty() else "[ ]", static_count, meshes.size()])
	lines.append("%s  No more than one directional light (%d)" % ["[ok]" if root.find_children("*", "DirectionalLight3D", true, false).size() <= 1 else "[ ]", root.find_children("*", "DirectionalLight3D", true, false).size()])
	lines.append("[?]  Meshes need a second UV set (UV2): import them with 'Generate Lightmap UV2' enabled, or the bake will skip them.")
	lines.append("[?]  Press Bake Lightmaps on the LightmapGI node in the 3D editor when you are ready.")
	if changed and _save.button_pressed:
		var packed := PackedScene.new()
		var err := packed.pack(root)
		if err == OK:
			err = ResourceSaver.save(packed, _path.text)
		lines.append("")
		lines.append("Saved the scene." if err == OK else "Could not save the scene (error %d)." % err)
	root.free()
	_report.text = "\n".join(lines)
	_say("Done.")
