@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Racing template. Source: templates/files/racing/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_racing", "title": "Racing", "icon": "VehicleBody3D", "preview": "racing",
		"folder": "res://templates/racing", "root_type": "Node2D",
		"blurb": "A top-down circuit race against computer drivers. Stay on the road (grass slows you), complete the laps and beat the rivals. The track is made from a list of points so you can reshape it.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Top Down Racer"}, {"key": "LAPS", "label": "Laps", "type": "int", "default": 3, "min": 1, "max": 20}, {"key": "TOP_SPEED", "label": "Top speed", "type": "float", "default": 420.0, "min": 150, "max": 1000, "step": 10}, {"key": "RIVALS", "label": "Rival cars", "type": "int", "default": 3, "min": 0, "max": 7}, {"key": "AI_SKILL", "label": "Rival skill (0.5 easy, 1 hard)", "type": "float", "default": 0.8, "min": 0.4, "max": 1.0, "step": 0.05}],
		"files": [["racing/main.gd.tpl", "main.gd"]],
		"notes": "Controls: W / S gas and brake, A / D steer, Enter restarts after the finish.",
	}
