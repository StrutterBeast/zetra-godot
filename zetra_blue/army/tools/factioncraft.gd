@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## FactionCraft (Zetra Army > Forces): sides in your game, their colour, starting resources and who is hostile to whom.


func _spec() -> Dictionary:
	return {
		"id": "factioncraft", "title": "FactionCraft", "icon": "Flag",
		"dir": "res://armycraft/factions", "file": "factions.json", "noun": "faction", "label_key": "name",
		"src": "res://addons/zetra_blue/army/runtime/%s.gd.tpl",
		"fields": [
			["name", "Name", "line", "New faction"],
			["color", "Colour", "color", "#4a7fd1"],
			["doctrine", "Default doctrine id", "line", "", "A DoctrineCraft id the AI of this side uses."],
			["resources", "Starting resources", "line", "", "Like ammo:100, fuel:50, money:500."],
			["relations", "Relations", "line", "", "Like south:enemy, west:ally. Anything not listed is neutral."],
			["notes", "Notes", "text", ""],
		],
		"runtime": [["factions", "factions.gd"]],
		"autoload": ["Factions", "factions.gd"],
		"usage": "Use Factions.color(\"id\"), Factions.relation(\"a\", \"b\"), Factions.is_hostile(\"a\", \"b\").",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		var rel := _pairs(String((_records[id] as Dictionary).get("relations", "")), ":")
		for other in rel:
			if not _records.has(other):
				out.append("%s: relation to '%s' which is not a faction." % [id, other])
			elif not ["ally", "enemy", "neutral"].has(String(rel[other])):
				out.append("%s: relation to '%s' must be ally, enemy or neutral." % [id, other])
	return out
