@tool
extends RefCounted
## The Source and Program monitors: a Stage that draws the picture, a scrub bar and a transport row.
##
## A render item is a Dictionary the editor builds for each visible clip, bottom layer first:
##   {"type": "tex"|"matte"|"title", "tex": Texture2D, "x", "y", "scale", "rot", "opacity",
##    "bright", "contrast", "sat", "text", "size", "color"}
## The Stage draws them with real nodes so the colour effect can be a shader.

const Fx := preload("res://addons/zetra_blue/filmcraft/fc_fx.gd")
const UI := preload("res://addons/zetra_blue/filmcraft/fc_ui.gd")
const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const W := preload("res://addons/zetra_blue/filmcraft/fc_widgets.gd")
const Intros := preload("res://addons/zetra_blue/filmcraft/fc_intros.gd")
const Openings := preload("res://addons/zetra_blue/filmcraft/fc_openings.gd")

## One drawn layer. It covers the whole frame and draws its item with a transform, so rotation and scale
## around the picture centre are exact and a material (the colour effect) applies to just this layer.
class Layer extends Control:
	var item: Dictionary = {}
	var canvas := Vector2(1920, 1080)
	var k := 1.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if item.is_empty():
			return
		var sc := float(item.get("scale", 1.0))
		var xf := Transform2D(deg_to_rad(float(item.get("rot", 0.0))), Vector2(k * sc, k * sc), 0.0, (canvas * 0.5 + Vector2(float(item.get("x", 0.0)), float(item.get("y", 0.0)))) * k)
		draw_set_transform_matrix(xf)
		var op := clampf(float(item.get("opacity", 1.0)), 0.0, 1.0)
		match String(item.get("type", "")):
			"tex":
				var tex: Texture2D = item.get("tex")
				if tex != null:
					var ts := tex.get_size()
					var f := minf(canvas.x / ts.x, canvas.y / ts.y)
					var sz := ts * f
					draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false, Color(1, 1, 1, op))
			"matte":
				var col := Color.from_string(String(item.get("color", "#000000")), Color.BLACK)
				draw_rect(Rect2(-canvas * 0.5, canvas), Color(col, col.a * op))
			"title":
				var font := get_theme_default_font()
				var fs := int(item.get("size", 96))
				var text := String(item.get("text", ""))
				var odef: Dictionary = item.get("opening_def", {})
				if not odef.is_empty():
					Openings.paint(self, font, xf, odef, text, String(item.get("sub", "")), fs, minf(float(item.get("t", 0.0)), Openings.duration(odef)), canvas, op)
					draw_set_transform_matrix(xf)
					return
				var idef: Dictionary = item.get("intro_def", {})
				if not idef.is_empty():
					Intros.paint(self, font, xf, idef, text, String(item.get("sub", "")), fs, float(item.get("t", 0.0)), canvas, op)
					draw_set_transform_matrix(xf)
					return
				var w := canvas.x * 0.9
				var hh := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, w, fs).y
				var pos := Vector2(-w * 0.5, -hh * 0.5 + font.get_ascent(fs))
				var col2 := Color.from_string(String(item.get("color", "#ffffff")), Color.WHITE)
				draw_multiline_string(font, pos + Vector2(fs * 0.04, fs * 0.04), text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, Color(0, 0, 0, 0.55 * op))
				draw_multiline_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fs, -1, Color(col2, col2.a * op))


## The picture area: a dark surround, the frame (clipped) and the layers.
class Stage extends Control:
	var canvas := Vector2(1920, 1080)
	var empty_text := ""
	var show_safe := false
	var zoom := 0.0                # 0 = fit
	var _frame := Control.new()
	var _layers: Array = []
	var _items: Array = []

	func _init() -> void:
		clip_contents = true
		custom_minimum_size = Vector2(120, 80)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		_frame.clip_contents = true
		_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_frame)
		resized.connect(_relayout)

	func _k() -> float:
		var fit := minf(size.x / canvas.x, size.y / canvas.y)
		return fit if zoom <= 0.0 else fit * zoom

	func _relayout() -> void:
		var k := _k()
		var fs := canvas * k
		_frame.position = ((size - fs) * 0.5).round()
		_frame.size = fs.round()
		for l in _layers:
			var ly: Layer = l
			ly.position = Vector2.ZERO
			ly.size = _frame.size
			ly.k = k
			ly.canvas = canvas
			ly.queue_redraw()
		queue_redraw()

	func set_canvas(c: Vector2) -> void:
		if c != canvas:
			canvas = c
			_relayout()

	func render(items: Array) -> void:
		_items = items
		while _layers.size() < items.size():
			var ly := Layer.new()
			_frame.add_child(ly)
			_layers.append(ly)
		for i in _layers.size():
			var ly2: Layer = _layers[i]
			if i < items.size():
				var it: Dictionary = items[i]
				ly2.item = it
				ly2.visible = true
				var b := float(it.get("bright", 0.0))
				var c := float(it.get("contrast", 1.0))
				var s := float(it.get("sat", 1.0))
				var fx_list: Array = it.get("fx", [])
				if b != 0.0 or c != 1.0 or s != 1.0 or Fx.any_on(fx_list):
					var mat: ShaderMaterial = ly2.material as ShaderMaterial
					if mat == null:
						mat = ShaderMaterial.new()
						mat.shader = Fx.get_shader()
						ly2.material = mat
					mat.set_shader_parameter("bright", b)
					mat.set_shader_parameter("contrast", c)
					mat.set_shader_parameter("sat", s)
					Fx.set_params(mat, fx_list, float(it.get("t", 0.0)))
				else:
					ly2.material = null
			else:
				ly2.item = {}
				ly2.visible = false
			ly2.queue_redraw()
		_relayout()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0c0c0c"))
		if _items.is_empty() or empty_text != "":
			pass
		var fr := Rect2(_frame.position, _frame.size)
		draw_rect(fr, Color.BLACK)
		if _items.is_empty() and empty_text != "":
			var font := get_theme_default_font()
			var sz := font.get_string_size(empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			draw_string(font, (size - sz) * 0.5 + Vector2(0, 13), empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#7d7d7d"))
		if show_safe:
			var col := Color(1, 1, 1, 0.35)
			draw_rect(fr.grow_individual(-fr.size.x * 0.05, -fr.size.y * 0.05, -fr.size.x * 0.05, -fr.size.y * 0.05), col, false, 1.0)
			draw_rect(fr.grow_individual(-fr.size.x * 0.1, -fr.size.y * 0.1, -fr.size.x * 0.1, -fr.size.y * 0.1), col, false, 1.0)


## Seek bar under a monitor: time line, in / out range and a playhead.
class Scrub extends Control:
	signal seek(t: float)
	var dur := 1.0
	var t := 0.0
	var mark_in := -1.0
	var mark_out := -1.0
	var _drag := false

	func _init() -> void:
		custom_minimum_size = Vector2(60, 18)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func _x(time: float) -> float:
		return 6.0 + clampf(time / maxf(dur, 0.001), 0.0, 1.0) * (size.x - 12.0)

	func _draw() -> void:
		var y := size.y * 0.5
		draw_rect(Rect2(6, y - 2, size.x - 12, 4), Color("#303030"))
		if mark_in >= 0.0 or mark_out >= 0.0:
			var a := _x(maxf(mark_in, 0.0))
			var b := _x(mark_out if mark_out >= 0.0 else dur)
			draw_rect(Rect2(a, y - 2, maxf(1.0, b - a), 4), Color("#5b7fb8"))
		var px := _x(t)
		draw_rect(Rect2(6, y - 2, maxf(0.0, px - 6), 4), Color(UI.ACCENT, 0.55))
		draw_colored_polygon(PackedVector2Array([Vector2(px - 5, 1), Vector2(px + 5, 1), Vector2(px, 10)]), UI.PLAYHEAD)
		draw_line(Vector2(px, 8), Vector2(px, size.y - 1), UI.PLAYHEAD, 1.5)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
			if mb.pressed:
				_emit(mb.position.x)
		var mm := ev as InputEventMouseMotion
		if mm != null and _drag:
			_emit(mm.position.x)

	func _emit(x: float) -> void:
		seek.emit(clampf((x - 6.0) / maxf(1.0, size.x - 12.0), 0.0, 1.0) * dur)


## A full monitor: stage, time readouts, scrub bar and transport buttons.
class Monitor extends VBoxContainer:
	signal seek(t: float)
	signal action(name: String)

	var stage: Stage
	var scrub: Scrub
	var fps := 30.0
	var _t_label: Label
	var _d_label: Label
	var _play_btn: W.IconButton
	var _fit: OptionButton
	var _bar: HBoxContainer

	## `extra` are transport buttons placed at the right: [[icon, action, tooltip], ...]
	func setup(extra: Array) -> void:
		add_theme_constant_override("separation", 2)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		stage = Stage.new()
		add_child(stage)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_t_label = UI.label("00:00:00:00", UI.ACCENT_TEXT, 14)
		row.add_child(UI.margin(_t_label, 0))
		_fit = OptionButton.new()
		for z in ["Fit", "25%", "50%", "100%", "200%"]:
			_fit.add_item(z)
		_fit.item_selected.connect(func(i: int) -> void:
			stage.zoom = [0.0, 0.25, 0.5, 1.0, 2.0][i] as float
			stage._relayout())
		_fit.focus_mode = Control.FOCUS_NONE
		row.add_child(_fit)
		row.add_child(UI.spacer())
		_d_label = UI.label("00:00:00:00", Color("#9a9a9a"), 14)
		row.add_child(_d_label)
		add_child(UI.margin(row, 4))
		scrub = Scrub.new()
		scrub.seek.connect(func(t: float) -> void: seek.emit(t))
		add_child(scrub)
		_bar = HBoxContainer.new()
		_bar.alignment = BoxContainer.ALIGNMENT_CENTER
		_bar.add_theme_constant_override("separation", 2)
		for d in [["markin", "mark_in", "Mark In (I)"], ["markout", "mark_out", "Mark Out (O)"], ["tostart", "go_start", "Go to In / Start (Home)"], ["stepb", "step_back", "Step Back (Left)"]]:
			_add_btn(d[0], d[1], d[2])
		_play_btn = W.IconButton.new("play", "Play / Stop (Space)")
		_play_btn.custom_minimum_size = Vector2(34, 26)
		_play_btn.pressed.connect(func() -> void: action.emit("play"))
		_bar.add_child(_play_btn)
		for d2 in [["stepf", "step_fwd", "Step Forward (Right)"], ["toend", "go_end", "Go to Out / End (End)"]]:
			_add_btn(d2[0], d2[1], d2[2])
		for e in extra:
			_add_btn(e[0], e[1], e[2])
		add_child(UI.margin(_bar, 3))

	func _add_btn(icon: String, act: String, tip: String) -> void:
		var b := W.IconButton.new(icon, tip)
		b.pressed.connect(func() -> void: action.emit(act))
		_bar.add_child(b)

	func set_playing(on: bool) -> void:
		_play_btn.kind = "pause" if on else "play"
		_play_btn.queue_redraw()

	func set_time(t: float, dur: float) -> void:
		_t_label.text = Doc.timecode(t, fps)
		_d_label.text = Doc.timecode(dur, fps)
		scrub.t = t
		scrub.dur = maxf(dur, 0.001)
		scrub.queue_redraw()

	func set_marks(a: float, b: float) -> void:
		scrub.mark_in = a
		scrub.mark_out = b
		scrub.queue_redraw()


## The colour-effect shader (brightness, contrast, saturation), created once and shared by every layer.
class FilmShader:
	static var _shader: Shader = null
	const CODE := """
shader_type canvas_item;
uniform float bright = 0.0;
uniform float contrast = 1.0;
uniform float sat = 1.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	vec3 rgb = c.rgb + vec3(bright);
	rgb = (rgb - vec3(0.5)) * contrast + vec3(0.5);
	float g = dot(rgb, vec3(0.299, 0.587, 0.114));
	rgb = mix(vec3(g), rgb, sat);
	COLOR = vec4(clamp(rgb, 0.0, 1.0), c.a);
}
"""

	static func get_shader() -> Shader:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = CODE
		return _shader
