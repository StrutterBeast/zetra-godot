extends Node
## Sky and weather (written by WeatherCraft, autoload "SkyWeather"). It controls the node that is in the
## group "world_env" (a WorldEnvironment) and the one in the group "sun" (a DirectionalLight3D).
##     SkyWeather.set_weather("rain", 3.0)     # blend to a preset over 3 seconds
##     SkyWeather.time = 18.0                  # hour of the day, 0 to 24
##     SkyWeather.day_minutes = 10.0           # real minutes per game day (0 = time stands still)
## Presets are edited in WeatherCraft (res://weathercraft/weather.json).

signal weather_changed(name: String)

const DATA_PATH := "res://weathercraft/weather.json"

var presets: Dictionary = {}
var current := ""
var time := 12.0
var day_minutes := 10.0

var _fog_density := 0.0
var _fog_color := Color(0.7, 0.75, 0.8)
var _ambient := Color(0.5, 0.5, 0.55)
var _ambient_energy := 1.0
var _sun_energy := 1.0
var _sun_color := Color.WHITE
var _tween: Tween


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			presets = (parsed as Dictionary).get("records", {})
			var first: Array = (parsed as Dictionary).get("order", [])
			if not first.is_empty():
				set_weather(String(first[0]), 0.0)


func set_weather(name: String, blend_seconds: float = 2.0) -> void:
	if not presets.has(name):
		push_warning("SkyWeather: no preset called '%s'" % name)
		return
	current = name
	var p: Dictionary = presets[name]
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	var secs := maxf(0.001, blend_seconds)
	_tween.tween_property(self, "_fog_density", float(p.get("fog_density", 0.0)), secs)
	_tween.tween_property(self, "_fog_color", Color.from_string(String(p.get("fog_color", "#b3bfcc")), Color.GRAY), secs)
	_tween.tween_property(self, "_ambient", Color.from_string(String(p.get("ambient_color", "#808090")), Color.GRAY), secs)
	_tween.tween_property(self, "_ambient_energy", float(p.get("ambient_energy", 1.0)), secs)
	_tween.tween_property(self, "_sun_energy", float(p.get("sun_energy", 1.0)), secs)
	_tween.tween_property(self, "_sun_color", Color.from_string(String(p.get("sun_color", "#ffffff")), Color.WHITE), secs)
	weather_changed.emit(name)


func _process(delta: float) -> void:
	if day_minutes > 0.0:
		time = fposmod(time + delta * 24.0 / (day_minutes * 60.0), 24.0)
	var we := get_tree().get_first_node_in_group("world_env") as WorldEnvironment
	var sun := get_tree().get_first_node_in_group("sun") as DirectionalLight3D
	var daylight := clampf(sin((time - 6.0) / 24.0 * TAU) * 1.4, 0.0, 1.0)
	if sun != null:
		sun.rotation_degrees.x = -((time - 6.0) / 24.0) * 360.0
		sun.light_energy = _sun_energy * daylight
		sun.light_color = _sun_color
	if we != null and we.environment != null:
		var env := we.environment
		env.fog_enabled = _fog_density > 0.0005
		env.fog_density = _fog_density
		env.fog_light_color = _fog_color * Color(1, 1, 1).lerp(Color(0.25, 0.28, 0.4), 1.0 - daylight)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = _ambient
		env.ambient_light_energy = _ambient_energy * lerpf(0.25, 1.0, daylight)
