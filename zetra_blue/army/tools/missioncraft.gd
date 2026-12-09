@tool
extends "res://addons/zetra_blue/kit/timeline_tool.gd"
## MissionCraft (Zetra Army > Battlefield): a mission as a list of events: briefing, objectives, reinforcement waves, win and lose rules.


func _spec() -> Dictionary:
	return {
		"id": "missioncraft", "title": "MissionCraft", "icon": "Flag",
		"dir": "res://armycraft/missions", "file": "missions.json", "noun": "mission",
		"src": "res://addons/zetra_blue/army/runtime/%s.gd.tpl",
		"types": ["briefing", "objective", "wave", "win", "lose", "end"],
		"fields": {
			"briefing": [["text", "Briefing text", "line"]],
			"objective": [["id", "Objective id", "line"], ["kind", "Kind", "opt:capture,destroy,defend,reach,survive,escort"], ["target", "Target name (or * for any)", "line"], ["amount", "Amount", "line"], ["optional", "Optional", "opt:no,yes"], ["text", "Text shown to the player", "line"]],
			"wave": [["time", "Time (seconds)", "line"], ["unit", "Unit id", "line"], ["count", "Count", "line"], ["faction", "Faction id", "line"], ["marker", "Spawn marker (BattleMapCraft)", "line"]],
			"win": [["condition", "all_objectives or an objective id", "line"]],
			"lose": [["kind", "Kind", "opt:time_limit,units_lost_percent"], ["value", "Value", "line"]],
			"end": [],
		},
		"runtime": [["mission", "mission.gd"]],
		"autoload": ["Mission", "mission.gd"],
		"usage": "Use Mission.start(\"id\"), Mission.report(\"destroy\", \"target\") and connect to Mission.spawn_requested.",
	}


## Ids of another tool's data file, or [] if it does not exist (same helper as kit/data_tool.gd).
func _ids_from(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
		return ((parsed as Dictionary)["records"] as Dictionary).keys()
	return []


func _extra_check(_unused = null) -> PackedStringArray:
	var out := PackedStringArray()
	var units := _ids_from("res://armycraft/roster/units.json")
	var facs := _ids_from("res://armycraft/factions/factions.json")
	for id in _order:
		var ids := []
		var has_win := false
		for e in _events_of(id):
			var t := String(e.get("type", ""))
			if t == "objective":
				var oid := String(e.get("id", "")).strip_edges()
				if oid == "":
					out.append("%s: an objective has no id." % id)
				elif ids.has(oid):
					out.append("%s: two objectives are called '%s'." % [id, oid])
				ids.append(oid)
			elif t == "win":
				has_win = true
			elif t == "wave":
				var u := String(e.get("unit", "")).strip_edges()
				if not units.is_empty() and not units.has(u):
					out.append("%s: wave unit '%s' is not in RosterCraft." % [id, u])
				var f := String(e.get("faction", "")).strip_edges()
				if f != "" and not facs.is_empty() and not facs.has(f):
					out.append("%s: wave faction '%s' is not in FactionCraft." % [id, f])
		if not has_win:
			out.append("%s: no win event, the mission can never be won." % id)
	return out
