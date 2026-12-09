extends Node
## Config tables (written by ConfigCraft, autoload "Config"). Each table is CSV text with a header row.
##     Config.table("enemies")                    # Array of Dictionaries, one per row
##     Config.row("enemies", "goblin")            # the row whose first column is "goblin"
##     Config.value("enemies", "goblin", "hp")

const DATA_PATH := "res://configcraft/config.json"

var tables: Dictionary = {}
var _cache: Dictionary = {}


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			tables = (parsed as Dictionary).get("records", {})


func table(table_id: String) -> Array:
	if _cache.has(table_id):
		return _cache[table_id]
	var rows: Array = []
	var lines := String((tables.get(table_id, {}) as Dictionary).get("csv", "")).split("\n")
	var header: PackedStringArray = []
	for line in lines:
		if line.strip_edges() == "":
			continue
		var cells := line.split(",")
		if header.is_empty():
			for c in cells:
				header.append(c.strip_edges())
			continue
		var row := {}
		for i in header.size():
			row[header[i]] = _convert(cells[i].strip_edges() if i < cells.size() else "")
		rows.append(row)
	_cache[table_id] = rows
	return rows


func row(table_id: String, key: String) -> Dictionary:
	for r in table(table_id):
		if not (r as Dictionary).is_empty() and str((r as Dictionary).values()[0]) == key:
			return r
	return {}


func value(table_id: String, key: String, column: String, fallback = null):
	return row(table_id, key).get(column, fallback)


func _convert(s: String):
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	if s == "true":
		return true
	if s == "false":
		return false
	return s
