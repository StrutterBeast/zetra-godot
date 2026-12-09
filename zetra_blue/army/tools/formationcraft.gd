@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## FormationCraft (Zetra Army > Forces): groups of units (squad, platoon, fleet) and how they line up.


func _spec() -> Dictionary:
	return {
		"id": "formationcraft", "title": "FormationCraft", "icon": "Groups",
		"dir": "res://armycraft/formations", "file": "formations.json", "noun": "formation", "label_key": "name",
		"src": "res://addons/zetra_blue/army/runtime/%s.gd.tpl",
		"fields": [
			["name", "Name", "line", "New formation"],
			["composition", "Units", "text", "", "One per line: unit id | count. Like rifle_squad | 3"],
			["commander", "Commander unit id (optional)", "line", ""],
			["shape", "Shape", "opt:line,column,wedge,circle,box", "line"],
		],
		"runtime": [["formations", "formations.gd"]],
		"autoload": ["Formations", "formations.gd"],
		"usage": "Use Formations.roster(\"id\") and Formations.offsets(\"id\", count, spacing).",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	var known := _ids_from("res://armycraft/roster/units.json")
	for id in _order:
		var r: Dictionary = _records[id]
		var lines := String(r.get("composition", "")).split("\n")
		var any := false
		for line in lines:
			var p := line.split("|")
			var u := p[0].strip_edges()
			if u == "":
				continue
			any = true
			if not known.is_empty() and not known.has(u):
				out.append("%s: '%s' is not in RosterCraft." % [id, u])
			if p.size() > 1 and not p[1].strip_edges().is_valid_int():
				out.append("%s: the count for '%s' is not a whole number." % [id, u])
		if not any:
			out.append("%s: no units listed." % id)
	return out
