@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## BattleMapCraft (Zetra Army > Battlefield): paint a grid battle map with terrain types (move cost, cover,
## line-of-sight blocking) and markers such as @spawn_A. Left click paints, right click erases.

const DEFAULT_TERRAIN := "grass | 1 | 0 | no | #6a9a4a\nforest | 2 | 0.4 | yes | #2f6b34\nwater | 0 | 0 | no | #3a6ea5\nroad | 0.6 | 0 | no | #b0a27a\nhill | 1.5 | 0.3 | no | #8a7b55\nwall | 0 | 0.6 | yes | #555555"
const DEFAULT_MARKERS := "@spawn_A\n@spawn_B\n@objective\n@patrol"

var _terrain_text: TextEdit
var _marker_text: TextEdit
var _palette: ItemList
var _cell: SpinBox
var _cols: SpinBox
var _rows: SpinBox
var _name: LineEdit
var _canvas: Control
var _terrain := {}            # Vector2i -> terrain name
var _markers := {}            # Vector2i -> marker name
var _defs := {}               # terrain name -> {move, cover, blocks, color}


func _get_id() -> String:
	return "battlemapcraft"


func _get_title() -> String:
	return "BattleMapCraft"


func _get_icon_name() -> String:
	return "TileMap"


func _register() -> void:
	_label(self, "Terrain types, one per line: name | move cost (0 = blocked) | cover 0-1 | blocks sight yes/no | #colour")
	_terrain_text = TextEdit.new()
	_terrain_text.custom_minimum_size = Vector2(0, 90)
	_terrain_text.text = DEFAULT_TERRAIN
	add_child(_terrain_text)
	_label(self, "Markers, one per line, starting with @ (spawn points, objectives)")
	_marker_text = TextEdit.new()
	_marker_text.custom_minimum_size = Vector2(0, 50)
	_marker_text.text = DEFAULT_MARKERS
	add_child(_marker_text)
	var r1 := _hflow()
	_btn(r1, "Update palette", _refresh_palette)
	_label(r1, "Cell size")
	_cell = _spin(r1, 32, 4, 256)
	_label(r1, "Map size")
	_cols = _spin(r1, 30, 1, 200)
	_rows = _spin(r1, 20, 1, 200)
	_cell.value_changed.connect(_on_param)
	_cols.value_changed.connect(_on_param)
	_rows.value_changed.connect(_on_param)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_palette = ItemList.new()
	_palette.custom_minimum_size = Vector2(150, 0)
	split.add_child(_palette)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(scroll)
	_canvas = Control.new()
	_canvas.draw.connect(_on_draw)
	_canvas.gui_input.connect(_on_input)
	scroll.add_child(_canvas)
	var r2 := _hflow()
	_label(r2, "Map name")
	_name = _edit(r2, "valley")
	_btn(r2, "Fill with first terrain", _fill_all)
	_btn(r2, "Save map", _save)
	_btn(r2, "Load map", _load_map)
	_btn(r2, "Check", _check)
	_btn(r2, "Install runtime", _install)
	_make_status()
	_refresh_palette()
	_on_param(0.0)


func _parse_defs() -> void:
	_defs = {}
	for line in _terrain_text.text.split("\n"):
		var p := line.split("|")
		var tname := p[0].strip_edges()
		if tname == "":
			continue
		_defs[tname] = {
			"move": float(p[1].strip_edges()) if p.size() > 1 else 1.0,
			"cover": float(p[2].strip_edges()) if p.size() > 2 else 0.0,
			"blocks": p.size() > 3 and p[3].strip_edges() == "yes",
			"color": p[4].strip_edges() if p.size() > 4 else "#888888",
		}


func _refresh_palette() -> void:
	_parse_defs()
	_palette.clear()
	for tname in _defs:
		_palette.add_item(String(tname))
		_palette.set_item_custom_bg_color(_palette.item_count - 1, Color.from_string(String((_defs[tname] as Dictionary)["color"]), Color.GRAY).darkened(0.3))
	for line in _marker_text.text.split("\n"):
		var m := line.strip_edges()
		if m.begins_with("@") and m.length() > 1:
			_palette.add_item(m)
	if _palette.item_count > 0:
		_palette.select(0)
	if _canvas != null:
		_canvas.queue_redraw()


func _on_param(_v: float) -> void:
	_canvas.custom_minimum_size = Vector2(_cols.value * _cell.value, _rows.value * _cell.value)
	_canvas.queue_redraw()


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
	var c := Vector2i(floori(pos.x / _cell.value), floori(pos.y / _cell.value))
	if not _inside(c):
		return
	if paint and not _palette.get_selected_items().is_empty():
		var item := _palette.get_item_text(_palette.get_selected_items()[0])
		if item.begins_with("@"):
			_markers[c] = item
		else:
			_terrain[c] = item
		_canvas.queue_redraw()
	elif erase:
		if _markers.has(c):
			_markers.erase(c)
		else:
			_terrain.erase(c)
		_canvas.queue_redraw()


func _on_draw() -> void:
	var cs := _cell.value
	_canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(_cols.value * cs, _rows.value * cs)), Color(0.1, 0.11, 0.13), true)
	for c in _terrain:
		var cc: Vector2i = c
		var d: Dictionary = _defs.get(String(_terrain[c]), {})
		_canvas.draw_rect(Rect2(Vector2(cc.x, cc.y) * cs, Vector2(cs, cs)), Color.from_string(String(d.get("color", "#888888")), Color.GRAY), true)
	for x in int(_cols.value) + 1:
		_canvas.draw_line(Vector2(x * cs, 0), Vector2(x * cs, _rows.value * cs), Color(0, 0, 0, 0.25))
	for y in int(_rows.value) + 1:
		_canvas.draw_line(Vector2(0, y * cs), Vector2(_cols.value * cs, y * cs), Color(0, 0, 0, 0.25))
	var font := ThemeDB.fallback_font
	for c in _markers:
		var cc: Vector2i = c
		var center := Vector2(cc.x + 0.5, cc.y + 0.5) * cs
		_canvas.draw_circle(center, cs * 0.35, Color(1, 0.85, 0.2))
		_canvas.draw_string(font, center + Vector2(-cs * 0.3, 4), String(_markers[c]).substr(1, 3), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.BLACK)


func _fill_all() -> void:
	_parse_defs()
	if _defs.is_empty():
		_say("Add at least one terrain type first.")
		return
	var first: String = String(_defs.keys()[0])
	for y in int(_rows.value):
		for x in int(_cols.value):
			_terrain[Vector2i(x, y)] = first
	_canvas.queue_redraw()


func _map_path() -> String:
	var n := _name.text.strip_edges().to_snake_case()
	return "res://armycraft/maps/%s.json" % (n if n != "" else "map")


func _save() -> void:
	_parse_defs()
	var first: String = String(_defs.keys()[0]) if not _defs.is_empty() else ""
	var grid: Array = []
	for y in int(_rows.value):
		var row: Array = []
		for x in int(_cols.value):
			row.append(String(_terrain.get(Vector2i(x, y), first)))
		grid.append(row)
	var marks := {}
	for c in _markers:
		var cc: Vector2i = c
		marks["%d,%d" % [cc.x, cc.y]] = String(_markers[c]).substr(1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://armycraft/maps"))
	var f := FileAccess.open(_map_path(), FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % _map_path())
		return
	f.store_string(JSON.stringify({"version": 1, "cols": int(_cols.value), "rows": int(_rows.value), "cell": _cell.value, "terrain": _defs, "markers_text": _marker_text.text, "grid": grid, "markers": marks}, "\t"))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_say("Saved %s. Load it in the game with BattleMap.load_map(\"%s\")." % [_map_path(), _map_path()])


func _load_map() -> void:
	if not FileAccess.file_exists(_map_path()):
		_say("No saved map at %s" % _map_path())
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_map_path()))
	if not (parsed is Dictionary):
		_say("That file could not be read.")
		return
	var d: Dictionary = parsed
	_cols.value = float(d.get("cols", 30))
	_rows.value = float(d.get("rows", 20))
	_cell.value = float(d.get("cell", 32))
	var lines: Array = []
	var defs: Dictionary = d.get("terrain", {})
	for tname in defs:
		var t: Dictionary = defs[tname]
		lines.append("%s | %s | %s | %s | %s" % [tname, t.get("move", 1), t.get("cover", 0), "yes" if bool(t.get("blocks", false)) else "no", t.get("color", "#888888")])
	_terrain_text.text = "\n".join(lines)
	_marker_text.text = String(d.get("markers_text", DEFAULT_MARKERS))
	_terrain = {}
	_markers = {}
	var grid: Array = d.get("grid", [])
	for y in grid.size():
		var row: Array = grid[y]
		for x in row.size():
			_terrain[Vector2i(x, y)] = String(row[x])
	var marks: Dictionary = d.get("markers", {})
	for key in marks:
		var p := String(key).split(",")
		_markers[Vector2i(int(p[0]), int(p[1]))] = "@" + String(marks[key])
	_refresh_palette()
	_on_param(0.0)
	_say("Loaded %s." % _map_path())


func _check() -> void:
	_parse_defs()
	var problems := PackedStringArray()
	if _defs.is_empty():
		problems.append("No terrain types.")
	var spawns := 0
	for c in _markers:
		if String(_markers[c]).begins_with("@spawn"):
			spawns += 1
		var cc: Vector2i = c
		var d: Dictionary = _defs.get(String(_terrain.get(cc, "")), {})
		if not d.is_empty() and float(d.get("move", 1.0)) <= 0.0:
			problems.append("Marker %s at %d,%d sits on blocked terrain." % [_markers[c], cc.x, cc.y])
	if spawns == 0:
		problems.append("No spawn markers yet (@spawn_A etc).")
	for c in _terrain:
		if not _defs.has(String(_terrain[c])):
			problems.append("Terrain '%s' is painted but no longer defined." % _terrain[c])
			break
	if problems.is_empty():
		_say("The map looks fine.")
	else:
		_say("Found %d problem(s):\n%s" % [problems.size(), "\n".join(problems.slice(0, 10))])


func _install() -> void:
	var src := FileAccess.open("res://addons/zetra_blue/army/runtime/battlemap.gd.tpl", FileAccess.READ)
	if src == null:
		_say("Missing the runtime template. Reinstall the addon.")
		return
	var text := src.get_as_text()
	src.close()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://armycraft/maps"))
	var dst := FileAccess.open("res://armycraft/maps/battlemap.gd", FileAccess.WRITE)
	if dst == null:
		_say("Could not write into res://armycraft/maps")
		return
	dst.store_string(text)
	dst.close()
	ProjectSettings.set_setting("autoload/BattleMap", "*res://armycraft/maps/battlemap.gd")
	ProjectSettings.save()
	EditorInterface.get_resource_filesystem().scan()
	_say("Installed BattleMap into res://armycraft/maps. If the autoload is missing, restart Godot once.")
