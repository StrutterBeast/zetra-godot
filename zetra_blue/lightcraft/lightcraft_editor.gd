@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## LightCraft: a Lightroom-style photo editor, written from scratch for Godot (no Adobe code or files).
## Layout: menu bar + photo search on top, the photo in the middle, a filmstrip underneath, and an Edit panel
## on the right (histogram, Auto / B&W / Reset, Profile, Light / Color / Effects / Detail / Optics / Calibration).
## Edits never touch the original file: they are a list of slider values per photo, applied live by one shader,
## saved in a catalog file (.lightcraft) and baked into a new image only when you Export.
## Godot cannot read camera metadata (EXIF), so the line under the histogram shows size and format instead.

const ZBLook := preload("res://addons/zetra_blue/studio/zb_look.gd")
const CATALOG_PATH := "res://craft/catalog.lightcraft"
const THUMB_H := 74
const MAX_HISTORY := 40
const IMAGE_EXTS := ["png", "jpg", "jpeg", "webp", "bmp", "tga"]

const SHADER_CODE := """
shader_type canvas_item;
uniform float exposure = 0.0;
uniform float contrast = 0.0;
uniform float highlights = 0.0;
uniform float shadows = 0.0;
uniform float whites = 0.0;
uniform float blacks = 0.0;
uniform float temperature = 0.0;
uniform float tint = 0.0;
uniform float vibrance = 0.0;
uniform float saturation = 0.0;
uniform float tex_amt = 0.0;
uniform float clarity = 0.0;
uniform float dehaze = 0.0;
uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float sharpen = 0.0;
uniform float denoise = 0.0;
uniform float distortion = 0.0;
uniform float fringe = 0.0;
uniform float cal_r_hue = 0.0;
uniform float cal_r_sat = 0.0;
uniform float cal_g_hue = 0.0;
uniform float cal_g_sat = 0.0;
uniform float cal_b_hue = 0.0;
uniform float cal_b_sat = 0.0;
uniform vec4 prof = vec4(0.0);      // profile: saturation, contrast, warmth, monochrome
uniform vec4 crop = vec4(0.0, 0.0, 1.0, 1.0);   // x, y, w, h of the kept area (0..1)
uniform float angle = 0.0;           // radians: straighten + 90 degree turns
uniform vec2 flip = vec2(1.0, 1.0);
uniform vec2 out_px = vec2(1.0, 1.0);
uniform vec2 src_px = vec2(1.0, 1.0);

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float hash21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 p = (UV - 0.5) * flip * out_px;
	float cs = cos(angle);
	float sn = sin(angle);
	p = vec2(cs * p.x - sn * p.y, sn * p.x + cs * p.y);
	vec2 uv = p / src_px + 0.5;
	vec2 d = uv - 0.5;
	uv = 0.5 + d * (1.0 + distortion * dot(d, d) * 2.0);
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec2 suv = crop.xy + uv * crop.zw;
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec2 fd = (suv - 0.5) * fringe * 0.004;
		vec3 c;
		c.r = texture(TEXTURE, suv + fd).r;
		c.g = texture(TEXTURE, suv).g;
		c.b = texture(TEXTURE, suv - fd).b;
		vec3 blur = (texture(TEXTURE, suv + vec2(px.x, 0.0)).rgb + texture(TEXTURE, suv - vec2(px.x, 0.0)).rgb
			+ texture(TEXTURE, suv + vec2(0.0, px.y)).rgb + texture(TEXTURE, suv - vec2(0.0, px.y)).rgb) * 0.25;
		vec3 wide = (texture(TEXTURE, suv + px * 5.0).rgb + texture(TEXTURE, suv - px * 5.0).rgb
			+ texture(TEXTURE, suv + vec2(px.x, -px.y) * 5.0).rgb + texture(TEXTURE, suv - vec2(px.x, -px.y) * 5.0).rgb) * 0.25;
		c = mix(c, blur, clamp(denoise, 0.0, 1.0));
		c += (c - blur) * (sharpen * 2.0 + tex_amt * 1.5);
		float mid = 1.0 - abs(luma(c) - 0.5) * 2.0;
		c += (c - wide) * clarity * 1.2 * mid;
		// light
		c *= exp2(exposure);
		float k = 1.0 + contrast + prof.y;
		c = (c - 0.5) * k + 0.5;
		float l = luma(c);
		c += vec3(shadows * 0.35 * (1.0 - smoothstep(0.0, 0.5, l)));
		c += vec3(highlights * 0.35 * smoothstep(0.5, 1.0, l));
		c += vec3(whites * 0.3 * smoothstep(0.7, 1.0, l));
		c += vec3(blacks * 0.3 * (1.0 - smoothstep(0.0, 0.3, l)));
		// dehaze
		if (dehaze > 0.0) {
			float a = dehaze * 0.25;
			c = (c - vec3(a)) / (1.0 - a);
		} else {
			c = mix(c, vec3(0.8), -dehaze * 0.3);
		}
		// white balance
		float w = temperature + prof.z;
		c.r *= 1.0 + w * 0.3;
		c.b *= 1.0 - w * 0.3;
		c.g *= 1.0 - tint * 0.2;
		c.r *= 1.0 + tint * 0.1;
		c.b *= 1.0 + tint * 0.1;
		// calibration (approximate primary shifts)
		c.g += cal_r_hue * 0.2 * c.r;
		c.b -= cal_r_hue * 0.2 * c.r;
		c += cal_r_sat * 0.3 * c.r * vec3(1.0, -0.5, -0.5);
		c.b += cal_g_hue * 0.2 * c.g;
		c.r -= cal_g_hue * 0.2 * c.g;
		c += cal_g_sat * 0.3 * c.g * vec3(-0.5, 1.0, -0.5);
		c.r += cal_b_hue * 0.2 * c.b;
		c.g -= cal_b_hue * 0.2 * c.b;
		c += cal_b_sat * 0.3 * c.b * vec3(-0.5, -0.5, 1.0);
		// colour
		float g = luma(c);
		float sat_now = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
		c = mix(vec3(g), c, 1.0 + saturation + prof.x + vibrance * (1.0 - sat_now));
		c = mix(c, vec3(luma(c)), clamp(prof.w, 0.0, 1.0));
		// effects
		float vg = smoothstep(0.3, 0.75, length(UV - 0.5));
		c *= 1.0 + vignette * vg * 0.9;
		c += (hash21(UV * 1531.0) - 0.5) * grain * 0.25;
		COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
	}
}
"""

## [key, label, min, max, default] per section. Slider values are shown as -100..100 except where noted.
const SECTIONS := [
	["Light", [["exposure", "Exposure", -5.0, 5.0, 0.0], ["contrast", "Contrast", -100.0, 100.0, 0.0], ["highlights", "Highlights", -100.0, 100.0, 0.0],
		["shadows", "Shadows", -100.0, 100.0, 0.0], ["whites", "Whites", -100.0, 100.0, 0.0], ["blacks", "Blacks", -100.0, 100.0, 0.0]]],
	["Color", [["temperature", "Temp", -100.0, 100.0, 0.0], ["tint", "Tint", -100.0, 100.0, 0.0], ["vibrance", "Vibrance", -100.0, 100.0, 0.0],
		["saturation", "Saturation", -100.0, 100.0, 0.0]]],
	["Effects", [["tex_amt", "Texture", -100.0, 100.0, 0.0], ["clarity", "Clarity", -100.0, 100.0, 0.0], ["dehaze", "Dehaze", -100.0, 100.0, 0.0],
		["vignette", "Vignette", -100.0, 100.0, 0.0], ["grain", "Grain", 0.0, 100.0, 0.0]]],
	["Detail", [["sharpen", "Sharpening", 0.0, 100.0, 0.0], ["denoise", "Noise reduction", 0.0, 100.0, 0.0]]],
	["Optics", [["distortion", "Distortion", -100.0, 100.0, 0.0], ["fringe", "Remove fringe", -100.0, 100.0, 0.0]]],
	["Calibration", [["cal_r_hue", "Red hue", -100.0, 100.0, 0.0], ["cal_r_sat", "Red saturation", -100.0, 100.0, 0.0],
		["cal_g_hue", "Green hue", -100.0, 100.0, 0.0], ["cal_g_sat", "Green saturation", -100.0, 100.0, 0.0],
		["cal_b_hue", "Blue hue", -100.0, 100.0, 0.0], ["cal_b_sat", "Blue saturation", -100.0, 100.0, 0.0]]],
]
const EV_KEYS := ["exposure"]   # shown and stored in stops; every other slider is stored as -100..100 and sent as /100

## Profiles: [name, saturation, contrast, warmth, monochrome]
const PROFILES := [["Color", 0.0, 0.0, 0.0, 0.0], ["Monochrome", 0.0, 0.1, 0.0, 1.0], ["Vivid", 0.25, 0.1, 0.0, 0.0],
	["Portrait", -0.05, -0.08, 0.06, 0.0], ["Landscape", 0.15, 0.15, 0.0, 0.0], ["Flat", -0.15, -0.25, 0.0, 0.0]]

const PRESETS := {
	"Vivid pop": {"vibrance": 35.0, "saturation": 15.0, "contrast": 15.0, "clarity": 15.0},
	"Matte": {"blacks": 35.0, "contrast": -15.0, "saturation": -10.0, "highlights": -15.0},
	"Warm sunset": {"temperature": 35.0, "tint": 8.0, "vibrance": 20.0, "highlights": -25.0, "vignette": -20.0},
	"Cool shadows": {"temperature": -25.0, "shadows": 20.0, "contrast": 10.0},
	"High contrast B&W": {"profile": 1, "contrast": 35.0, "clarity": 25.0, "blacks": -20.0, "grain": 20.0},
	"Faded film": {"blacks": 30.0, "saturation": -15.0, "grain": 30.0, "temperature": 8.0, "contrast": -10.0},
	"Teal and orange": {"cal_r_hue": 30.0, "cal_b_hue": -30.0, "cal_b_sat": 25.0, "contrast": 12.0, "vibrance": 15.0},
}

# photos: [{path, name, ext, rating, flag, edit: {}, w, h}]
var _photos: Array = []
var _cur := -1
var _history: Array = []        # [{label, edit}] of the current photo only (not saved)
var _clip: Dictionary = {}      # Copy Edit Settings
var _filter_text := ""
var _filter_mode := "all"
var _before := false
var _grid_mode := false
var _one_to_one := false
var _pan := Vector2.ZERO
var _panning := false
var _side_tab := "edit"
var _shown_path := ""
var _dialog_mode := ""
var _tex_cache: Dictionary = {}     # path -> ImageTexture (full size)
var _thumb_cache: Dictionary = {}   # path -> ImageTexture (filmstrip)
var _sliders: Dictionary = {}       # key -> HSlider
var _value_labels: Dictionary = {}
var _hist_data := PackedFloat32Array()
var _hist_timer: Timer
var _mat: ShaderMaterial
var _rendering := false

var _view: Control
var _img_rect: TextureRect
var _grid_scroll: ScrollContainer
var _grid_box: HFlowContainer
var _film_scroll: ScrollContainer
var _film_box: HBoxContainer
var _film_panel: Control
var _side_panel: Control
var _side_body: VBoxContainer
var _hist: Control
var _info_label: Label
var _search_edit: LineEdit
var _profile_option: OptionButton
var _star_buttons: Array = []
var _status: Label
var _file_dialog: EditorFileDialog
var _about: AcceptDialog
var _zoom_btn: Button
var _before_btn: Button
var _tab_buttons: Dictionary = {}
var _section_open: Dictionary = {"Light": true}
var _crop_sliders: Dictionary = {}


func _get_id() -> String:
	return "lightcraft"


func _get_title() -> String:
	return "LightCraft"


func _get_icon_name() -> String:
	return "Image"


func _register() -> void:
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_hist_timer = Timer.new()
	_hist_timer.one_shot = true
	_hist_timer.wait_time = 0.2
	_hist_timer.timeout.connect(_update_histogram)
	add_child(_hist_timer)
	_build_ui()
	_load_catalog()
	if _photos.is_empty():
		_add_demo_photos()
	_rebuild_filmstrip()
	_select(0 if not _photos.is_empty() else -1)


func _open(_extra = null) -> void:
	_show_current()


func _save_changes() -> void:
	_save_catalog()


# --- UI ------------------------------------------------------------------------------------------------

## --- Clean PhotoCraft-style framing (bordered dark panels, thin edges, tab-style headers) ---------------

func _box(bg: Color, border: Color = ZBLook.EDGE, bw: int = 1, mh: int = 6, mv: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.content_margin_left = mh
	sb.content_margin_right = mh
	sb.content_margin_top = mv
	sb.content_margin_bottom = mv
	return sb


## Wraps `inner` in a bordered panel, like PhotoCraft's menu bar, options bar and status bar.
func _framed(inner: Control, mh: int = 6, mv: int = 4) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _box(ZBLook.PANEL_BG, ZBLook.EDGE, 1, mh, mv))
	pc.add_child(inner)
	return pc


func _build_ui() -> void:
	add_theme_constant_override("separation", 2)
	# menu bar (File Edit View ... Export ?) and options bar (search, filter), each in its own bordered panel
	var bars := _build_top_bar()
	add_child(_framed(bars[0], 6, 2))
	add_child(_framed(bars[1], 8, 5))
	var mid := HSplitContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 2)
	add_child(mid)

	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.add_theme_constant_override("separation", 2)
	mid.add_child(centre)

	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(300, 260)
	stage.clip_contents = true
	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.add_theme_stylebox_override("panel", _box(Color(0.10, 0.10, 0.11), ZBLook.EDGE, 1, 0, 0))
	stage_frame.add_child(stage)
	centre.add_child(stage_frame)
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.10, 0.11)
	stage.add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = Control.new()
	stage.add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.clip_contents = true
	_view.resized.connect(_layout_image)
	_view.gui_input.connect(_on_view_input)
	_img_rect = TextureRect.new()
	_img_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_img_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_img_rect.material = _mat
	_img_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_img_rect)
	_grid_scroll = ScrollContainer.new()
	stage.add_child(_grid_scroll)
	_grid_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid_scroll.visible = false
	_grid_box = HFlowContainer.new()
	_grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid_scroll.add_child(_grid_box)

	_film_panel = PanelContainer.new()
	_film_panel.custom_minimum_size.y = THUMB_H + 46
	_film_panel.add_theme_stylebox_override("panel", _box(ZBLook.PANEL_BG, ZBLook.EDGE, 1, 8, 6))
	centre.add_child(_film_panel)
	_film_scroll = ScrollContainer.new()
	_film_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_film_panel.add_child(_film_scroll)
	_film_box = HBoxContainer.new()
	_film_scroll.add_child(_film_box)
	centre.add_child(_framed(_build_bottom_bar(), 6, 4))

	_side_panel = _build_side()
	mid.add_child(_side_panel)

	_status = Label.new()
	_status.clip_text = true
	_status.modulate = Color(1, 1, 1, 0.75)
	add_child(_framed(_status, 8, 3))
	_file_dialog = EditorFileDialog.new()
	_file_dialog.files_selected.connect(_on_files_picked)
	_file_dialog.file_selected.connect(func(p: String) -> void: _on_files_picked(PackedStringArray([p])))
	_file_dialog.dir_selected.connect(_on_dir_picked)
	add_child(_file_dialog)
	_about = AcceptDialog.new()
	_about.title = "About LightCraft"
	add_child(_about)


func _build_top_bar() -> Array:
	var bar := HBoxContainer.new()
	var opts := HBoxContainer.new()
	opts.add_theme_constant_override("separation", 8)
	var menus := {
		"File": [["Add photos...", _pick.bind("add")], ["Open folder...", _pick.bind("folder")], ["Add demo photos", _add_demo_photos], ["-"],
			["Export current photo...", _pick.bind("export")], ["Save catalog", _save_catalog], ["-"], ["Remove from catalog", _remove_current]],
		"Edit": [["Auto", _auto_edit], ["Reset", _reset_edit], ["-"], ["Copy edit settings", _copy_edit], ["Paste edit settings", _paste_edit]],
		"View": [["Loupe", _set_grid.bind(false)], ["Grid", _set_grid.bind(true)], ["-"], ["Fit / 1:1", _toggle_zoom], ["Before / after", _toggle_before]],
		"Photo": [["Pick flag", _set_flag.bind(1)], ["Reject flag", _set_flag.bind(-1)], ["Remove flag", _set_flag.bind(0)], ["-"],
			["Rotate left", _rotate_by.bind(-1)], ["Rotate right", _rotate_by.bind(1)], ["Flip horizontal", _flip_h]],
		"Window": [["Show / hide filmstrip", _toggle_filmstrip], ["Show / hide right panel", _toggle_side]],
		"Help": [["About LightCraft", _show_about]],
	}
	for k in ["File", "Edit", "View", "Photo", "Window", "Help"]:
		var mb := MenuButton.new()
		mb.text = String(k)
		mb.flat = true
		var pop := mb.get_popup()
		var cbs: Array = []
		for e in menus[k]:
			if String(e[0]) == "-":
				pop.add_separator()
			else:
				pop.add_item(String(e[0]), cbs.size())
				cbs.append(e[1])
		pop.id_pressed.connect(func(id: int) -> void: (cbs[id] as Callable).call())
		bar.add_child(mb)
	var sp1 := Control.new()
	sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp1)
	bar.add_child(_btn("Export", _pick.bind("export"), "Export the current photo with its edits"))
	bar.add_child(_btn("?", _show_about, "About LightCraft"))
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search Photos"
	_search_edit.custom_minimum_size.x = 340
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(func(t: String) -> void:
		_filter_text = t.strip_edges().to_lower()
		_rebuild_filmstrip())
	opts.add_child(_search_edit)
	var fb := MenuButton.new()
	fb.text = "Filter"
	fb.flat = false
	var fp := fb.get_popup()
	for f in [["All photos", "all"], ["Picked", "pick"], ["Rejected", "reject"], ["3 stars or more", "r3"], ["5 stars", "r5"], ["Edited", "edited"]]:
		fp.add_item(String(f[0]))
	fp.index_pressed.connect(func(i: int) -> void:
		_filter_mode = String(["all", "pick", "reject", "r3", "r5", "edited"][i])
		_rebuild_filmstrip())
	opts.add_child(fb)
	return [bar, opts]


func _build_bottom_bar() -> Control:
	var bar := HBoxContainer.new()
	var vb := _btn("Grid", _set_grid.bind(true), "Grid view (G)")
	bar.add_child(vb)
	bar.add_child(_btn("Loupe", _set_grid.bind(false), "Single photo (E)"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	for i in 5:
		var b := Button.new()
		b.flat = true
		b.text = "☆"
		b.tooltip_text = "%d star%s (key %d)" % [i + 1, "" if i == 0 else "s", i + 1]
		b.pressed.connect(_set_rating.bind(i + 1))
		bar.add_child(b)
		_star_buttons.append(b)
	bar.add_child(_btn("Pick", _set_flag.bind(1), "Pick flag (P)"))
	bar.add_child(_btn("Reject", _set_flag.bind(-1), "Reject flag (X)"))
	bar.add_child(_btn("Copy Edit Settings", _copy_edit, "Copy this photo's edits"))
	var gear := MenuButton.new()
	gear.text = "⚙"
	gear.flat = true
	var gp := gear.get_popup()
	gp.add_item("Paste edit settings")
	gp.add_item("Paste to all photos")
	gp.add_item("Reset this photo")
	gp.index_pressed.connect(_on_gear_pressed)
	bar.add_child(gear)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp2)
	_before_btn = _btn("Before", _toggle_before, "Hold the original (backslash)")
	_before_btn.toggle_mode = true
	bar.add_child(_before_btn)
	_zoom_btn = _btn("Fit", _toggle_zoom, "Fit / 100%")
	bar.add_child(_zoom_btn)
	return bar


func _on_gear_pressed(i: int) -> void:
	match i:
		0:
			_paste_edit()
		1:
			_paste_all()
		2:
			_reset_edit()


func _build_side() -> Control:
	# One bordered panel: tab headers (Edit / Crop / Presets / History / Info) on top, like PhotoCraft's
	# Properties / Adjustments tabs, then the histogram, the photo info line and the scrolling controls.
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(ZBLook.PANEL_BG, ZBLook.EDGE, 1, 0, 0))
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 300
	body.add_theme_constant_override("separation", 0)
	panel.add_child(body)

	var strip_bg := PanelContainer.new()
	strip_bg.add_theme_stylebox_override("panel", _box(ZBLook.HEAD_BG, ZBLook.EDGE, 1, 0, 0))
	body.add_child(strip_bg)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 0)
	strip_bg.add_child(strip)
	for t in [["edit", "Edit", "Edit: sliders"], ["crop", "Crop", "Crop, straighten, rotate, flip"], ["presets", "Presets", "Presets"],
			["history", "History", "Edit history of this photo"], ["info", "Info", "File info"]]:
		var b := Button.new()
		b.text = String(t[1])
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = String(t[2])
		var tab_on := _box(ZBLook.PANEL_BG, Color("#5aa9ff"), 0, 12, 6)
		tab_on.border_width_top = 2
		var tab_off := _box(ZBLook.HEAD_BG, ZBLook.HEAD_BG, 0, 12, 6)
		var tab_hover := _box(ZBLook.HOVER_BG, ZBLook.HOVER_BG, 0, 12, 6)
		b.add_theme_stylebox_override("normal", tab_off)
		b.add_theme_stylebox_override("hover", tab_hover)
		b.add_theme_stylebox_override("pressed", tab_on)
		b.add_theme_stylebox_override("hover_pressed", tab_on)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.pressed.connect(_set_side_tab.bind(String(t[0])))
		strip.add_child(b)
		_tab_buttons[String(t[0])] = b
	(_tab_buttons["edit"] as Button).set_pressed_no_signal(true)

	var inner := MarginContainer.new()
	inner.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		inner.add_theme_constant_override("margin_" + side, 8)
	body.add_child(inner)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	inner.add_child(col)
	_hist = Control.new()
	_hist.custom_minimum_size = Vector2(250, 84)
	_hist.draw.connect(_draw_histogram)
	col.add_child(_hist)
	_info_label = Label.new()
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info_label.modulate = Color(1, 1, 1, 0.65)
	col.add_child(_info_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_side_body = VBoxContainer.new()
	_side_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_body.add_theme_constant_override("separation", 4)
	scroll.add_child(_side_body)
	_build_side_edit()
	return panel


func _set_side_tab(t: String) -> void:
	_side_tab = t
	for k in _tab_buttons:
		(_tab_buttons[k] as Button).set_pressed_no_signal(String(k) == t)
	_rebuild_side()


func _rebuild_side() -> void:
	for c in _side_body.get_children():
		c.queue_free()
	_sliders.clear()
	_value_labels.clear()
	_crop_sliders.clear()
	match _side_tab:
		"edit":
			_build_side_edit()
		"crop":
			_build_side_crop()
		"presets":
			_build_side_presets()
		"history":
			_build_side_history()
		"info":
			_build_side_info()


func _btn(text: String, cb: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	return b


func _lbl(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.75)
	return l


func _build_side_edit() -> void:
	var head := HBoxContainer.new()
	_side_body.add_child(head)
	var t := Label.new()
	t.text = "Edit"
	t.add_theme_font_size_override("font_size", 15)
	head.add_child(t)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	head.add_child(_btn("Auto", _auto_edit, "Set exposure, whites, blacks and vibrance from the picture"))
	head.add_child(_btn("B&W", _toggle_bw, "Black and white"))
	head.add_child(_btn("Reset", _reset_edit, "Back to the original look"))
	var prow := HBoxContainer.new()
	_side_body.add_child(prow)
	prow.add_child(_lbl("Profile"))
	_profile_option = OptionButton.new()
	for p in PROFILES:
		_profile_option.add_item(String(p[0]))
	_profile_option.item_selected.connect(func(i: int) -> void:
		_set_param("profile", i, true, "Profile: " + String(PROFILES[i][0])))
	prow.add_child(_profile_option)
	for sec in SECTIONS:
		_build_section(String(sec[0]), sec[1])
	_sync_sliders()


func _build_section(title: String, rows: Array) -> void:
	var open: bool = bool(_section_open.get(title, false))
	var head := Button.new()
	head.text = ("▾  " if open else "▸  ") + title
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.focus_mode = Control.FOCUS_NONE
	head.add_theme_stylebox_override("normal", _box(ZBLook.HEAD_BG, ZBLook.HEAD_BG, 0, 8, 4))
	head.add_theme_stylebox_override("hover", _box(ZBLook.HOVER_BG, ZBLook.HOVER_BG, 0, 8, 4))
	head.add_theme_stylebox_override("pressed", _box(ZBLook.HEAD_BG, ZBLook.HEAD_BG, 0, 8, 4))
	head.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	head.pressed.connect(func() -> void:
		_section_open[title] = not bool(_section_open.get(title, false))
		_rebuild_side())
	_side_body.add_child(head)
	if not open:
		return
	for r in rows:
		_build_slider(String(r[0]), String(r[1]), float(r[2]), float(r[3]), float(r[4]))


func _build_slider(key: String, label: String, lo: float, hi: float, def: float) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 96
	l.tooltip_text = "Double-click to reset"
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.double_click:
			_set_param(key, def, true, "Reset " + label))
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01 if key in EV_KEYS else (0.1 if key == "straighten" else 1.0)
	s.value = def
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size.x = 90
	s.value_changed.connect(func(v: float) -> void: _set_param(key, v, false, label))
	s.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			_push_history(label))
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size.x = 40
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	_side_body.add_child(row)
	_sliders[key] = s
	_value_labels[key] = v


func _build_side_crop() -> void:
	var t := Label.new()
	t.text = "Crop and rotate"
	t.add_theme_font_size_override("font_size", 15)
	_side_body.add_child(t)
	var row := HBoxContainer.new()
	_side_body.add_child(row)
	row.add_child(_btn("↺ 90°", _rotate_by.bind(-1)))
	row.add_child(_btn("↻ 90°", _rotate_by.bind(1)))
	row.add_child(_btn("Flip", _flip_h, "Flip horizontally"))
	row.add_child(_btn("Reset", _reset_crop))
	for r in [["crop_l", "Left", 0.0, 45.0], ["crop_t", "Top", 0.0, 45.0], ["crop_r", "Right", 0.0, 45.0], ["crop_b", "Bottom", 0.0, 45.0], ["straighten", "Straighten", -15.0, 15.0]]:
		_build_slider(String(r[0]), String(r[1]), float(r[2]), float(r[3]), 0.0)
	_sync_sliders()


func _build_side_presets() -> void:
	var t := Label.new()
	t.text = "Presets"
	t.add_theme_font_size_override("font_size", 15)
	_side_body.add_child(t)
	_side_body.add_child(_lbl("Adds to the current edit."))
	for k in PRESETS.keys():
		var b := Button.new()
		b.text = String(k)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_apply_preset.bind(String(k)))
		_side_body.add_child(b)


func _build_side_history() -> void:
	var t := Label.new()
	t.text = "History"
	t.add_theme_font_size_override("font_size", 15)
	_side_body.add_child(t)
	if _history.is_empty():
		_side_body.add_child(_lbl("No edits yet in this session."))
	for i in range(_history.size() - 1, -1, -1):
		var b := Button.new()
		b.text = String(_history[i]["label"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_restore_history.bind(i))
		_side_body.add_child(b)


func _build_side_info() -> void:
	var t := Label.new()
	t.text = "Info"
	t.add_theme_font_size_override("font_size", 15)
	_side_body.add_child(t)
	if _cur < 0:
		return
	var p: Dictionary = _photos[_cur]
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.custom_minimum_size.x = 240
	l.text = "%s\n%s\n%d × %d px\nRating: %d   Flag: %s\nEdited: %s" % [p["name"], p["path"], int(p["w"]), int(p["h"]), int(p["rating"]),
		["Rejected", "None", "Picked"][int(p["flag"]) + 1], "yes" if not (p["edit"] as Dictionary).is_empty() else "no"]
	_side_body.add_child(l)
	_side_body.add_child(_lbl("Camera data (ISO, lens, shutter) is not read: Godot cannot read EXIF."))


# --- Photos and catalog -----------------------------------------------------------------------------

func _new_photo(path: String) -> Dictionary:
	return {"path": path, "name": path.get_file().get_basename(), "ext": path.get_extension().to_upper(), "rating": 0, "flag": 0, "edit": {}, "w": 0, "h": 0}


func _add_paths(paths: PackedStringArray) -> void:
	var first := _photos.size()
	for p in paths:
		if not (p.get_extension().to_lower() in IMAGE_EXTS):
			continue
		var known := false
		for ph in _photos:
			if ph["path"] == p:
				known = true
				break
		if not known:
			_photos.append(_new_photo(p))
	_rebuild_filmstrip()
	if _photos.size() > first:
		_select(first)
	_set_status("%d photo(s) in the catalog." % _photos.size())


func _add_demo_photos() -> void:
	var first := _photos.size()
	for i in 3:
		var path := "demo://sunset_lake" if i == 0 else ("demo://aurora" if i == 1 else "demo://dunes")
		var known := false
		for ph in _photos:
			if ph["path"] == path:
				known = true
		if not known:
			var ph := _new_photo(path)
			ph["name"] = ["Sunset lake", "Aurora", "Dunes"][i]
			ph["ext"] = "DEMO"
			_photos.append(ph)
	_rebuild_filmstrip()
	if _photos.size() > first:
		_select(first)


## Loads (and caches) the full-size texture of a photo. demo:// photos are drawn in code.
func _texture_for(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var img: Image = null
	if path.begins_with("demo://"):
		img = _make_demo(path)
	else:
		img = Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[path] = tex
	if _tex_cache.size() > 8:
		for k in _tex_cache.keys():
			if k != path and k != _shown_path:
				_tex_cache.erase(k)
				break
	return tex


func _thumb_for(path: String) -> Texture2D:
	if _thumb_cache.has(path):
		return _thumb_cache[path]
	var tex := _texture_for(path)
	if tex == null:
		return null
	var img := tex.get_image()
	var h := THUMB_H
	var w := maxi(8, int(round(float(img.get_width()) * h / maxf(1.0, float(img.get_height())))))
	img.resize(w, h, Image.INTERPOLATE_BILINEAR)
	var t := ImageTexture.create_from_image(img)
	_thumb_cache[path] = t
	return t


## Small procedural pictures so the editor works with no files.
func _make_demo(path: String) -> Image:
	var w := 200
	var h := 300
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	var kind := path.get_file()
	for y in h:
		var fy := float(y) / h
		for x in w:
			var fx := float(x) / w
			var c := Color.BLACK
			match kind:
				"sunset_lake":
					var horizon := 0.45
					var yy := fy if fy < horizon else horizon - (fy - horizon)   # mirror = lake reflection
					var sky := Color("6f6aa8").lerp(Color("f0b28c"), smoothf(yy / horizon))
					var ridge := 0.34 + 0.05 * sin(fx * 9.0) + 0.03 * sin(fx * 23.0)
					var ridge2 := 0.40 + 0.03 * sin(fx * 6.0 + 1.0)
					c = sky
					if yy > ridge:
						c = Color("b9a2a8")
					if yy > ridge2:
						c = Color("52584f")
					if fy > horizon:
						c = c.darkened(0.12).lerp(Color("c7aeb0"), 0.18)
				"aurora":
					c = Color("07110f").lerp(Color("0a2c2a"), fy)
					var band := 0.3 + 0.08 * sin(fx * 7.0)
					c = c.lerp(Color("2bff9a"), clampf(1.0 - absf(fy - band) * 7.0, 0.0, 1.0) * 0.9)
					if fy > 0.62:
						c = Color("0b0f0e")
				_:
					c = Color("e8c9a0").lerp(Color("c78a55"), fy)
					var dune := 0.55 + 0.12 * sin(fx * 5.0 + fy * 2.0)
					if fy > dune:
						c = c.darkened(0.25)
					if fy < 0.25:
						c = Color("9fc4dd").lerp(Color("f4e3cf"), fy / 0.25)
			img.set_pixel(x, y, c)
	return img


static func smoothf(t: float) -> float:
	var x := clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _visible_indices() -> Array:
	var out: Array = []
	for i in _photos.size():
		var p: Dictionary = _photos[i]
		if _filter_text != "" and not String(p["name"]).to_lower().contains(_filter_text):
			continue
		match _filter_mode:
			"pick":
				if int(p["flag"]) != 1:
					continue
			"reject":
				if int(p["flag"]) != -1:
					continue
			"r3":
				if int(p["rating"]) < 3:
					continue
			"r5":
				if int(p["rating"]) < 5:
					continue
			"edited":
				if (p["edit"] as Dictionary).is_empty():
					continue
		out.append(i)
	return out


func _rebuild_filmstrip() -> void:
	for c in _film_box.get_children():
		c.queue_free()
	for c in _grid_box.get_children():
		c.queue_free()
	for i in _visible_indices():
		_film_box.add_child(_make_cell(i, false))
		_grid_box.add_child(_make_cell(i, true))


func _make_cell(i: int, big: bool) -> Control:
	var p: Dictionary = _photos[i]
	var cell := VBoxContainer.new()
	cell.mouse_filter = Control.MOUSE_FILTER_PASS
	var head := HBoxContainer.new()
	cell.add_child(head)
	var nm := Label.new()
	nm.text = String(p["name"]).left(14)
	nm.add_theme_font_size_override("font_size", 10)
	nm.modulate = Color(1, 1, 1, 0.7)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(nm)
	var ex := Label.new()
	ex.text = String(p["ext"])
	ex.add_theme_font_size_override("font_size", 10)
	ex.modulate = Color(1, 1, 1, 0.5)
	head.add_child(ex)
	var tb := Button.new()
	tb.flat = true
	tb.toggle_mode = false
	var th := _thumb_for(String(p["path"]))
	if th != null:
		tb.icon = th
		tb.expand_icon = false
	else:
		tb.text = "?"
	tb.pressed.connect(func() -> void:
		_select(i)
		if big:
			_set_grid(false))
	if i == _cur:
		tb.add_theme_stylebox_override("normal", _outline())
	cell.add_child(tb)
	var meta := Label.new()
	var stars := ""
	for s in 5:
		stars += "★" if s < int(p["rating"]) else "☆"
	meta.text = stars + ("  ⚑" if int(p["flag"]) == 1 else ("  ✗" if int(p["flag"]) == -1 else ""))
	meta.add_theme_font_size_override("font_size", 10)
	cell.add_child(meta)
	return cell


func _outline() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("#5aa9ff", 0.14)
	s.border_color = Color("#5aa9ff")
	s.set_border_width_all(1)
	s.set_corner_radius_all(0)
	return s


func _select(i: int) -> void:
	_cur = i
	_history.clear()
	_pan = Vector2.ZERO
	_show_current()
	_rebuild_filmstrip()
	if _side_tab != "edit":
		_rebuild_side()


func _cur_photo() -> Dictionary:
	if _cur < 0 or _cur >= _photos.size():
		return {}
	return _photos[_cur]


func _show_current() -> void:
	if _img_rect == null:
		return
	var p := _cur_photo()
	if p.is_empty():
		_img_rect.texture = null
		_info_label.text = "No photo. File > Add photos..."
		_hist_data = PackedFloat32Array()
		_hist.queue_redraw()
		return
	var tex := _texture_for(String(p["path"]))
	_shown_path = String(p["path"])
	_img_rect.texture = tex
	if tex != null:
		p["w"] = tex.get_width()
		p["h"] = tex.get_height()
		_info_label.text = "%d × %d px  ·  %s" % [tex.get_width(), tex.get_height(), p["ext"]]
	else:
		_info_label.text = "Could not load " + String(p["path"])
	_apply_params()
	_layout_image()
	_sync_sliders()
	_refresh_stars()
	_hist_timer.start()


# --- Edit values -------------------------------------------------------------------------------------------

func _edit() -> Dictionary:
	var p := _cur_photo()
	return {} if p.is_empty() else (p["edit"] as Dictionary)


func _get_val(key: String, def: float = 0.0) -> float:
	return float(_edit().get(key, def))


func _set_param(key: String, v: float, push: bool, label: String) -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	var e: Dictionary = p["edit"]
	if is_equal_approx(v, 0.0) and key != "profile":
		e.erase(key)
	elif key == "profile" and int(v) == 0:
		e.erase(key)
	else:
		e[key] = v
	if _value_labels.has(key):
		_update_value_label(key)
	if _sliders.has(key) and not is_equal_approx((_sliders[key] as HSlider).value, v):
		(_sliders[key] as HSlider).set_value_no_signal(v)
	if key == "profile" and _profile_option != null:
		_profile_option.select(int(v))
	_apply_params()
	if key.begins_with("crop_") or key == "straighten":
		_layout_image()
	if push:
		_push_history(label)
	_hist_timer.start()


func _update_value_label(key: String) -> void:
	var v := _get_val(key)
	var txt := str(int(round(v)))
	if key in EV_KEYS:
		txt = "%+.2f" % v
	elif key == "straighten":
		txt = "%.1f" % v
	(_value_labels[key] as Label).text = txt


func _sync_sliders() -> void:
	for k in _sliders:
		var s := _sliders[k] as HSlider
		s.set_value_no_signal(_get_val(String(k)))
		_update_value_label(String(k))
	if _profile_option != null and is_instance_valid(_profile_option):
		_profile_option.select(int(_get_val("profile")))


func _push_history(label: String) -> void:
	_history.append({"label": label, "edit": _edit().duplicate(true)})
	if _history.size() > MAX_HISTORY:
		_history.pop_front()
	_rebuild_filmstrip_cell_state()


func _rebuild_filmstrip_cell_state() -> void:
	# Cheap: the filter "Edited" and the star row depend on the edit, so refresh the strip lazily.
	if _filter_mode == "edited":
		_rebuild_filmstrip()


func _restore_history(i: int) -> void:
	var p := _cur_photo()
	if p.is_empty() or i < 0 or i >= _history.size():
		return
	p["edit"] = (_history[i]["edit"] as Dictionary).duplicate(true)
	_apply_params()
	_layout_image()
	_sync_sliders()
	_hist_timer.start()


func _reset_edit() -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	p["edit"] = {}
	_push_history("Reset")
	_apply_params()
	_layout_image()
	_sync_sliders()
	_hist_timer.start()


func _reset_crop() -> void:
	var e := _edit()
	for k in ["crop_l", "crop_t", "crop_r", "crop_b", "straighten", "rot90", "flip_h"]:
		e.erase(k)
	_push_history("Reset crop")
	_apply_params()
	_layout_image()
	_sync_sliders()
	_hist_timer.start()


func _toggle_bw() -> void:
	_set_param("profile", 0.0 if int(_get_val("profile")) == 1 else 1.0, true, "Black and white")


func _rotate_by(d: int) -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	(p["edit"] as Dictionary)["rot90"] = float(posmod(int(_get_val("rot90")) + d, 4))
	_push_history("Rotate")
	_apply_params()
	_layout_image()
	_hist_timer.start()


func _flip_h() -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	(p["edit"] as Dictionary)["flip_h"] = 0.0 if _get_val("flip_h") > 0.5 else 1.0
	_push_history("Flip")
	_apply_params()
	_hist_timer.start()


func _copy_edit() -> void:
	_clip = _edit().duplicate(true)
	_set_status("Edit settings copied.")


func _paste_edit() -> void:
	var p := _cur_photo()
	if p.is_empty() or _clip.is_empty():
		_set_status("Nothing copied yet. Use Copy Edit Settings first.")
		return
	p["edit"] = _clip.duplicate(true)
	_push_history("Paste edit settings")
	_apply_params()
	_layout_image()
	_sync_sliders()
	_hist_timer.start()


func _paste_all() -> void:
	if _clip.is_empty():
		_set_status("Nothing copied yet. Use Copy Edit Settings first.")
		return
	for p in _photos:
		p["edit"] = _clip.duplicate(true)
	_show_current()
	_set_status("Pasted to %d photos." % _photos.size())


func _apply_preset(preset: String) -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	var e: Dictionary = p["edit"]
	for k in (PRESETS[preset] as Dictionary):
		e[k] = float((PRESETS[preset] as Dictionary)[k])
	_push_history("Preset: " + preset)
	_apply_params()
	_sync_sliders()
	_hist_timer.start()


## Auto: reads the brightness spread of a small copy and nudges exposure, whites, blacks, contrast and vibrance.
func _auto_edit() -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	var tex := _texture_for(String(p["path"]))
	if tex == null:
		return
	var img := tex.get_image()
	img.resize(96, maxi(8, int(96.0 * img.get_height() / maxf(1.0, float(img.get_width())))), Image.INTERPOLATE_BILINEAR)
	var lums: Array = []
	var total := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
			lums.append(l)
			total += l
	lums.sort()
	var mean := total / maxf(1.0, float(lums.size()))
	var p1 := float(lums[int(lums.size() * 0.01)])
	var p99 := float(lums[int(lums.size() * 0.99)])
	var e: Dictionary = p["edit"]
	e["exposure"] = clampf(log(0.45 / maxf(0.02, mean)) / log(2.0) * 0.6, -2.0, 2.0)
	e["blacks"] = -clampf(p1 * 200.0, 0.0, 40.0)
	e["whites"] = clampf((0.95 - p99) * 200.0, 0.0, 40.0)
	e["contrast"] = 10.0
	e["vibrance"] = 15.0
	_push_history("Auto")
	_apply_params()
	_sync_sliders()
	_hist_timer.start()
	_set_status("Auto applied.")


# --- Showing the edit ----------------------------------------------------------------------------------------

func _crop_vec() -> Vector4:
	var l := _get_val("crop_l") / 100.0
	var t := _get_val("crop_t") / 100.0
	var r := _get_val("crop_r") / 100.0
	var b := _get_val("crop_b") / 100.0
	return Vector4(l, t, maxf(0.05, 1.0 - l - r), maxf(0.05, 1.0 - t - b))


## Source size of the kept area in pixels, and output size after the 90 degree turns.
func _sizes() -> Array:
	var p := _cur_photo()
	var cv := _crop_vec()
	var src := Vector2(float(p.get("w", 1)) * cv.z, float(p.get("h", 1)) * cv.w)
	src = Vector2(maxf(1.0, src.x), maxf(1.0, src.y))
	var out := src if int(_get_val("rot90")) % 2 == 0 else Vector2(src.y, src.x)
	return [src, out]


func _apply_params() -> void:
	if _mat == null:
		return
	_set_mat_params(_mat, _before)


func _set_mat_params(m: ShaderMaterial, defaults: bool) -> void:
	var all_keys: Array = []
	for sec in SECTIONS:
		for r in sec[1]:
			all_keys.append(String(r[0]))
	for k in all_keys:
		var v := 0.0 if defaults else _get_val(k)
		if not (k in EV_KEYS):
			v /= 100.0
		m.set_shader_parameter(k, v)
	var pr: Array = PROFILES[0 if defaults else clampi(int(_get_val("profile")), 0, PROFILES.size() - 1)]
	m.set_shader_parameter("prof", Vector4(float(pr[1]), float(pr[2]), float(pr[3]), float(pr[4])))
	var cv := Vector4(0, 0, 1, 1) if defaults else _crop_vec()
	m.set_shader_parameter("crop", cv)
	var sz: Array = _sizes()
	if defaults:
		var p := _cur_photo()
		sz = [Vector2(float(p.get("w", 1)), float(p.get("h", 1))), Vector2(float(p.get("w", 1)), float(p.get("h", 1)))]
	m.set_shader_parameter("src_px", sz[0])
	m.set_shader_parameter("out_px", sz[1])
	var ang := 0.0 if defaults else deg_to_rad(_get_val("straighten")) + _get_val("rot90") * PI * 0.5
	m.set_shader_parameter("angle", ang)
	m.set_shader_parameter("flip", Vector2(-1.0 if (_get_val("flip_h") > 0.5 and not defaults) else 1.0, 1.0))


func _layout_image() -> void:
	if _img_rect == null or _img_rect.texture == null or _view == null:
		return
	var out: Vector2 = (_sizes() as Array)[1] if not _before else Vector2(_img_rect.texture.get_size())
	var avail := _view.size - Vector2(24, 24)
	var s := minf(avail.x / out.x, avail.y / out.y)
	if _one_to_one:
		s = 1.0
	s = maxf(s, 0.02)
	_img_rect.size = out * s
	_img_rect.position = (_view.size - _img_rect.size) * 0.5 + (_pan if _one_to_one else Vector2.ZERO)


func _on_view_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		_panning = mb.pressed and _one_to_one
		if mb.pressed and mb.double_click:
			_toggle_zoom()
	var mm := event as InputEventMouseMotion
	if mm != null and _panning:
		_pan += mm.relative
		_layout_image()


func _toggle_zoom() -> void:
	_one_to_one = not _one_to_one
	_pan = Vector2.ZERO
	_zoom_btn.text = "1:1" if _one_to_one else "Fit"
	_layout_image()


func _toggle_before() -> void:
	_before = not _before
	_before_btn.set_pressed_no_signal(_before)
	_apply_params()
	_layout_image()


func _set_grid(on: bool) -> void:
	_grid_mode = on
	_view.visible = not on   # the loupe view
	_grid_scroll.visible = on
	if on:
		_rebuild_filmstrip()


func _toggle_filmstrip() -> void:
	_film_panel.visible = not _film_panel.visible


func _toggle_side() -> void:
	_side_panel.visible = not _side_panel.visible


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or k.ctrl_pressed or k.alt_pressed:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if k.pressed and k.keycode >= KEY_0 and k.keycode <= KEY_5:
		_set_rating(k.keycode - KEY_0)
	elif k.pressed and k.keycode == KEY_P:
		_set_flag(1)
	elif k.pressed and k.keycode == KEY_X:
		_set_flag(-1)
	elif k.pressed and k.keycode == KEY_U:
		_set_flag(0)
	elif k.pressed and k.keycode == KEY_G:
		_set_grid(true)
	elif k.pressed and k.keycode == KEY_E:
		_set_grid(false)
	elif k.keycode == KEY_BACKSLASH and k.pressed != _before:
		_toggle_before()
	elif k.pressed and k.keycode == KEY_RIGHT:
		_step(1)
	elif k.pressed and k.keycode == KEY_LEFT:
		_step(-1)


func _step(d: int) -> void:
	var vis := _visible_indices()
	if vis.is_empty():
		return
	var at := vis.find(_cur)
	_select(int(vis[clampi(at + d, 0, vis.size() - 1)]))


# --- Rating and flags ---------------------------------------------------------------------------------

func _set_rating(n: int) -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	p["rating"] = 0 if int(p["rating"]) == n else n
	_refresh_stars()
	_rebuild_filmstrip()


func _set_flag(f: int) -> void:
	var p := _cur_photo()
	if p.is_empty():
		return
	p["flag"] = 0 if int(p["flag"]) == f else f
	_rebuild_filmstrip()


func _refresh_stars() -> void:
	var r := int(_cur_photo().get("rating", 0))
	for i in _star_buttons.size():
		(_star_buttons[i] as Button).text = "★" if i < r else "☆"


func _remove_current() -> void:
	if _cur < 0:
		return
	_photos.remove_at(_cur)
	_rebuild_filmstrip()
	_select(mini(_cur, _photos.size() - 1))


# --- Histogram (rendered from the edited picture) -----------------------------------------------------------

func _update_histogram() -> void:
	if _cur < 0:
		return
	if _rendering:
		_hist_timer.start()   # a render is still running: try again shortly
		return
	_rendering = true
	var img: Image = await _render(220)
	_rendering = false
	if img == null:
		return
	var bins := PackedFloat32Array()
	bins.resize(256 * 3)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			bins[int(c.r * 255.0)] += 1.0
			bins[256 + int(c.g * 255.0)] += 1.0
			bins[512 + int(c.b * 255.0)] += 1.0
	_hist_data = bins
	if is_instance_valid(_hist):
		_hist.queue_redraw()


func _draw_histogram() -> void:
	var r := Rect2(Vector2.ZERO, _hist.size)
	_hist.draw_rect(r, Color(0.09, 0.09, 0.1))
	if _hist_data.size() != 768:
		return
	var peak := 1.0
	for i in 768:
		peak = maxf(peak, _hist_data[i])
	peak = peak * 0.6   # let tall spikes clip, like a real histogram
	var cols := [Color(1, 0.25, 0.25, 0.8), Color(0.3, 1, 0.3, 0.8), Color(0.35, 0.5, 1, 0.8)]
	for ch in 3:
		var pts := PackedVector2Array()
		for i in 256:
			pts.append(Vector2(r.size.x * i / 255.0, r.size.y - minf(1.0, _hist_data[ch * 256 + i] / peak) * (r.size.y - 4.0)))
		_hist.draw_polyline(pts, cols[ch], 1.4)


## Renders the current photo (edits included) with the shader at no more than max_side pixels on the long edge.
func _render(max_side: int) -> Image:
	var p := _cur_photo()
	if p.is_empty():
		return null
	var tex := _texture_for(String(p["path"]))
	if tex == null:
		return null
	var out: Vector2 = (_sizes() as Array)[1]
	var s := minf(1.0, float(max_side) / maxf(out.x, out.y))
	var px_size := Vector2i(maxi(1, int(out.x * s)), maxi(1, int(out.y * s)))
	var vp := SubViewport.new()
	vp.size = px_size
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.size = Vector2(px_size)
	var m := ShaderMaterial.new()
	m.shader = _mat.shader
	_set_mat_params(m, false)
	tr.material = m
	vp.add_child(tr)
	add_child(vp)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


# --- Export and files -------------------------------------------------------------------------------------------

func _pick(mode: String) -> void:
	_dialog_mode = mode
	_file_dialog.clear_filters()
	_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	match mode:
		"add":
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
			_file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga", "Images")
		"folder":
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
		"export":
			if _cur < 0:
				return
			_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
			_file_dialog.add_filter("*.jpg, *.jpeg", "JPEG")
			_file_dialog.add_filter("*.png", "PNG")
			_file_dialog.add_filter("*.webp", "WebP")
	_file_dialog.popup_centered_ratio(0.6)


func _on_dir_picked(dir: String) -> void:
	var found := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		_set_status("Could not open " + dir)
		return
	for f in d.get_files():
		found.append(dir.path_join(f))
	_add_paths(found)


func _on_files_picked(paths: PackedStringArray) -> void:
	if _dialog_mode == "add":
		_add_paths(paths)
	elif _dialog_mode == "export" and not paths.is_empty():
		_export_to(paths[0])


func _export_to(path: String) -> void:
	var out := path if path.get_extension() != "" else path + ".jpg"
	var img: Image = await _render(8192)
	if img == null:
		_set_status("Nothing to export.")
		return
	var err := OK
	match out.get_extension().to_lower():
		"png":
			err = img.save_png(out)
		"webp":
			err = img.save_webp(out, true, 0.92)
		_:
			err = img.save_jpg(out, 0.92)
	if err != OK:
		_set_status("Could not write %s (error %d)" % [out, err])
		return
	_set_status("Exported %s (%d × %d)" % [out, img.get_width(), img.get_height()])
	if out.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()


func _save_catalog() -> void:
	DirAccess.make_dir_recursive_absolute(CATALOG_PATH.get_base_dir())
	var f := FileAccess.open(CATALOG_PATH, FileAccess.WRITE)
	if f == null:
		return
	var rows: Array = []
	for p in _photos:
		rows.append({"path": p["path"], "name": p["name"], "ext": p["ext"], "rating": p["rating"], "flag": p["flag"], "edit": p["edit"]})
	f.store_string(JSON.stringify({"format": 1, "photos": rows}, "\t"))
	f.close()


func _load_catalog() -> void:
	if not FileAccess.file_exists(CATALOG_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not (data is Dictionary) or not (data.get("photos") is Array):
		return
	for r in data["photos"]:
		if not (r is Dictionary):
			continue
		var path := String(r.get("path", ""))
		if path == "" or (not path.begins_with("demo://") and not FileAccess.file_exists(path)):
			continue
		var p := _new_photo(path)
		p["name"] = String(r.get("name", p["name"]))
		p["ext"] = String(r.get("ext", p["ext"]))
		p["rating"] = int(r.get("rating", 0))
		p["flag"] = int(r.get("flag", 0))
		p["edit"] = r.get("edit", {}) if r.get("edit", {}) is Dictionary else {}
		_photos.append(p)


func _set_status(t: String) -> void:
	if _status != null:
		_status.text = t


func _show_about() -> void:
	_about.dialog_text = "LightCraft (Zetra Blue)\nA Lightroom-style photo editor written from scratch.\nNon-destructive: edits are slider values saved in the catalog; Export bakes them into a new file.\nNot included: masks, healing, red-eye, tone curve, RAW files, camera metadata, cloud sync.\nCalibration and Optics are simple approximations, not lens profiles."
	_about.popup_centered(Vector2i(520, 240))
