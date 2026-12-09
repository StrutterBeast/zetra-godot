@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## SupplyCraft (Zetra Army > Command): resource types (ammo, fuel, rations, money) with start amount, cap and regeneration.


func _spec() -> Dictionary:
	return {
		"id": "supplycraft", "title": "SupplyCraft", "icon": "Package",
		"dir": "res://armycraft/supply", "file": "supply.json", "noun": "resource", "label_key": "name",
		"src": "res://addons/zetra_blue/army/runtime/%s.gd.tpl",
		"fields": [
			["name", "Name", "line", "New resource"],
			["start", "Start amount", "float", 100.0],
			["max", "Maximum", "float", 1000.0],
			["regen", "Regeneration per second", "float", 0.0, "Negative drains it over time."],
			["notes", "Notes", "text", ""],
		],
		"runtime": [["supply", "supply.gd"]],
		"autoload": ["Supply", "supply.gd"],
		"usage": "Use Supply.setup_faction(\"id\"), Supply.spend(\"id\", \"ammo\", 10), Supply.tick(delta).",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		var r: Dictionary = _records[id]
		if float(r.get("start", 0.0)) > float(r.get("max", 0.0)):
			out.append("%s: the start amount is above the maximum." % id)
	return out
