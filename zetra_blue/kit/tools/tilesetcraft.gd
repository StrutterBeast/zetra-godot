@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## TilesetCraft (Zetra Green > Assets): slice a tile sheet, click tiles to make them solid, save a TileSet.

var _path: LineEdit
var _tw: SpinBox
var _th: SpinBox
var _margin: SpinBox
var _sep: SpinBox
var _out: LineEdit
var _canvas: Control
var _tex: Texture2D
var _solid := {}
var _zoom := 2.0


func _get_id() -> String:
	return "tilesetcraft"


func _get_title() -> String:
	return "TilesetCraft"


func _get_icon_name() -> String:
	return "TileSet"


func _register() -> void:
	var r1 := _hflow()
	_label(r1, "Sheet")
	_path = _edit(r1, "", "res://tiles.png")
	_btn(r1, "Load", _load_sheet)
	var r2 := _hflow()
	_label(r2, "Tile width")
	_tw = _spin(r2, 16, 1, 512)
	_label(r2, "height")
	_th = _spin(r2, 16, 1, 512)
	_label(r2, "Margin")
	_margin = _spin(r2, 0, 0, 64)
	_label(r2, "Spacing")
	_sep = _spin(r2, 0, 0, 64)
	_tw.value_changed.connect(_on_param)
	_th.value_changed.connect(_on_param)
	_margin.value_changed.connect(_on_param)
	_sep.value_changed.connect(_on_param)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_canvas = Control.new()
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_canvas_input)
	scroll.add_child(_canvas)
	var r3 := _hflow()
	_btn(r3, "All solid", _all_solid)
	_btn(r3, "Clear solid", _clear_solid)
	_label(r3, "Save TileSet as")
	_out = _edit(r3, "res://tilesets/tileset.tres")
	_btn(r3, "Create TileSet", _create)
	_make_status()
	_say("Load a sheet, then click tiles to mark them solid (red). Create TileSet writes the resource.")


func _on_param(_v: float) -> void:
	_canvas.queue_redraw()


func _step() -> Vector2i:
	return Vector2i(int(_tw.value) + int(_sep.value), int(_th.value) + int(_sep.value))


func _grid() -> Vector2i:
	if _tex == null:
		return Vector2i.ZERO
	var st := _step()
	return Vector2i(maxi(0, (_tex.get_width() - 2 * int(_margin.value) + int(_sep.value)) / st.x), maxi(0, (_tex.get_height() - 2 * int(_margin.value) + int(_sep.value)) / st.y))


func _load_sheet() -> void:
	if not ResourceLoader.exists(_path.text):
		_say("That picture does not exist.")
		return
	_tex = load(_path.text) as Texture2D
	_solid = {}
	_canvas.custom_minimum_size = Vector2(_tex.get_size()) * _zoom
	_canvas.queue_redraw()
	_say("Loaded %dx%d, %d x %d tiles." % [_tex.get_width(), _tex.get_height(), _grid().x, _grid().y])


func _on_draw() -> void:
	if _tex == null:
		return
	_canvas.draw_texture_rect(_tex, Rect2(Vector2.ZERO, Vector2(_tex.get_size()) * _zoom), false)
	var g := _grid()
	var st := _step()
	for y in g.y:
		for x in g.x:
			var r := Rect2(Vector2(int(_margin.value) + x * st.x, int(_margin.value) + y * st.y) * _zoom, Vector2(_tw.value, _th.value) * _zoom)
			if _solid.has(Vector2i(x, y)):
				_canvas.draw_rect(r, Color(1, 0.2, 0.2, 0.4), true)
			_canvas.draw_rect(r, Color(1, 1, 1, 0.35), false)


func _on_canvas_input(event: InputEvent) -> void:
	if _tex == null or not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var p := mb.position / _zoom - Vector2(_margin.value, _margin.value)
	var st := _step()
	var cell := Vector2i(floori(p.x / st.x), floori(p.y / st.y))
	var g := _grid()
	if cell.x < 0 or cell.y < 0 or cell.x >= g.x or cell.y >= g.y:
		return
	if _solid.has(cell):
		_solid.erase(cell)
	else:
		_solid[cell] = true
	_canvas.queue_redraw()


func _all_solid() -> void:
	var g := _grid()
	for y in g.y:
		for x in g.x:
			_solid[Vector2i(x, y)] = true
	_canvas.queue_redraw()


func _clear_solid() -> void:
	_solid = {}
	_canvas.queue_redraw()


func _create() -> void:
	if _tex == null:
		_say("Load a sheet first.")
		return
	var w := int(_tw.value)
	var h := int(_th.value)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(w, h)
	ts.add_physics_layer()
	ts.set_physics_layer_collision_layer(0, 1)
	var src := TileSetAtlasSource.new()
	src.texture = _tex
	src.texture_region_size = Vector2i(w, h)
	src.margins = Vector2i(int(_margin.value), int(_margin.value))
	src.separation = Vector2i(int(_sep.value), int(_sep.value))
	ts.add_source(src)
	var g := src.get_atlas_grid_size()
	for y in g.y:
		for x in g.x:
			src.create_tile(Vector2i(x, y))
	for cell in _solid:
		var c: Vector2i = cell
		if c.x >= g.x or c.y >= g.y:
			continue
		var td := src.get_tile_data(c, 0)
		td.add_collision_polygon(0)
		var hw := w / 2.0
		var hh := h / 2.0
		td.set_collision_polygon_points(0, 0, PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)]))
	var out := _out.text if _out.text != "" else "res://tilesets/tileset.tres"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var err := ResourceSaver.save(ts, out)
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved %s with %d tiles (%d solid)." % [out, g.x * g.y, _solid.size()] if err == OK else "Could not save (error %d)." % err)
