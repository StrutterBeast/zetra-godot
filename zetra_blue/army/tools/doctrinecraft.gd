@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## DoctrineCraft (Zetra Army > Command): rule lists that decide what a unit's AI does.
## Each rule is "condition -> action"; the first true rule wins.

const SAMPLE := "hp_pct < 30 -> retreat\nenemy_dist < 50 and in_cover -> hold_and_fire\nenemy_dist < 150 -> advance\nelse -> patrol"


func _spec() -> Dictionary:
	return {
		"id": "doctrinecraft", "title": "DoctrineCraft", "icon": "Script",
		"dir": "res://armycraft/doctrine", "file": "doctrine.json", "noun": "doctrine", "label_key": "name",
		"src": "res://addons/zetra_blue/army/runtime/%s.gd.tpl",
		"fields": [
			["name", "Name", "line", "New doctrine"],
			["rules", "Rules", "text", SAMPLE, "One per line: condition -> action. Conditions use the names in the state you pass to Doctrine.decide. Lines starting with # are ignored."],
		],
		"runtime": [["doctrine", "doctrine.gd"]],
		"autoload": ["Doctrine", "doctrine.gd"],
		"usage": "Use Doctrine.decide(\"id\", {\"hp_pct\": 40, \"enemy_dist\": 120}) and act on the text it returns.",
	}


func _extra_check() -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		var n := 0
		var has_else := false
		for line in String((_records[id] as Dictionary).get("rules", "")).split("\n"):
			var t := line.strip_edges()
			if t == "" or t.begins_with("#"):
				continue
			n += 1
			var at := t.find("->")
			if at < 0:
				out.append("%s: '%s' has no '->'." % [id, t])
				continue
			var cond := t.substr(0, at).strip_edges()
			if cond == "else":
				has_else = true
			elif cond == "":
				out.append("%s: a rule has no condition." % id)
			elif t.substr(at + 2).strip_edges() == "":
				out.append("%s: '%s' has no action." % [id, cond])
			else:
				if cond.count("(") != cond.count(")"):
					out.append("%s: the brackets in '%s' do not match." % [id, cond])
		if n == 0:
			out.append("%s: no rules." % id)
		elif not has_else:
			out.append("%s: no 'else' rule, so unmatched states will 'hold'." % id)
	return out
