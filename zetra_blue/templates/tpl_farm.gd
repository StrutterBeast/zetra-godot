@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Farming Sim template. Source: templates/files/farm/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_farm", "title": "Farming Sim", "icon": "Tree", "preview": "farm",
		"folder": "res://templates/farm", "root_type": "Node2D",
		"blurb": "Till soil, plant wheat, carrots and pumpkins, water them, and harvest when ripe. Crops only grow on days after they were watered. Earn gold to reach your goal. Energy refills when you sleep.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Little Farm"}, {"key": "GOLD", "label": "Starting gold", "type": "int", "default": 50, "min": 0, "max": 9999}, {"key": "ENERGY", "label": "Energy per day", "type": "int", "default": 20, "min": 5, "max": 200}, {"key": "GOAL", "label": "Gold goal", "type": "int", "default": 1000, "min": 100, "max": 99999, "step": 100}],
		"files": [["farm/main.gd.tpl", "main.gd"]],
		"notes": "Controls: 1 Hoe, 2 Water, 3-5 Plant wheat / carrot / pumpkin, 6 Harvest, Space or N ends the day.",
	}
