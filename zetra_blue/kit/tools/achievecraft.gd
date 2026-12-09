@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## AchieveCraft (Zetra Green > Bolt): achievements and stats, plus a popup and a list screen.


func _spec() -> Dictionary:
	return {
		"id": "achievecraft", "title": "AchieveCraft", "icon": "Favorites",
		"dir": "res://achievecraft", "file": "achievements.json", "noun": "achievement", "label_key": "title",
		"fields": [
			["title", "Title", "line", "New achievement"],
			["description", "Description", "text", ""],
			["stat", "Stat counted", "line", "", "Name of a stat, like enemies_killed. Leave empty to unlock it from code."],
			["goal", "Goal", "int", 1, "Unlocks when the stat reaches this number."],
			["hidden", "Hidden until unlocked", "bool", false],
			["icon", "Icon", "path", ""],
		],
		"runtime": [["achievements", "achievements.gd"], ["achievement_list", "achievement_list.gd"]],
		"autoload": ["Achievements", "achievements.gd"],
		"usage": "Use Achievements.add_stat(\"enemies_killed\") or Achievements.unlock(\"id\"). A popup shows by itself. Add the list with add_child(preload(\"res://achievecraft/achievement_list.gd\").new()).",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		var r: Dictionary = _records[id]
		if String(r.get("stat", "")) != "" and int(r.get("goal", 0)) <= 0:
			out.append("%s counts a stat but its goal is 0." % id)
	return out
