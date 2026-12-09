@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## RosterCraft (Zetra Army > Forces): your unit types with game stats (hp, armor, attack, speed, cost...).
## All numbers are your own game-balance values.


func _spec() -> Dictionary:
	return {
		"id": "rostercraft", "title": "RosterCraft", "icon": "Groups",
		"dir": "res://armycraft/roster", "file": "units.json", "noun": "unit", "label_key": "name",
		"src": "res://addons/zetra_blue/army/runtime/%s.gd.tpl",
		"fields": [
			["name", "Name", "line", "New unit"],
			["faction", "Faction id", "line", "", "A FactionCraft id. Leave empty for a unit anyone can use."],
			["class", "Class", "opt:infantry,armor,artillery,air,naval,support", "infantry"],
			["hp", "Health", "float", 100.0],
			["armor", "Armor", "float", 0.0],
			["attack", "Attack", "float", 10.0],
			["accuracy", "Accuracy (0 to 1)", "float", 0.6],
			["range", "Range", "float", 150.0],
			["speed", "Speed", "float", 60.0],
			["vision", "Vision", "float", 200.0],
			["morale", "Morale", "float", 100.0],
			["ammo", "Ammo", "float", 100.0],
			["cost", "Cost", "int", 100],
			["upkeep", "Upkeep per minute", "int", 0],
			["tags", "Tags", "line", "", "Words you use in your own code, like scout, transport, heavy."],
		],
		"runtime": [["roster", "roster.gd"]],
		"autoload": ["Roster", "roster.gd"],
		"usage": "Use Roster.stat(\"id\", \"hp\"), Roster.of_class(\"armor\"), Roster.make_state(\"id\").",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	var known := _ids_from("res://armycraft/factions/factions.json")
	for id in _order:
		var r: Dictionary = _records[id]
		var f := String(r.get("faction", "")).strip_edges()
		if f != "" and not known.is_empty() and not known.has(f):
			out.append("%s: faction '%s' is not in FactionCraft." % [id, f])
		if float(r.get("hp", 0.0)) <= 0.0:
			out.append("%s: health must be above 0." % id)
		var acc := float(r.get("accuracy", 0.0))
		if acc < 0.0 or acc > 1.0:
			out.append("%s: accuracy should be between 0 and 1." % id)
	return out
