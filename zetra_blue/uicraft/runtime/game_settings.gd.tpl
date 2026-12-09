extends Node
## GameSettings (written by UICraft). Audio volumes, display, language and key bindings, saved to
## user://settings.cfg and applied at startup in every scene (it is an autoload).
## From your game:  GameSettings.set_volume("Music", 0.5)   GameSettings.set_fullscreen(true)
##                  GameSettings.rebind("jump", event)       GameSettings.describe("jump")

signal changed
## Fired when any setting from the catalog changes (also once per setting at startup).
signal setting_changed(id: String, value: Variant)

const PATH := "user://settings.cfg"
const CONFIG_PATH := "res://uicraft/ui_config.json"
const KINDS := ["key", "mouse", "pad"]

var cfg := ConfigFile.new()
var ui: Dictionary = {}
var _items := {}            # id -> catalog row (a Dictionary)
var _overlay: CanvasLayer
var _fps_label: Label
var _dark: ColorRect
var _light: ColorRect
var _cb_rect: ColorRect
var _cb_mat: ShaderMaterial
var _was_muted := false
var defaults := {}          # action -> the events your Input Map had before any rebinding


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists(CONFIG_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
		if parsed is Dictionary:
			ui = parsed
	for a in actions():
		if InputMap.has_action(String(a)):
			defaults[String(a)] = InputMap.action_get_events(String(a))
	for g in ui.get("catalog", []):
		for it in g.get("items", []):
			_items[String(it["id"])] = it
	cfg.load(PATH)
	apply_all()
	get_tree().node_added.connect(_on_node_added)


## Whether a part of the Settings screen is switched on in UICraft (all on by default):
## "audio", "fullscreen", "vsync", "controls", "language", "reset".
func feature(name: String) -> bool:
	var fallback := true
	if _items.has(name):
		fallback = bool((_items[name] as Dictionary).get("on", true))
	return bool(ui.get("set_" + name, fallback))


func buses() -> Array:
	var b = ui.get("buses", ["Master", "Music", "SFX"])
	return b if b is Array else ["Master"]


func actions() -> Array:
	if not feature("controls"):
		return []
	var a = ui.get("actions", [])
	return a if a is Array else []


## [[code, name], ...]. From the UICraft "Languages" box ("en:English, fr:Francais"), or, if that is
## empty, every language your translations provide.
func languages() -> Array:
	var out: Array = []
	var list = ui.get("languages", [])
	if list is Array and not (list as Array).is_empty():
		for item in list:
			var parts := String(item).split(":")
			out.append([parts[0].strip_edges(), parts[1].strip_edges() if parts.size() > 1 else parts[0].strip_edges()])
	else:
		for code in TranslationServer.get_loaded_locales():
			out.append([code, TranslationServer.get_locale_name(code)])
	return out


func apply_all() -> void:
	for b in buses():
		_ensure_bus(String(b))
		set_volume(String(b), get_volume(String(b)), false)
	set_fullscreen(get_fullscreen(), false)
	set_vsync(get_vsync(), false)
	if cfg.has_section_key("game", "language"):
		TranslationServer.set_locale(String(cfg.get_value("game", "language")))
	_apply_bindings()
	for id in _items:
		if bool((_items[id] as Dictionary).get("auto", false)) and cfg.has_section_key("opts", String(id)):
			apply_item(String(id), false)


func save() -> void:
	cfg.save(PATH)
	changed.emit()


# --- audio -------------------------------------------------------------------------------------------

func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, "Master")


func get_volume(bus_name: String) -> float:
	return float(cfg.get_value("audio", bus_name, 1.0))


func set_volume(bus_name: String, linear: float, store := true) -> void:
	var i := AudioServer.get_bus_index(bus_name)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(i, linear <= 0.001)
	cfg.set_value("audio", bus_name, linear)
	if store:
		save()


# --- display and language ---------------------------------------------------------------------------

func get_fullscreen() -> bool:
	return bool(cfg.get_value("display", "fullscreen", false))


func set_fullscreen(on: bool, store := true) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	cfg.set_value("display", "fullscreen", on)
	if store:
		save()


func get_vsync() -> bool:
	return bool(cfg.get_value("display", "vsync", true))


func set_vsync(on: bool, store := true) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)
	cfg.set_value("display", "vsync", on)
	if store:
		save()


func get_language() -> String:
	return String(cfg.get_value("game", "language", TranslationServer.get_locale()))


func set_language(code: String, store := true) -> void:
	TranslationServer.set_locale(code)
	cfg.set_value("game", "language", code)
	if store:
		save()


# --- key bindings -------------------------------------------------------------------------------------

func _kind(ev: InputEvent) -> String:
	if ev is InputEventKey:
		return "key"
	if ev is InputEventMouseButton:
		return "mouse"
	if ev is InputEventJoypadButton:
		return "pad"
	return ""


func _code(ev: InputEvent) -> int:
	if ev is InputEventKey:
		return int((ev as InputEventKey).physical_keycode)
	if ev is InputEventMouseButton:
		return int((ev as InputEventMouseButton).button_index)
	return int((ev as InputEventJoypadButton).button_index)


func _make_event(kind: String, code: int) -> InputEvent:
	if kind == "key":
		var k := InputEventKey.new()
		k.physical_keycode = code as Key
		return k
	if kind == "mouse":
		var m := InputEventMouseButton.new()
		m.button_index = code as MouseButton
		return m
	var j := InputEventJoypadButton.new()
	j.button_index = code as JoyButton
	return j


func _replace_kind(action: String, kind: String, ev: InputEvent) -> void:
	for e in InputMap.action_get_events(action):
		if _kind(e) == kind:
			InputMap.action_erase_event(action, e)
	InputMap.action_add_event(action, ev)


func _apply_bindings() -> void:
	for a in actions():
		var action := String(a)
		if not InputMap.has_action(action):
			continue
		for kind in KINDS:
			var key := "%s:%s" % [action, kind]
			if cfg.has_section_key("input", key):
				_replace_kind(action, kind, _make_event(kind, int(cfg.get_value("input", key))))


func rebind(action: String, ev: InputEvent) -> void:
	var kind := _kind(ev)
	if kind == "" or not InputMap.has_action(action):
		return
	_replace_kind(action, kind, ev)
	cfg.set_value("input", "%s:%s" % [action, kind], _code(ev))
	save()


func describe(action: String) -> String:
	var parts: PackedStringArray = []
	if InputMap.has_action(action):
		for e in InputMap.action_get_events(action):
			parts.append(e.as_text().replace(" (Physical)", ""))
	return " / ".join(parts.slice(0, 2)) if not parts.is_empty() else "(unbound)"


func reset_bindings() -> void:
	if cfg.has_section("input"):
		cfg.erase_section("input")
	for a in defaults:
		InputMap.action_erase_events(a)
		for ev in defaults[a]:
			InputMap.action_add_event(a, ev)
	save()


func reset_all() -> void:
	cfg.clear()
	for b in buses():
		set_volume(String(b), 1.0, false)
	set_fullscreen(false, false)
	set_vsync(true, false)
	reset_bindings()
	for id in _items:
		if bool((_items[id] as Dictionary).get("auto", false)) and not ["resolution", "audio_device", "quality", "fullscreen", "vsync", "language"].has(String(id)):
			apply_item(String(id), false)
	for id in _items:
		setting_changed.emit(String(id), get_value(String(id)))


# --- every other setting (the catalog) --------------------------------------------------------------

## The current value of a catalog setting: a bool for on/off, a float for a slider, an int (the position) for a list.
## A setting that is switched off in UICraft returns its default.
func get_value(id: String) -> Variant:
	var it: Dictionary = _items.get(id, {})
	var def: Variant = it.get("def", false)
	if id == "fullscreen":
		return get_fullscreen()
	if id == "vsync":
		return get_vsync()
	if id == "language":
		return get_language()
	if not feature(id):
		return def
	var v: Variant = cfg.get_value("opts", id, def)
	match String(it.get("kind", "t")):
		"t":
			return bool(v)
		"s":
			return float(v)
		"o", "res", "audiodev":
			return int(v)
	return v


func set_value(id: String, value: Variant, store := true) -> void:
	if id == "fullscreen":
		set_fullscreen(bool(value), store)
	elif id == "vsync":
		set_vsync(bool(value), store)
	elif id == "language":
		set_language(String(value), store)
	else:
		cfg.set_value("opts", id, value)
		if PRESETS.has(id) and int(cfg.get_value("opts", "quality", 2)) != 4:
			cfg.set_value("opts", "quality", 4)
		apply_item(id, true)
		if store:
			save()
	setting_changed.emit(id, get_value(id))


const PRESETS := {
	"render_scale": [0.67, 0.8, 1.0, 1.0],
	"aa": [0, 1, 3, 4],
	"shadows": [1, 2, 3, 4],
	"texture_quality": [0, 1, 2, 3],
	"aniso": [0, 1, 3, 4],
	"object_detail": [0, 1, 2, 3],
	"view_distance": [0.5, 0.75, 1.0, 1.25],
	"effects_detail": [0, 1, 2, 2],
	"ao": [false, false, true, true],
	"bloom": [false, true, true, true],
	"ssr": [false, false, false, true],
	"volumetric": [false, false, true, true],
}


func _apply_preset(level: int) -> void:
	if level < 0 or level > 3:
		return
	for id in PRESETS:
		cfg.set_value("opts", String(id), (PRESETS[id] as Array)[level])
		apply_item(String(id), false)
		setting_changed.emit(String(id), get_value(String(id)))


## Applies one setting that the engine can do by itself. Safe to call on any platform or renderer.
func apply_item(id: String, from_user := false) -> void:
	var v: Variant = get_value(id)
	var vp := get_viewport()
	match id:
		"quality":
			if from_user:
				_apply_preset(int(v))
		"borderless":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, bool(v))
		"resolution":
			var sizes := resolutions()
			var i := int(v)
			if i >= 0 and i < sizes.size() and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
				DisplayServer.window_set_size(sizes[i])
		"fps_limit":
			var caps := [0, 30, 60, 90, 120, 144, 165, 240]
			Engine.max_fps = int(caps[clampi(int(v), 0, caps.size() - 1)])
		"show_fps", "brightness", "colorblind", "colorblind_strength":
			_update_overlay()
		"render_scale":
			vp.set("scaling_3d_scale", float(v))
		"upscaler":
			vp.set("scaling_3d_mode", int(v))
		"aa":
			var a := int(v)
			vp.set("msaa_3d", clampi(a - 1, 0, 3) if a >= 2 and a <= 4 else 0)
			vp.set("screen_space_aa", 1 if a == 1 else 0)
			vp.set("use_taa", a == 5)
		"shadows":
			var q := int(v)
			var sizes2 := [0, 1024, 2048, 4096, 8192]
			if q > 0:
				RenderingServer.directional_shadow_atlas_set_size(int(sizes2[q]), true)
			RenderingServer.directional_soft_shadow_filter_set_quality(clampi(q, 1, 5) - 1 if q > 0 else 0)
			RenderingServer.positional_soft_shadow_filter_set_quality(clampi(q, 1, 5) - 1 if q > 0 else 0)
			_walk(get_tree().root, _fix_node)
		"texture_quality":
			vp.set("texture_mipmap_bias", [1.5, 0.75, 0.0, -0.25][clampi(int(v), 0, 3)])
		"aniso":
			vp.set("anisotropic_filtering_level", clampi(int(v), 0, 4))
		"object_detail":
			vp.set("mesh_lod_threshold", [8.0, 4.0, 1.0, 0.25][clampi(int(v), 0, 3)])
		"view_distance", "effects_detail", "ao", "bloom", "ssr", "volumetric", "dof":
			_walk(get_tree().root, _fix_node)
		"ui_scale":
			get_window().content_scale_factor = float(v)
		"game_speed":
			Engine.time_scale = float(v)
		"mute_unfocused", "pause_unfocused":
			pass
		"audio_device":
			var devs := AudioServer.get_output_device_list()
			var d := int(v)
			if d >= 0 and d < devs.size():
				AudioServer.output_device = String(devs[d])
		"autosave":
			var ss := get_node_or_null("/root/SaveSystem")
			if ss != null and ss.has_method("set_autosave"):
				ss.call("set_autosave", bool(v))


func resolutions() -> Array[Vector2i]:
	var out: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
	var screen := DisplayServer.screen_get_size()
	var keep: Array[Vector2i] = []
	for r in out:
		if screen.x <= 0 or r.x <= screen.x:
			keep.append(r)
	return keep if not keep.is_empty() else out


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if get_value("mute_unfocused"):
			_was_muted = AudioServer.is_bus_mute(0)
			AudioServer.set_bus_mute(0, true)
		if get_value("pause_unfocused") and get_tree() != null:
			get_tree().paused = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if get_value("mute_unfocused"):
			AudioServer.set_bus_mute(0, _was_muted)
		if get_value("pause_unfocused") and get_tree() != null:
			get_tree().paused = false


func _walk(n: Node, fn: Callable) -> void:
	fn.call(n)
	for c in n.get_children():
		_walk(c, fn)


func _on_node_added(n: Node) -> void:
	_fix_node.call_deferred(n)


## Applies the graphics options to a node: cameras, environments, particles, lights.
func _fix_node(n: Node) -> void:
	if not is_instance_valid(n):
		return
	if n is Camera3D:
		var cam := n as Camera3D
		if not cam.has_meta("zb_far"):
			cam.set_meta("zb_far", cam.far)
		cam.far = float(cam.get_meta("zb_far")) * float(get_value("view_distance"))
		if cam.environment != null:
			_fix_env(cam.environment)
		_fix_attr(cam.attributes)
	elif n is WorldEnvironment:
		var we := n as WorldEnvironment
		if we.environment != null:
			_fix_env(we.environment)
		_fix_attr(we.camera_attributes)
	elif n is GPUParticles3D:
		if cfg.has_section_key("opts", "effects_detail"):
			(n as GPUParticles3D).amount_ratio = [0.35, 0.7, 1.0][clampi(int(get_value("effects_detail")), 0, 2)]
	elif n is GPUParticles2D:
		if cfg.has_section_key("opts", "effects_detail"):
			(n as GPUParticles2D).amount_ratio = [0.35, 0.7, 1.0][clampi(int(get_value("effects_detail")), 0, 2)]
	elif n is Light3D:
		var l := n as Light3D
		if not l.has_meta("zb_shadow"):
			l.set_meta("zb_shadow", l.shadow_enabled)
		l.shadow_enabled = bool(l.get_meta("zb_shadow")) and int(get_value("shadows")) > 0


func _remember(res: Resource, prop: String) -> Variant:
	var key := "zb_" + prop
	if not res.has_meta(key):
		res.set_meta(key, res.get(prop))
	return res.get_meta(key)


func _fix_env(env: Environment) -> void:
	for pair in [["ao", "ssao_enabled"], ["bloom", "glow_enabled"], ["ssr", "ssr_enabled"], ["volumetric", "volumetric_fog_enabled"]]:
		var orig: Variant = _remember(env, String(pair[1]))
		env.set(String(pair[1]), bool(orig) and bool(get_value(String(pair[0]))))


func _fix_attr(attr: CameraAttributes) -> void:
	if attr is CameraAttributesPractical:
		var pr := attr as CameraAttributesPractical
		var orig: Variant = _remember(pr, "dof_blur_far_enabled")
		pr.dof_blur_far_enabled = bool(orig) and bool(get_value("dof"))


# --- screen overlay: brightness, colour-blind filter, FPS counter -----------------------------------

const CB_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int mode = 0;
uniform float strength = 1.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec3 sim = c;
	if (mode == 1) { sim = vec3(0.567 * c.r + 0.433 * c.g, 0.558 * c.r + 0.442 * c.g, 0.242 * c.g + 0.758 * c.b); }
	else if (mode == 2) { sim = vec3(0.625 * c.r + 0.375 * c.g, 0.7 * c.r + 0.3 * c.g, 0.3 * c.g + 0.7 * c.b); }
	else if (mode == 3) { sim = vec3(0.95 * c.r + 0.05 * c.g, 0.433 * c.g + 0.567 * c.b, 0.475 * c.g + 0.525 * c.b); }
	vec3 err = c - sim;
	vec3 fix = c + vec3(0.0, 0.7 * err.r + err.g, 0.7 * err.r + err.b);
	COLOR = vec4(mix(c, clamp(fix, 0.0, 1.0), strength), 1.0);
}
"""


func _make_overlay() -> void:
	if _overlay != null:
		return
	_overlay = CanvasLayer.new()
	_overlay.layer = 120
	add_child(_overlay)
	_cb_rect = ColorRect.new()
	_cb_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cb_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = CB_SHADER
	_cb_mat = ShaderMaterial.new()
	_cb_mat.shader = sh
	_cb_rect.material = _cb_mat
	_overlay.add_child(_cb_rect)
	_dark = ColorRect.new()
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_dark)
	_light = ColorRect.new()
	_light.set_anchors_preset(Control.PRESET_FULL_RECT)
	_light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	_overlay.add_child(_light)
	_fps_label = Label.new()
	_fps_label.position = Vector2(8, 6)
	_overlay.add_child(_fps_label)


func _update_overlay() -> void:
	_make_overlay()
	var b := float(get_value("brightness"))
	_dark.color = Color(0, 0, 0, clampf((1.0 - b) * 1.2, 0.0, 0.7)) if b < 1.0 else Color(0, 0, 0, 0)
	var glow := clampf((b - 1.0) * 0.5, 0.0, 0.3)
	_light.color = Color(glow, glow, glow, 1.0)
	var mode := int(get_value("colorblind"))
	_cb_rect.visible = mode > 0
	_cb_mat.set_shader_parameter("mode", mode)
	_cb_mat.set_shader_parameter("strength", float(get_value("colorblind_strength")))
	_fps_label.visible = bool(get_value("show_fps"))
	set_process(_fps_label.visible)


func _process(_d: float) -> void:
	if _fps_label != null and _fps_label.visible:
		_fps_label.text = "%d FPS" % Engine.get_frames_per_second()
