@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## 2D Pixel Art Game template: a small platformer with crisp pixels and its own drawn sprites.


func _def() -> Dictionary:
	return {
		"preview": "pixel", "id": "tpl_pixel2d", "title": "2D Pixel Art Game", "icon": "Sprite2D",
		"folder": "res://templates/pixel2d", "root_type": "Node2D",
		"blurb": "A pixel-art platformer: run and jump across a level, collect coins, stomp slimes and reach the flag. The art is drawn from tiny text pictures inside main.gd (player, slime, coin, tiles), so you can repaint it by editing letters, or swap in your own PNGs. The game renders at a small size and scales up in whole steps, so pixels stay sharp.",
		"options": [
			{"key": "TITLE", "label": "Game title", "type": "string", "default": "My Pixel Game"},
			{"key": "LIVES", "label": "Lives", "type": "int", "default": 3, "min": 1, "max": 99},
			{"key": "RUN", "label": "Run speed", "type": "float", "default": 90.0, "min": 30, "max": 300, "step": 5},
			{"key": "JUMP", "label": "Jump strength", "type": "float", "default": 300.0, "min": 150, "max": 600, "step": 10},
			{"key": "VIEW_W", "label": "Pixel screen width", "type": "int", "default": 320, "min": 160, "max": 640, "step": 16},
			{"key": "VIEW_H", "label": "Pixel screen height", "type": "int", "default": 180, "min": 90, "max": 360, "step": 9},
		],
		"files": [["pixel2d/main.gd.tpl", "main.gd"]],
		"project_settings_label": "Apply pixel-art project settings (low-res screen, sharp scaling, nearest filter)",
		"project_settings": {
			"display/window/size/viewport_width": 320,
			"display/window/size/viewport_height": 180,
			"display/window/size/window_width_override": 1280,
			"display/window/size/window_height_override": 720,
			"display/window/stretch/mode": "viewport",
			"display/window/stretch/scale_mode": "integer",
			"rendering/textures/canvas_textures/default_texture_filter": 0,
			"rendering/2d/snap/snap_2d_transforms_to_pixel": true,
		},
		"notes": "Controls: A/D or arrows run, W / Up / Space jump, Enter restarts after a win or game over. The game also sets its own pixel screen size when it starts, so it looks right even if you skip the project settings.",
	}
