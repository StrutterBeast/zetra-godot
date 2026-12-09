@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Tower Defense template. Source: templates/files/tower/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_tower", "title": "Tower Defense", "icon": "Path2D", "preview": "tower",
		"folder": "res://templates/tower", "root_type": "Node2D",
		"blurb": "Build towers beside a winding road to stop waves of enemies. Three towers: a fast Gun, a long-range Sniper and a splash-damage Cannon. Earn gold for every kill; lose a life for every enemy that gets through.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Tower Defense"}, {"key": "LIVES", "label": "Lives", "type": "int", "default": 20, "min": 1, "max": 200}, {"key": "GOLD", "label": "Starting gold", "type": "int", "default": 150, "min": 0, "max": 9999}],
		"files": [["tower/main.gd.tpl", "main.gd"]],
		"notes": "Controls: 1-3 choose a tower, click to build, Space starts the next wave. Change PATH in main.gd for a new road.",
	}
