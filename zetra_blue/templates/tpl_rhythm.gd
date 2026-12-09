@tool
extends "res://addons/zetra_blue/templates/tpl_base.gd"
## Rhythm Game template. Source: templates/files/rhythm/main.gd.tpl


func _def() -> Dictionary:
	return {
		"id": "tpl_rhythm", "title": "Rhythm Game", "icon": "AudioStreamPlayer", "preview": "rhythm",
		"folder": "res://templates/rhythm", "root_type": "Node2D",
		"blurb": "Four lanes, notes fall, press D F J K on the line. If you render a song in SoundCraft and put the .wav in your project, the game plays it and charts notes to its BPM. With no song, it makes its own beat so it works right away.",
		"options": [{"key": "TITLE", "label": "Game title", "type": "string", "default": "Beat Runner"}, {"key": "SONG", "label": "Song file (.wav / .ogg, optional)", "type": "string", "default": "res://soundcraft/rendered/song.wav", "tip": "Leave it empty or missing to use the generated beat."}, {"key": "BPM", "label": "Beats per minute", "type": "int", "default": 120, "min": 60, "max": 240}, {"key": "SECONDS", "label": "Length of the generated beat (s)", "type": "int", "default": 45, "min": 15, "max": 180}, {"key": "FALL", "label": "Fall time (s), lower = faster", "type": "float", "default": 1.6, "min": 0.6, "max": 3.0, "step": 0.1}, {"key": "DENSITY", "label": "Note density", "type": "float", "default": 0.55, "min": 0.15, "max": 0.95, "step": 0.05}],
		"files": [["rhythm/main.gd.tpl", "main.gd"]],
		"notes": "SoundCraft: FILE > Export the song as a .wav, move it into your project, and type its path above. Set BPM to the song's tempo. The chart is made from BPM only, not by listening to the song.",
	}
