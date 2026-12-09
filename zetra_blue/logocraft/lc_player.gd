extends Control
## LogoCraft player: plays a startup sequence (logo cards, text cards, scrolling credits) with
## fades, an optional sound per card and optional music, then loads the next scene.
##
## Plain GDScript with no editor code, so it is safe to ship in the game. LogoCraft copies this file
## to res://logocraft/logocraft_player.gd and builds a scene that uses it, so the game does not
## depend on the Zetra addon being installed.
##
## Any key, mouse click or touch skips the current card; Escape skips everything (if "skippable").

signal finished

## The sequence as JSON text (written by LogoCraft into the generated scene).
@export_multiline var data_json: String = ""
## True when shown inside the LogoCraft editor preview: no input skipping, no scene change.
var embedded: bool = false

var _data: Dictionary = {}
var _cards: Array = []
var _index: int = -1
var _from: int = 0
var _only_one: bool = false
var _run: int = 0
var _active: bool = false
var _bg: ColorRect
var _layer: Control
var _audio: AudioStreamPlayer
var _music: AudioStreamPlayer
var _tween: Tween
var _st: Dictionary = {}          # a running Studio clip: card, t, layers, nodes, hold, tapped, waited


func _ready() -> void:
	clip_contents = true
	if not embedded:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = ColorRect.new()
	_bg.color = Color.BLACK
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer = Control.new()
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	if not embedded and data_json != "":
		load_json(data_json)
		play()


func load_json(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("LogoCraft: the sequence data is not valid.")
		return false
	load_data(parsed)
	return true


func load_data(d: Dictionary) -> void:
	_data = d
	_cards = d.get("cards", [])


## Plays the sequence. play(i, true) plays only card i (preview).
func play(from_index: int = 0, only_one: bool = false) -> void:
	stop()
	_active = true
	_only_one = only_one
	_from = from_index
	_index = from_index - 1
	if not only_one:
		var m: Dictionary = _data.get("music", {})
		var path: String = String(m.get("path", ""))
		if path != "" and ResourceLoader.exists(path):
			_music.stream = load(path) as AudioStream
			_music.volume_db = float(m.get("volume_db", 0.0))
			_music.play()
	_next()


func stop() -> void:
	_run += 1
	_active = false
	_st = {}
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_clear_card()
	if _audio != null:
		_audio.stop()
		_music.stop()


func _clear_card() -> void:
	if _layer == null:
		return
	_layer.modulate.a = 1.0
	for c in _layer.get_children():
		_layer.remove_child(c)
		c.queue_free()


func _next() -> void:
	if not _active:
		return
	_clear_card()
	_index += 1
	if _index >= _cards.size() or (_only_one and _index > _from):
		_finish()
		return
	_show_card(_cards[_index])


func _finish() -> void:
	_active = false
	if _music != null:
		_music.stop()
	finished.emit()
	if embedded:
		return
	var next_path: String = String(_data.get("next_scene", ""))
	if next_path != "" and ResourceLoader.exists(next_path):
		get_tree().change_scene_to_file(next_path)
	else:
		push_warning("LogoCraft: no next scene set, so the intro just ends.")


func _input(ev: InputEvent) -> void:
	if not embedded and _active and not _st.is_empty() and _studio_waiting() and _is_press(ev) and not (ev is InputEventKey and (ev as InputEventKey).keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_studio_tap()
		return
	if embedded or not _active or not bool(_data.get("skippable", true)):
		return
	var skip := false
	var all := false
	if ev is InputEventKey:
		var k := ev as InputEventKey
		skip = k.pressed and not k.echo
		all = skip and k.keycode == KEY_ESCAPE
	elif ev is InputEventMouseButton:
		skip = (ev as InputEventMouseButton).pressed
	elif ev is InputEventScreenTouch:
		skip = (ev as InputEventScreenTouch).pressed
	elif ev is InputEventJoypadButton:
		skip = (ev as InputEventJoypadButton).pressed
	if not skip:
		return
	get_viewport().set_input_as_handled()
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if all:
		_clear_card()
		_finish()
	else:
		_next()


func _is_press(ev: InputEvent) -> bool:
	if ev is InputEventKey:
		return (ev as InputEventKey).pressed and not (ev as InputEventKey).echo
	if ev is InputEventMouseButton:
		return (ev as InputEventMouseButton).pressed
	if ev is InputEventScreenTouch:
		return (ev as InputEventScreenTouch).pressed
	if ev is InputEventJoypadButton:
		return (ev as InputEventJoypadButton).pressed
	return false


# --- cards --------------------------------------------------------------------------------------

func _col(v: Variant, fallback: Color) -> Color:
	var s: String = String(v)
	if s == "":
		return fallback
	return Color.html(s)


func _show_card(card: Dictionary) -> void:
	var run: int = _run
	var k: float = maxf(size.y, 1.0) / 1080.0
	_bg.color = _col(card.get("bg", "#000000"), Color.BLACK)
	var dur: float = maxf(float(card.get("duration", 3.0)), 0.1)
	var fi: float = clampf(float(card.get("fade_in", 0.6)), 0.0, dur * 0.5)
	var fo: float = clampf(float(card.get("fade_out", 0.6)), 0.0, dur * 0.5)
	if String(card.get("type", "")) == "studio":
		_studio_begin(card)
		var sfx: String = String(card.get("sound", ""))
		if sfx != "" and ResourceLoader.exists(sfx):
			_play_sound(sfx, float(card.get("volume_db", 0.0)), float(card.get("sound_delay", 0.0)), run)
		return
	var node: Control = _build(card, k, dur)
	_layer.add_child(node)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.pivot_offset = size * 0.5
	if fi > 0.0:
		node.modulate.a = 0.0

	_tween = create_tween()
	if fi > 0.0:
		_tween.tween_property(node, "modulate:a", 1.0, fi)
	_tween.tween_interval(maxf(dur - fi - fo, 0.0))
	if fo > 0.0:
		_tween.tween_property(node, "modulate:a", 0.0, fo)
	_tween.tween_callback(_next)

	match String(card.get("anim", "fade")):
		"zoom":
			node.scale = Vector2(0.88, 0.88)
			create_tween().tween_property(node, "scale", Vector2.ONE, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		"slide_up":
			node.position.y = 70.0 * k
			create_tween().tween_property(node, "position:y", 0.0, minf(dur, 1.2)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var sound: String = String(card.get("sound", ""))
	if sound != "" and ResourceLoader.exists(sound):
		_play_sound(sound, float(card.get("volume_db", 0.0)), float(card.get("sound_delay", 0.0)), run)


func _play_sound(path: String, volume_db: float, delay: float, run: int) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	if run != _run or not _active:
		return
	_audio.stream = load(path) as AudioStream
	_audio.volume_db = volume_db
	_audio.play()


func _label(text: String, font_size: float, color: Color, font_path: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", maxi(int(font_size), 6))
	l.add_theme_color_override("font_color", color)
	if font_path != "" and ResourceLoader.exists(font_path):
		var f: Font = load(font_path) as Font
		if f != null:
			l.add_theme_font_override("font", f)
	return l


func _build(card: Dictionary, k: float, dur: float) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var color: Color = _col(card.get("color", "#ffffff"), Color.WHITE)
	var fsize: float = float(card.get("font_size", 64)) * k
	var font_path: String = String(card.get("font", ""))
	var text: String = String(card.get("text", ""))
	match String(card.get("type", "text")):
		"logo":
			var img_path: String = String(card.get("image", ""))
			var has_image: bool = false
			if img_path != "" and ResourceLoader.exists(img_path):
				var tex: Texture2D = load(img_path) as Texture2D
				if tex != null:
					has_image = true
					var s: float = clampf(float(card.get("image_scale", 0.5)), 0.05, 1.0)
					var tr := TextureRect.new()
					tr.texture = tex
					tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
					tr.anchor_left = (1.0 - s) * 0.5
					tr.anchor_right = 1.0 - (1.0 - s) * 0.5
					tr.anchor_top = (1.0 - s) * 0.5 - (0.06 if text != "" else 0.0)
					tr.anchor_bottom = 1.0 - (1.0 - s) * 0.5 - (0.06 if text != "" else 0.0)
					root.add_child(tr)
			if text != "":
				var cap := _label(text, fsize, color, font_path)
				cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				if has_image:
					cap.anchor_left = 0.1
					cap.anchor_right = 0.9
					cap.anchor_top = 0.78
					cap.anchor_bottom = 0.94
				else:
					cap.set_anchors_preset(Control.PRESET_FULL_RECT)
				root.add_child(cap)
		"credits":
			_build_credits(root, text, fsize, color, font_path, k, dur)
		_:
			var l := _label(text, fsize, color, font_path)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.anchor_left = 0.08
			l.anchor_right = 0.92
			l.anchor_top = 0.0
			l.anchor_bottom = 1.0
			root.add_child(l)
	return root


## Scrolls the text upward across the whole card. A line starting with "# " is a heading.
func _build_credits(root: Control, text: String, fsize: float, color: Color, font_path: String, k: float, dur: float) -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", int(10.0 * k))
	for line in text.split("\n"):
		var s: String = String(line).strip_edges()
		if s == "":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(0, fsize * 0.8)
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(gap)
		elif s.begins_with("# "):
			box.add_child(_label(s.substr(2), fsize * 1.35, color, font_path))
		else:
			box.add_child(_label(s, fsize, color.darkened(0.12), font_path))
	root.add_child(box)
	box.anchor_left = 0.15
	box.anchor_right = 0.85
	box.anchor_top = 0.0
	box.anchor_bottom = 0.0
	var h: float = box.get_combined_minimum_size().y
	var start: float = size.y
	var end: float = -h
	box.offset_left = 0.0
	box.offset_right = 0.0
	box.offset_top = start
	box.offset_bottom = start + h
	var t := create_tween()
	t.tween_method(func(y: float):
		if is_instance_valid(box):
			box.offset_top = y
			box.offset_bottom = y + h, start, end, dur)


# --- studio clips -------------------------------------------------------------------------------
# A studio clip is a timeline of layers (images, text, shapes, a "tap screen" prompt). Each layer has a start and an
# end, an animation in, an animation out and an optional loop. Everything is a function of the clip time, so the editor
# can scrub it. A "tap" layer holds the clip until the player taps, clicks or presses a key.

func _process(delta: float) -> void:
	if _st.is_empty() or not _active:
		return
	if _studio_waiting():
		_st["waited"] = float(_st["waited"]) + delta
		if embedded and float(_st["waited"]) > 1.6:
			_studio_tap()
	else:
		_st["t"] = float(_st["t"]) + delta
	_studio_apply(float(_st["t"]))
	var dur: float = maxf(float((_st["card"] as Dictionary).get("duration", 10.0)), 0.5)
	if float(_st["t"]) >= dur:
		_st = {}
		_next()


func _studio_waiting() -> bool:
	return float(_st.get("hold", -1.0)) >= 0.0 and not bool(_st.get("tapped", false)) and float(_st["t"]) >= float(_st["hold"])


func _studio_tap() -> void:
	if _st.is_empty() or bool(_st.get("tapped", false)):
		return
	_st["tapped"] = true
	var ring := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.0)
	sb.border_color = Color(1, 1, 1, 0.9)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(1000)
	ring.add_theme_stylebox_override("panel", sb)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var d: float = size.y * 0.12
	ring.size = Vector2(d, d)
	ring.pivot_offset = ring.size * 0.5
	ring.position = size * 0.5 - ring.size * 0.5
	add_child(ring)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(5, 5), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(ring.queue_free)


## Builds the nodes of a studio clip (also used by the editor to show one frame).
func _studio_begin(card: Dictionary) -> void:
	_clear_card()
	var layers: Array = card.get("layers", [])
	var nodes: Array = []
	var hold := -1.0
	for L in layers:
		var d: Dictionary = L
		var n: Control = _studio_make(d)
		_layer.add_child(n)
		nodes.append(n)
		if String(d.get("type", "")) == "tap":
			var h: float = float(d.get("start", 0.0)) + maxf(float(d.get("in_dur", 0.7)), 0.5)
			hold = h if hold < 0.0 else minf(hold, h)
	var dur: float = maxf(float(card.get("duration", 10.0)), 0.5)
	if hold >= dur:
		hold = dur - 0.1
	_st = {"card": card, "t": 0.0, "layers": layers, "nodes": nodes, "hold": hold, "tapped": false, "waited": 0.0}
	_bg.color = _col(card.get("bg", "#000000"), Color.BLACK)
	_studio_apply(0.0)


## Shows the clip at time t without playing it (the editor's scrub bar).
func show_studio_at(card: Dictionary, t: float) -> void:
	if _layer == null or not is_inside_tree():
		return
	stop()
	_studio_begin(card)
	_st["t"] = t
	_studio_apply(t)
	_st = {}


func _studio_make(L: Dictionary) -> Control:
	var kind := String(L.get("type", "text"))
	var k: float = maxf(size.y, 1.0) / 1080.0
	var n: Control
	match kind:
		"image":
			var tr := TextureRect.new()
			var img: String = String(L.get("image", ""))
			if img != "" and ResourceLoader.exists(img):
				tr.texture = load(img) as Texture2D
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			n = tr
		"shape":
			if String(L.get("shape", "rect")) == "circle":
				var p := Panel.new()
				var sb := StyleBoxFlat.new()
				sb.bg_color = _col(L.get("color", "#ffffff"), Color.WHITE)
				sb.set_corner_radius_all(2000)
				p.add_theme_stylebox_override("panel", sb)
				n = p
			else:
				var cr := ColorRect.new()
				cr.color = _col(L.get("color", "#ffffff"), Color.WHITE)
				n = cr
		_:
			n = _label(String(L.get("text", "")), float(L.get("font_size", 64)) * k, _col(L.get("color", "#ffffff"), Color.WHITE), String(L.get("font", "")))
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return n


func _studio_ease_bounce(x: float) -> float:
	var n1 := 7.5625
	var d1 := 2.75
	if x < 1.0 / d1:
		return n1 * x * x
	if x < 2.0 / d1:
		x -= 1.5 / d1
		return n1 * x * x + 0.75
	if x < 2.5 / d1:
		x -= 2.25 / d1
		return n1 * x * x + 0.9375
	x -= 2.625 / d1
	return n1 * x * x + 0.984375


func _studio_apply(t: float) -> void:
	var card: Dictionary = _st["card"]
	var dur: float = maxf(float(card.get("duration", 10.0)), 0.5)
	var fi: float = clampf(float(card.get("fade_in", 0.6)), 0.0, dur * 0.5)
	var fo: float = clampf(float(card.get("fade_out", 0.6)), 0.0, dur * 0.5)
	var ra := 1.0
	if fi > 0.0:
		ra = minf(ra, t / fi)
	if fo > 0.0:
		ra = minf(ra, (dur - t) / fo)
	_layer.modulate.a = clampf(ra, 0.0, 1.0)
	var layers: Array = _st["layers"]
	var nodes: Array = _st["nodes"]
	for i in nodes.size():
		if is_instance_valid(nodes[i]):
			_studio_layer(nodes[i] as Control, layers[i] as Dictionary, t)


func _studio_layer(n: Control, L: Dictionary, t: float) -> void:
	var W: float = size.x
	var H: float = size.y
	var k: float = maxf(H, 1.0) / 1080.0
	var st: float = float(L.get("start", 0.0))
	var en: float = maxf(float(L.get("end", 10.0)), st + 0.1)
	if t < st or t > en:
		n.visible = false
		return
	n.visible = true
	var kind := String(L.get("type", "text"))
	# size of the layer
	var sz := Vector2.ZERO
	match kind:
		"image":
			var s: float = clampf(float(L.get("image_scale", 0.4)), 0.02, 2.0)
			sz = Vector2(H * s, H * s)
		"shape":
			var shape := String(L.get("shape", "rect"))
			sz = Vector2(W * float(L.get("w", 30.0)) * 0.01, H * float(L.get("h", 30.0)) * 0.01)
			if shape == "line":
				sz.y = maxf(2.0, 6.0 * k)
		_:
			var text := String(L.get("text", ""))
			var lines: int = maxi(1, text.count("\n") + 1)
			sz = Vector2(W * 0.9, float(L.get("font_size", 64)) * k * 1.45 * float(lines))
	n.custom_minimum_size = sz
	n.size = sz
	n.pivot_offset = sz * 0.5
	var base := Vector2(W, H) * 0.5 + Vector2(W * float(L.get("x", 0.0)) * 0.01, H * float(L.get("y", 0.0)) * 0.01) - sz * 0.5
	# animation
	var in_d: float = maxf(float(L.get("in_dur", 0.7)), 0.01)
	var out_d: float = maxf(float(L.get("out_dur", 0.5)), 0.01)
	var a: float = clampf((t - st) / in_d, 0.0, 1.0)
	var o: float = clampf((en - t) / out_d, 0.0, 1.0)
	var e: float = 1.0 - pow(1.0 - a, 3.0)
	var alpha := 1.0
	var sc := 1.0
	var off := Vector2.ZERO
	var rot := 0.0
	var ratio := 1.0
	match String(L.get("anim_in", "fade")):
		"fade":
			alpha = a
		"zoom":
			alpha = a
			sc = lerpf(0.6, 1.0, e)
		"pop":
			alpha = minf(a * 3.0, 1.0)
			sc = 1.0 + 2.70158 * pow(a - 1.0, 3.0) + 1.70158 * pow(a - 1.0, 2.0)
		"slide_up":
			alpha = a
			off.y = (1.0 - e) * 0.15 * H
		"slide_down":
			alpha = a
			off.y = -(1.0 - e) * 0.15 * H
		"slide_left":
			alpha = a
			off.x = (1.0 - e) * 0.2 * W
		"slide_right":
			alpha = a
			off.x = -(1.0 - e) * 0.2 * W
		"drop":
			alpha = minf(a * 4.0, 1.0)
			off.y = -(1.0 - _studio_ease_bounce(a)) * 0.6 * H
		"spin":
			alpha = a
			rot = (1.0 - e) * TAU
			sc = lerpf(0.2, 1.0, e)
		"typewriter":
			ratio = a
			if not (n is Label):
				alpha = a
	match String(L.get("anim_out", "fade")):
		"fade":
			alpha *= o
		"zoom_out":
			alpha *= o
			sc *= lerpf(1.4, 1.0, o)
		"slide_up":
			alpha *= o
			off.y -= (1.0 - o) * 0.15 * H
		"slide_down":
			alpha *= o
			off.y += (1.0 - o) * 0.15 * H
	var lt: float = t - st
	var sp: float = float(L.get("speed", 1.0))
	var bright := 1.0
	match String(L.get("loop", "none")):
		"pulse":
			sc *= 1.0 + 0.05 * sin(lt * TAU * 0.8 * sp)
		"float":
			off.y += sin(lt * TAU * 0.5 * sp) * 0.012 * H
		"glow":
			bright = 1.0 + 0.35 * (0.5 + 0.5 * sin(lt * TAU * 0.7 * sp))
		"wobble":
			rot += 0.05 * sin(lt * TAU * 0.6 * sp)
		"blink":
			alpha *= 0.25 + 0.75 * (0.5 + 0.5 * sin(lt * TAU * 1.0 * sp))
		"spin":
			rot += lt * 0.8 * sp
		"shake":
			off += Vector2(sin(lt * 47.0), cos(lt * 53.0)) * 0.004 * H * sp
	n.position = base + off
	n.scale = Vector2(sc, sc)
	n.rotation = rot
	n.modulate = Color(bright, bright, bright, clampf(alpha, 0.0, 1.0))
	if n is Label:
		(n as Label).visible_ratio = ratio
