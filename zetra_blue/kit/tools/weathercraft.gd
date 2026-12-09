@tool
extends "res://addons/zetra_blue/kit/data_tool.gd"
## WeatherCraft (Zetra Green > Worlds): weather presets and a day/night cycle for 3D scenes.


func _spec() -> Dictionary:
	return {
		"id": "weathercraft", "title": "WeatherCraft", "icon": "WorldEnvironment",
		"dir": "res://weathercraft", "file": "weather.json", "noun": "weather", "label_key": "",
		"fields": [
			["fog_density", "Fog density", "float", 0.0, "0 is no fog. Try 0.01 for mist and 0.05 for thick fog."],
			["fog_color", "Fog colour", "color", "#b3bfcc"],
			["ambient_color", "Ambient light colour", "color", "#808090"],
			["ambient_energy", "Ambient light strength", "float", 1.0],
			["sun_energy", "Sun strength", "float", 1.0],
			["sun_color", "Sun colour", "color", "#ffffff"],
		],
		"runtime": [["weather", "weather.gd"]],
		"autoload": ["SkyWeather", "weather.gd"],
		"buttons": [["Add standard presets", "_add_standard"]],
		"usage": "Put your WorldEnvironment in the group 'world_env' and your DirectionalLight3D in 'sun'. Then SkyWeather.set_weather(\"rain\", 3.0). The first preset is the starting weather.",
	}


func _add_standard() -> void:
	var presets := {
		"clear": {"fog_density": 0.0, "fog_color": "#b3bfcc", "ambient_color": "#8090a8", "ambient_energy": 1.0, "sun_energy": 1.2, "sun_color": "#fff4e0"},
		"cloudy": {"fog_density": 0.004, "fog_color": "#a0a8b0", "ambient_color": "#707880", "ambient_energy": 0.9, "sun_energy": 0.6, "sun_color": "#e0e4ea"},
		"rain": {"fog_density": 0.015, "fog_color": "#6a7480", "ambient_color": "#505860", "ambient_energy": 0.8, "sun_energy": 0.3, "sun_color": "#b0b8c8"},
		"fog": {"fog_density": 0.05, "fog_color": "#c8ccd0", "ambient_color": "#909498", "ambient_energy": 0.9, "sun_energy": 0.4, "sun_color": "#e8e8e8"},
		"storm": {"fog_density": 0.02, "fog_color": "#3c4450", "ambient_color": "#30343c", "ambient_energy": 0.6, "sun_energy": 0.15, "sun_color": "#8890a0"},
	}
	for id in presets:
		if not _records.has(id):
			_records[id] = presets[id]
			_order.append(id)
	_dirty = true
	_refresh_list()
	_say("Added the standard presets that were missing.")
