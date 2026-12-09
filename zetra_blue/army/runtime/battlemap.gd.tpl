extends Node
## BattleMap (written by BattleMapCraft, autoload "BattleMap"): loads a painted grid map and answers
## terrain, pathing and line-of-sight questions.
##     BattleMap.load_map("res://armycraft/maps/valley.json")
##     var path: Array = BattleMap.find_path(Vector2i(1, 1), Vector2i(10, 6))
##     BattleMap.cover_at(Vector2i(3, 4))       BattleMap.line_of_sight(Vector2i(1, 1), Vector2i(8, 3))
##     BattleMap.markers("spawn_A")             BattleMap.cell_to_world(Vector2i(2, 2))

var cols := 0
var rows := 0
var cell := 32.0
var terrain_defs: Dictionary = {}
var grid: Array = []
var marker_cells: Dictionary = {}
var _astar := AStarGrid2D.new()


func load_map(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("BattleMap: missing %s" % path)
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return false
	var d: Dictionary = parsed
	cols = int(d.get("cols", 0))
	rows = int(d.get("rows", 0))
	cell = float(d.get("cell", 32.0))
	terrain_defs = d.get("terrain", {})
	grid = d.get("grid", [])
	marker_cells = d.get("markers", {})
	_build_astar()
	return true


func _build_astar() -> void:
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, maxi(cols, 1), maxi(rows, 1))
	_astar.cell_size = Vector2(cell, cell)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.update()
	for y in rows:
		for x in cols:
			var c := Vector2i(x, y)
			var cost := move_cost(c)
			if cost <= 0.0:
				_astar.set_point_solid(c, true)
			else:
				_astar.set_point_weight_scale(c, cost)


func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows


func terrain_at(c: Vector2i) -> String:
	if not inside(c) or c.y >= grid.size():
		return ""
	var row: Array = grid[c.y]
	return String(row[c.x]) if c.x < row.size() else ""


func _def(c: Vector2i) -> Dictionary:
	return terrain_defs.get(terrain_at(c), {})


## 0 means the cell cannot be entered.
func move_cost(c: Vector2i) -> float:
	return float(_def(c).get("move", 1.0)) if inside(c) else 0.0


## 0 to 1, how much cover the cell gives.
func cover_at(c: Vector2i) -> float:
	return float(_def(c).get("cover", 0.0))


func blocks_los(c: Vector2i) -> bool:
	return bool(_def(c).get("blocks", false))


func find_path(from: Vector2i, to: Vector2i) -> Array:
	if not inside(from) or not inside(to):
		return []
	var out: Array = []
	for p in _astar.get_id_path(from, to):
		out.append(p)
	return out


## Walks a straight line between two cells; false if a blocking cell is in between.
func line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	var dx := absi(b.x - a.x)
	var dy := absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx - dy
	var c := a
	while c != b:
		var e2 := 2 * err
		if e2 > -dy:
			err -= dy
			c.x += sx
		if e2 < dx:
			err += dx
			c.y += sy
		if c != b and blocks_los(c):
			return false
	return true


## All cells carrying a marker name (for example "spawn_A").
func markers(marker_name: String) -> Array:
	var out: Array = []
	for key in marker_cells:
		if String(marker_cells[key]) == marker_name:
			var p := String(key).split(",")
			out.append(Vector2i(int(p[0]), int(p[1])))
	return out


func cell_to_world(c: Vector2i) -> Vector2:
	return Vector2(c.x + 0.5, c.y + 0.5) * cell


func world_to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / cell), floori(p.y / cell))
