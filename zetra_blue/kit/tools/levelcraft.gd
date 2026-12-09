@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## LevelCraft (Zetra Green > Worlds): place scenes on a grid from a palette and save the level as a scene.
## 2D only. Left click or drag paints, right click erases.

var _palette_text: TextEdit
var _palette: ItemList
var _cw: SpinBox
var _ch: SpinBox
var _cols: SpinBox
var _rows: SpinBox
var _name: LineEdit
var _canvas: Control
var _cells := {}              # Vector2i -> scene path


func _get_id() -> String:
	return "levelcraft"


func _get_title() -> String:
	return "LevelCraft"


func _get_icon_name() -> String:
	return "GridMap"


func _register() -> void:
	_label(self, "Palette: one scene per line (res://enemies/goblin.tscn). Press Update palette, pick one, then paint.")
	_palette_text = TextEdit.new()
	_palette_text.custom_minimum_size = Vector2(0, 70)
	add_child(_palette_text)
	var r1 := _hflow()
	_btn(r1, "Update palette", _refresh_palette)
	_label(r1, "Cell")
	_cw = _spin(r1, 32, 4, 512)
	_ch = _spin(r1, 32, 4, 512)
	_label(r1, "Map size")
	_cols = _spin(r1, 24, 1, 200)
	_rows = _spin(r1, 14, 1, 200)
	_cw.value_changed.connect(_on_param)
	_ch.value_changed.connect(_on_param)
	_cols.value_changed.connect(_on_param)
	_rows.value_changed.connect(_on_param)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_palette = ItemList.new()
	_palette.custom_minimum_size = Vector2(170, 0)
	split.add_child(_palette)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)
	_canvas = Control.new()
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_input)
	scroll.add_child(_canvas)
	var r2 := _hflow()
	_label(r2, "Level name")
	_name = _edit(r2, "level_1")
	_btn(r2, "Save level (.tscn)", _save)
	_btn(r2, "Load layout", _load_layout)
	_btn(r2, "Clear", _clear)
	_make_status()
	_on_param(0.0)


func _refresh_palette() -> void:
	_palette.clear()
	for line in _palette_text.text.split("\n"):
		var p := line.strip_edges()
		if p != "":
			_palette.add_item(p.get_file().get_basename())
			_palette.set_item_metadata(_palette.item_count - 1, p)
	if _palette.item_count > 0:
		_palette.select(0)


func _on_param(_v: float) -> void:
	_canvas.custom_minimum_size = Vector2(_cols.value * _cw.value, _rows.value * _ch.value)
	_canvas.queue_redraw()


func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / _cw.value), floori(pos.y / _ch.value))


func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < int(_cols.value) and c.y < int(_rows.value)


func _on_input(event: InputEvent) -> void:
	var paint := false
	var erase := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		pos = (event as InputEventMouseButton).position
		paint = (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
		erase = (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT
	elif event is InputEventMouseMotion:
		pos = (event as InputEventMouseMotion).position
		var mask := (event as InputEventMouseMotion).button_mask
		paint = (mask & MOUSE_BUTTON_MASK_LEFT) != 0
		erase = (mask & MOUSE_BUTTON_MASK_RIGHT) != 0
	var c := _cell_at(pos)
	if not _inside(c):
		return
	if paint and not _palette.get_selected_items().is_empty():
		_cells[c] = String(_palette.get_item_metadata(_palette.get_selected_items()[0]))
		_canvas.queue_redraw()
	elif erase and _cells.has(c):
		_cells.erase(c)
		_canvas.queue_redraw()


func _on_draw() -> void:
	var cw := _cw.value
	var chh := _ch.value
	_canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(_cols.value * cw, _rows.value * chh)), Color(0.12, 0.13, 0.16), true)
	for x in int(_cols.value) + 1:
		_canvas.draw_line(Vector2(x * cw, 0), Vector2(x * cw, _rows.value * chh), Color(1, 1, 1, 0.12))
	for y in int(_rows.value) + 1:
		_canvas.draw_line(Vector2(0, y * chh), Vector2(_cols.value * cw, y * chh), Color(1, 1, 1, 0.12))
	var font := ThemeDB.fallback_font
	for c in _cells:
		var cell: Vector2i = c
		var path := String(_cells[c])
		var col := Color.from_hsv(float(path.hash() % 360) / 360.0, 0.55, 0.85)
		var r := Rect2(Vector2(cell.x * cw, cell.y * chh) + Vector2(2, 2), Vector2(cw - 4, chh - 4))
		_canvas.draw_rect(r, col, true)
		_canvas.draw_string(font, r.position + Vector2(3, 14), path.get_file().get_basename().substr(0, 4), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.BLACK)


func _clear() -> void:
	_cells = {}
	_canvas.queue_redraw()


func _save() -> void:
	var n := _name.text.strip_edges()
	if n == "":
		_say("Give the level a name.")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://levelcraft"))
	var cells_out := {}
	var layout := {"palette": _palette_text.text, "cell": [_cw.value, _ch.value], "size": [_cols.value, _rows.value], "cells": cells_out}
	var root := Node2D.new()
	root.name = n.to_pascal_case()
	var missing := 0
	for c in _cells:
		var cell: Vector2i = c
		cells_out["%d,%d" % [cell.x, cell.y]] = _cells[c]
		var ps: PackedScene = null
		if ResourceLoader.exists(String(_cells[c])):
			ps = load(String(_cells[c])) as PackedScene
		if ps == null:
			missing += 1
			continue
		var inst := ps.instantiate()
		root.add_child(inst)
		inst.owner = root
		inst.set("position", Vector2((cell.x + 0.5) * _cw.value, (cell.y + 0.5) * _ch.value))
	var f := FileAccess.open("res://levelcraft/%s.json" % n, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(layout, "\t"))
		f.close()
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	if err == OK:
		err = ResourceSaver.save(packed, "res://levelcraft/%s.tscn" % n)
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved res://levelcraft/%s.tscn (%d objects%s)." % [n, _cells.size() - missing, ", %d scenes were missing" % missing if missing > 0 else ""] if err == OK else "Could not save (error %d)." % err)


func _load_layout() -> void:
	var p := "res://levelcraft/%s.json" % _name.text.strip_edges()
	if not FileAccess.file_exists(p):
		_say("No layout called %s." % p)
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (d is Dictionary):
		_say("That layout file is broken.")
		return
	_palette_text.text = String((d as Dictionary).get("palette", ""))
	_refresh_palette()
	var cell: Array = (d as Dictionary).get("cell", [32, 32])
	var map_size: Array = (d as Dictionary).get("size", [24, 14])
	_cw.value = float(cell[0])
	_ch.value = float(cell[1])
	_cols.value = float(map_size[0])
	_rows.value = float(map_size[1])
	_cells = {}
	var cells: Dictionary = (d as Dictionary).get("cells", {})
	for k in cells:
		var xy := String(k).split(",")
		if xy.size() == 2:
			_cells[Vector2i(int(xy[0]), int(xy[1]))] = String(cells[k])
	_on_param(0.0)
	_say("Loaded %s." % p)
