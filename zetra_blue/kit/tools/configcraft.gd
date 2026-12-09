@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## ConfigCraft (Zetra Green > Bolt): game-balance tables as CSV text, readable from code.


func _spec() -> Dictionary:
	return {
		"id": "configcraft", "title": "ConfigCraft", "icon": "GridContainer",
		"dir": "res://configcraft", "file": "config.json", "noun": "table", "label_key": "",
		"fields": [
			["csv", "Table (CSV)", "text", "id,hp,attack,gold\ngoblin,20,3,5\norc,45,8,15", "First line is the column names. Numbers and true/false are converted."],
			["csv_path", "CSV file", "path", "", "Optional res:// path used by Load CSV and Save CSV."],
		],
		"runtime": [["config", "config.gd"]],
		"autoload": ["Config", "config.gd"],
		"buttons": [["Load CSV", "_load_csv"], ["Save CSV", "_save_csv"]],
		"usage": "Use Config.table(\"enemies\"), Config.row(\"enemies\", \"goblin\"), Config.value(\"enemies\", \"goblin\", \"hp\").",
	}


func _load_csv() -> void:
	_write_back()
	var p := String(_current().get("csv_path", ""))
	if p == "" or not FileAccess.file_exists(p):
		_say("Set a CSV file that exists first.")
		return
	(_current())["csv"] = FileAccess.get_file_as_string(p)
	_dirty = true
	_fill()
	_say("Loaded %s." % p)


func _save_csv() -> void:
	_write_back()
	var p := String(_current().get("csv_path", ""))
	if p == "":
		_say("Set a CSV file path first.")
		return
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		_say("Could not write %s" % p)
		return
	f.store_string(String(_current().get("csv", "")))
	f.close()
	_say("Saved %s." % p)


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		var lines := String((_records[id] as Dictionary).get("csv", "")).split("\n")
		var cols := 0
		for i in lines.size():
			if lines[i].strip_edges() == "":
				continue
			var n := lines[i].split(",").size()
			if cols == 0:
				cols = n
			elif n != cols:
				out.append("%s line %d has %d columns, expected %d." % [id, i + 1, n, cols])
	return out
