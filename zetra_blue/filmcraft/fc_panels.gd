@tool
extends RefCounted
## FilmCraft's panels: Media (Libraries, Info, Media, Projects) and Effects (Effects, Intros, Outros, Fonts, Audio, Text), Properties (+ Essential Graphics, Text),
## Effect Controls, Audio Clip Mixer, Metadata and the loudness Meter.
##
## Every panel gets the editor as `ed` and has refresh() which the editor calls when the project, the
## selection or the playhead changed. Panels never edit clips directly: they call ed.set_prop() and friends.

const Fx := preload("res://addons/zetra_blue/filmcraft/fc_fx.gd")
const UI := preload("res://addons/zetra_blue/filmcraft/fc_ui.gd")
const W := preload("res://addons/zetra_blue/filmcraft/fc_widgets.gd")
const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const Intros := preload("res://addons/zetra_blue/filmcraft/fc_intros.gd")
const IntroPreview := preload("res://addons/zetra_blue/filmcraft/fc_intro_preview.gd")
const Openings := preload("res://addons/zetra_blue/filmcraft/fc_openings.gd")
const OpeningPreview := preload("res://addons/zetra_blue/filmcraft/fc_opening_preview.gd")

## Title / matte presets used by Libraries and Essential Graphics.
const PRESETS := [
	{"name": "Title - Center", "kind": "title", "text": "Your Title", "size": 110, "color": "#ffffff", "y": 0.0},
	{"name": "Title - Lower Third", "kind": "title", "text": "Name Surname\nJob Title", "size": 56, "color": "#ffffff", "y": 330.0},
	{"name": "Title - Subtitle", "kind": "title", "text": "Subtitle text goes here", "size": 44, "color": "#ffe9a8", "y": 400.0},
	{"name": "Title - Big Impact", "kind": "title", "text": "BIG", "size": 260, "color": "#ff5a4a", "y": 0.0},
	{"name": "Color Matte - Black", "kind": "matte", "color": "#000000"},
	{"name": "Color Matte - White", "kind": "matte", "color": "#ffffff"},
	{"name": "Color Matte - Zetra Blue", "kind": "matte", "color": "#2f6fe0"},
	{"name": "Color Matte - Green Screen", "kind": "matte", "color": "#00b140"},
]

## Effects that Effects > double click applies to the selected clips.
const EFFECTS := [
	{"group": "Video Effects", "name": "Brightness +20%", "id": "bright_up"},
	{"group": "Video Effects", "name": "Brightness -20%", "id": "bright_down"},
	{"group": "Video Effects", "name": "Contrast +25%", "id": "contrast_up"},
	{"group": "Video Effects", "name": "Contrast -25%", "id": "contrast_down"},
	{"group": "Video Effects", "name": "Black & White", "id": "bw"},
	{"group": "Video Effects", "name": "Saturate +50%", "id": "sat_up"},
	{"group": "Video Effects", "name": "Clear Video Effects", "id": "clear_color"},
	{"group": "Video Transitions", "name": "Dip to Black / Fade In (1s)", "id": "fade_in"},
	{"group": "Video Transitions", "name": "Dip to Black / Fade Out (1s)", "id": "fade_out"},
	{"group": "Video Transitions", "name": "Fade In and Out (1s)", "id": "fade_both"},
	{"group": "Audio Effects", "name": "Gain +6 dB", "id": "gain_up"},
	{"group": "Audio Effects", "name": "Gain -6 dB", "id": "gain_down"},
	{"group": "Audio Effects", "name": "Mute Clip", "id": "gain_mute"},
	{"group": "Audio Effects", "name": "Reset Gain", "id": "gain_reset"},
	{"group": "Audio Transitions", "name": "Constant Power Fade In (1s)", "id": "fade_in"},
	{"group": "Audio Transitions", "name": "Constant Power Fade Out (1s)", "id": "fade_out"},
]

# ======================================================================================================================
# Effect demo box
# ======================================================================================================================

## A small box in the Effects tab: a looping demo of one effect on a sample picture and the effect's name.
## Drag it onto a clip on the timeline to add the effect (drag data: {"fc_fx": id}); double-click adds it to the
## selected clips.
class FxCard extends PanelContainer:
	var ed
	var fx_id := ""
	var _mat: ShaderMaterial
	var _t := 0.0

	func setup(editor, d: Dictionary) -> void:
		ed = editor
		fx_id = String(d["id"])
		custom_minimum_size = Vector2(112, 0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "%s\nDrag onto a clip on the timeline, or select a clip and double-click.\nExport to video: %s" % [
			String(d["name"]),
			{"ok": "exact", "approx": "approximate", "none": "preview only"}.get(String(d.get("export", "approx")), "approximate")]
		_set_hover(false)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 3)
		var pic := TextureRect.new()
		pic.texture = Fx.demo_texture()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.custom_minimum_size = Vector2(104, 58)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.clip_contents = true
		_mat = Fx.demo_material(fx_id)
		_t = float(fx_id.hash() % 1000) * 0.013   # so the boxes don't all pulse in step
		pic.material = _mat
		v.add_child(pic)
		var l := UI.label(String(d["name"]), UI.TEXT, 11)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		add_child(v)

	func _set_hover(on: bool) -> void:
		add_theme_stylebox_override("panel", UI.sb(UI.BG3 if on else UI.BG2, UI.ACCENT if on else UI.EDGE, 4, 1, 4, 4))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_set_hover(true)
		elif what == NOTIFICATION_MOUSE_EXIT:
			_set_hover(false)

	func _process(delta: float) -> void:
		# only play while the tab is actually on screen
		if _mat == null or not is_visible_in_tree():
			return
		_t = fmod(_t + delta, 600.0)
		_mat.set_shader_parameter("t", _t)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			ed.apply_effect("fx:" + fx_id)

	func _get_drag_data(_at: Vector2) -> Variant:
		var pv := TextureRect.new()
		pv.texture = Fx.demo_texture()
		pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pv.stretch_mode = TextureRect.STRETCH_SCALE
		pv.custom_minimum_size = Vector2(96, 54)
		pv.size = Vector2(96, 54)
		pv.material = Fx.demo_material(fx_id)
		pv.modulate = Color(1, 1, 1, 0.9)
		set_drag_preview(pv)
		return {"fc_fx": fx_id}


## Looping waveform demo for the audio effects and audio transitions (gain up / down, mute, fades).
class AudioDemo extends Control:
	var mode := ""
	var _t := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(104, 58)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t = fmod(_t + delta, 600.0)
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#101614"))
		var mid := size.y * 0.5
		draw_line(Vector2(0, mid), Vector2(size.x, mid), Color(1, 1, 1, 0.12))
		var k := 0.5 - 0.5 * cos(_t * 2.0)
		var ph := fposmod(_t * 0.3, 1.0)
		var n := 26
		var bw := size.x / float(n)
		for i in n:
			var x01 := float(i) / float(n - 1)
			var base := 0.25 + 0.65 * absf(sin(float(i) * 0.9) * cos(float(i) * 0.37))
			var m := 1.0
			match mode:
				"gain_up":
					m = 0.55 + 0.9 * k
				"gain_down":
					m = 1.15 - 0.8 * k
				"gain_mute":
					m = 1.0 - k
				"gain_reset":
					m = 1.5 - 0.5 * k
				"fade_in":
					m = clampf(x01 * (0.4 + 1.6 * ph), 0.0, 1.0)
				"fade_out":
					m = clampf((1.0 - x01) * (0.4 + 1.6 * ph), 0.0, 1.0)
			var h := clampf(base * m, 0.0, 1.0) * (size.y * 0.42)
			var col := Color("#3ddc84") if m <= 1.0 else Color("#f2c94c")
			if mode == "gain_mute" and k > 0.9:
				col = Color("#8a8a8a")
			draw_rect(Rect2(float(i) * bw + 1.0, mid - h, maxf(1.0, bw - 2.0), maxf(1.0, h * 2.0)), col)


## Small box in the Effects tab for the basic effects (Video Effects, Video Transitions, Audio Effects, Audio
## Transitions): a looping demo (a picture or a waveform) with the effect's name. Double-click, or drag onto a clip.
class BasicFxCard extends PanelContainer:
	const MODES := {"bright_up": 0, "bright_down": 1, "contrast_up": 2, "contrast_down": 3, "bw": 4, "sat_up": 5, "clear_color": 6, "fade_in": 7, "fade_out": 8, "fade_both": 9}
	const CODE := """shader_type canvas_item;
uniform int mode = 0;
uniform float t = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float k = 0.5 - 0.5 * cos(t * 2.0);
	float ph = fract(t * 0.3);
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 o = c.rgb;
	if (mode == 0) { o = c.rgb + 0.35 * k; }
	else if (mode == 1) { o = c.rgb - 0.35 * k; }
	else if (mode == 2) { o = (c.rgb - 0.5) * (1.0 + 0.9 * k) + 0.5; }
	else if (mode == 3) { o = (c.rgb - 0.5) * (1.0 - 0.6 * k) + 0.5; }
	else if (mode == 4) { o = mix(c.rgb, vec3(g), k); }
	else if (mode == 5) { o = mix(vec3(g), c.rgb, 1.0 + 0.9 * k); }
	else if (mode == 6) { vec3 gr = (c.rgb - 0.5) * 1.7 + 0.5; gr = mix(vec3(dot(gr, vec3(0.299, 0.587, 0.114))), gr, 1.8) + 0.12; o = mix(gr, c.rgb, k); }
	else if (mode == 7) { o = c.rgb * smoothstep(0.0, 0.5, ph); }
	else if (mode == 8) { o = c.rgb * (1.0 - smoothstep(0.5, 1.0, ph)); }
	else { o = c.rgb * smoothstep(0.0, 0.3, ph) * (1.0 - smoothstep(0.7, 1.0, ph)); }
	COLOR = vec4(clamp(o, 0.0, 1.0), 1.0);
}
"""
	static var _shader: Shader = null

	var ed
	var fx_id := ""
	var _mat: ShaderMaterial
	var _t := 0.0

	func setup(editor, d: Dictionary) -> void:
		ed = editor
		fx_id = String(d["id"])
		var audio := String(d["group"]).begins_with("Audio")
		custom_minimum_size = Vector2(112, 0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "%s\nDrag onto a clip on the timeline, or select a clip and double-click." % String(d["name"])
		_set_hover(false)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 3)
		if audio:
			var a := AudioDemo.new()
			a.mode = fx_id
			a._t = float(String(d["group"] + fx_id).hash() % 1000) * 0.013
			v.add_child(a)
		else:
			if _shader == null:
				_shader = Shader.new()
				_shader.code = CODE
			var pic := TextureRect.new()
			pic.texture = Fx.demo_texture()
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_SCALE
			pic.custom_minimum_size = Vector2(104, 58)
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pic.clip_contents = true
			_mat = ShaderMaterial.new()
			_mat.shader = _shader
			_mat.set_shader_parameter("mode", int(MODES.get(fx_id, 0)))
			_t = float(fx_id.hash() % 1000) * 0.013
			pic.material = _mat
			v.add_child(pic)
		var l := UI.label(String(d["name"]), UI.TEXT, 11)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		add_child(v)

	func _set_hover(on: bool) -> void:
		add_theme_stylebox_override("panel", UI.sb(UI.BG3 if on else UI.BG2, UI.ACCENT if on else UI.EDGE, 4, 1, 4, 4))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_set_hover(true)
		elif what == NOTIFICATION_MOUSE_EXIT:
			_set_hover(false)

	func _process(delta: float) -> void:
		if _mat == null or not is_visible_in_tree():
			return
		_t = fmod(_t + delta, 600.0)
		_mat.set_shader_parameter("t", _t)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			ed.apply_effect(fx_id)

	func _get_drag_data(_at: Vector2) -> Variant:
		var pv := UI.label(tooltip_text.get_slice("\n", 0), Color.WHITE, 12)
		set_drag_preview(pv)
		return {"fc_basic": fx_id}


## Small box in Effects > Text for an animated title: it plays on a loop. Drag it onto the timeline (it is added
## where you let go), or double-click to add it at the playhead. Right-click one of your own to delete it.
class IntroCard extends PanelContainer:
	var ed
	var def: Dictionary = {}

	func setup(editor, d: Dictionary) -> void:
		ed = editor
		def = d
		custom_minimum_size = Vector2(112, 0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "%s\nDrag onto the timeline, or double-click to add at the playhead." % String(d["name"])
		_set_hover(false)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 3)
		var pv: Control = IntroPreview.new()
		pv.def = d
		pv.text = "Your Title"
		pv.sub = ""
		pv.fs = 210
		pv._t = float(String(d["id"]).hash() % 100) * 0.01
		v.add_child(pv)
		var l := UI.label(String(d["name"]), UI.TEXT, 11)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		add_child(v)

	func _set_hover(on: bool) -> void:
		add_theme_stylebox_override("panel", UI.sb(UI.BG3 if on else UI.BG2, UI.ACCENT if on else UI.EDGE, 4, 1, 4, 4))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_set_hover(true)
		elif what == NOTIFICATION_MOUSE_EXIT:
			_set_hover(false)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb == null or not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			var track := "V%d" % int(ed.seq["vtracks"]) if not ed.seq.is_empty() else "V1"
			ed.add_intro(String(def["id"]), track, ed.time)

	func _get_drag_data(_at: Vector2) -> Variant:
		set_drag_preview(UI.label(String(def["name"]), Color.WHITE, 12))
		return {"fc_intro": String(def["id"])}


## Small box in Effects > Intros for a video opening: it plays the opening on a loop. Drag it onto the timeline, or
## double-click to add it at the playhead. Right-click one of your own to delete it.
class OpeningCard extends PanelContainer:
	var ed
	var def: Dictionary = {}

	func setup(editor, d: Dictionary) -> void:
		ed = editor
		def = d
		custom_minimum_size = Vector2(120, 0)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "%s\nDrag onto the timeline, or double-click to add at the playhead." % String(d["name"])
		_set_hover(false)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 3)
		var pv: Control = OpeningPreview.new()
		pv.def = d
		pv.text = "Your Title"
		pv.sub = ""
		pv.fs = int(d.get("size", 170))
		pv._t = float(String(d["id"]).hash() % 100) * 0.02
		v.add_child(pv)
		var l := UI.label(String(d["name"]), UI.TEXT, 11)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
		add_child(v)

	func _set_hover(on: bool) -> void:
		add_theme_stylebox_override("panel", UI.sb(UI.BG3 if on else UI.BG2, UI.ACCENT if on else UI.EDGE, 4, 1, 4, 4))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_ENTER:
			_set_hover(true)
		elif what == NOTIFICATION_MOUSE_EXIT:
			_set_hover(false)

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb == null or not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			var track := "V%d" % int(ed.seq["vtracks"]) if not ed.seq.is_empty() else "V1"
			ed.add_opening(String(def["id"]), track, ed.time)

	func _get_drag_data(_at: Vector2) -> Variant:
		set_drag_preview(UI.label(String(def["name"]), Color.WHITE, 12))
		return {"fc_opening": String(def["id"])}


# ======================================================================================================================
# Project panel
# ======================================================================================================================

class ProjectPanel extends VBoxContainer:
	var ed
	var tabs: W.TabGroup
	var list: ItemList
	var _name_label: Label
	var _count: Label
	var _search: LineEdit
	var _zoom: HSlider
	var _mode := "grid"
	var _sort := 0
	var _new_menu: PopupMenu
	var _info: Label
	var _browser_list: ItemList
	var _browser_path: LineEdit
	var _browser_dir := "res://"
	var _lib: ItemList

	func setup(editor) -> void:
		ed = editor
		add_theme_constant_override("separation", 0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		tabs = W.TabGroup.new()
		add_child(tabs)
		tabs.add_tab("Media", _build_media_hub())
		tabs.add_tab("Effects", _build_effects_hub())

	# --- Media: four buttons (Libraries, Info, Media, Projects) --------------------------------------------------------
	var media_hub: W.TabGroup
	var effects_hub: W.TabGroup

	func _build_media_hub() -> Control:
		media_hub = W.TabGroup.new()
		media_hub.add_tab("Libraries", _build_libraries())
		media_hub.add_tab("Info", _build_info())
		media_hub.add_tab("Media", _build_browser())
		media_hub.add_tab("Projects", _build_project())
		media_hub.select(3)
		return media_hub

	## Shows the Projects button of the Media tab (used by Find).
	func show_projects() -> void:
		tabs.select(0)
		media_hub.select(3)

	# --- Effects: Effects, Intros, Outros, Fonts, Audio, Text ----------------------------------------------------------
	func _build_effects_hub() -> Control:
		effects_hub = W.TabGroup.new()
		effects_hub.add_tab("Effects", _build_effects())
		effects_hub.add_tab("Intros", _build_pack("Intros"))
		effects_hub.add_tab("Outros", _build_pack("Outros"))
		effects_hub.add_tab("Lower Thirds", _build_pack("Lower Thirds"))
		effects_hub.add_tab("Overlays", _build_pack("Overlays"))
		effects_hub.add_tab("Backgrounds", _build_pack("Backgrounds"))
		effects_hub.add_tab("Social", _build_pack("Social"))
		effects_hub.add_tab("Fonts", _coming_soon("Fonts"))
		effects_hub.add_tab("Audio", _coming_soon("Audio"))
		effects_hub.add_tab("Text", _build_text())
		return effects_hub

	func _coming_soon(what: String) -> Control:
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		var l := UI.label("%s: coming soon" % what, Color("#8a8a8a"), 13)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		return v

	# --- Project tab ---------------------------------------------------------------------------------------------------------
	func _build_project() -> Control:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		var ic := W.IconButton.new("folder", "")
		ic.disabled = true
		top.add_child(ic)
		_name_label = UI.label("Untitled.fcproj", UI.TEXT)
		top.add_child(_name_label)
		v.add_child(UI.margin(top, 4))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_search = LineEdit.new()
		_search.placeholder_text = "Search"
		_search.clear_button_enabled = true
		_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_search.text_changed.connect(func(_t: String) -> void: refresh())
		row.add_child(_search)
		_count = UI.label("0 items", Color("#9a9a9a"), 12)
		row.add_child(_count)
		var mc := MarginContainer.new()
		mc.add_theme_constant_override("margin_left", 6)
		mc.add_theme_constant_override("margin_right", 6)
		mc.add_child(row)
		v.add_child(mc)
		list = ItemList.new()
		list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		list.select_mode = ItemList.SELECT_MULTI
		list.allow_reselect = true
		list.max_columns = 0
		list.icon_mode = ItemList.ICON_MODE_TOP
		list.fixed_icon_size = Vector2i(96, 54)
		list.same_column_width = true
		list.item_activated.connect(_on_activate)
		list.multi_selected.connect(func(_i: int, _s: bool) -> void: ed.project_selection_changed())
		list.empty_clicked.connect(func(_p: Vector2, _b: int) -> void:
			list.deselect_all()
			ed.project_selection_changed())
		list.set_drag_forwarding(_get_drag, Callable(), Callable())
		v.add_child(list)
		v.add_child(_build_bottom())
		_new_menu = PopupMenu.new()
		for e in [["New Sequence...", "seq"], ["Color Matte", "matte"], ["Title", "title"]]:
			_new_menu.add_item(String(e[0]))
			_new_menu.set_item_metadata(_new_menu.item_count - 1, e[1])
		_new_menu.index_pressed.connect(_on_new_menu)
		add_child(_new_menu)
		return v

	func _on_new_menu(i: int) -> void:
		match String(_new_menu.get_item_metadata(i)):
			"seq":
				ed.new_sequence_dialog()
			"matte":
				ed.add_preset("Color Matte - Black")
			"title":
				ed.add_preset("Title - Center")

	func _build_bottom() -> Control:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 2)
		var b_list := W.IconButton.new("list", "List view", true)
		var b_grid := W.IconButton.new("grid", "Icon view", true)
		var b_free := W.IconButton.new("free", "Freeform view", true)
		b_grid.button_pressed = true
		var set_mode := func(m: String) -> void:
			_mode = m
			b_list.set_pressed_no_signal(m == "list")
			b_grid.set_pressed_no_signal(m == "grid")
			b_free.set_pressed_no_signal(m == "free")
			_apply_mode()
		b_list.pressed.connect(func() -> void: set_mode.call("list"))
		b_grid.pressed.connect(func() -> void: set_mode.call("grid"))
		b_free.pressed.connect(func() -> void: set_mode.call("free"))
		h.add_child(b_list)
		h.add_child(b_grid)
		h.add_child(b_free)
		_zoom = HSlider.new()
		_zoom.min_value = 48
		_zoom.max_value = 200
		_zoom.value = 96
		_zoom.custom_minimum_size = Vector2(90, 0)
		_zoom.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_zoom.value_changed.connect(func(_v: float) -> void: _apply_mode())
		h.add_child(_zoom)
		var sorter := W.IconButton.new("sort", "Sort by name / type / duration")
		sorter.pressed.connect(func() -> void:
			_sort = (_sort + 1) % 3
			ed.status("Sorted by %s" % ["name", "type", "duration"][_sort])
			refresh())
		h.add_child(sorter)
		h.add_child(UI.spacer())
		var nb := W.IconButton.new("folder", "New Sequence")
		nb.pressed.connect(func() -> void: ed.new_sequence_dialog())
		h.add_child(nb)
		var fb := W.IconButton.new("search", "Find")
		fb.pressed.connect(func() -> void: _search.grab_focus())
		h.add_child(fb)
		var nw := W.IconButton.new("newitem", "New Item")
		nw.pressed.connect(func() -> void:
			_new_menu.position = Vector2i(nw.get_screen_position() + Vector2(0, -90))
			_new_menu.popup())
		h.add_child(nw)
		var dl := W.IconButton.new("trash", "Delete (Del)")
		dl.pressed.connect(func() -> void: ed.delete_project_selection())
		h.add_child(dl)
		return UI.margin(h, 3)

	func _apply_mode() -> void:
		var z := int(_zoom.value)
		if _mode == "list":
			list.icon_mode = ItemList.ICON_MODE_LEFT
			list.max_columns = 1
			list.fixed_icon_size = Vector2i(int(z * 0.5), int(z * 0.28))
		else:
			list.icon_mode = ItemList.ICON_MODE_TOP
			list.max_columns = 0
			list.fixed_icon_size = Vector2i(z, int(z * 0.5625))
		refresh()

	func refresh() -> void:
		if list == null:
			return
		var keep: Array = selected_ids()
		list.clear()
		var q := _search.text.strip_edges().to_lower()
		var entries: Array = []
		for s in ed.doc.seqs:
			var sd: Dictionary = s
			entries.append({"type": "seq", "id": int(sd["id"]), "name": String(sd["name"]), "sort": "0", "dur": ed.doc.seq_duration(sd)})
		for m in ed.doc.media:
			var md: Dictionary = m
			entries.append({"type": "media", "id": int(md["id"]), "name": String(md["name"]), "sort": String(md["kind"]), "dur": float(md["dur"]), "m": md})
		if _sort == 0:
			entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["type"]) < String(b["type"]) if String(a["type"]) != String(b["type"]) else String(a["name"]).naturalnocasecmp_to(String(b["name"])) < 0)
		elif _sort == 1:
			entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["sort"]) + String(a["name"]) < String(b["sort"]) + String(b["name"]))
		else:
			entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dur"]) > float(b["dur"]))
		var shown := 0
		for e in entries:
			var d: Dictionary = e
			if q != "" and String(d["name"]).to_lower().find(q) < 0:
				continue
			var tex: Texture2D
			var label := String(d["name"])
			if String(d["type"]) == "seq":
				tex = W.glyph("sequence")
			else:
				var m2: Dictionary = d["m"]
				tex = ed.media.thumbnail(m2) if String(m2["kind"]) in ["video", "image"] else null
				if tex == null:
					tex = W.glyph(String(m2["kind"]))
				if bool(m2.get("offline", false)):
					label += " (offline)"
			if _mode == "list":
				label += "    " + Doc.short_time(float(d["dur"]))
			var i := list.add_item(label, tex)
			list.set_item_metadata(i, {"type": d["type"], "id": d["id"]})
			list.set_item_tooltip(i, String(d["name"]))
			if keep.has(int(d["id"])):
				list.select(i, false)
			shown += 1
		_count.text = "%d items" % shown
		_name_label.text = "%s.fcproj" % String(ed.doc.name)

	func selected_ids() -> Array:
		var out: Array = []
		if list == null:
			return out
		for i in list.get_selected_items():
			out.append(int((list.get_item_metadata(i) as Dictionary)["id"]))
		return out

	func selected_media_ids() -> Array:
		var out: Array = []
		for i in list.get_selected_items():
			var md: Dictionary = list.get_item_metadata(i)
			if String(md["type"]) == "media":
				out.append(int(md["id"]))
		return out

	func selected_seq_ids() -> Array:
		var out: Array = []
		for i in list.get_selected_items():
			var md: Dictionary = list.get_item_metadata(i)
			if String(md["type"]) == "seq":
				out.append(int(md["id"]))
		return out

	func _on_activate(i: int) -> void:
		var md: Dictionary = list.get_item_metadata(i)
		if String(md["type"]) == "seq":
			ed.open_sequence(int(md["id"]))
		else:
			ed.open_source(int(md["id"]))

	func _get_drag(at: Vector2) -> Variant:
		var idx := list.get_item_at_position(at, true)
		if idx < 0:
			return null
		if not list.is_selected(idx):
			list.select(idx, true)
		var ids := selected_media_ids()
		if ids.is_empty():
			return null
		var l := Label.new()
		l.text = "  %d clip%s  " % [ids.size(), "" if ids.size() == 1 else "s"]
		l.add_theme_stylebox_override("normal", UI.sb(UI.ACCENT, Color(0, 0, 0, 0), 4, 0, 6, 3))
		list.set_drag_preview(l)
		return {"fc_media": ids}

	# --- Media Browser tab -----------------------------------------------------------------------------------------------
	func _build_browser() -> Control:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		var row := HBoxContainer.new()
		var up := W.IconButton.new("stepb", "Up one folder")
		up.pressed.connect(func() -> void: _go(_browser_dir.get_base_dir() if _browser_dir != "res://" else "res://"))
		row.add_child(up)
		_browser_path = LineEdit.new()
		_browser_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_browser_path.text_submitted.connect(func(t: String) -> void: _go(t))
		row.add_child(_browser_path)
		var home := W.IconButton.new("home", "Home folder")
		home.pressed.connect(func() -> void: _go(OS.get_environment("HOME") if OS.get_environment("HOME") != "" else OS.get_environment("USERPROFILE")))
		row.add_child(home)
		var proj := W.IconButton.new("folder", "Project folder (res://)")
		proj.pressed.connect(func() -> void: _go("res://"))
		row.add_child(proj)
		v.add_child(UI.margin(row, 4))
		_browser_list = ItemList.new()
		_browser_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_browser_list.select_mode = ItemList.SELECT_MULTI
		_browser_list.item_activated.connect(_browser_activate)
		v.add_child(_browser_list)
		var imp := Button.new()
		imp.text = "Import Selected"
		imp.pressed.connect(func() -> void:
			var paths: PackedStringArray = []
			for i in _browser_list.get_selected_items():
				var md: Dictionary = _browser_list.get_item_metadata(i)
				if not bool(md["dir"]):
					paths.append(String(md["path"]))
			ed.import_paths(paths))
		v.add_child(UI.margin(imp, 4))
		_go("res://")
		return v

	func _go(dir: String) -> void:
		if dir == "" or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir) if dir.begins_with("res://") else dir):
			ed.status("Folder not found: %s" % dir)
			return
		_browser_dir = dir
		_browser_path.text = dir
		_browser_list.clear()
		var d := DirAccess.open(dir)
		if d == null:
			return
		var dirs := PackedStringArray()
		var files := PackedStringArray()
		for n in d.get_directories():
			if not n.begins_with("."):
				dirs.append(n)
		for f in d.get_files():
			if Doc.kind_for_path(f) != "":
				files.append(f)
		dirs.sort()
		files.sort()
		var th: Texture2D = ed.get_theme_icon_safe("Folder")
		for n2 in dirs:
			var i := _browser_list.add_item(n2, th)
			_browser_list.set_item_metadata(i, {"dir": true, "path": dir.path_join(n2)})
		for f2 in files:
			var k := Doc.kind_for_path(f2)
			var i2 := _browser_list.add_item(f2, W.glyph(k))
			_browser_list.set_item_metadata(i2, {"dir": false, "path": dir.path_join(f2)})

	func _browser_activate(i: int) -> void:
		var md: Dictionary = _browser_list.get_item_metadata(i)
		if bool(md["dir"]):
			_go(String(md["path"]))
		else:
			ed.import_paths(PackedStringArray([String(md["path"])]))

	# --- Libraries tab ---------------------------------------------------------------------------------------------------------
	func _lib_drag(at: Vector2) -> Variant:
		var i := _lib.get_item_at_position(at, true)
		if i < 0:
			return null
		_lib.set_drag_preview(UI.label(_lib.get_item_text(i), Color.WHITE, 12))
		return {"fc_preset": String(_lib.get_item_metadata(i))}

	func _build_libraries() -> Control:
		var v := VBoxContainer.new()
		v.add_child(UI.margin(UI.label("Presets (drag onto the timeline, or double-click to add at the playhead)", Color("#8a8a8a"), 12), 4))
		_lib = ItemList.new()
		_lib.size_flags_vertical = Control.SIZE_EXPAND_FILL
		for p in PRESETS:
			var pd: Dictionary = p
			var i := _lib.add_item(String(pd["name"]), W.glyph(String(pd["kind"]), Color.from_string(String(pd.get("color", "#ffffff")), Color.WHITE)))
			_lib.set_item_metadata(i, String(pd["name"]))
		_lib.item_activated.connect(func(i: int) -> void: ed.add_preset(String(_lib.get_item_metadata(i))))
		_lib.set_drag_forwarding(_lib_drag, Callable(), Callable())
		v.add_child(_lib)
		return v

	# --- Info tab ----------------------------------------------------------------------------------------------------------------
	func _build_info() -> Control:
		_info = UI.label("Select an item to see its info.", Color("#9a9a9a"), 12)
		_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_info.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		var sc := ScrollContainer.new()
		var m := UI.margin(_info, 8)
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(m)
		return sc

	func update_info() -> void:
		var lines: PackedStringArray = []
		var ids := selected_media_ids()
		var sids := selected_seq_ids()
		if not ids.is_empty():
			var m: Dictionary = ed.doc.find_media(int(ids[0]))
			lines.append(String(m["name"]))
			lines.append("Type: %s" % String(m["kind"]))
			lines.append("Path: %s" % String(m["path"]))
			lines.append("Duration: %s" % Doc.timecode(float(m["dur"]), maxf(1.0, float(m.get("fps", 30.0)))))
			if int(m["w"]) > 0:
				lines.append("Size: %d x %d" % [int(m["w"]), int(m["h"])])
			if float(m.get("fps", 0.0)) > 0.0:
				lines.append("Frame rate: %.3f fps" % float(m["fps"]))
			lines.append("Audio: %s" % ("yes" if bool(m.get("audio", false)) else "no"))
			if String(m["kind"]) == "video":
				lines.append("Proxy: %d%%" % int(ed.media.proxy_progress(m) * 100.0))
		elif not sids.is_empty():
			var s: Dictionary = ed.doc.seq(int(sids[0]))
			lines.append(String(s["name"]))
			lines.append("Sequence %d x %d at %s fps" % [int(s["w"]), int(s["h"]), str(snappedf(float(s["fps"]), 0.001))])
			lines.append("Tracks: %d video, %d audio" % [int(s["vtracks"]), int(s["atracks"])])
			lines.append("Clips: %d" % (s["clips"] as Array).size())
			lines.append("Duration: %s" % Doc.timecode(ed.doc.seq_duration(s), float(s["fps"])))
		else:
			lines.append("Select an item to see its info.")
		_info.text = "\n".join(lines)

	# --- Effects tab -------------------------------------------------------------------------------------------------------------

	func _new_flow() -> HFlowContainer:
		var f := HFlowContainer.new()
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f.add_theme_constant_override("h_separation", 6)
		f.add_theme_constant_override("v_separation", 6)
		return f

	## One category of the Effects tab (Intros, Outros, Lower Thirds, ...): just its groups of boxes.
	## Drag onto the timeline, or double-click to add at the playhead.
	func _build_pack(cat: String) -> Control:
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 6)
		var groups: Dictionary = {}
		for dd in Openings.builtin():
			var od: Dictionary = dd
			if String(od.get("cat", "Intros")) != cat:
				continue
			var gk := String(od["group"])
			if not groups.has(gk):
				body.add_child(UI.label(gk, UI.ACCENT_TEXT, 12))
				var gfl := _new_flow()
				body.add_child(gfl)
				groups[gk] = gfl
			var oc := OpeningCard.new()
			oc.setup(ed, od)
			(groups[gk] as HFlowContainer).add_child(oc)
		var sc2 := ScrollContainer.new()
		sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc2.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc2.add_child(UI.margin(body, 4))
		(sc2.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return sc2

	## The Text button: your own animated titles first, then the 60 built in. Drag onto the timeline to add.
	func _build_text() -> Control:
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 6)
		var hint := UI.label("Animated titles: drag one onto the timeline, or double-click to add it at the playhead.", Color("#8a8a8a"), 12)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(hint)
		var ig: Dictionary = {}
		for dd in Intros.builtin():
			var idf: Dictionary = dd
			var lk := String(idf["look"])
			if not ig.has(lk):
				body.add_child(UI.label(lk, UI.ACCENT_TEXT, 12))
				var ifl := _new_flow()
				body.add_child(ifl)
				ig[lk] = ifl
			var icard := IntroCard.new()
			icard.setup(ed, idf)
			(ig[lk] as HFlowContainer).add_child(icard)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.add_child(UI.margin(body, 4))
		(sc.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return sc

	func _build_effects() -> Control:
		# Sci-Fi / Horror / Psychological: small boxes that play a demo; drag onto a clip on the timeline
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 6)
		body.add_child(UI.label("Drag an effect onto a clip on the timeline, or select clips and double-click it.", Color("#8a8a8a"), 12))
		(body.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var flows: Dictionary = {}
		# Basic video / transition / audio effects: the same small demo boxes, no drop-down lists
		for e in EFFECTS:
			var d: Dictionary = e
			var g := String(d["group"])
			if not flows.has(g):
				body.add_child(UI.label(g, UI.ACCENT_TEXT, 12))
				var fl0 := HFlowContainer.new()
				fl0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				fl0.add_theme_constant_override("h_separation", 6)
				fl0.add_theme_constant_override("v_separation", 6)
				body.add_child(fl0)
				flows[g] = fl0
			var bcard := BasicFxCard.new()
			bcard.setup(ed, d)
			(flows[g] as HFlowContainer).add_child(bcard)
		for e2 in Fx.CATALOG:
			var d2: Dictionary = e2
			var g2 := String(d2["group"])
			if not flows.has(g2):
				body.add_child(UI.label(g2, UI.ACCENT_TEXT, 12))
				var fl := HFlowContainer.new()
				fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				fl.add_theme_constant_override("h_separation", 6)
				fl.add_theme_constant_override("v_separation", 6)
				body.add_child(fl)
				flows[g2] = fl
			var card := FxCard.new()
			card.setup(ed, d2)
			(flows[g2] as HFlowContainer).add_child(card)
		var clear := Button.new()
		clear.text = "Clear Effects on selected clips"
		clear.pressed.connect(func() -> void: ed.apply_effect("fx_clear"))
		body.add_child(clear)
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.add_child(UI.margin(body, 4))
		(sc.get_child(0) as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return sc


# ======================================================================================================================
# Audio meter
# ======================================================================================================================

class Meter extends Control:
	const DB_LABELS := [0, -3, -6, -9, -12, -15, -18, -21, -24, -27, -30, -33, -36, -39, -42, -45, -48, -51, -54, -57]
	var level_l := -90.0
	var level_r := -90.0
	var hold_l := -90.0
	var hold_r := -90.0
	var lufs_m := -INF
	var lufs_s := -INF
	var lufs_i := -INF
	var tp := -INF
	var solo_l := false
	var solo_r := false

	func _init() -> void:
		custom_minimum_size = Vector2(88, 120)
		size_flags_vertical = Control.SIZE_EXPAND_FILL

	func set_levels(l: float, r: float) -> void:
		level_l = l
		level_r = r
		hold_l = maxf(l, hold_l - 0.6)
		hold_r = maxf(r, hold_r - 0.6)
		queue_redraw()

	func reset() -> void:
		level_l = -90.0
		level_r = -90.0
		hold_l = -90.0
		hold_r = -90.0
		lufs_m = -INF
		lufs_s = -INF
		lufs_i = -INF
		tp = -INF
		queue_redraw()

	func _y(db: float, top: float, h: float) -> float:
		return top + h * clampf(-db / 60.0, 0.0, 1.0)

	func _fmt(v: float) -> String:
		return "–" if is_inf(v) or v < -99.0 else "%.1f" % v

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var by := size.y - 92.0
			if mb.position.y > by and mb.position.y < by + 18.0:
				if mb.position.x < 40.0:
					solo_l = not solo_l
				elif mb.position.x < 70.0:
					solo_r = not solo_r
				queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color("#1b1b1b"))
		var top := 8.0
		var h := size.y - 112.0
		var bars := [Rect2(10, top, 12, h), Rect2(26, top, 12, h)]
		var lv := [level_l, level_r]
		var hv := [hold_l, hold_r]
		for i in 2:
			var br: Rect2 = bars[i]
			draw_rect(br, Color.BLACK)
			var yy := _y(lv[i] as float, top, h)
			if yy < br.end.y:
				var steps := 24
				for s in steps:
					var y0 := top + h * float(s) / steps
					var y1 := top + h * float(s + 1) / steps
					if y1 < yy:
						continue
					var db := -60.0 * (float(s) + 0.5) / steps
					var col := Color("#3fae55") if db < -18.0 else (Color("#d8c040") if db < -6.0 else Color("#e0534a"))
					draw_rect(Rect2(br.position.x, maxf(y0, yy), br.size.x, y1 - maxf(y0, yy) - 1.0), col)
			var hy := _y(hv[i] as float, top, h)
			if (hv[i] as float) > -80.0:
				draw_rect(Rect2(br.position.x, hy, br.size.x, 2), Color.WHITE)
		for db in DB_LABELS:
			var ly := _y(float(db), top, h)
			draw_string(font, Vector2(size.x - 24, ly + 4), str(db), HORIZONTAL_ALIGNMENT_RIGHT, 22, 9, Color("#a0a0a0"))
		draw_string(font, Vector2(size.x - 24, top + h + 14), "dB", HORIZONTAL_ALIGNMENT_RIGHT, 22, 9, Color("#a0a0a0"))
		var by := top + h + 6.0
		for i in 2:
			var r := Rect2(10 + i * 16, by, 12, 14)
			var on := (solo_l if i == 0 else solo_r)
			draw_rect(r, Color("#e0b030") if on else Color("#303030"))
			draw_string(font, r.position + Vector2(2, 11), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.BLACK if on else Color("#c0c0c0"))
		var rows := [["M", lufs_m], ["S", lufs_s], ["I", lufs_i], ["TP", tp]]
		for i in rows.size():
			var yy2 := size.y - 52.0 + i * 12.0
			draw_string(font, Vector2(6, yy2), String((rows[i] as Array)[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#b8b8b8"))
			draw_string(font, Vector2(24, yy2), _fmt((rows[i] as Array)[1] as float), HORIZONTAL_ALIGNMENT_RIGHT, 34, 10, Color("#ffffff") if i != 2 else UI.ACCENT_TEXT)
			draw_string(font, Vector2(60, yy2), "dBTP" if i == 3 else "LUFS", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("#b8b8b8") if i != 2 else UI.ACCENT_TEXT)
