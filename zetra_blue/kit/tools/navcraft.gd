@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## NavCraft (Zetra Green > Worlds): finds the navigation regions in a scene, bakes them and reports
## what came out, so you can see at a glance which ones are empty.

var _path: LineEdit
var _save: CheckBox
var _report: TextEdit


func _get_id() -> String:
	return "navcraft"


func _get_title() -> String:
	return "NavCraft"


func _get_icon_name() -> String:
	return "NavigationRegion3D"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Scene")
	_path = _edit(r1, "", "res://levels/level_1.tscn")
	_btn(r1, "Scan only", _run.bind(false))
	_btn(r1, "Bake all", _run.bind(true))
	_save = CheckBox.new()
	_save.text = "Save the baked result into the scene"
	_save.button_pressed = true
	add_child(_save)
	_report = TextEdit.new()
	_report.editable = false
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_report)
	_make_status()
	_say("Back up the scene first (or use version control): saving rewrites it.")


func _run(bake: bool) -> void:
	if not ResourceLoader.exists(_path.text):
		_say("That scene does not exist.")
		return
	var ps := load(_path.text) as PackedScene
	if ps == null:
		_say("That is not a scene.")
		return
	var root := ps.instantiate()
	var lines := PackedStringArray()
	var r3 := root.find_children("*", "NavigationRegion3D", true, false)
	var r2 := root.find_children("*", "NavigationRegion2D", true, false)
	var agents := root.find_children("*", "NavigationAgent3D", true, false).size() + root.find_children("*", "NavigationAgent2D", true, false).size()
	lines.append("3D regions: %d   2D regions: %d   agents: %d" % [r3.size(), r2.size(), agents])
	if r3.is_empty() and r2.is_empty() and agents > 0:
		lines.append("WARNING: there are navigation agents but no navigation region, so they cannot find paths.")
	for n in r3:
		var region := n as NavigationRegion3D
		if bake:
			if region.navigation_mesh == null:
				region.navigation_mesh = NavigationMesh.new()
			region.bake_navigation_mesh(false)
		var mesh := region.navigation_mesh
		var polys := mesh.get_polygon_count() if mesh != null else 0
		lines.append("%s: %d polygons%s" % [root.get_path_to(region), polys, "   EMPTY: nothing to walk on (check the geometry and the bake settings)" if polys == 0 else ""])
	for n in r2:
		var region2 := n as NavigationRegion2D
		if bake:
			if region2.navigation_polygon == null:
				region2.navigation_polygon = NavigationPolygon.new()
			region2.bake_navigation_polygon(false)
		var poly := region2.navigation_polygon
		var count := poly.get_polygon_count() if poly != null else 0
		lines.append("%s: %d polygons, %d outlines%s" % [root.get_path_to(region2), count, poly.get_outline_count() if poly != null else 0, "   EMPTY: draw an outline or add geometry" if count == 0 else ""])
	if bake and _save.button_pressed:
		var packed := PackedScene.new()
		var err := packed.pack(root)
		if err == OK:
			err = ResourceSaver.save(packed, _path.text)
		lines.append("Saved the scene." if err == OK else "Could not save the scene (error %d)." % err)
	root.free()
	_report.text = "\n".join(lines)
	_say("Done.")
