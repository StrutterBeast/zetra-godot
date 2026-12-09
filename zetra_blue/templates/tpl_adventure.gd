@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Point-and-Click Adventure template. Source: templates/files/adventure/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_adventure", "title": "Point-and-Click Adventure", "icon": "Camera2D", "preview": "adventure",
		"folder": "res://templates/adventure", "root_type": "Node2D",
		"blurb": "A classic puzzle adventure. Click objects to look at them or take them, select an item from your bar and use it on something. The starter has three rooms, a locked door and a dark stair. Rewrite the ROOMS data to make your own story.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "The Cellar"}, {"key": "HINTS", "label": "Always outline clickable things", "type": "bool", "default": true}],
		"files": [["adventure/main.gd.tpl", "main.gd"]],
		"notes": "Everything is data in ROOMS: each hotspot has a name, a rectangle, a text, and optionally take / needs / go / win. The screen is 960 x 540.",
	}
