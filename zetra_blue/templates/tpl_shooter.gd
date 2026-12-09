@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Top-down Shooter template. Source: templates/files/shooter/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_shooter", "title": "Top-down Shooter", "icon": "Sprite2D", "preview": "shooter",
		"folder": "res://templates/shooter", "root_type": "Node2D",
		"blurb": "An arena shooter. Move with WASD, aim with the mouse, hold left click to fire. Waves of enemies rush you from the edges; bigger ones take several hits. Score points, survive as long as you can.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Arena Shooter"}, {"key": "HP", "label": "Hit points", "type": "int", "default": 5, "min": 1, "max": 99}, {"key": "SPEED", "label": "Move speed", "type": "float", "default": 260.0, "min": 80, "max": 800, "step": 10}, {"key": "FIRE_DELAY", "label": "Seconds between shots", "type": "float", "default": 0.15, "min": 0.03, "max": 1.0, "step": 0.01}, {"key": "WAVE_SIZE", "label": "Enemies in first wave", "type": "int", "default": 5, "min": 1, "max": 50}],
		"files": [["shooter/main.gd.tpl", "main.gd"]],
		"notes": "Controls: WASD move, mouse aim, hold left click to shoot, Enter restarts.",
	}
