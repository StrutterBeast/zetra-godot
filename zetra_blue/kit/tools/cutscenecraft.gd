@tool
extends "res://addons/zetra_blue/kit/timeline_tool.gd"
## CutsceneCraft (Zetra Green > Bolt): a timeline for camera moves, character moves, animations,
## dialogue (DialogCraft), sound and fades.


func _spec() -> Dictionary:
	return {
		"id": "cutscenecraft", "title": "CutsceneCraft", "icon": "Animation",
		"dir": "res://cutscenecraft", "file": "cutscenes.json", "noun": "cutscene",
		"types": ["wait", "dialog", "camera", "move", "anim", "sound", "fade", "signal", "call", "end"],
		"fields": {
			"wait": [["seconds", "Seconds", "line"]],
			"dialog": [["timeline", "DialogCraft timeline id", "line"]],
			"camera": [["node", "Camera node path (relative to the scene)", "line"], ["x", "X", "line"], ["y", "Y", "line"], ["zoom", "Zoom (optional)", "line"], ["seconds", "Seconds (0 = jump)", "line"]],
			"move": [["node", "Node path (relative to the scene)", "line"], ["x", "X", "line"], ["y", "Y", "line"], ["seconds", "Seconds (0 = jump)", "line"]],
			"anim": [["node", "AnimationPlayer path", "line"], ["animation", "Animation name", "line"], ["wait", "Wait until it ends", "opt:yes,no"]],
			"sound": [["path", "Sound file", "line"]],
			"fade": [["to", "Fade to", "opt:black,clear"], ["color", "Colour", "line"], ["seconds", "Seconds", "line"]],
			"signal": [["name", "Signal name", "line"]],
			"call": [["node", "Node path", "line"], ["method", "Method name", "line"]],
			"end": [],
		},
		"runtime": [["cutscene", "cutscene.gd"]],
		"autoload": ["Cutscene", "cutscene.gd"],
		"usage": "Use Cutscene.play(\"intro\") then await Cutscene.finished.",
	}


func _extra_check(_unused = null) -> PackedStringArray:
	var out := PackedStringArray()
	for id in _order:
		for e in _events_of(id):
			var t := String(e.get("type", ""))
			if (t == "camera" or t == "move" or t == "anim" or t == "call") and String(e.get("node", "")).strip_edges() == "":
				out.append("%s: a %s event has no node path." % [id, t])
			if t == "dialog" and String(e.get("timeline", "")).strip_edges() == "":
				out.append("%s: a dialog event has no timeline id." % id)
	return out
