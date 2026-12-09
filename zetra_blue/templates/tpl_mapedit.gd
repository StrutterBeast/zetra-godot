@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Map editor for the RPG map and the pixel-art platformer level: paint tiles instead of editing text.
## It reads the MAP (RPG) or LEVEL (platformer) block out of a created main.gd, lets you paint it, and
## writes it back. Left click paints, right click erases, drag to paint a line of tiles.

const KINDS := {
	"RPG map": {
		"const": "MAP", "path": "res://templates/rpg/main.gd", "single": ["P"],
		"tiles": {"#": ["Wall", Color("52525f")], "~": ["Water", Color("2f6fb5")], "T": ["Tree", Color("2f6b2f")],
			".": ["Floor", Color("5c8f4a")], "P": ["Hero start", Color("4da3ff")], "N": ["Villager", Color("e0b84a")],
			"E": ["Monster", Color("c44d4d")], "C": ["Chest", Color("d49a3c")]},
	},
	"Platformer level": {
		"const": "LEVEL", "path": "res://templates/pixel2d/main.gd", "single": ["P", "F"],
		"tiles": {"#": ["Ground", Color("8a5a2b")], "B": ["Brick", Color("c8643c")], "o": ["Coin", Color("ffd23c")],
			"e": ["Slime", Color("4caf3a")], ".": ["Empty", Color("6cb4ff")], "P": ["Start", Color("e03c3c")], "F": ["Goal flag", Color("ffffff")]},
	},
}


class Grid extends Control:
	var rows: Array = []      # Array of Array[String]
	var tiles: Dictionary = {}
	var cell := 22
	var brush := "#"
	var single: Array = []
	signal changed

	func set_rows(r: Array) -> void:
		rows = r
		custom_minimum_size = Vector2((r[0].size() if r.size() > 0 else 1) * cell, r.size() * cell)
		queue_redraw()

	func _draw() -> void:
		for y in rows.size():
			for x in (rows[y] as Array).size():
				var ch: String = rows[y][x]
				var col: Color = (tiles[ch][1] as Color) if tiles.has(ch) else Color.MAGENTA
				draw_rect(Rect2(x * cell, y * cell, cell - 1, cell - 1), col)
				if ch != "." and ch != "#" and ch != "~":
					draw_string(ThemeDB.fallback_font, Vector2(x * cell + 5, y * cell + cell - 6), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)

	func _gui_input(ev: InputEvent) -> void:
		if (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventMouseMotion and ev.button_mask != 0):
			var left: bool = ev.button_index == MOUSE_BUTTON_LEFT if ev is InputEventMouseButton else (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
			var x := int(ev.position.x) / cell
			var y := int(ev.position.y) / cell
			if y < 0 or y >= rows.size() or x < 0 or x >= (rows[y] as Array).size():
				return
			var ch := brush if left else "."
			if ch in single:
				for yy in rows.size():
					for xx in (rows[yy] as Array).size():
						if rows[yy][xx] == ch:
							rows[yy][xx] = "."
			rows[y][x] = ch
			changed.emit()
			queue_redraw()


var _kind: OptionButton
var _path: LineEdit
var _grid: Grid
var _palette: HBoxContainer
var _w: SpinBox
var _h: SpinBox
var _status: Label


func _get_id() -> String:
	return "tpl_mapedit"


func _get_title() -> String:
	return "Map editor"


func _get_icon_name() -> String:
	return "TileMapLayer"


func _register() -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	add_child(top)
	_kind = OptionButton.new()
	for k in KINDS:
		_kind.add_item(String(k))
	_kind.item_selected.connect(func(_i): _on_kind())
	top.add_child(_kind)
	_path = LineEdit.new()
	_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_path)
	top.add_child(_btn("Load", _load))
	top.add_child(_btn("Save", _save))
	var sz := HBoxContainer.new()
	add_child(sz)
	var l1 := Label.new()
	l1.text = "Width"
	sz.add_child(l1)
	_w = _spin(10, 200, 24)
	sz.add_child(_w)
	var l2 := Label.new()
	l2.text = "Height"
	sz.add_child(l2)
	_h = _spin(6, 60, 13)
	sz.add_child(_h)
	sz.add_child(_btn("Resize", _resize))
	_palette = HBoxContainer.new()
	_palette.add_theme_constant_override("separation", 4)
	add_child(_palette)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	_grid = Grid.new()
	scroll.add_child(_grid)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_on_kind()


func _spin(lo: int, hi: int, v: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = v
	return s


func _btn(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b


func _cfg() -> Dictionary:
	return KINDS[_kind.get_item_text(_kind.selected)]


func _on_kind() -> void:
	var c := _cfg()
	_path.text = String(c["path"])
	_grid.tiles = c["tiles"]
	_grid.single = c["single"]
	_grid.brush = "#"
	for ch in _palette.get_children():
		ch.queue_free()
	for k in (c["tiles"] as Dictionary):
		var info: Array = c["tiles"][k]
		var b := Button.new()
		b.text = "%s  %s" % [k, info[0]]
		b.toggle_mode = true
		b.button_pressed = (k == "#")
		b.pressed.connect(func():
			_grid.brush = String(k)
			for o in _palette.get_children():
				(o as Button).button_pressed = (o == b))
		_palette.add_child(b)
	_load()


func _block_bounds(text: String, const_name: String) -> Vector2i:
	var start := text.find("const %s := [" % const_name)
	if start < 0:
		return Vector2i(-1, -1)
	var end := text.find("\n]", start)
	return Vector2i(start, end + 2)


func _load() -> void:
	var path := _path.text.strip_edges()
	if not FileAccess.file_exists(path):
		_grid.set_rows([])
		_status.text = "%s does not exist yet. Create the template first, then load its map here." % path
		return
	var text := FileAccess.get_file_as_string(path)
	var b := _block_bounds(text, String(_cfg()["const"]))
	if b.x < 0:
		_status.text = "Could not find the %s block in that file." % _cfg()["const"]
		return
	var rows: Array = []
	for line in text.substr(b.x, b.y - b.x).split("\n"):
		var q1 := line.find("\"")
		var q2 := line.rfind("\"")
		if q1 >= 0 and q2 > q1:
			rows.append(Array(line.substr(q1 + 1, q2 - q1 - 1).split("")))
	_grid.set_rows(rows)
	if rows.size() > 0:
		_w.value = (rows[0] as Array).size()
		_h.value = rows.size()
	_status.text = "Loaded %d x %d from %s." % [(_w.value), (_h.value), path]


func _resize() -> void:
	var nw := int(_w.value)
	var nh := int(_h.value)
	var rows: Array = []
	for y in nh:
		var r: Array = []
		for x in nw:
			r.append(_grid.rows[y][x] if y < _grid.rows.size() and x < (_grid.rows[y] as Array).size() else ".")
		rows.append(r)
	_grid.set_rows(rows)


func _save() -> void:
	var path := _path.text.strip_edges()
	if not FileAccess.file_exists(path) or _grid.rows.is_empty():
		_status.text = "Nothing to save."
		return
	var text := FileAccess.get_file_as_string(path)
	var cname := String(_cfg()["const"])
	var b := _block_bounds(text, cname)
	if b.x < 0:
		_status.text = "Could not find the %s block in that file." % cname
		return
	var out := "const %s := [\n" % cname
	for r in _grid.rows:
		out += "\t\"%s\",\n" % "".join(r)
	out += "]"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_status.text = "Could not write %s." % path
		return
	f.store_string(text.substr(0, b.x) + out + text.substr(b.y))
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	_status.text = "Saved to %s. Press Play on the template to try it." % path
