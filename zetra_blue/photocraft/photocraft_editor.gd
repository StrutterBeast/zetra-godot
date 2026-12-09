@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## PhotoCraft: a layered paint editor with a Photoshop-style workspace, drawn with the Godot editor theme.
##
## Layout (same idea as the PhotoCraft desktop app):
##   menu bar  >  options bar  >  [ toolbox | canvas | Color / Properties / Layers docks ]  >  status bar
## With no document open the canvas area shows the welcome page (New / Open / Recent).
##
## Layers are RGBA images stacked bottom to top. Each has visibility, opacity and a blend mode.
## Projects are saved as .photocraft (JSON, layers stored as base64 PNG), format 1, same as before.

const ZBLook := preload("res://addons/zetra_blue/studio/zb_look.gd")
const Blend := preload("res://addons/zetra_blue/photocraft/photocraft_blend.gd")
const Adjust := preload("res://addons/zetra_blue/photocraft/photocraft_adjust.gd")
const Filters := preload("res://addons/zetra_blue/photocraft/photocraft_filters.gd")
const Retouch := preload("res://addons/zetra_blue/photocraft/photocraft_retouch.gd")
const Select := preload("res://addons/zetra_blue/photocraft/photocraft_select.gd")
const LayerMask := preload("res://addons/zetra_blue/photocraft/photocraft_layermask.gd")
const Styles := preload("res://addons/zetra_blue/photocraft/photocraft_styles.gd")
const TextTool := preload("res://addons/zetra_blue/photocraft/photocraft_text.gd")
const Paths := preload("res://addons/zetra_blue/photocraft/photocraft_paths.gd")
const NewDoc := preload("res://addons/zetra_blue/photocraft/photocraft_newdoc.gd")
const Timeline := preload("res://addons/zetra_blue/photocraft/photocraft_timeline.gd")
const BrushTips := preload("res://addons/zetra_blue/photocraft/photocraft_brushes.gd")
const Exporter := preload("res://addons/zetra_blue/photocraft/photocraft_export.gd")
const Importer := preload("res://addons/zetra_blue/photocraft/photocraft_import.gd")
const TextFx := preload("res://addons/zetra_blue/photocraft/photocraft_textfx.gd")
const TextPanel := preload("res://addons/zetra_blue/photocraft/photocraft_textpanel.gd")
const LAYERED_EXTS: Array[String] = ["psd", "kra", "ora", "gif"]
const FONT_DIR := "user://zetra_photocraft_fonts"
const BRUSH_DIR := "user://zetra_photocraft_brushes"
const FONT_LIST_ROWS := 10             # rows the font drop-down shows before it scrolls
const FONT_EXTS: Array[String] = ["ttf", "otf", "ttc", "woff", "woff2"]
const PAINT_MODES: Array[String] = ["normal", "multiply", "add"]
const UNDO_LIMIT := 30
const RECENT_FILE := "user://zetra_photocraft.cfg"
const MAX_RECENT := 8
const IMAGE_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "tga"]

## id, tooltip, procedural icon name, key. This is the tool belt, top to bottom, and nothing else.
const TOOL_DEFS: Array = [
	{"id": "move", "tip": "Move (V)", "icons": [], "proc": "move", "key": KEY_V},
	{"id": "marquee", "tip": "Rectangular Marquee (M)", "icons": [], "proc": "marquee", "key": KEY_M},
	{"id": "lasso", "tip": "Lasso (L)", "icons": [], "proc": "lasso", "key": KEY_L},
	{"id": "objsel", "tip": "Object Selection (W)", "icons": [], "proc": "objsel", "key": KEY_W},
	{"id": "crop", "tip": "Crop (C)", "icons": [], "proc": "crop", "key": KEY_C},
	{"id": "picker", "tip": "Eyedropper (I)", "icons": [], "proc": "picker", "key": KEY_I},
	{"id": "spot", "tip": "Spot Healing Brush (J)", "icons": [], "proc": "spot", "key": KEY_J},
	{"id": "brush", "tip": "Brush (B)", "icons": [], "proc": "brush", "key": KEY_B},
	{"id": "clone", "tip": "Clone Stamp (S)", "icons": [], "proc": "clone", "key": KEY_S},
	{"id": "history", "tip": "History Brush (Y)", "icons": [], "proc": "history", "key": KEY_Y},
	{"id": "eraser", "tip": "Eraser (E)", "icons": [], "proc": "eraser", "key": KEY_E},
	{"id": "gradient", "tip": "Gradient (G)", "icons": [], "proc": "gradient", "key": KEY_G},
	{"id": "blur_t", "tip": "Blur (R)", "icons": [], "proc": "blur", "key": KEY_R},
	{"id": "dodge", "tip": "Dodge (O)", "icons": [], "proc": "dodge", "key": KEY_O},
	{"id": "pen", "tip": "Pen (P)", "icons": [], "proc": "pen", "key": KEY_P},
	{"id": "text", "tip": "Type (T)", "icons": [], "proc": "text", "key": KEY_T},
	{"id": "pathsel", "tip": "Path Selection (A)", "icons": [], "proc": "pathsel", "key": KEY_A},
	{"id": "shape", "tip": "Rectangle (U)", "icons": [], "proc": "shape", "key": KEY_U},
	{"id": "hand", "tip": "Hand (H)", "icons": [], "proc": "hand", "key": KEY_H},
	{"id": "zoom", "tip": "Zoom (Z)", "icons": [], "proc": "zoom", "key": KEY_Z},
]

## What each tool shows in its own options bar, left to right (laid out like the reference screenshots).
## Plain names are number fields or pick lists; "btn_*" are buttons (see OPT_BUTTONS); the rest are
## small custom widgets built in _add_option. A tool that lists nothing shows just its hint.
const TOOL_OPTS := {
	"move": [],
	"marquee": ["selbtns", "feather", "antialias", "marq_style", "marq_w", "marq_swap", "marq_h"],
	"lasso": ["selbtns", "feather", "antialias"],
	"objsel": ["sample_all", "btn_subject"],
	"wand": ["selbtns", "tolerance", "antialias", "contig"],
	"crop": ["crop_ratio", "crop_w", "crop_swap", "crop_h", "btn_crop_clear", "crop_grid"],
	"picker": [],
	"spot": ["brush", "spot_type", "sample_all"],
	"brush": ["brush", "mode", "opacity", "flow", "smoothing"],
	"clone": ["brush", "aligned", "clone_sample"],
	"history": ["brush", "opacity", "flow"],
	"eraser": ["brush", "mode_er", "opacity", "flow", "smoothing"],
	"gradient": ["grad_type", "grad_prev", "grad_shapes", "mode", "opacity", "reverse", "dither"],
	"blur_t": ["brush", "strength", "sample_all"],
	"dodge": ["brush", "range", "strength"],
	"pen": ["pen_mode"],
	"text": ["text_font", "text_style", "textsize", "text_aa", "text_format", "text_styles", "text_color"],
	"pathsel": [],
	"shape": ["shape_mode", "shape_fill", "shape_stroke", "radius"],
	"hand": ["btn_fit", "btn_zoom100"],
	"zoom": ["btn_zoom_in", "btn_zoom_out", "btn_fit", "btn_zoom100"],
}

const OPT_SPECS := {
	"size": {"label": "Size", "lo": 1, "hi": 500, "suffix": "px"},
	"hardness": {"label": "Hardness", "lo": 0, "hi": 100, "suffix": "%"},
	"opacity": {"label": "Opacity", "lo": 1, "hi": 100, "suffix": "%"},
	"flow": {"label": "Flow", "lo": 1, "hi": 100, "suffix": "%"},
	"smoothing": {"label": "Smoothing", "lo": 0, "hi": 100, "suffix": "%"},
	"tolerance": {"label": "Tolerance", "lo": 0, "hi": 100, "suffix": "%"},
	"strength": {"label": "Strength", "lo": 1, "hi": 100, "suffix": "%"},
	"textsize": {"label": "Size", "lo": 1, "hi": 1200, "suffix": "pt"},
	"feather": {"label": "Feather", "lo": 0, "hi": 1000, "suffix": "px"},
	"radius": {"label": "Radius", "lo": 0, "hi": 4000, "suffix": "px"},
	"strokew": {"label": "", "lo": 0, "hi": 500, "suffix": "px"},
	"marq_w": {"label": "Width", "lo": 1, "hi": 8192, "suffix": ""},
	"marq_h": {"label": "Height", "lo": 1, "hi": 8192, "suffix": ""},
	"crop_w": {"label": "W", "lo": 0, "hi": 99999, "suffix": ""},
	"crop_h": {"label": "H", "lo": 0, "hi": 99999, "suffix": ""},
}

## button token -> [label, tooltip, action passed to _do()]
const OPT_BUTTONS := {
	"btn_all": ["Select All", "Select the whole canvas", "sel_all"],
	"btn_deselect": ["Deselect", "Clear the selection (Esc)", "deselect"],
	"btn_invert": ["Invert", "Invert the selection", "sel_invert"],
	"btn_crop_apply": ["Apply Crop", "Crop the canvas to the selection (Enter)", "crop_sel"],
	"btn_crop_clear": ["Clear", "Reset the crop ratio and remove the crop box", "crop_clear"],
	"btn_subject": ["Select Subject", "Select the main subject by colour (works best on plain backgrounds)", "select_subject"],
	"btn_path_close": ["Close", "Close the path", "path_close"],
	"btn_path_stroke": ["Stroke", "Stroke the path with the brush settings here", "path_stroke"],
	"btn_path_fill": ["Fill", "Fill the path with the foreground colour", "path_fill"],
	"btn_path_sel": ["Selection", "Turn the path into a selection", "path_sel"],
	"btn_path_clear": ["Clear", "Throw the path away", "path_clear"],
	"btn_fit": ["Fit", "Fit the canvas in the window", "fit"],
	"btn_zoom100": ["100%", "Actual pixels", "zoom100"],
	"btn_zoom_in": ["Zoom In", "Zoom in", "zoom_in"],
	"btn_zoom_out": ["Zoom Out", "Zoom out", "zoom_out"],
}

const SEL_SHORT: Array[String] = ["New", "Add", "Sub", "Int"]
const CROP_RATIO_NAMES: Array[String] = ["Ratio", "Original Ratio", "1:1 (Square)", "4:5", "5:7", "3:2", "16:9"]
## width, height per CROP_RATIO_NAMES entry; (-1, -1) means "the canvas's own ratio"
const CROP_RATIOS: Array = [[0, 0], [-1, -1], [1, 1], [4, 5], [5, 7], [3, 2], [16, 9]]
const TEXT_WEIGHTS: Array = [["Thin", 100], ["ExtraLight", 200], ["Light", 300], ["Regular", 400], ["Medium", 500], ["SemiBold", 600], ["Bold", 700], ["ExtraBold", 800], ["Black", 900]]
const TEXT_AA_NAMES: Array[String] = ["None", "Sharp", "Crisp", "Strong", "Smooth"]
const TEXT_ALIGNS: Array = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT]
const TEXT_ALIGN_NAMES: Array[String] = ["Align Left", "Align Center", "Align Right"]
const GRAD_SHAPE_NAMES: Array[String] = ["Linear Gradient", "Radial Gradient", "Angle Gradient", "Reflected Gradient", "Diamond Gradient"]
const SPOT_TYPE_NAMES: Array[String] = ["Content-Aware", "Create Texture", "Proximity Match"]
const CLONE_SAMPLE_NAMES: Array[String] = ["Current Layer", "Current & Below", "All Layers"]
## size, hardness (0..1) of the round brush presets in the brush picker
const BRUSH_PRESETS: Array = [
	[30, 1.0], [45, 0.0], [5, 1.0], [300, 1.0], [30, 1.0], [45, 0.0],
	[30, 1.0], [45, 0.0], [30, 1.0], [80, 0.0], [120, 0.0], [28, 1.0],
]

const SEL_MODES: Array[String] = ["replace", "add", "sub", "intersect"]
const SEL_MODE_NAMES: Array[String] = ["New", "Add", "Subtract", "Intersect"]

## Tools that live in the second column, under the Timeline button.
const EXTRA_TOOL_DEFS: Array = [
	{"id": "wand", "tip": "Magic Wand (Shift+W)", "icons": [], "proc": "wand", "key": KEY_W},
]

## Settings every tool starts with, and the few tools that start differently. Each tool then keeps
## its own copy, so Eraser can be big while Brush stays small.
const BASE_CFG := {
	"size": 20.0, "hardness": 0.8, "opacity": 1.0, "flow": 1.0, "smoothing": 0.1,
	"tolerance": 0.1, "strength": 0.5, "range": "midtones", "sponge": false, "mode": "normal",
}
const TOOL_CFG := {
	"eraser": {"size": 30.0},
	"dodge": {"size": 40.0, "hardness": 0.5},
	"burn": {"size": 40.0, "hardness": 0.5},
	"sponge": {"size": 40.0, "hardness": 0.5},
	"blur_t": {"size": 30.0, "hardness": 0.5},
	"sharpen": {"size": 30.0, "hardness": 0.5},
	"smudge": {"size": 30.0, "hardness": 0.5},
	"clone": {"size": 40.0, "hardness": 0.5},
	"heal": {"size": 30.0, "hardness": 0.5},
	"pen": {"size": 4.0, "hardness": 1.0, "smoothing": 0.0},
	"spot": {"size": 30.0, "hardness": 0.5},
	"history": {"size": 40.0, "hardness": 0.5},
}

const TOOL_HINTS := {
	"brush": "Drag to paint. [ and ] change the size.",
	"eraser": "Drag to erase. [ and ] change the size.",
	"dodge": "Paint to lighten the tones under the brush.",
	"burn": "Paint to darken. O cycles Dodge / Burn / Sponge.",
	"sponge": "Paint to change colour saturation. O cycles Dodge / Burn / Sponge.",
	"clone": "Alt-click to set the source, then paint where it should go.",
	"heal": "Alt+click a source, then paint. Blends the texture into the surroundings.",
	"smudge": "Drag to smear the pixels under the brush.",
	"blur_t": "Paint to soften the pixels under the brush.",
	"sharpen": "Paint to sharpen. R switches Blur / Sharpen.",
	"move": "Drag to move the active layer.",
	"marquee": "Drag a rectangle. Shift adds, Alt subtracts. Painting, fills and filters stay inside it.",
	"crop": "Drag the area to keep, then press Enter (Esc cancels).",
	"picker": "Click to pick the foreground colour, Alt+click for the background colour.",
	"fill": "Click to fill the area of similar colour on the active layer.",
	"gradient": "Drag to draw a gradient from the foreground to the background colour.",
	"hand": "Drag to pan. Hold Space to pan with any tool.",
	"lasso": "Drag a freehand outline. Shift adds to the selection, Alt subtracts.",
	"wand": "Click to select similar colour. Shift adds, Alt subtracts, Ctrl selects it everywhere.",
	"pen": "Click: corner point. Click the first point to close. Enter finish. Esc cancel. Path menu: smooth, stroke, fill, selection.",
	"text": "Click and type on the canvas. Enter finishes, Shift+Enter is a new line, Esc cancels. Double-click placed text to edit it.",
	"zoom": "Click to zoom in, right click or Alt+click to zoom out.",
	"objsel": "Drag a rectangle around the object. Select Subject picks the main subject by colour.",
	"spot": "Click or paint over a blemish. It finds a matching area nearby and blends it in.",
	"history": "Paint to bring back how the layer looked when the document was opened.",
	"pathsel": "Click a path point to move it, or click inside a closed path to move all of it.",
	"shape": "Drag a rectangle. Shape fills and strokes as set above, Path makes an outline, Pixels uses the foreground colour.",
}

const SWATCH_COLORS: Array[Color] = [
	Color("000000"), Color("404040"), Color("808080"), Color("c0c0c0"), Color("ffffff"), Color("7a4a2a"),
	Color("ff0000"), Color("ff6a00"), Color("ffc800"), Color("ffff00"), Color("a6e000"), Color("00c800"),
	Color("00c8a0"), Color("00c8ff"), Color("0078ff"), Color("0000ff"), Color("6a00ff"), Color("c800ff"),
	Color("ff00c8"), Color("ff7a9a"), Color("ffb090"), Color("f2d2a9"), Color("8a2a2a"), Color("2a5a2a"),
	Color("2a3a7a"), Color("5a2a6a"), Color("e8e0c8"), Color("20202a"),
]


## The overlapping foreground / background colour squares.
class SwatchView extends Control:
	signal picked(is_bg: bool)
	var fg := Color.BLACK
	var bg := Color.WHITE
	var editing_bg := false

	func _init() -> void:
		custom_minimum_size = Vector2(44, 44)
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = "Foreground / background colour. Click one to edit it. X swaps, D resets."

	func _draw() -> void:
		var back := Rect2(20, 20, 22, 22)
		var front := Rect2(2, 2, 22, 22)
		draw_rect(back, bg)
		draw_rect(back, Color(0.6, 0.6, 0.6) if not editing_bg else Color.WHITE, false, 1.0)
		draw_rect(front, fg)
		draw_rect(front, Color.WHITE if not editing_bg else Color(0.6, 0.6, 0.6), false, 1.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				picked.emit(not Rect2(2, 2, 22, 22).has_point(mb.position))


# --- state -----------------------------------------------------------------------------------

var _w := 512
var _h := 512
var _layers: Array = []   # bottom first: {name, image, tex, node, visible, opacity, blend, thumb}
var _active := -1
var _has_doc := false
var _doc_name := "Untitled"
var _path := ""
var _dirty := false

var _zoom := 1.0
var _pan := Vector2.ZERO
var _auto_center := true
var _pending_fit := false

var _tool := "brush"
var _fg := Color.BLACK
var _bg := Color.WHITE
var _edit_bg := false
var _size := 20.0
var _hardness := 0.8
var _opacity := 1.0
var _flow := 1.0
var _smoothing := 0.1
var _paint_mode := "normal"
var _tolerance := 0.1

var _has_sel := false
var _sel := Rect2i()

var _undo: Array = []
var _redo: Array = []
var _building := false
var _recent: Array[String] = []

# interaction
var _space := false
var _panning := false
var _pan_from := Vector2.ZERO
var _mouse_in := false
var _mouse_view := Vector2.ZERO
var _painting := false
var _last := Vector2.ZERO
var _smooth_pos := Vector2.ZERO
var _stroke_base: Image
var _cov := PackedFloat32Array()
var _drag := ""
var _drag_start := Vector2.ZERO
var _drag_now := Vector2.ZERO
var _move_base: Image
var _last_fill_tool := "gradient"

# ui
var _menu_items: Array = []
var _recent_menu: PopupMenu
var _tool_buttons: Dictionary = {}
var _tool_group := ButtonGroup.new()
var _swatch_views: Array = []
var _picker: ColorPicker
var _welcome: Control
var _recent_box: VBoxContainer
var _doc_area: Control
var _doc_tab_label: Label
var _view: Control
var _stage: Control
var _checker: TextureRect
var _overlay: Control
var _overlay_clip: Control   # draws pen paths / lasso / gradient preview, clipped to the document rectangle
var _toolbox: Control
var _timeline: Control              # the timeline panel under the canvas (photocraft_timeline.gd)
var _timeline_btn: Button           # square button in the second tool column that shows / hides it
var _options_bar: Control
var _right: Control
var _dock_color: Control
var _dock_props: Control
var _dock_layers: Control
var _tool_bars: Dictionary = {}     # tool id -> that tool's own options bar
var _tool_cfg: Dictionary = {}      # tool id -> its saved settings (size, hardness, ...)
var _opt_spins: Dictionary = {}     # setting key -> Array of SpinBoxes (one per bar that shows it)
var _opt_pickers: Dictionary = {}   # setting key -> Array of OptionButtons
var _opt_checks: Dictionary = {}    # setting key -> Array of CheckBoxes
var _sel_pick := "replace"          # selection mode picked in the bar (New / Add / Subtract / Intersect)
var _wand_contig := true
var _clone_aligned := true
var _text_px := 48
var _text_font_i := 0
var _text_style_i := 6               # "Regular" in _style_names()
var _text_aa := 1
var _text_align := 0
var _text_col := Color.BLACK
var _font_names: Array[String] = []
var _system_font_names: Array[String] = []
var _custom_fonts: Dictionary = {}      # family name -> FontFile added with the + next to the font list
var _asset_dialog: EditorFileDialog     # file picker for the + buttons (fonts, brushes)
var _asset_mode := ""
var _brush_tips: Array = []             # imported brush tips: {name, file, img, thumb}
var _tips_loaded := false
var _tip := -1                          # index into _brush_tips, -1 = the round brush
var _tip_cache_key := ""
var _tip_cache: Dictionary = {}         # {w, h, a} the current tip scaled to the brush size
var _brush_tip_grid: GridContainer
var _brush_tip_head: Label
var _brush_tip_btns: Array = []
var _feather_px := 0.0
var _sel_aa := true
var _marq_style := 0                 # 0 Normal, 1 Fixed Ratio, 2 Fixed Size
var _marq_w := 1
var _marq_h := 1
var _crop_ratio_i := 0
var _crop_w := 0.0
var _crop_h := 0.0
var _crop_grid := true
var _sample_all := false
var _spot_type := 0
var _clone_sample := 0
var _grad_shape := 0
var _grad_type := 0
var _grad_reverse := false
var _grad_dither := true
var _pen_mode := 0
var _shape_mode := 0
var _shape_fill_on := true
var _shape_fill_col := Color.BLACK
var _shape_stroke_col := Color.BLACK
var _shape_stroke_w := 0.0
var _shape_radius := 0.0
var _eraser_bg := false
var _opt_lock := false
var _opt_colors: Dictionary = {}     # setting key -> Array of ColorPickerButtons
var _sel_btn_sets: Array = []
var _grad_btn_sets: Array = []
var _spot_btn_sets: Array = []
var _align_btn_sets: Array = []
var _text_panel: RefCounted                   # the Format and Styles popups (photocraft_textpanel.gd)
var _grad_previews: Array = []
var _brush_btns: Array = []
var _brush_sliders: Dictionary = {}
var _brush_spins: Dictionary = {}
var _brush_preset_btns: Array = []
var _brush_pop: PopupPanel = null
var _brush_head: Label = null
var _src_img: Image = null
var _hist_snap: Image = null
var _pathsel_i := -1
var _path_base := PackedVector2Array()
var _retouch_strength := 0.5
var _retouch_range := "midtones"
var _sponge_saturate := false
var _sel_mask: Image = null
var _sel_edges := PackedVector2Array()
var _lasso_pts := PackedVector2Array()
var _edit_mask := false
var _clone_src := Vector2.ZERO
var _clone_has := false
var _clone_locked := false
var _clone_off := Vector2i.ZERO
var _heal_low: Image = null
var _heal_scale := 8.0
var _smudge_prev := Vector2.ZERO
var _path_pts: Array[Vector2] = []
var _path_closed := false
var _path_smooth := false
var _text_pos := Vector2i.ZERO
# typing on the canvas (see "typing on the canvas" below)
var _te_on := false
var _te_text := ""
var _te_caret := 0
var _te_pos := Vector2i.ZERO            # where the text starts: its top-left corner, in document pixels
var _te_layer: Dictionary = {}          # the text layer being re-edited ({} for new text)
var _te_was_visible := true
var _te_blink_t0 := 0
var _te_timer: Timer
var _styles_dialog: ConfirmationDialog
var _styles_box: VBoxContainer
var _styles_fields: Dictionary = {}
var _layer_tree: Tree
var _blend_option: OptionButton
var _layer_opacity: HSlider
var _layer_opacity_label: Label
var _layers_empty: Label
var _layers_body: Control
var _props_empty: Label
var _props_body: Control
var _prop_name: LineEdit
var _prop_canvas: Label
var _prop_layers: Label
var _prop_sel: Label
var _status: Label
var _coords: Label
var _file_dialog: EditorFileDialog
var _dialog_mode := ""
var _new_dialog: ConfirmationDialog
var _newdoc: Control  # the template picker inside the New Document dialog (photocraft_newdoc.gd)
var _doc_ppi := 72
var _size_dialog: ConfirmationDialog
var _adj_dialog: ConfirmationDialog
var _adj_grid: GridContainer
var _adj_kind := ""
var _adj_fields: Dictionary = {}
var _size_w: SpinBox
var _size_h: SpinBox
var _confirm: ConfirmationDialog
var _confirm_action := Callable()
var _info_dialog: AcceptDialog


func _get_id() -> String:
	return "photocraft"


func _get_title() -> String:
	return "PhotoCraft"


func _get_icon_name() -> String:
	return "Image"


func _register() -> void:
	_load_recent()
	_build_ui()
	_show_doc_ui(false)
	_apply_cfg("brush")
	_set_tool("brush")
	_sync_color_ui()


func _open(_extra = null) -> void:
	_refresh_recent_ui()
	if _pending_fit:
		_fit()


# --- editor theme helpers --------------------------------------------------------------------

func _ed_color(color_name: String, fallback: Color) -> Color:
	var t := EditorInterface.get_editor_theme()
	if t != null and t.has_color(color_name, "Editor"):
		return t.get_color(color_name, "Editor")
	return fallback


func _ed_icon(names: Array) -> Texture2D:
	var t := EditorInterface.get_editor_theme()
	if t != null:
		for n in names:
			if t.has_icon(String(n), "EditorIcons"):
				return t.get_icon(String(n), "EditorIcons")
	return null


static func _pv(u: float, x: float, y: float) -> Vector2:
	return Vector2(x * u, y * u)


static func _pi_disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(maxi(0, int(floor(c.y - r))), mini(h, int(ceil(c.y + r)) + 1)):
		for x in range(maxi(0, int(floor(c.x - r))), mini(w, int(ceil(c.x + r)) + 1)):
			if Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, col)


static func _pi_ring(img: Image, c: Vector2, r: float, t: float, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var e := r + t
	for y in range(maxi(0, int(floor(c.y - e))), mini(h, int(ceil(c.y + e)) + 1)):
		for x in range(maxi(0, int(floor(c.x - e))), mini(w, int(ceil(c.x + e)) + 1)):
			var d := Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(c)
			if absf(d - r) <= t * 0.5:
				img.set_pixel(x, y, col)


static func _pi_line(img: Image, a: Vector2, b: Vector2, t: float, col: Color) -> void:
	var n := maxi(1, int(a.distance_to(b) * 2.0))
	for i in range(n + 1):
		_pi_disc(img, a.lerp(b, float(i) / float(n)), t * 0.5, col)


static func _pi_poly(img: Image, pts: Array, t: float, col: Color, closed: bool = true) -> void:
	var segs := pts.size() if closed else pts.size() - 1
	for i in range(segs):
		_pi_line(img, pts[i], pts[(i + 1) % pts.size()], t, col)


static func _pi_dashrect(img: Image, r: Rect2, t: float, col: Color, dash: float) -> void:
	var pts: Array = [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in range(4):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % 4]
		var n := maxi(1, int(a.distance_to(b) / dash))
		for k in range(n):
			if k % 2 == 0:
				_pi_line(img, a.lerp(b, float(k) / float(n)), a.lerp(b, float(k + 1) / float(n)), t, col)


func _proc_icon(kind: String) -> Texture2D:
	var scale := maxf(1.0, EditorInterface.get_editor_scale())
	var s := int(16.0 * scale)
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var u := float(s) / 16.0
	var t := 1.35 * u
	var col := Color(0.88, 0.9, 0.95)
	match kind:
		"move":
			_pi_line(img, _pv(u, 8, 2), _pv(u, 8, 14), t, col)
			_pi_line(img, _pv(u, 2, 8), _pv(u, 14, 8), t, col)
			_pi_poly(img, [_pv(u, 6, 4), _pv(u, 8, 2), _pv(u, 10, 4)], t, col, false)
			_pi_poly(img, [_pv(u, 6, 12), _pv(u, 8, 14), _pv(u, 10, 12)], t, col, false)
			_pi_poly(img, [_pv(u, 4, 6), _pv(u, 2, 8), _pv(u, 4, 10)], t, col, false)
			_pi_poly(img, [_pv(u, 12, 6), _pv(u, 14, 8), _pv(u, 12, 10)], t, col, false)
		"marquee":
			_pi_dashrect(img, Rect2(_pv(u, 2.5, 2.5), _pv(u, 11, 11)), t, col, 2.2 * u)
		"lasso":
			var lp: Array = []
			for i in range(20):
				var a := TAU * float(i) / 20.0
				lp.append(_pv(u, 8.0 + 6.0 * cos(a), 6.0 + 3.6 * sin(a)))
			_pi_poly(img, lp, t, col)
			_pi_poly(img, [_pv(u, 4.6, 8.6), _pv(u, 3.6, 12.0), _pv(u, 6.5, 13.5)], t, col, false)
		"objsel":
			_pi_dashrect(img, Rect2(_pv(u, 2, 2), _pv(u, 9, 9)), t, col, 2.2 * u)
			_pi_poly(img, [_pv(u, 8, 8), _pv(u, 8, 14), _pv(u, 9.8, 12.2), _pv(u, 11.5, 15), _pv(u, 12.6, 14.3), _pv(u, 11, 11.6), _pv(u, 13.6, 11.6)], t, col)
		"crop":
			var ti := maxi(1, int(round(scale)))
			for i in range(int(1 * u), int(13 * u)):
				for k in ti:
					img.set_pixel(int(4 * u) + k, i, col)
					img.set_pixel(s - 1 - int(4 * u) - k, s - 1 - i, col)
			for i in range(int(4 * u), s):
				for k in ti:
					img.set_pixel(i, int(12 * u) + k, col)
					img.set_pixel(s - 1 - i, s - 1 - int(12 * u) - k, col)
		"picker":
			_pi_line(img, _pv(u, 3.5, 12.5), _pv(u, 10, 6), t * 1.6, col)
			_pi_disc(img, _pv(u, 12, 4), 2.3 * u, col)
			_pi_line(img, _pv(u, 3.5, 12.5), _pv(u, 2.5, 14), t, col)
		"spot":
			_pi_line(img, _pv(u, 4, 12), _pv(u, 12, 4), 6.0 * u, col)
			_pi_line(img, _pv(u, 4.6, 11.4), _pv(u, 11.4, 4.6), 3.2 * u, Color(0, 0, 0, 0))
			_pi_disc(img, _pv(u, 7, 9), 0.55 * u, col)
			_pi_disc(img, _pv(u, 9, 7), 0.55 * u, col)
		"brush":
			_pi_line(img, _pv(u, 4, 12), _pv(u, 11, 5), t * 1.7, col)
			_pi_disc(img, _pv(u, 12.4, 3.6), 2.2 * u, col)
			_pi_disc(img, _pv(u, 3.4, 12.8), 1.5 * u, col)
		"clone":
			_pi_ring(img, _pv(u, 8, 4.2), 2.4 * u, t, col)
			_pi_line(img, _pv(u, 8, 6.6), _pv(u, 8, 9.2), t, col)
			_pi_line(img, _pv(u, 3.5, 9.6), _pv(u, 12.5, 9.6), t * 1.4, col)
			_pi_line(img, _pv(u, 2.5, 13), _pv(u, 13.5, 13), t, col)
		"history":
			_pi_ring(img, _pv(u, 8, 8), 5.6 * u, t, col)
			_pi_line(img, _pv(u, 8, 8), _pv(u, 8, 4.6), t, col)
			_pi_line(img, _pv(u, 8, 8), _pv(u, 10.6, 9.6), t, col)
		"eraser":
			_pi_poly(img, [_pv(u, 2.5, 10), _pv(u, 9, 3.5), _pv(u, 14, 8.5), _pv(u, 7.5, 14)], t, col)
			_pi_line(img, _pv(u, 5.6, 7), _pv(u, 11, 12.2), t, col)
		"gradient":
			_pi_ring(img, _pv(u, 6, 8), 4.6 * u, t, col)
			_pi_ring(img, _pv(u, 10, 8), 4.6 * u, t, col)
		"blur":
			_pi_ring(img, _pv(u, 8, 10), 4.0 * u, t, col)
			_pi_line(img, _pv(u, 8, 2), _pv(u, 4.7, 8), t, col)
			_pi_line(img, _pv(u, 8, 2), _pv(u, 11.3, 8), t, col)
		"dodge":
			_pi_ring(img, _pv(u, 7, 7), 4.6 * u, t, col)
			_pi_ring(img, _pv(u, 7, 7), 2.0 * u, t, col)
			_pi_line(img, _pv(u, 10.4, 10.4), _pv(u, 14, 14), t * 1.3, col)
		"pen":
			_pi_poly(img, [_pv(u, 3, 13), _pv(u, 5, 7), _pv(u, 9, 3), _pv(u, 13, 7), _pv(u, 9, 11)], t, col)
			_pi_line(img, _pv(u, 3, 13), _pv(u, 8.2, 7.8), t, col)
			_pi_disc(img, _pv(u, 8.2, 7.8), 1.0 * u, col)
		"text":
			_pi_line(img, _pv(u, 3, 3.6), _pv(u, 13, 3.6), t * 1.2, col)
			_pi_line(img, _pv(u, 8, 3.6), _pv(u, 8, 13), t * 1.2, col)
			_pi_line(img, _pv(u, 6, 13), _pv(u, 10, 13), t, col)
		"pathsel":
			_pi_poly(img, [_pv(u, 4, 2), _pv(u, 4, 13), _pv(u, 6.8, 10.4), _pv(u, 9.4, 14.4), _pv(u, 11, 13.4), _pv(u, 8.4, 9.6), _pv(u, 12, 9.2)], t, col)
		"shape":
			_pi_poly(img, [_pv(u, 2, 4), _pv(u, 14, 4), _pv(u, 14, 12), _pv(u, 2, 12)], t * 1.1, col)
		"hand":
			for fx in [5.0, 7.4, 9.8, 12.2]:
				_pi_line(img, _pv(u, fx, 8), _pv(u, fx, 3.6 if fx > 6.0 and fx < 11.0 else 4.8), t * 1.1, col)
			_pi_poly(img, [_pv(u, 4, 8), _pv(u, 4, 11), _pv(u, 7, 14), _pv(u, 11, 14), _pv(u, 13.2, 11), _pv(u, 13.2, 8)], t, col, false)
			_pi_line(img, _pv(u, 4, 9), _pv(u, 2.4, 6.6), t * 1.1, col)
		"zoom":
			_pi_ring(img, _pv(u, 6.8, 6.8), 4.4 * u, t, col)
			_pi_line(img, _pv(u, 10.2, 10.2), _pv(u, 14, 14), t * 1.3, col)
			_pi_line(img, _pv(u, 4.8, 6.8), _pv(u, 8.8, 6.8), t, col)
			_pi_line(img, _pv(u, 6.8, 4.8), _pv(u, 6.8, 8.8), t, col)
		"swap":
			_pi_line(img, _pv(u, 3, 5), _pv(u, 13, 5), t, col)
			_pi_poly(img, [_pv(u, 11, 3), _pv(u, 13, 5), _pv(u, 11, 7)], t, col, false)
			_pi_line(img, _pv(u, 13, 11), _pv(u, 3, 11), t, col)
			_pi_poly(img, [_pv(u, 5, 9), _pv(u, 3, 11), _pv(u, 5, 13)], t, col, false)
		"reset":
			_pi_poly(img, [_pv(u, 2, 2), _pv(u, 9, 2), _pv(u, 9, 9), _pv(u, 2, 9)], t, col)
			_pi_disc(img, _pv(u, 10.5, 10.5), 3.4 * u, col)
		"timeline":
			_pi_poly(img, [_pv(u, 2, 2), _pv(u, 14, 2), _pv(u, 14, 14), _pv(u, 2, 14)], t, col)
			_pi_line(img, _pv(u, 2, 6), _pv(u, 14, 6), t, col)
			_pi_line(img, _pv(u, 5, 9), _pv(u, 11, 9), t, col)
			_pi_line(img, _pv(u, 5, 12), _pv(u, 9, 12), t, col)
			_pi_line(img, _pv(u, 8, 2), _pv(u, 8, 6), t, Color(0.95, 0.35, 0.35))
		"g0":
			_pi_poly(img, [_pv(u, 2, 3), _pv(u, 14, 3), _pv(u, 14, 13), _pv(u, 2, 13)], t, col)
			_pi_line(img, _pv(u, 5, 3), _pv(u, 5, 13), t, col)
			_pi_line(img, _pv(u, 8, 3), _pv(u, 8, 13), t, col)
			_pi_line(img, _pv(u, 11, 3), _pv(u, 11, 13), t, col)
		"g1":
			_pi_ring(img, _pv(u, 8, 8), 5.6 * u, t, col)
			_pi_ring(img, _pv(u, 8, 8), 2.6 * u, t, col)
		"g2":
			_pi_line(img, _pv(u, 8, 8), _pv(u, 8, 2), t, col)
			_pi_line(img, _pv(u, 8, 8), _pv(u, 13.2, 11), t, col)
			_pi_line(img, _pv(u, 8, 8), _pv(u, 2.8, 11), t, col)
		"g3":
			_pi_poly(img, [_pv(u, 2, 3), _pv(u, 14, 3), _pv(u, 14, 13), _pv(u, 2, 13)], t, col)
			_pi_line(img, _pv(u, 8, 3), _pv(u, 8, 13), t, col)
			_pi_line(img, _pv(u, 5, 3), _pv(u, 5, 13), t, col)
			_pi_line(img, _pv(u, 11, 3), _pv(u, 11, 13), t, col)
		"g4":
			_pi_poly(img, [_pv(u, 8, 2), _pv(u, 14, 8), _pv(u, 8, 14), _pv(u, 2, 8)], t, col)
			_pi_poly(img, [_pv(u, 8, 5), _pv(u, 11, 8), _pv(u, 8, 11), _pv(u, 5, 8)], t, col)
		"al0":
			_pi_line(img, _pv(u, 3, 4), _pv(u, 13, 4), t, col)
			_pi_line(img, _pv(u, 3, 7.3), _pv(u, 9, 7.3), t, col)
			_pi_line(img, _pv(u, 3, 10.6), _pv(u, 13, 10.6), t, col)
			_pi_line(img, _pv(u, 3, 13.4), _pv(u, 8, 13.4), t, col)
		"al1":
			_pi_line(img, _pv(u, 3, 4), _pv(u, 13, 4), t, col)
			_pi_line(img, _pv(u, 5, 7.3), _pv(u, 11, 7.3), t, col)
			_pi_line(img, _pv(u, 3, 10.6), _pv(u, 13, 10.6), t, col)
			_pi_line(img, _pv(u, 5.5, 13.4), _pv(u, 10.5, 13.4), t, col)
		"wand":
			_pi_line(img, _pv(u, 2, 14), _pv(u, 9.5, 6.5), t * 1.4, col)
			_pi_line(img, _pv(u, 12, 1.5), _pv(u, 12, 6.5), t, col)
			_pi_line(img, _pv(u, 9.5, 4), _pv(u, 14.5, 4), t, col)
			_pi_line(img, _pv(u, 10.3, 2.3), _pv(u, 13.7, 5.7), t * 0.7, col)
			_pi_line(img, _pv(u, 13.7, 2.3), _pv(u, 10.3, 5.7), t * 0.7, col)
		"al3":
			_pi_line(img, _pv(u, 3, 4), _pv(u, 13, 4), t, col)
			_pi_line(img, _pv(u, 3, 7.3), _pv(u, 13, 7.3), t, col)
			_pi_line(img, _pv(u, 3, 10.6), _pv(u, 13, 10.6), t, col)
			_pi_line(img, _pv(u, 3, 13.4), _pv(u, 13, 13.4), t, col)
		"al2":
			_pi_line(img, _pv(u, 3, 4), _pv(u, 13, 4), t, col)
			_pi_line(img, _pv(u, 7, 7.3), _pv(u, 13, 7.3), t, col)
			_pi_line(img, _pv(u, 3, 10.6), _pv(u, 13, 10.6), t, col)
			_pi_line(img, _pv(u, 8, 13.4), _pv(u, 13, 13.4), t, col)
	return ImageTexture.create_from_image(img)


func _flat_style(fill: Color, border: Color, radius: int, border_w: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


# --- UI --------------------------------------------------------------------------------------

func _build_ui() -> void:
	# menu bar
	var menu_panel := PanelContainer.new()
	add_child(menu_panel)
	var menu_bar := HBoxContainer.new()
	menu_panel.add_child(menu_bar)
	_build_menus(menu_bar)

	# options bar
	var opt_panel := PanelContainer.new()
	add_child(opt_panel)
	_options_bar = opt_panel
	opt_panel.add_child(_build_options_bar())

	# middle: toolbox | centre | docks
	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	add_child(middle)

	var tb_panel := PanelContainer.new()
	_toolbox = tb_panel
	middle.add_child(tb_panel)
	# compact toolbox: narrow, tight padding, the colour swatches centred under both tool columns.
	# Same panel colour and outline as the other panels.
	var tb_flat := StyleBoxFlat.new()
	tb_flat.bg_color = ZBLook.PANEL_BG
	tb_flat.border_color = ZBLook.EDGE
	tb_flat.set_border_width_all(1)
	tb_flat.content_margin_left = 6
	tb_flat.content_margin_right = 6
	tb_flat.content_margin_top = 3
	tb_flat.content_margin_bottom = 16
	tb_panel.add_theme_stylebox_override("panel", tb_flat)
	var tb_stack := VBoxContainer.new()
	tb_stack.add_theme_constant_override("separation", 2)
	tb_panel.add_child(tb_stack)
	var tb_cols := HBoxContainer.new()
	tb_cols.add_theme_constant_override("separation", 2)
	tb_stack.add_child(tb_cols)
	tb_cols.add_child(_build_extra_column())
	tb_cols.add_child(_build_toolbox())
	var tb_spacer := Control.new()
	tb_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tb_stack.add_child(tb_spacer)
	tb_stack.add_child(_build_toolbox_footer())

	var center := PanelContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cbg := StyleBoxFlat.new()
	cbg.bg_color = _ed_color("dark_color_2", Color(0.14, 0.15, 0.17))
	center.add_theme_stylebox_override("panel", cbg)
	middle.add_child(center)
	var center_stack := Control.new()
	center_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(center_stack)
	_welcome = _build_welcome()
	center_stack.add_child(_welcome)
	_welcome.set_anchors_preset(Control.PRESET_FULL_RECT)
	_doc_area = _build_doc_area()
	center_stack.add_child(_doc_area)
	_doc_area.set_anchors_preset(Control.PRESET_FULL_RECT)

	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.custom_minimum_size.x = 310
	_right = right_scroll
	middle.add_child(right_scroll)
	var docks := _build_right_docks()
	docks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	docks.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(docks)

	# status bar
	var st_panel := PanelContainer.new()
	add_child(st_panel)
	var st := HBoxContainer.new()
	st_panel.add_child(st)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.text = "No document"
	_status.clip_text = true
	st.add_child(_status)
	_coords = Label.new()
	_coords.modulate = Color(1, 1, 1, 0.7)
	st.add_child(_coords)

	_build_dialogs()


func _build_menus(bar: HBoxContainer) -> void:
	var ctrl := KEY_MASK_CMD_OR_CTRL
	var shift := KEY_MASK_SHIFT
	var defs: Array = [
		["File", [
			["New...", "new", ctrl | KEY_N],
			["Open...", "open", ctrl | KEY_O],
			["@recent"],
			["Place Image as Layer...", "place", 0],
			"-",
			["Save", "save", ctrl | KEY_S],
			["Save As...", "save_as", ctrl | shift | KEY_S],
			["Export PNG...", "export", ctrl | shift | KEY_E],
			["Export PSD (Photoshop)...", "export_psd", 0],
			["Export Krita (.kra)...", "export_kra", 0],
			["Export OpenRaster (.ora)...", "export_ora", 0],
			"-",
			["Close", "close", ctrl | KEY_W],
		]],
		["Edit", [
			["Undo", "undo", ctrl | KEY_Z],
			["Redo", "redo", ctrl | shift | KEY_Z],
			"-",
			["Fill with Foreground", "fill_fg", KEY_MASK_ALT | KEY_BACKSPACE],
			["Fill with Background", "fill_bg", ctrl | KEY_BACKSPACE],
			["Clear", "clear", KEY_DELETE],
		]],
		["Image", [
			["Canvas Size...", "canvas_size", 0],
			["Crop to Selection", "crop_sel", 0],
			"-",
			["Rotate Canvas 90° Clockwise", "rot_cw", 0],
			["Rotate Canvas 90° Counter-clockwise", "rot_ccw", 0],
			["Rotate Canvas 180°", "rot_180", 0],
			["Flip Canvas Horizontal", "flip_canvas_h", 0],
			["Flip Canvas Vertical", "flip_canvas_v", 0],
			"-",
			["Levels...", "adj_levels", ctrl | KEY_L],
			["Hue/Saturation...", "adj_huesat", ctrl | KEY_U],
			["Contrast...", "adj_contrast", 0],
			["Posterize...", "adj_posterize", 0],
			["Threshold...", "adj_threshold", 0],
		]],
		["Layer", [
			["New Layer", "layer_new", ctrl | shift | KEY_N],
			["Duplicate Layer", "layer_dup", ctrl | KEY_J],
			["Delete Layer", "layer_del", 0],
			"-",
			["Move Layer Up", "layer_up", ctrl | KEY_BRACKETRIGHT],
			["Move Layer Down", "layer_down", ctrl | KEY_BRACKETLEFT],
			["Merge Down", "layer_merge", ctrl | KEY_E],
			["Flatten Image", "flatten", 0],
			"-",
			["Flip Layer Horizontal", "flip_layer_h", 0],
			["Flip Layer Vertical", "flip_layer_v", 0],
			"-",
			["Add Layer Mask", "mask_add", 0],
			["Add Mask from Selection", "mask_sel", 0],
			["Edit Mask / Edit Pixels", "mask_edit", 0],
			["Enable / Disable Mask", "mask_toggle", 0],
			["Invert Mask", "mask_invert", 0],
			["Apply Layer Mask", "mask_apply", 0],
			["Delete Layer Mask", "mask_del", 0],
			"-",
			["Layer Style...", "style_dialog", 0],
			["Clear Layer Style", "style_clear", 0],
		]],
		["Type", [
			["Text Tool", "type_tool", 0],
		]],
		["Path", [
			["Pen Tool", "path_tool", 0],
			["Close Path", "path_close", 0],
			["Smooth Path (toggle)", "path_smooth", 0],
			"-",
			["Stroke Path", "path_stroke", 0],
			["Fill Path", "path_fill", 0],
			["Path to Selection", "path_sel", 0],
			"-",
			["Clear Path", "path_clear", 0],
		]],
		["Select", [
			["All", "sel_all", ctrl | KEY_A],
			["Deselect", "deselect", ctrl | KEY_D],
			["Invert Selection", "sel_invert", ctrl | shift | KEY_I],
			["Feather...", "flt_feather", 0],
		]],
		["Filter", [
			["Invert", "f_invert", ctrl | KEY_I],
			["Desaturate", "f_desat", ctrl | shift | KEY_U],
			"-",
			["Brighter", "f_bright", 0],
			["Darker", "f_dark", 0],
			["More Contrast", "f_contrast", 0],
			["Less Contrast", "f_flat", 0],
			"-",
			["Blur", "f_blur", 0],
			["Strong Blur", "f_blur_big", 0],
			"-",
			["Gaussian Blur...", "flt_gaussian", 0],
			["Unsharp Mask...", "flt_unsharp", 0],
			["Add Noise...", "flt_noise", 0],
			["Mosaic...", "flt_mosaic", 0],
			["Emboss...", "flt_emboss", 0],
			["Find Edges", "flt_edges", 0],
		]],
		["View", [
			["Zoom In", "zoom_in", ctrl | KEY_EQUAL],
			["Zoom Out", "zoom_out", ctrl | KEY_MINUS],
			["Fit on Screen", "fit", ctrl | KEY_0],
			["Actual Pixels (100%)", "zoom100", ctrl | KEY_1],
		]],
		["Window", [
			["Tools", "win_toolbox", 0],
			["Options", "win_options", 0],
			["Color", "win_color", 0],
			["Properties", "win_props", 0],
			["Layers", "win_layers", 0],
		]],
		["Help", [
			["Keyboard Shortcuts", "shortcuts", 0],
			["About PhotoCraft", "about", 0],
		]],
	]
	for def in defs:
		var mb := MenuButton.new()
		mb.text = String(def[0])
		mb.flat = true
		mb.switch_on_hover = true
		bar.add_child(mb)
		var popup := mb.get_popup()
		for entry in def[1]:
			if entry is String:
				popup.add_separator()
				continue
			var item: Array = entry
			if String(item[0]) == "@recent":
				_recent_menu = PopupMenu.new()
				_recent_menu.name = "RecentMenu"
				popup.add_child(_recent_menu)
				popup.add_submenu_node_item("Open Recent", _recent_menu)
				_recent_menu.id_pressed.connect(_on_recent_pressed)
				continue
			var id := _menu_items.size()
			var action := String(item[1])
			var accel := int(item[2])
			if action.begins_with("win_"):
				popup.add_check_item(String(item[0]), id)
			else:
				popup.add_item(String(item[0]), id, accel as Key)
			_menu_items.append({"popup": popup, "idx": popup.get_item_index(id), "action": action})
		popup.id_pressed.connect(_on_menu_id)
		popup.about_to_popup.connect(_refresh_menu_state)


func _on_menu_id(id: int) -> void:
	if id >= 0 and id < _menu_items.size():
		_do(String(_menu_items[id]["action"]))


func _refresh_menu_state() -> void:
	_refresh_recent_menu()
	for entry in _menu_items:
		var popup: PopupMenu = entry["popup"]
		var idx: int = entry["idx"]
		var action: String = entry["action"]
		popup.set_item_disabled(idx, not _action_enabled(action))
		if action.begins_with("win_"):
			popup.set_item_checked(idx, _window_visible(action))


func _action_enabled(action: String) -> bool:
	match action:
		"new", "open", "about", "shortcuts":
			return true
		"never":
			return false
		"undo":
			return _has_doc and not _undo.is_empty()
		"redo":
			return _has_doc and not _redo.is_empty()
		"crop_sel", "deselect", "flt_feather", "mask_sel":
			return _has_doc and _has_sel
		"path_close", "path_stroke", "path_fill", "path_sel", "path_clear":
			return _has_doc and _path_pts.size() >= 2
		"mask_del", "mask_apply", "mask_toggle", "mask_edit", "mask_invert":
			return _has_doc and _active >= 0 and _active < _layers.size() and (_layers[_active] as Dictionary).get("mask") != null
		"mask_add":
			return _has_doc and _active >= 0 and _active < _layers.size() and (_layers[_active] as Dictionary).get("mask") == null
		"layer_del":
			return _has_doc and _layers.size() > 1
		"layer_merge":
			return _has_doc and _active > 0
		"layer_up":
			return _has_doc and _active < _layers.size() - 1
		"layer_down":
			return _has_doc and _active > 0
		"flatten":
			return _has_doc and _layers.size() > 1
		"win_toolbox", "win_options", "win_color", "win_props", "win_layers":
			return true
	return _has_doc


func _window_node(action: String) -> Control:
	match action:
		"win_toolbox":
			return _toolbox
		"win_options":
			return _options_bar
		"win_color":
			return _dock_color
		"win_props":
			return _dock_props
		"win_layers":
			return _dock_layers
	return null


func _window_visible(action: String) -> bool:
	var n := _window_node(action)
	return n != null and n.visible


## One options bar per tool. Only the selected tool's bar is visible, so every tool shows just
## its own settings, led by a chip with the tool's icon and name.
func _build_options_bar() -> Control:
	var root := HBoxContainer.new()
	root.custom_minimum_size.y = 34.0 * maxf(1.0, EditorInterface.get_editor_scale())
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for def in TOOL_DEFS + EXTRA_TOOL_DEFS:
		var d: Dictionary = def
		var bar := _build_tool_bar(d)
		root.add_child(bar)
		_tool_bars[String(d["id"])] = bar
	return root


func _tool_icon(d: Dictionary) -> Texture2D:
	if d.has("proc"):
		return _proc_icon(String(d["proc"]))
	return _ed_icon(d["icons"])


func _tool_name(d: Dictionary) -> String:
	var tip := String(d["tip"])
	var cut := tip.rfind(" (")
	return tip.substr(0, cut) if cut > 0 else tip


func _build_tool_bar(d: Dictionary) -> Control:
	var id := String(d["id"])
	var bar := HBoxContainer.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_constant_override("separation", 8)
	bar.visible = false
	bar.add_child(_tool_chip(d))
	for tok in (TOOL_OPTS.get(id, []) as Array):
		_add_option(bar, String(tok))
	var hint := Label.new()
	hint.text = String(TOOL_HINTS.get(id, ""))
	hint.tooltip_text = hint.text
	hint.modulate = Color(1, 1, 1, 0.7)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if hint.text != "":
		bar.add_child(hint)
	else:
		var fill := Control.new()
		fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_child(fill)
	return bar


func _tool_chip(d: Dictionary) -> Control:
	var accent := _ed_color("accent_color", Color(0.25, 0.7, 1.0))
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.22)
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	chip.add_child(row)
	var icon := _tool_icon(d)
	if icon != null:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.custom_minimum_size = Vector2(20, 20)
		tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tr)
	var name_label := Label.new()
	name_label.text = _tool_name(d)
	row.add_child(name_label)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return chip


func _add_option(bar: Control, tok: String) -> void:
	if OPT_BUTTONS.has(tok):
		var spec: Array = OPT_BUTTONS[tok]
		var b := Button.new()
		b.text = String(spec[0])
		b.tooltip_text = String(spec[1])
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_do.bind(String(spec[2])))
		bar.add_child(b)
		return
	if OPT_SPECS.has(tok):
		_opt_spin(bar, tok)
		return
	match tok:
		"selmode":
			bar.add_child(_small_label("Selection:"))
			_opt_pick(bar, "selmode", SEL_MODE_NAMES, "New, add to, subtract from or intersect the current selection (Shift / Alt do the same)", func(i: int) -> void: _sel_pick = SEL_MODES[i])
		"mode":
			bar.add_child(_small_label("Mode:"))
			var names: Array[String] = []
			for m in PAINT_MODES:
				names.append(m.capitalize())
			_opt_pick(bar, "mode", names, "How the paint combines with the pixels under it", func(i: int) -> void: _paint_mode = PAINT_MODES[i])
		"range":
			bar.add_child(_small_label("Range:"))
			var names: Array[String] = []
			for rg in Retouch.RANGES:
				names.append(rg.capitalize())
			_opt_pick(bar, "range", names, "Tonal range this tool affects", func(i: int) -> void: _retouch_range = Retouch.RANGES[i])
		"sponge":
			bar.add_child(_small_label("Mode:"))
			_opt_pick(bar, "sponge", ["Desaturate", "Saturate"], "Sponge direction", func(i: int) -> void: _sponge_saturate = i == 1)
		"contig":
			_opt_check(bar, "contig", "Contiguous", "Off selects the colour everywhere (same as holding Ctrl)", func(on: bool) -> void: _wand_contig = on)
		"aligned":
			_opt_check(bar, "aligned", "Aligned", "On keeps the source offset between strokes", func(on: bool) -> void: _clone_aligned = on)
		"pathsmooth":
			_opt_check(bar, "pathsmooth", "Smooth", "Draw the path as a smooth curve", _on_path_smooth_toggled)
		"brush":
			_opt_brush(bar)
		"selbtns":
			_opt_selbtns(bar)
		"antialias":
			_opt_check(bar, "antialias", "Anti-alias", "Smooth the edge of the selection", func(on: bool) -> void: _sel_aa = on)
		"marq_style":
			bar.add_child(_small_label("Style:"))
			_opt_pick(bar, "marq_style", ["Normal", "Fixed Ratio", "Fixed Size"], "Normal drags freely. Fixed Ratio keeps Width:Height. Fixed Size places a Width x Height box.", func(i: int) -> void: _marq_style = i)
		"marq_swap":
			_opt_button(bar, "", "Swap Width and Height", _swap_marq, "swap")
		"crop_swap":
			_opt_button(bar, "", "Swap W and H", _swap_crop, "swap")
		"crop_ratio":
			_opt_pick(bar, "crop_ratio", CROP_RATIO_NAMES, "Crop box shape: free, a preset ratio, or the W:H typed here", _on_crop_ratio)
		"crop_grid":
			_opt_check(bar, "crop_grid", "Grid", "Show a rule-of-thirds grid inside the crop box", _on_crop_grid)
		"spot_type":
			bar.add_child(_small_label("Type:"))
			_opt_radios(bar, SPOT_TYPE_NAMES, _spot_btn_sets, _set_spot_type)
		"clone_sample":
			bar.add_child(_small_label("Sample:"))
			_opt_pick(bar, "clone_sample", CLONE_SAMPLE_NAMES, "Which layers the clone source is copied from", func(i: int) -> void: _clone_sample = i)
		"sample_all":
			_opt_check(bar, "sample_all", "Sample All Layers", "Use every visible layer as the source, not only the active one", func(on: bool) -> void: _sample_all = on)
		"mode_er":
			bar.add_child(_small_label("Mode:"))
			_opt_pick(bar, "mode_er", ["Normal", "Background"], "Normal erases to transparent. Background paints the background colour.", func(i: int) -> void: _eraser_bg = i == 1)
		"grad_type":
			_opt_pick(bar, "grad_type", ["Gradient", "To Transparent"], "Foreground to background colour, or foreground to transparent", _set_grad_type)
		"grad_prev":
			_opt_grad_preview(bar)
		"grad_shapes":
			_opt_icon_toggles(bar, "g", GRAD_SHAPE_NAMES, _grad_btn_sets, _set_grad_shape)
		"reverse":
			_opt_check(bar, "reverse", "Reverse", "Swap the two ends of the gradient", _set_grad_reverse)
		"dither":
			_opt_check(bar, "dither", "Dither", "Add a little noise so the gradient does not band", func(on: bool) -> void: _grad_dither = on)
		"pen_mode":
			_opt_pick(bar, "pen_mode", ["Path", "Shape"], "Path keeps an outline for the Path menu. Shape fills the outline with the foreground colour when you close it.", func(i: int) -> void: _pen_mode = i)
		"shape_mode":
			_opt_pick(bar, "shape_mode", ["Shape", "Path", "Pixels"], "Shape: fill and stroke as set here. Path: an outline only. Pixels: fill with the foreground colour.", func(i: int) -> void: _shape_mode = i)
		"shape_fill":
			bar.add_child(_small_label("Fill:"))
			_opt_check(bar, "shape_fill", "", "Fill the shape", func(on: bool) -> void: _shape_fill_on = on)
			_opt_color(bar, "shape_fill_col", "Fill colour")
		"shape_stroke":
			bar.add_child(_small_label("Stroke:"))
			_opt_color(bar, "shape_stroke_col", "Stroke colour")
			_opt_spin(bar, "strokew", false)
		"text_font":
			_opt_text_font(bar)
		"text_style":
			_opt_text_style(bar)
		"text_aa":
			_opt_pick(bar, "text_aa", TEXT_AA_NAMES, "How the edges of the letters are drawn", _on_text_aa)
		"text_align":
			_opt_icon_toggles(bar, "al", TEXT_ALIGN_NAMES, _align_btn_sets, _set_text_align)
		"text_format":
			_opt_text_panel_btn(bar, "Format", "Line and letter spacing, alignment, case, italic, bold, underline", false)
		"text_styles":
			_opt_text_panel_btn(bar, "Styles", "Curve, Warp, Background, Outline and Shadow", true)
		"text_color":
			_opt_color(bar, "text_color", "Text colour")


func _on_path_smooth_toggled(on: bool) -> void:
	_path_smooth = on
	if _overlay != null:
		_overlay.queue_redraw()


func _opt_pick(bar: Control, key: String, names: Array[String], tip: String, cb: Callable) -> void:
	var o := OptionButton.new()
	for n in names:
		o.add_item(n)
	o.tooltip_text = tip
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(cb)
	bar.add_child(o)
	if not _opt_pickers.has(key):
		_opt_pickers[key] = []
	(_opt_pickers[key] as Array).append(o)


func _opt_check(bar: Control, key: String, text: String, tip: String, cb: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.tooltip_text = tip
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(cb)
	bar.add_child(c)
	if not _opt_checks.has(key):
		_opt_checks[key] = []
	(_opt_checks[key] as Array).append(c)


func _opt_spin(parent: Control, key: String, with_label: bool = true) -> void:
	var spec: Dictionary = OPT_SPECS[key]
	if with_label:
		parent.add_child(_small_label(String(spec["label"]) + ":"))
	var s := SpinBox.new()
	s.min_value = float(spec["lo"])
	s.max_value = float(spec["hi"])
	s.step = 1
	s.suffix = String(spec["suffix"])
	s.custom_minimum_size.x = 86
	s.value = _opt_get(key)
	s.value_changed.connect(func(v: float) -> void: _opt_set(key, v))
	parent.add_child(s)
	if not _opt_spins.has(key):
		_opt_spins[key] = []
	(_opt_spins[key] as Array).append(s)


func _opt_get(key: String) -> float:
	match key:
		"size": return _size
		"hardness": return _hardness * 100.0
		"opacity": return _opacity * 100.0
		"flow": return _flow * 100.0
		"smoothing": return _smoothing * 100.0
		"tolerance": return _tolerance * 100.0
		"strength": return _retouch_strength * 100.0
		"textsize": return float(_text_px)
		"feather": return _feather_px
		"radius": return _shape_radius
		"strokew": return _shape_stroke_w
		"marq_w": return float(_marq_w)
		"marq_h": return float(_marq_h)
		"crop_w": return _crop_w
		"crop_h": return _crop_h
	return 0.0


func _opt_set(key: String, v: float) -> void:
	match key:
		"size": _size = v
		"hardness": _hardness = v / 100.0
		"opacity": _opacity = v / 100.0
		"flow": _flow = v / 100.0
		"smoothing": _smoothing = v / 100.0
		"tolerance": _tolerance = v / 100.0
		"strength": _retouch_strength = v / 100.0
		"textsize": _text_px = int(v)
		"feather": _feather_px = v
		"radius": _shape_radius = v
		"strokew": _shape_stroke_w = v
		"marq_w": _marq_w = maxi(1, int(v))
		"marq_h": _marq_h = maxi(1, int(v))
		"crop_w":
			_crop_w = v
			_crop_ratio_i = 0
		"crop_h":
			_crop_h = v
			_crop_ratio_i = 0


## Pushes the current values into every bar's widgets without firing their signals.
func _sync_opts() -> void:
	for key in _opt_spins:
		for s in (_opt_spins[key] as Array):
			(s as SpinBox).set_value_no_signal(_opt_get(String(key)))
	for o in (_opt_pickers.get("selmode", []) as Array):
		(o as OptionButton).select(maxi(0, SEL_MODES.find(_sel_pick)))
	for o in (_opt_pickers.get("mode", []) as Array):
		(o as OptionButton).select(maxi(0, PAINT_MODES.find(_paint_mode)))
	for o in (_opt_pickers.get("range", []) as Array):
		(o as OptionButton).select(maxi(0, Retouch.RANGES.find(_retouch_range)))
	for o in (_opt_pickers.get("sponge", []) as Array):
		(o as OptionButton).select(1 if _sponge_saturate else 0)
	for c in (_opt_checks.get("contig", []) as Array):
		(c as CheckBox).set_pressed_no_signal(_wand_contig)
	for c in (_opt_checks.get("aligned", []) as Array):
		(c as CheckBox).set_pressed_no_signal(_clone_aligned)
	for c in (_opt_checks.get("pathsmooth", []) as Array):
		(c as CheckBox).set_pressed_no_signal(_path_smooth)
	_opt_lock = true
	_sync_pick("marq_style", _marq_style)
	_sync_pick("crop_ratio", _crop_ratio_i)
	_sync_pick("clone_sample", _clone_sample)
	_sync_pick("grad_type", _grad_type)
	_sync_pick("pen_mode", _pen_mode)
	_sync_pick("shape_mode", _shape_mode)
	_sync_pick("text_font", _text_font_i)
	_sync_pick("text_style", _text_style_i)
	_sync_pick("text_aa", _text_aa)
	_sync_pick("mode_er", 1 if _eraser_bg else 0)
	_sync_check("antialias", _sel_aa)
	_sync_check("sample_all", _sample_all)
	_sync_check("reverse", _grad_reverse)
	_sync_check("dither", _grad_dither)
	_sync_check("crop_grid", _crop_grid)
	_sync_check("shape_fill", _shape_fill_on)
	_sync_btn_sets(_sel_btn_sets, SEL_MODES.find(_sel_pick))
	_sync_btn_sets(_grad_btn_sets, _grad_shape)
	_sync_btn_sets(_spot_btn_sets, _spot_type)
	_sync_btn_sets(_align_btn_sets, _text_align)
	if _text_panel != null:
		_text_panel.sync()
	for ckey in _opt_colors:
		for cp in (_opt_colors[ckey] as Array):
			(cp as ColorPickerButton).color = _opt_color_get(String(ckey))
	for bkey in _brush_sliders:
		(_brush_sliders[bkey] as HSlider).set_value_no_signal(_opt_get(String(bkey)))
	for bkey in _brush_spins:
		(_brush_spins[bkey] as SpinBox).set_value_no_signal(_opt_get(String(bkey)))
	_opt_lock = false
	_refresh_brush_btns()
	_refresh_grad_previews()


func _tool_uses(key: String) -> bool:
	var opts := TOOL_OPTS.get(_tool, []) as Array
	if opts.has(key):
		return true
	return (key == "size" or key == "hardness") and opts.has("brush")


func _store_cfg(id: String) -> void:
	_tool_cfg[id] = {
		"size": _size, "hardness": _hardness, "opacity": _opacity, "flow": _flow,
		"smoothing": _smoothing, "tolerance": _tolerance, "strength": _retouch_strength,
		"range": _retouch_range, "sponge": _sponge_saturate, "mode": _paint_mode,
	}


func _apply_cfg(id: String) -> void:
	var c: Dictionary = BASE_CFG.duplicate()
	c.merge(TOOL_CFG.get(id, {}), true)
	if _tool_cfg.has(id):
		c.merge(_tool_cfg[id], true)
	_size = float(c["size"])
	_hardness = float(c["hardness"])
	_opacity = float(c["opacity"])
	_flow = float(c["flow"])
	_smoothing = float(c["smoothing"])
	_tolerance = float(c["tolerance"])
	_retouch_strength = float(c["strength"])
	_retouch_range = String(c["range"])
	_sponge_saturate = bool(c["sponge"])
	_paint_mode = String(c["mode"])


func _build_toolbox() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	for def in TOOL_DEFS:
		var d: Dictionary = def
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = _tool_group
		b.flat = true
		b.tooltip_text = String(d["tip"])
		b.focus_mode = Control.FOCUS_NONE
		var icon: Texture2D = _tool_icon(d)
		if icon != null:
			b.icon = icon
		else:
			b.text = String(d["id"]).substr(0, 2)
		b.pressed.connect(_set_tool.bind(String(d["id"])))
		box.add_child(b)
		_tool_buttons[String(d["id"])] = b
	return box


## The foreground / background swatch with the swap and reset buttons, centred under the two tool columns.
func _build_toolbox_footer() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var sw := SwatchView.new()
	sw.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sw.picked.connect(_on_swatch_picked)
	_swatch_views.append(sw)
	box.add_child(sw)
	var colour_row := HBoxContainer.new()
	colour_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var swap_b := Button.new()
	swap_b.flat = true
	swap_b.icon = _proc_icon("swap")
	swap_b.tooltip_text = "Swap foreground and background colours (X)"
	swap_b.focus_mode = Control.FOCUS_NONE
	swap_b.pressed.connect(_swap_colors)
	colour_row.add_child(swap_b)
	var reset_b := Button.new()
	reset_b.flat = true
	reset_b.icon = _proc_icon("reset")
	reset_b.tooltip_text = "Default colours: black and white (D)"
	reset_b.focus_mode = Control.FOCUS_NONE
	reset_b.pressed.connect(_reset_colors)
	colour_row.add_child(reset_b)
	box.add_child(colour_row)
	return box


## The second tool column, in front of the main one. Its first button (a square) shows or hides the timeline.
func _build_extra_column() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	_timeline_btn = Button.new()
	_timeline_btn.toggle_mode = true
	_timeline_btn.flat = true
	_timeline_btn.focus_mode = Control.FOCUS_NONE
	_timeline_btn.tooltip_text = "Timeline"
	_timeline_btn.icon = _proc_icon("timeline")
	_timeline_btn.toggled.connect(func(on: bool) -> void:
		if _timeline != null:
			_timeline.visible = on)
	col.add_child(_timeline_btn)
	for def in EXTRA_TOOL_DEFS:
		var d: Dictionary = def
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = _tool_group
		b.flat = true
		b.tooltip_text = String(d["tip"])
		b.focus_mode = Control.FOCUS_NONE
		b.icon = _tool_icon(d)
		b.pressed.connect(_set_tool.bind(String(d["id"])))
		col.add_child(b)
		_tool_buttons[String(d["id"])] = b
	return col


func _build_welcome() -> Control:
	var center := CenterContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = 420
	center.add_child(v)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(title_row)
	var title := Label.new()
	title.text = "PhotoCraft"
	title.add_theme_font_size_override("font_size", 34)
	title_row.add_child(title)
	var sub := Label.new()
	sub.text = "  Zetra Blue"
	sub.modulate = Color(1, 1, 1, 0.55)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	title_row.add_child(sub)

	var tag := Label.new()
	tag.text = "Create a new document or open an existing file."
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tag)

	var accent := _ed_color("accent_color", Color(0.25, 0.55, 0.95))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var nb := Button.new()
	nb.text = "New document...   Ctrl+N"
	nb.add_theme_stylebox_override("normal", _flat_style(accent, accent, 16))
	nb.add_theme_stylebox_override("hover", _flat_style(accent.lightened(0.15), accent, 16))
	nb.add_theme_stylebox_override("pressed", _flat_style(accent.darkened(0.15), accent, 16))
	nb.add_theme_color_override("font_color", Color.WHITE)
	nb.add_theme_color_override("font_hover_color", Color.WHITE)
	nb.add_theme_color_override("font_pressed_color", Color.WHITE)
	nb.focus_mode = Control.FOCUS_NONE
	nb.pressed.connect(_do.bind("new"))
	row.add_child(nb)
	var ob := Button.new()
	ob.text = "Open...   Ctrl+O"
	var edge := Color(0.85, 0.87, 0.9)
	ob.add_theme_stylebox_override("normal", _flat_style(Color(0, 0, 0, 0), edge, 16, 1))
	ob.add_theme_stylebox_override("hover", _flat_style(Color(1, 1, 1, 0.08), edge, 16, 1))
	ob.add_theme_stylebox_override("pressed", _flat_style(Color(1, 1, 1, 0.15), edge, 16, 1))
	ob.focus_mode = Control.FOCUS_NONE
	ob.pressed.connect(_do.bind("open"))
	row.add_child(ob)

	var hint := Label.new()
	hint.text = "Use File > Open to open an image or a .photocraft project."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate = Color(1, 1, 1, 0.55)
	v.add_child(hint)

	var recent_title := Label.new()
	recent_title.text = "Recent"
	recent_title.add_theme_font_size_override("font_size", 13)
	v.add_child(recent_title)
	_recent_box = VBoxContainer.new()
	v.add_child(_recent_box)
	return center


func _refresh_recent_ui() -> void:
	if _recent_box == null:
		return
	for c in _recent_box.get_children():
		_recent_box.remove_child(c)
		c.queue_free()
	if _recent.is_empty():
		var none := Label.new()
		none.text = "Nothing opened yet."
		none.modulate = Color(1, 1, 1, 0.5)
		_recent_box.add_child(none)
		return
	for p in _recent:
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s     %s" % [p.get_file(), p.get_base_dir()]
		b.tooltip_text = p
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: _confirm_discard(func() -> void: _open_path(p)))
		_recent_box.add_child(b)


func _build_doc_area() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)

	var tab_panel := PanelContainer.new()
	v.add_child(tab_panel)
	var tab_row := HBoxContainer.new()
	tab_panel.add_child(tab_row)
	_doc_tab_label = Label.new()
	tab_row.add_child(_doc_tab_label)

	_view = Control.new()
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.clip_contents = true
	_view.focus_mode = Control.FOCUS_CLICK
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(_on_view_input)
	_view.draw.connect(_draw_view_background)
	_view.resized.connect(_on_view_resized)
	_view.mouse_entered.connect(func() -> void:
		_mouse_in = true
		_overlay.queue_redraw())
	_view.mouse_exited.connect(func() -> void:
		_mouse_in = false
		_overlay.queue_redraw())
	v.add_child(_view)

	_timeline = Timeline.new()
	_timeline.setup(self)
	_timeline.visible = false
	v.add_child(_timeline)

	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.clip_contents = true
	_view.add_child(_stage)
	_checker = TextureRect.new()
	_checker.texture = _make_checker()
	_checker.stretch_mode = TextureRect.STRETCH_TILE
	_checker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_checker.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_overlay)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	_overlay_clip = Control.new()
	_overlay_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_clip.clip_contents = true
	_overlay_clip.draw.connect(_draw_overlay_clipped)
	_view.add_child(_overlay_clip)
	return v


func _build_right_docks() -> Control:
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 2)

	# Color
	var color_tabs := TabContainer.new()
	_dock_color = color_tabs
	right.add_child(color_tabs)
	var color_page := VBoxContainer.new()
	color_page.name = "Color"
	color_tabs.add_child(color_page)
	var sw_row := HBoxContainer.new()
	color_page.add_child(sw_row)
	var sw := SwatchView.new()
	sw.picked.connect(_on_swatch_picked)
	_swatch_views.append(sw)
	sw_row.add_child(sw)
	var swap_btn := Button.new()
	swap_btn.text = "Swap"
	swap_btn.icon = _ed_icon(["Reload"])
	swap_btn.tooltip_text = "Swap foreground and background (X)"
	swap_btn.focus_mode = Control.FOCUS_NONE
	swap_btn.pressed.connect(_swap_colors)
	sw_row.add_child(swap_btn)
	var reset_btn := Button.new()
	reset_btn.text = "Black / White"
	reset_btn.tooltip_text = "Default colours (D)"
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_reset_colors)
	sw_row.add_child(reset_btn)
	_picker = ColorPicker.new()
	_picker.edit_alpha = false
	_picker.sampler_visible = false
	_picker.color_modes_visible = false
	_picker.presets_visible = false
	_picker.sliders_visible = false
	_picker.hex_visible = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.color_changed.connect(_on_picker_changed)
	color_page.add_child(_picker)

	var swatch_page := ScrollContainer.new()
	swatch_page.name = "Swatches"
	color_tabs.add_child(swatch_page)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	swatch_page.add_child(grid)
	for c in SWATCH_COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(28, 28)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "#%s   Click: foreground   Right click: background" % c.to_html(false)
		for state in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = c if state != "hover" else c.lightened(0.15)
			sb.set_border_width_all(1)
			sb.border_color = Color(0.5, 0.5, 0.5, 0.8)
			b.add_theme_stylebox_override(state, sb)
		b.gui_input.connect(func(e: InputEvent) -> void:
			if e is InputEventMouseButton and e.pressed:
				if e.button_index == MOUSE_BUTTON_LEFT:
					_set_fg(c)
				elif e.button_index == MOUSE_BUTTON_RIGHT:
					_set_bg(c))
		grid.add_child(b)
	for tab_name in ["Gradients", "Patterns"]:
		var l := Label.new()
		l.name = tab_name
		l.text = "Not available yet."
		color_tabs.add_child(l)

	# Properties
	var props_tabs := TabContainer.new()
	_dock_props = props_tabs
	right.add_child(props_tabs)
	var props_page := VBoxContainer.new()
	props_page.name = "Properties"
	props_tabs.add_child(props_page)
	_props_empty = Label.new()
	_props_empty.text = "No properties"
	_props_empty.modulate = Color(1, 1, 1, 0.55)
	props_page.add_child(_props_empty)
	var pg := GridContainer.new()
	pg.columns = 2
	_props_body = pg
	props_page.add_child(pg)
	pg.add_child(_small_label("Layer"))
	_prop_name = LineEdit.new()
	_prop_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prop_name.text_changed.connect(_on_name_changed)
	pg.add_child(_prop_name)
	pg.add_child(_small_label("Canvas"))
	_prop_canvas = _small_label("")
	pg.add_child(_prop_canvas)
	pg.add_child(_small_label("Layers"))
	_prop_layers = _small_label("")
	pg.add_child(_prop_layers)
	pg.add_child(_small_label("Selection"))
	_prop_sel = _small_label("")
	pg.add_child(_prop_sel)
	var adj := Label.new()
	adj.name = "Adjustments"
	adj.text = "Not available yet. See the Filter menu."
	props_tabs.add_child(adj)

	# Layers
	var layer_tabs := TabContainer.new()
	_dock_layers = layer_tabs
	layer_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layer_tabs.custom_minimum_size.y = 260
	right.add_child(layer_tabs)
	var lp := VBoxContainer.new()
	lp.name = "Layers"
	layer_tabs.add_child(lp)
	_layers_empty = Label.new()
	_layers_empty.text = "No document"
	_layers_empty.modulate = Color(1, 1, 1, 0.55)
	lp.add_child(_layers_empty)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layers_body = body
	lp.add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	_blend_option = OptionButton.new()
	for b in Blend.MODES:
		_blend_option.add_item(Blend.label(b))
	_blend_option.item_selected.connect(_on_blend_selected)
	top.add_child(_blend_option)
	var ol := _small_label("Opacity:")
	top.add_child(ol)
	_layer_opacity = HSlider.new()
	_layer_opacity.min_value = 0.0
	_layer_opacity.max_value = 1.0
	_layer_opacity.step = 0.01
	_layer_opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layer_opacity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_layer_opacity.value_changed.connect(_on_opacity_changed)
	top.add_child(_layer_opacity)
	_layer_opacity_label = _small_label("100%")
	_layer_opacity_label.custom_minimum_size.x = 40
	top.add_child(_layer_opacity_label)

	_layer_tree = Tree.new()
	_layer_tree.hide_root = true
	_layer_tree.columns = 2
	_layer_tree.set_column_expand(0, false)
	_layer_tree.set_column_custom_minimum_width(0, 34)
	_layer_tree.set_column_expand(1, true)
	_layer_tree.select_mode = Tree.SELECT_SINGLE
	_layer_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layer_tree.custom_minimum_size.y = 120
	_layer_tree.add_theme_constant_override("icon_max_width", 48)
	_layer_tree.item_selected.connect(_on_layer_selected)
	_layer_tree.item_edited.connect(_on_layer_edited)
	_layer_tree.item_activated.connect(func() -> void:
		_prop_name.grab_focus()
		_prop_name.select_all())
	body.add_child(_layer_tree)
	var btns := HBoxContainer.new()
	body.add_child(btns)
	btns.add_child(_icon_btn(["Add"], "New layer", "layer_new"))
	btns.add_child(_icon_btn(["Duplicate"], "Duplicate layer", "layer_dup"))
	btns.add_child(_icon_btn(["MoveUp", "ArrowUp"], "Move layer up", "layer_up"))
	btns.add_child(_icon_btn(["MoveDown", "ArrowDown"], "Move layer down", "layer_down"))
	btns.add_child(_icon_btn(["Load"], "Merge into the layer below", "layer_merge"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(sp)
	btns.add_child(_icon_btn(["Remove"], "Delete layer", "layer_del"))
	for tab_name in ["Channels", "Paths"]:
		var l := Label.new()
		l.name = tab_name
		l.text = "Not available yet."
		layer_tabs.add_child(l)
	return right


func _small_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _icon_btn(icon_names: Array, tip: String, action: String) -> Button:
	var b := Button.new()
	b.flat = true
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	var icon := _ed_icon(icon_names)
	if icon != null:
		b.icon = icon
	else:
		b.text = tip.substr(0, 3)
	b.pressed.connect(_do.bind(action))
	return b


func _build_dialogs() -> void:
	_file_dialog = EditorFileDialog.new()
	_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_selected.connect(_on_file_picked)
	add_child(_file_dialog)

	_confirm = ConfirmationDialog.new()
	_confirm.title = "PhotoCraft"
	_confirm.dialog_text = "This document has unsaved changes. Discard them?"
	_confirm.ok_button_text = "Discard"
	_confirm.confirmed.connect(func() -> void:
		if _confirm_action.is_valid():
			_confirm_action.call())
	add_child(_confirm)

	_info_dialog = AcceptDialog.new()
	_info_dialog.title = "PhotoCraft"
	add_child(_info_dialog)

	# New document
	_new_dialog = ConfirmationDialog.new()
	_new_dialog.title = "New Document"
	_new_dialog.ok_button_text = "Create"
	_new_dialog.cancel_button_text = "Close"
	_new_dialog.min_size = Vector2i(900, 540)
	_newdoc = NewDoc.new()
	_new_dialog.add_child(_newdoc)
	_newdoc.create_requested.connect(func() -> void:
		_new_dialog.hide()
		_create_from_dialog())
	_new_dialog.confirmed.connect(_create_from_dialog)
	add_child(_new_dialog)

	# Canvas size
	_size_dialog = ConfirmationDialog.new()
	_size_dialog.title = "Canvas Size"
	var g2 := GridContainer.new()
	g2.columns = 2
	_size_dialog.add_child(g2)
	g2.add_child(_small_label("Width (px)"))
	_size_w = _spin(512, 16, 4096)
	g2.add_child(_size_w)
	g2.add_child(_small_label("Height (px)"))
	_size_h = _spin(512, 16, 4096)
	g2.add_child(_size_h)
	var note := _small_label("Existing pixels stay in the top left corner.")
	note.modulate = Color(1, 1, 1, 0.6)
	g2.add_child(note)
	_size_dialog.confirmed.connect(func() -> void: _resize_canvas(int(_size_w.value), int(_size_h.value)))
	add_child(_size_dialog)


func _spin(value: float, lo: float, hi: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.value = value
	return s


func _make_checker() -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var light := ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, Color(0.8, 0.8, 0.8) if light else Color(0.6, 0.6, 0.6))
	return ImageTexture.create_from_image(img)


func _set_status(text: String) -> void:
	_status.text = text


func _show_doc_ui(on: bool) -> void:
	_welcome.visible = not on
	_doc_area.visible = on
	_props_empty.visible = not on
	_props_body.visible = on
	_layers_empty.visible = not on
	_layers_body.visible = on
	if not on:
		_coords.text = ""
		_set_status("No document")


# --- tools -----------------------------------------------------------------------------------

func _set_tool(id: String) -> void:
	if _te_on and id != "text":
		_te_commit()                           # switching tools finishes the text you were typing
	if id != _tool:
		# every tool keeps its own size / hardness / opacity / ...
		_store_cfg(_tool)
		_apply_cfg(id)
	_tool = id
	if _tool_buttons.has(id):
		(_tool_buttons[id] as Button).set_pressed_no_signal(true)
	# each tool has its own options bar; show only that one
	for tid in _tool_bars:
		(_tool_bars[tid] as Control).visible = String(tid) == id
	_sync_opts()
	if id == "fill" or id == "gradient":
		_last_fill_tool = id
	if _view != null:
		match id:
			"move":
				_view.mouse_default_cursor_shape = Control.CURSOR_MOVE
			"hand":
				_view.mouse_default_cursor_shape = Control.CURSOR_DRAG
			"text":
				_view.mouse_default_cursor_shape = Control.CURSOR_IBEAM
			"zoom", "fill":
				_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			_:
				_view.mouse_default_cursor_shape = Control.CURSOR_CROSS
		_overlay.queue_redraw()


# --- colours ---------------------------------------------------------------------------------

func _set_fg(c: Color) -> void:
	_fg = Color(c.r, c.g, c.b, 1.0)
	_sync_color_ui()


func _set_bg(c: Color) -> void:
	_bg = Color(c.r, c.g, c.b, 1.0)
	_sync_color_ui()


func _swap_colors() -> void:
	var t := _fg
	_fg = _bg
	_bg = t
	_sync_color_ui()


func _reset_colors() -> void:
	_fg = Color.BLACK
	_bg = Color.WHITE
	_sync_color_ui()


func _on_swatch_picked(is_bg: bool) -> void:
	_edit_bg = is_bg
	_sync_color_ui()


func _on_picker_changed(c: Color) -> void:
	if _edit_bg:
		_bg = Color(c.r, c.g, c.b, 1.0)
	else:
		_fg = Color(c.r, c.g, c.b, 1.0)
	_sync_color_ui(false)


func _sync_color_ui(update_picker: bool = true) -> void:
	for sv in _swatch_views:
		var s: SwatchView = sv
		s.fg = _fg
		s.bg = _bg
		s.editing_bg = _edit_bg
		s.queue_redraw()
	if update_picker and _picker != null:
		_picker.color = _bg if _edit_bg else _fg
	_refresh_grad_previews()


# --- view: zoom, pan, drawing ----------------------------------------------------------------

func _to_doc(p: Vector2) -> Vector2:
	return (p - _pan) / _zoom


func _on_view_resized() -> void:
	if not _has_doc:
		return
	if _pending_fit:
		_fit()
	elif _auto_center:
		_center_view()


func _center_view() -> void:
	_pan = ((_view.size - Vector2(_w, _h) * _zoom) * 0.5).floor()
	_apply_view()


func _fit() -> void:
	if _view == null or _view.size.x < 8.0 or _view.size.y < 8.0:
		_pending_fit = true
		return
	_pending_fit = false
	var avail := _view.size - Vector2(48, 48)
	_zoom = clampf(minf(avail.x / float(_w), avail.y / float(_h)), 0.05, 4.0)
	_auto_center = true
	_center_view()


func _set_zoom(z: float, anchor: Vector2) -> void:
	var d := _to_doc(anchor)
	_zoom = clampf(z, 0.05, 32.0)
	_pan = anchor - d * _zoom
	_auto_center = false
	_apply_view()


func _apply_view() -> void:
	if _stage == null:
		return
	_stage.position = _pan
	_stage.size = Vector2(_w, _h) * _zoom
	if _timeline != null:
		_timeline.reapply_positions()
	var filter := CanvasItem.TEXTURE_FILTER_NEAREST if _zoom >= 2.0 else CanvasItem.TEXTURE_FILTER_LINEAR
	for layer in _layers:
		var node: TextureRect = layer["node"]
		if node != null:
			node.texture_filter = filter
	_view.queue_redraw()
	_overlay.queue_redraw()
	_update_doc_tab()


func _draw_view_background() -> void:
	if not _has_doc:
		return
	var r := Rect2(_pan, Vector2(_w, _h) * _zoom)
	_view.draw_rect(Rect2(r.position + Vector2(4, 4), r.size), Color(0, 0, 0, 0.35))


func _draw_overlay_clipped() -> void:
	if not _has_doc:
		return
	# This control sits exactly on the document, so anything drawn here is cut off at the document edge.
	# The offset keeps the existing view-space coordinates (q * _zoom + _pan) working unchanged.
	_overlay_clip.draw_set_transform(-_pan)
	if _drag == "lasso" and _lasso_pts.size() > 1:
		var lp := PackedVector2Array()
		for q in _lasso_pts:
			lp.append(q * _zoom + _pan)
		_overlay_clip.draw_polyline(lp, Color.BLACK, 2.0)
		_overlay_clip.draw_polyline(lp, Color.WHITE, 1.0)
	if _path_pts.size() > 0:
		var pp := PackedVector2Array()
		for q in Paths.flatten(_path_pts, _path_closed, _path_smooth):
			pp.append(q * _zoom + _pan)
		if pp.size() > 1:
			_overlay_clip.draw_polyline(pp, Color.BLACK, 3.0)
			_overlay_clip.draw_polyline(pp, Color(0.3, 0.8, 1.0), 1.5)
		for q in _path_pts:
			_overlay_clip.draw_rect(Rect2(q * _zoom + _pan - Vector2(3, 3), Vector2(6, 6)), Color.WHITE)
			_overlay_clip.draw_rect(Rect2(q * _zoom + _pan - Vector2(3, 3), Vector2(6, 6)), Color.BLACK, false, 1.0)
	if _drag == "gradient":
		_overlay_clip.draw_line(_drag_start * _zoom + _pan, _drag_now * _zoom + _pan, Color.WHITE, 2.0)
		_overlay_clip.draw_line(_drag_start * _zoom + _pan, _drag_now * _zoom + _pan, Color.BLACK, 1.0)


func _draw_overlay() -> void:
	if _overlay_clip != null:
		_overlay_clip.visible = _has_doc
	if not _has_doc:
		return
	var r := Rect2(_pan, Vector2(_w, _h) * _zoom)
	if _overlay_clip != null:
		_overlay_clip.position = r.position
		_overlay_clip.size = r.size
		_overlay_clip.queue_redraw()
	_overlay.draw_rect(r, Color(0, 0, 0, 0.6), false, 1.0)
	_draw_text_edit()
	var sel_rect := Rect2i()
	var show_sel := false
	if _drag == "marquee" or _drag == "crop" or _drag == "objsel" or _drag == "shape":
		sel_rect = _drag_rect()
		show_sel = true
	elif _has_sel:
		sel_rect = _sel
		show_sel = _sel_mask == null
	if show_sel and sel_rect.size.x > 0 and sel_rect.size.y > 0:
		var sr := Rect2(Vector2(sel_rect.position) * _zoom + _pan, Vector2(sel_rect.size) * _zoom)
		if _tool == "crop":
			var dim := Color(0, 0, 0, 0.5)
			_overlay.draw_rect(Rect2(r.position, Vector2(r.size.x, sr.position.y - r.position.y)), dim)
			_overlay.draw_rect(Rect2(r.position.x, sr.end.y, r.size.x, r.end.y - sr.end.y), dim)
			_overlay.draw_rect(Rect2(r.position.x, sr.position.y, sr.position.x - r.position.x, sr.size.y), dim)
			_overlay.draw_rect(Rect2(sr.end.x, sr.position.y, r.end.x - sr.end.x, sr.size.y), dim)
		_overlay.draw_rect(sr, Color.WHITE, false, 1.0)
		if _tool == "crop" and _crop_grid:
			for gi in [1, 2]:
				var gx := sr.position.x + sr.size.x * float(gi) / 3.0
				var gy := sr.position.y + sr.size.y * float(gi) / 3.0
				_overlay.draw_line(Vector2(gx, sr.position.y), Vector2(gx, sr.end.y), Color(1, 1, 1, 0.6), 1.0)
				_overlay.draw_line(Vector2(sr.position.x, gy), Vector2(sr.end.x, gy), Color(1, 1, 1, 0.6), 1.0)
		var tl := sr.position
		var tr := Vector2(sr.end.x, sr.position.y)
		var br := sr.end
		var bl := Vector2(sr.position.x, sr.end.y)
		for seg in [[tl, tr], [tr, br], [br, bl], [bl, tl]]:
			_overlay.draw_dashed_line(seg[0], seg[1], Color.BLACK, 1.0, 4.0)
	if _has_sel and _sel_mask != null and not _sel_edges.is_empty():
		var edge_pts := PackedVector2Array()
		for ep in _sel_edges:
			edge_pts.append(ep * _zoom + _pan)
		_overlay.draw_multiline(edge_pts, Color(0, 0, 0, 0.8), 2.0)
		_overlay.draw_multiline(edge_pts, Color.WHITE, 1.0)
	if (_tool == "clone" or _tool == "heal") and _clone_has:
		var cs := _clone_src * _zoom + _pan
		_overlay.draw_line(cs - Vector2(8, 0), cs + Vector2(8, 0), Color.WHITE, 2.0)
		_overlay.draw_line(cs - Vector2(0, 8), cs + Vector2(0, 8), Color.WHITE, 2.0)
		_overlay.draw_line(cs - Vector2(8, 0), cs + Vector2(8, 0), Color.BLACK, 1.0)
		_overlay.draw_line(cs - Vector2(0, 8), cs + Vector2(0, 8), Color.BLACK, 1.0)
	if _mouse_in and (_tool_uses("brush") or Retouch.is_retouch_tool(_tool)) and not _space:
		var rad := maxf(1.0, _size * _zoom * 0.5)
		_overlay.draw_arc(_mouse_view, rad + 1.0, 0.0, TAU, 48, Color(0, 0, 0, 0.7), 1.0)
		_overlay.draw_arc(_mouse_view, rad, 0.0, TAU, 48, Color(1, 1, 1, 0.9), 1.0)


func _update_doc_tab() -> void:
	if _doc_tab_label == null:
		return
	var layer_name := ""
	if _active >= 0 and _active < _layers.size():
		layer_name = String(_layers[_active]["name"])
		if _editing_mask():
			layer_name += ", mask"
	_doc_tab_label.text = "%s%s @ %d%% (%s, RGB/8)" % [_doc_name, "*" if _dirty else "", int(round(_zoom * 100.0)), layer_name]
	if _has_doc:
		_set_status("%d x %d px     %d%%" % [_w, _h, int(round(_zoom * 100.0))])


func _mark_dirty() -> void:
	_dirty = true
	_update_doc_tab()


# --- document: new / close -------------------------------------------------------------------

func _show_new_dialog() -> void:
	_newdoc.reset()
	_new_dialog.popup_centered(Vector2i(900, 540))


func _create_from_dialog() -> void:
	var px: Vector2i = _newdoc.get_pixels()
	_newdoc.remember()
	_new_doc(_newdoc.get_doc_name(), px.x, px.y, _newdoc.get_bg(), _newdoc.get_ppi())


## bgkind: 0 white, 1 transparent, 2 background colour, 3 foreground colour
func _new_doc(doc_name: String, w: int, h: int, bgkind: int = 0, ppi: int = 72) -> void:
	_doc_ppi = ppi
	_w = clampi(w, 1, 8192)
	_h = clampi(h, 1, 8192)
	_doc_name = doc_name
	_path = ""
	_dirty = false
	_timeline.doc_from_json({})
	_layers.clear()
	_has_sel = false
	_sel_mask = null
	_clear_history()
	var base := Color.WHITE
	match bgkind:
		1:
			base = Color(0, 0, 0, 0)
		2:
			base = _bg
		3:
			base = _fg
	if bgkind == 1:
		_layers.append(_make_layer("Layer 1", _blank(Color(0, 0, 0, 0))))
		_active = 0
	else:
		_layers.append(_make_layer("Background", _blank(base)))
		_layers.append(_make_layer("Layer 1", _blank(Color(0, 0, 0, 0))))
		_active = 1
	_begin_doc()


func _begin_doc() -> void:
	_te_end()
	_snapshot_layers()
	_has_doc = true
	_show_doc_ui(true)
	_rebuild_stage()
	_pending_fit = true
	_fit.call_deferred()
	_set_status("%s  %d x %d px" % [_doc_name, _w, _h])


func _close_doc() -> void:
	_te_end()
	_has_doc = false
	_layers.clear()
	_active = -1
	_has_sel = false
	_sel_mask = null
	_path = ""
	_dirty = false
	_clear_history()
	_rebuild_stage()
	_show_doc_ui(false)


func _confirm_discard(action: Callable) -> void:
	if _has_doc and _dirty:
		_confirm_action = action
		_confirm.popup_centered()
	else:
		action.call()


# --- layers ----------------------------------------------------------------------------------

func _blank(color: Color) -> Image:
	var img := Image.create(_w, _h, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img


func _make_layer(layer_name: String, image: Image) -> Dictionary:
	return {"name": layer_name, "image": image, "tex": ImageTexture.create_from_image(image), "node": null,
		"visible": true, "opacity": 1.0, "blend": "normal", "thumb": null,
		"mask": null, "mask_on": true, "mask_tex": null, "styles": {}}


## Rebuilds the canvas nodes and the layer list from _layers.
func _rebuild_stage() -> void:
	_building = true
	for c in _stage.get_children():
		_stage.remove_child(c)
		if c != _checker:
			c.queue_free()
	if _has_doc:
		_stage.add_child(_checker)
		_checker.set_anchors_preset(Control.PRESET_FULL_RECT)
		for layer in _layers:
			_ensure_aux(layer)
			var node := TextureRect.new()
			node.texture = layer["tex"]
			node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			node.stretch_mode = TextureRect.STRETCH_SCALE
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_stage.add_child(node)
			node.set_anchors_preset(Control.PRESET_FULL_RECT)
			layer["node"] = node
			layer["thumb"] = null
			_apply_layer_look(layer)
	_building = false
	_refresh_layer_list()
	_apply_view()


func _apply_layer_look(layer: Dictionary) -> void:
	var node := layer["node"] as TextureRect
	if node == null:
		return
	node.visible = bool(layer["visible"])
	node.modulate = Color(1, 1, 1, float(layer["opacity"]))
	var blend_id := String(layer["blend"])
	if layer.get("mask") != null and bool(layer.get("mask_on", true)) and layer.get("mask_tex") != null:
		node.material = Blend.make_material(blend_id, layer["mask_tex"])
		return
	if blend_id == "normal" or blend_id == "multiply" or blend_id == "add":
		var mat := CanvasItemMaterial.new()
		match blend_id:
			"multiply":
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
			"add":
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_:
				mat.blend_mode = CanvasItemMaterial.BLEND_MODE_MIX
		node.material = mat
	else:
		# The other modes read what is already drawn under the layer (see photocraft_blend.gd).
		node.material = Blend.make_material(blend_id)


func _thumb(layer: Dictionary) -> Texture2D:
	if layer["thumb"] != null:
		return layer["thumb"]
	var src: Image = layer["image"]
	var scale := minf(48.0 / float(maxi(1, src.get_width())), 36.0 / float(maxi(1, src.get_height())))
	var tw := maxi(1, int(src.get_width() * scale))
	var th := maxi(1, int(src.get_height() * scale))
	var small := src.duplicate() as Image
	small.resize(tw, th, Image.INTERPOLATE_BILINEAR)
	var bg := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	for y in th:
		for x in tw:
			bg.set_pixel(x, y, Color(0.8, 0.8, 0.8) if ((x / 4) + (y / 4)) % 2 == 0 else Color(0.6, 0.6, 0.6))
	bg.blend_rect(small, Rect2i(0, 0, tw, th), Vector2i.ZERO)
	var tex := ImageTexture.create_from_image(bg)
	layer["thumb"] = tex
	return tex


func _refresh_layer_list() -> void:
	if _timeline != null and _timeline.is_inside_tree():
		_timeline.reapply.call_deferred()
	if _layer_tree == null:
		return
	_building = true
	_layer_tree.clear()
	var root := _layer_tree.create_item()
	for i in range(_layers.size() - 1, -1, -1):
		var layer: Dictionary = _layers[i]
		var item := _layer_tree.create_item(root)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_checked(0, bool(layer["visible"]))
		item.set_editable(0, true)
		item.set_tooltip_text(0, "Visible")
		item.set_icon(1, _thumb(layer))
		item.set_text(1, String(layer["name"]) + ("  [mask]" if layer.get("mask") != null else ""))
		item.set_metadata(0, i)
		if i == _active:
			item.select(1)
	_building = false
	_sync_layer_ui()


func _tree_item_for(idx: int) -> TreeItem:
	var root := _layer_tree.get_root()
	if root == null:
		return null
	for it in root.get_children():
		if int(it.get_metadata(0)) == idx:
			return it
	return null


func _refresh_thumb(idx: int) -> void:
	if idx < 0 or idx >= _layers.size():
		return
	_layers[idx]["thumb"] = null
	var it := _tree_item_for(idx)
	if it != null:
		it.set_icon(1, _thumb(_layers[idx]))


func _sync_layer_ui() -> void:
	if not _has_doc or _active < 0 or _active >= _layers.size():
		return
	var layer: Dictionary = _layers[_active]
	_building = true
	_prop_name.text = String(layer["name"])
	_blend_option.select(maxi(0, Blend.MODES.find(String(layer["blend"]))))
	_layer_opacity.set_value_no_signal(float(layer["opacity"]))
	_layer_opacity_label.text = "%d%%" % int(round(float(layer["opacity"]) * 100.0))
	_prop_canvas.text = "%d x %d px" % [_w, _h]
	_prop_layers.text = str(_layers.size())
	_prop_sel.text = "%d, %d   %d x %d" % [_sel.position.x, _sel.position.y, _sel.size.x, _sel.size.y] if _has_sel else "None"
	_building = false
	_update_doc_tab()


func _on_layer_selected() -> void:
	if _building:
		return
	var it := _layer_tree.get_selected()
	if it == null:
		return
	_active = int(it.get_metadata(0))
	_sync_layer_ui()


func _on_layer_edited() -> void:
	if _building:
		return
	var it := _layer_tree.get_edited()
	if it == null:
		return
	var idx := int(it.get_metadata(0))
	if idx >= 0 and idx < _layers.size():
		_layers[idx]["visible"] = it.is_checked(0)
		_apply_layer_look(_layers[idx])
		_mark_dirty()


func _on_name_changed(text: String) -> void:
	if _building or _active < 0 or _active >= _layers.size():
		return
	_layers[_active]["name"] = text
	var it := _tree_item_for(_active)
	if it != null:
		it.set_text(1, text)
	_mark_dirty()


## Timeline callbacks: show an animated opacity on the canvas and in the Layers panel, and pick a layer.
func _tl_apply(layer: Dictionary) -> void:
	_apply_layer_look(layer)
	if _active >= 0 and _active < _layers.size() and is_same(_layers[_active], layer):
		_building = true
		_layer_opacity.set_value_no_signal(float(layer["opacity"]))
		_layer_opacity_label.text = "%d%%" % int(round(float(layer["opacity"]) * 100.0))
		_building = false


func _tl_select(idx: int) -> void:
	if idx < 0 or idx >= _layers.size() or idx == _active:
		return
	_active = idx
	_refresh_layer_list()
	_sync_layer_ui()


func _on_opacity_changed(v: float) -> void:
	if _building or _active < 0:
		return
	_layers[_active]["opacity"] = v
	_layer_opacity_label.text = "%d%%" % int(round(v * 100.0))
	_apply_layer_look(_layers[_active])
	if _timeline != null:
		_timeline.value_edited(_layers[_active])
	_mark_dirty()


func _on_blend_selected(i: int) -> void:
	if _building or _active < 0:
		return
	_layers[_active]["blend"] = Blend.MODES[i]
	_apply_layer_look(_layers[_active])
	_mark_dirty()


func _structure_changed() -> void:
	_clear_history()
	_rebuild_stage()
	_mark_dirty()


func _add_layer() -> void:
	_layers.insert(_active + 1, _make_layer("Layer %d" % (_layers.size() + 1), _blank(Color(0, 0, 0, 0))))
	_active += 1
	_structure_changed()


func _duplicate_layer() -> void:
	var src: Dictionary = _layers[_active]
	var copy := _make_layer(String(src["name"]) + " copy", (src["image"] as Image).duplicate())
	copy["opacity"] = src["opacity"]
	copy["blend"] = src["blend"]
	copy["visible"] = src["visible"]
	if src.get("mask") != null:
		copy["mask"] = (src["mask"] as Image).duplicate()
		copy["mask_on"] = src.get("mask_on", true)
	copy["styles"] = (src.get("styles", {}) as Dictionary).duplicate(true)
	_layers.insert(_active + 1, copy)
	_active += 1
	_structure_changed()


func _delete_layer() -> void:
	if _layers.size() <= 1:
		_set_status("A canvas needs at least one layer.")
		return
	_layers.remove_at(_active)
	_active = clampi(_active, 0, _layers.size() - 1)
	_structure_changed()


func _move_layer(direction: int) -> void:
	var target := _active + direction
	if target < 0 or target >= _layers.size():
		return
	var moved = _layers[_active]
	_layers[_active] = _layers[target]
	_layers[target] = moved
	_active = target
	_structure_changed()


func _merge_down() -> void:
	if _active <= 0:
		return
	var top: Dictionary = _layers[_active]
	var below: Dictionary = _layers[_active - 1]
	if below.get("mask") != null or Styles.active(below.get("styles", {})):
		below["image"] = _effective(below)
		below["mask"] = null
		below["mask_tex"] = null
		below["styles"] = {}
	_composite_onto(below["image"], top)
	_upd(below)
	_layers.remove_at(_active)
	_active -= 1
	_structure_changed()


func _flatten_layers() -> void:
	if _layers.size() <= 1:
		return
	var flat := _flatten()
	_layers.clear()
	_layers.append(_make_layer("Flattened", flat))
	_active = 0
	_structure_changed()


# --- input: view -----------------------------------------------------------------------------

func _on_view_input(event: InputEvent) -> void:
	if not _has_doc:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					if mb.shift_pressed:
						_pan.x += 40.0
						_auto_center = false
						_apply_view()
					else:
						_set_zoom(_zoom * 1.15, mb.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					if mb.shift_pressed:
						_pan.x -= 40.0
						_auto_center = false
						_apply_view()
					else:
						_set_zoom(_zoom / 1.15, mb.position)
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
				_pan_from = mb.position
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_view.grab_focus()
					_press(mb)
				else:
					_release(mb)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and _tool == "zoom":
					_set_zoom(_zoom / 1.5, mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_mouse_view = mm.position
		var dp := _to_doc(mm.position)
		_coords.text = "%d, %d px" % [int(floor(dp.x)), int(floor(dp.y))]
		if _panning:
			_pan += mm.position - _pan_from
			_pan_from = mm.position
			_auto_center = false
			_apply_view()
		elif _painting:
			_stroke_to(dp)
		elif _drag != "":
			_drag_now = dp
			if _drag == "marquee" and _marq_style == 2:
				_drag_start = dp
				_drag_now = dp + Vector2(float(_marq_w), float(_marq_h))
			if _drag == "move":
				_move_to(dp)
			elif _drag == "lasso":
				_lasso_pts.append(dp)
			elif _drag == "pathsel":
				_pathsel_move(dp)
			_overlay.queue_redraw()
		else:
			_overlay.queue_redraw()
	elif event is InputEventPanGesture:
		var pg := event as InputEventPanGesture
		_pan -= pg.delta * 12.0
		_auto_center = false
		_apply_view()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		_set_zoom(_zoom * mg.factor, mg.position)


func _press(mb: InputEventMouseButton) -> void:
	if _space or _tool == "hand":
		_panning = true
		_pan_from = mb.position
		return
	var p := _to_doc(mb.position)
	if _tool == "zoom":
		if mb.alt_pressed:
			_set_zoom(_zoom / 1.5, mb.position)
		else:
			_set_zoom(_zoom * 1.5, mb.position)
		return
	if _active < 0 or _active >= _layers.size():
		return
	var layer: Dictionary = _layers[_active]
	if not (_tool in ["marquee", "crop", "picker", "lasso", "objsel", "pathsel", "wand", "pen", "text"]) and not bool(layer["visible"]):
		_set_status("The active layer is hidden. Turn it on to edit it.")
		return
	var img: Image = _target(layer)
	match _tool:
		"picker":
			var c := _sample(clampi(int(p.x), 0, _w - 1), clampi(int(p.y), 0, _h - 1))
			if mb.alt_pressed:
				_set_bg(c)
			else:
				_set_fg(c)
		"fill":
			var start := Vector2i(int(floor(p.x)), int(floor(p.y)))
			if _edit_rect().has_point(start):
				_push_undo()
				_flood(img, start, _fg)
				_clip_sel()
				_layer_changed()
		"brush", "eraser", "dodge", "burn", "sponge", "blur_t", "sharpen", "smudge":
			_begin_stroke(p)
		"clone", "heal":
			if mb.alt_pressed:
				_clone_src = p
				_clone_has = true
				_clone_locked = false
				_set_status("Clone source set. Now paint where it should go.")
				_overlay.queue_redraw()
			elif not _clone_has:
				_set_status("Alt+click to choose the source first.")
			else:
				if not _clone_locked:
					_clone_off = Vector2i(int(round(_clone_src.x - p.x)), int(round(_clone_src.y - p.y)))
					_clone_locked = true
				_begin_stroke(p)
		"spot":
			_spot_prepare(p)
			_begin_stroke(p)
		"history":
			if _hist_available():
				_begin_stroke(p)
		"objsel":
			_drag = "objsel"
			_drag_start = p
			_drag_now = p
		"pathsel":
			_pathsel_press(p)
		"shape":
			_drag = "shape"
			_drag_start = p
			_drag_now = p
		"lasso":
			_drag = "lasso"
			_lasso_pts = PackedVector2Array([p])
		"wand":
			_wand_click(p, mb)
		"pen":
			_path_add(p)
		"text":
			_text_press(p, mb)
		"marquee", "crop":
			_drag = _tool
			_drag_start = p
			_drag_now = p
			if _tool == "marquee" and _marq_style == 2:
				_drag_now = p + Vector2(float(_marq_w), float(_marq_h))
		"gradient":
			_drag = "gradient"
			_drag_start = p
			_drag_now = p
		"move":
			_drag = "move"
			_drag_start = p
			_drag_now = p
			_push_undo()
			_move_base = (layer["image"] as Image).duplicate()


func _release(mb: InputEventMouseButton) -> void:
	_panning = false
	var p := _to_doc(mb.position)
	if _painting:
		_end_stroke(p)
		if (_tool == "clone" or _tool == "heal") and not _clone_aligned:
			_clone_locked = false
		return
	match _drag:
		"marquee", "crop":
			_drag_now = p
			if _drag == "marquee" and _marq_style == 2:
				_drag_start = p
				_drag_now = p + Vector2(float(_marq_w), float(_marq_h))
			var r := _drag_rect()
			var mode := _sel_mode(mb) if _drag == "marquee" else "replace"
			if r.size.x >= 2 and r.size.y >= 2:
				if _drag == "marquee" and _feather_px > 0.0:
					_apply_selection(Select.feather(Select.rect(r, _w, _h), _feather_px * 0.5), mode)
				elif mode != "replace":
					_apply_selection(Select.rect(r, _w, _h), mode)
				else:
					_sel = r
					_has_sel = true
					_sel_mask = null
			elif _drag == "marquee" and mode == "replace":
				_has_sel = false
				_sel_mask = null
			_drag = ""
			_sync_layer_ui()
		"lasso":
			_drag = ""
			if _lasso_pts.size() >= 3:
				_apply_selection(_lasso_mask(_lasso_pts), _sel_mode(mb))
			_lasso_pts = PackedVector2Array()
		"gradient":
			_drag_now = p
			_drag = ""
			if _drag_start.distance_to(_drag_now) >= 1.0:
				_apply_gradient(_drag_start, _drag_now)
		"objsel":
			_drag_now = p
			var orr := _drag_rect()
			_drag = ""
			if orr.size.x >= 4 and orr.size.y >= 4:
				_set_status("Finding the subject...")
				var sm := _subject_mask(orr)
				if Select.bounds(sm).size.x > 0:
					_apply_selection(sm, _sel_mode(mb))
					_set_status("Subject selected")
				else:
					_set_status("Could not find a subject in that box.")
		"shape":
			_drag_now = p
			var shr := _drag_rect()
			_drag = ""
			_make_shape(shr)
		"pathsel":
			_drag = ""
			_pathsel_i = -1
		"move":
			_drag = ""
			_move_base = null
			_refresh_thumb(_active)
			_mark_dirty()
	_overlay.queue_redraw()


func _drag_rect() -> Rect2i:
	var a := Vector2i(int(round(_drag_start.x)), int(round(_drag_start.y)))
	var b := Vector2i(int(round(_drag_now.x)), int(round(_drag_now.y)))
	var rw := 0.0
	var rh := 0.0
	if _drag == "marquee" and _marq_style == 1:
		rw = float(_marq_w)
		rh = float(_marq_h)
	elif _drag == "crop":
		rw = _crop_w
		rh = _crop_h
	if rw > 0.0 and rh > 0.0:
		var sx := 1 if b.x >= a.x else -1
		var sy := 1 if b.y >= a.y else -1
		var adx := float(absi(b.x - a.x))
		var ady := float(absi(b.y - a.y))
		var w2 := adx
		var h2 := w2 * rh / rw
		if h2 > ady:
			h2 = ady
			w2 = h2 * rw / rh
		b = Vector2i(a.x + sx * int(round(w2)), a.y + sy * int(round(h2)))
	var tl := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var br := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(tl, br - tl).intersection(Rect2i(0, 0, _w, _h))


func _move_to(p: Vector2) -> void:
	if _move_base == null:
		return
	var off := Vector2i(int(round(p.x - _drag_start.x)), int(round(p.y - _drag_start.y)))
	var layer: Dictionary = _layers[_active]
	var img: Image = layer["image"]
	img.fill(Color(0, 0, 0, 0))
	img.blit_rect(_move_base, Rect2i(0, 0, _w, _h), off)
	_upd(layer, false)


func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	var focus := get_viewport().gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit or (focus is Control and focus.get_parent() is SpinBox)
	if key.keycode == KEY_SPACE:
		if _has_doc and not typing and _view.get_global_rect().has_point(get_global_mouse_position()):
			_space = key.pressed
			if key.pressed:
				_view.mouse_default_cursor_shape = Control.CURSOR_DRAG
				get_viewport().set_input_as_handled()
			else:
				_set_tool(_tool)
		return
	if not key.pressed or key.echo or typing:
		return
	if key.is_command_or_control_pressed():
		if key.keycode == KEY_Y:
			_do("redo")
			get_viewport().set_input_as_handled()
		return
	if not _has_doc or key.alt_pressed:
		return
	if not _view.get_global_rect().has_point(get_global_mouse_position()):
		return
	var handled := true
	match key.keycode:
		KEY_V: _set_tool("move")
		KEY_M: _set_tool("marquee")
		KEY_C: _set_tool("crop")
		KEY_I: _set_tool("picker")
		KEY_B: _set_tool("brush")
		KEY_E: _set_tool("eraser")
		KEY_O: _set_tool("dodge")
		KEY_R: _set_tool("blur_t")
		KEY_L: _set_tool("lasso")
		KEY_W: _set_tool("wand" if key.shift_pressed else "objsel")
		KEY_Y: _set_tool("history")
		KEY_A: _set_tool("pathsel")
		KEY_U: _set_tool("shape")
		KEY_P: _set_tool("pen")
		KEY_T: _set_tool("text")
		KEY_S: _set_tool("clone")
		KEY_J: _set_tool("spot")
		KEY_BACKSPACE:
			if _tool == "pen" and not _path_pts.is_empty():
				_path_pts.pop_back()
				_path_closed = false
				_overlay.queue_redraw()
			else:
				handled = false
		KEY_H: _set_tool("hand")
		KEY_Z: _set_tool("zoom")
		KEY_G: _set_tool("gradient")
		KEY_X: _swap_colors()
		KEY_D: _reset_colors()
		KEY_BRACKETLEFT:
			if _tool_uses("size"):
				_opt_set("size", maxf(1.0, _size - maxf(1.0, _size * 0.15)))
				_sync_opts()
			else:
				handled = false
		KEY_BRACKETRIGHT:
			if _tool_uses("size"):
				_opt_set("size", minf(500.0, _size + maxf(1.0, _size * 0.15)))
				_sync_opts()
			else:
				handled = false
		KEY_ENTER, KEY_KP_ENTER:
			if _tool == "crop" and _has_sel:
				_crop_to_selection()
			elif _tool == "pen" and _pen_mode == 1 and _path_pts.size() >= 3:
				_pen_finish()
			else:
				handled = false
		KEY_ESCAPE:
			if _tool == "pen" and not _path_pts.is_empty():
				_path_pts.clear()
				_path_closed = false
				_overlay.queue_redraw()
			elif _has_sel:
				_do("deselect")
			else:
				handled = false
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


# --- painting --------------------------------------------------------------------------------

func _edit_rect() -> Rect2i:
	if _has_sel:
		return _sel.intersection(Rect2i(0, 0, _w, _h))
	return Rect2i(0, 0, _w, _h)


func _layer_changed() -> void:
	var layer: Dictionary = _layers[_active]
	_upd(layer)
	_refresh_thumb(_active)
	_mark_dirty()


func _begin_stroke(p: Vector2) -> void:
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	_push_undo()
	_stroke_base = _undo_target()
	_src_img = null
	if _tool == "clone" and _clone_sample > 0:
		_src_img = _sample_image(_clone_sample)
	elif (_tool == "spot" or _tool == "blur_t") and _sample_all:
		_src_img = _sample_image(2)
	_hist_snap = null
	if _tool == "history":
		_hist_snap = _history_image()
	if _tool == "heal" or (_tool == "spot" and _spot_type != 1):
		_heal_scale = float(clampi(int(_size * 0.25), 2, 32))
		var low_src: Image = _src_img if _src_img != null else _stroke_base
		var small := low_src.duplicate() as Image
		small.resize(maxi(1, int(ceil(float(_w) / _heal_scale))), maxi(1, int(ceil(float(_h) / _heal_scale))), Image.INTERPOLATE_BILINEAR)
		_heal_low = small
	_smudge_prev = p
	_cov = PackedFloat32Array()
	_cov.resize(_w * _h)
	_painting = true
	_last = p
	_smooth_pos = p
	_dab(img, p, _tool == "eraser")
	_upd(layer, false)


func _stroke_to(pointer: Vector2) -> void:
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	_smooth_pos = _smooth_pos.lerp(pointer, 1.0 - _smoothing * 0.9)
	_dab_line(img, _smooth_pos)
	_upd(layer, false)


func _dab_line(img: Image, p: Vector2) -> void:
	var erase := _tool == "eraser"
	var dist := _last.distance_to(p)
	var step := maxf(1.0, _size * 0.25)
	var n := int(dist / step)
	for i in range(1, n + 1):
		_dab(img, _last.lerp(p, float(i) / float(n)), erase)
	_dab(img, p, erase)
	_last = p


func _end_stroke(pointer: Vector2) -> void:
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	if _smoothing > 0.0 and _smooth_pos.distance_to(pointer) > 0.5:
		_dab_line(img, pointer)
	_upd(layer)
	_painting = false
	_stroke_base = null
	_src_img = null
	_hist_snap = null
	_cov = PackedFloat32Array()
	_refresh_thumb(_active)
	_mark_dirty()


func _dab(img: Image, c: Vector2, erase: bool) -> void:
	var r := _size * 0.5
	if _tool == "smudge":
		Retouch.smudge_dab(img, c, _smudge_prev, r, _hardness, _retouch_strength * _flow, _edit_rect(), _sel_mask)
		_smudge_prev = c
		return
	var fgc := _fg
	if _editing_mask():
		var gl := (_bg if erase else _fg).get_luminance()
		fgc = Color(gl, gl, gl, 1.0)
		erase = false
	var src_img: Image = _src_img if _src_img != null else _stroke_base
	var bounds := _edit_rect()
	var x0 := maxi(bounds.position.x, int(floor(c.x - r)))
	var x1 := mini(bounds.end.x - 1, int(ceil(c.x + r)))
	var y0 := maxi(bounds.position.y, int(floor(c.y - r)))
	var y1 := mini(bounds.end.y - 1, int(ceil(c.y + r)))
	var edge := r * (1.0 - _hardness)
	var tip_on := _tip >= 0 and _tip < _brush_tips.size()
	var ta := PackedFloat32Array()
	var tw := 0
	var tox := 0
	var toy := 0
	if tip_on:
		var tp := _tip_scaled()
		tw = int(tp["w"])
		ta = tp["a"]
		tox = int(round(c.x - float(tw) * 0.5))
		toy = int(round(c.y - float(int(tp["h"])) * 0.5))
		x0 = maxi(bounds.position.x, tox)
		x1 = mini(bounds.end.x - 1, tox + tw - 1)
		y0 = maxi(bounds.position.y, toy)
		y1 = mini(bounds.end.y - 1, toy + int(tp["h"]) - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var a := 1.0
			if tip_on:
				a = ta[(y - toy) * tw + (x - tox)]
				if a <= 0.003:
					continue
			else:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
				if d > r:
					continue
				if edge > 0.0 and d > r - edge:
					a = clampf((r - d) / edge, 0.0, 1.0)
			a *= _flow * _sel_w(x, y)
			var i := y * _w + x
			var cov := _cov[i]
			cov = cov + (1.0 - cov) * a
			_cov[i] = cov
			var eff := minf(cov, _opacity)
			var base := _stroke_base.get_pixel(x, y)
			if _tool == "history":
				if _hist_snap == null:
					continue
				img.set_pixel(x, y, base.lerp(_hist_snap.get_pixel(x, y), eff))
				continue
			if _tool == "clone" or _tool == "heal" or _tool == "spot":
				var sx := x + _clone_off.x
				var sy := y + _clone_off.y
				if sx < 0 or sy < 0 or sx >= _w or sy >= _h:
					continue
				var sc := src_img.get_pixel(sx, sy)
				if (_tool == "heal" or (_tool == "spot" and _spot_type != 1)) and _heal_low != null:
					sc = Retouch.heal_px(sc, Retouch.low_at(_heal_low, _heal_scale, sx, sy), Retouch.low_at(_heal_low, _heal_scale, x, y))
				img.set_pixel(x, y, _over(base, Color(sc.r, sc.g, sc.b, sc.a * eff)))
				continue
			if Retouch.is_retouch_tool(_tool):
				img.set_pixel(x, y, Retouch.apply_px(_tool, base, eff, _retouch_strength, _retouch_range, _sponge_saturate, src_img, x, y))
				continue
			if erase:
				if _eraser_bg:
					img.set_pixel(x, y, _over(base, Color(_bg.r, _bg.g, _bg.b, eff)))
				else:
					base.a *= (1.0 - eff)
					img.set_pixel(x, y, base)
			else:
				var rgb := Color(fgc.r, fgc.g, fgc.b)
				if base.a > 0.0:
					if _paint_mode == "multiply":
						rgb = Color(base.r * fgc.r, base.g * fgc.g, base.b * fgc.b)
					elif _paint_mode == "add":
						rgb = Color(minf(1.0, base.r + fgc.r), minf(1.0, base.g + fgc.g), minf(1.0, base.b + fgc.b))
				img.set_pixel(x, y, _over(base, Color(rgb.r, rgb.g, rgb.b, eff)))


static func _over(dst: Color, src: Color) -> Color:
	var out_a := src.a + dst.a * (1.0 - src.a)
	if out_a <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Vector3(src.r, src.g, src.b) * src.a + Vector3(dst.r, dst.g, dst.b) * dst.a * (1.0 - src.a)) / out_a
	return Color(rgb.x, rgb.y, rgb.z, out_a)


func _near(a: Color, b: Color) -> bool:
	var t := _tolerance
	return absf(a.r - b.r) <= t and absf(a.g - b.g) <= t and absf(a.b - b.b) <= t and absf(a.a - b.a) <= t


func _flood(img: Image, start: Vector2i, color: Color) -> void:
	var bounds := _edit_rect()
	if not bounds.has_point(start):
		return
	var target := img.get_pixelv(start)
	if target.is_equal_approx(color):
		return
	var seen := PackedByteArray()
	seen.resize(_w * _h)
	var stack := PackedInt32Array([start.y * _w + start.x])
	while stack.size() > 0:
		var i := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		if seen[i] == 1:
			continue
		seen[i] = 1
		var x := i % _w
		var y := i / _w
		if not bounds.has_point(Vector2i(x, y)):
			continue
		if not _near(img.get_pixel(x, y), target):
			continue
		img.set_pixel(x, y, color)
		if x + 1 < _w:
			stack.append(i + 1)
		if x > 0:
			stack.append(i - 1)
		if y + 1 < _h:
			stack.append(i + _w)
		if y > 0:
			stack.append(i - _w)


func _apply_gradient(a: Vector2, b: Vector2) -> void:
	_push_undo()
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	var rect := _edit_rect()
	var dir := b - a
	var len2 := maxf(0.0001, dir.length_squared())
	var length := sqrt(len2)
	var base_ang := dir.angle()
	var c0 := _fg
	var c1 := _bg
	if _grad_type == 1:
		c1 = Color(_fg.r, _fg.g, _fg.b, 0.0)
	if _grad_reverse:
		var swap_c := c0
		c0 = c1
		c1 = swap_c
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var q := Vector2(float(x) + 0.5, float(y) + 0.5) - a
			var t := 0.0
			match _grad_shape:
				1:
					t = q.length() / length
				2:
					t = fposmod(q.angle() - base_ang, TAU) / TAU
				3:
					t = absf(q.dot(dir) / len2)
				4:
					var gu := q.dot(dir) / length
					var gv := q.cross(dir) / length
					t = (absf(gu) + absf(gv)) / length
				_:
					t = q.dot(dir) / len2
			t = clampf(t, 0.0, 1.0)
			var gc := c0.lerp(c1, t)
			if _grad_dither:
				var n := (randf() - 0.5) / 255.0
				gc = Color(clampf(gc.r + n, 0.0, 1.0), clampf(gc.g + n, 0.0, 1.0), clampf(gc.b + n, 0.0, 1.0), gc.a)
			gc.a *= _opacity
			var dst := img.get_pixel(x, y)
			var rgb := Color(gc.r, gc.g, gc.b)
			if dst.a > 0.0:
				if _paint_mode == "multiply":
					rgb = Color(dst.r * gc.r, dst.g * gc.g, dst.b * gc.b)
				elif _paint_mode == "add":
					rgb = Color(minf(1.0, dst.r + gc.r), minf(1.0, dst.g + gc.g), minf(1.0, dst.b + gc.b))
			img.set_pixel(x, y, _over(dst, Color(rgb.r, rgb.g, rgb.b, gc.a)))
	_clip_sel()
	_layer_changed()


func _fill_selection(color: Color) -> void:
	_push_undo()
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	var rect := _edit_rect()
	img.fill_rect(rect, color)
	_clip_sel()
	_layer_changed()


func _clear_selection() -> void:
	_push_undo()
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	img.fill_rect(_edit_rect(), Color(0, 0, 0, 0))
	_clip_sel()
	_layer_changed()


# --- filters ---------------------------------------------------------------------------------

## Levels, Hue/Saturation, Contrast, Posterize and Threshold (see photocraft_adjust.gd).
func _show_adjust_dialog(kind: String) -> void:
	if _adj_dialog == null:
		_adj_dialog = ConfirmationDialog.new()
		_adj_dialog.ok_button_text = "Apply"
		_adj_grid = GridContainer.new()
		_adj_grid.columns = 2
		_adj_dialog.add_child(_adj_grid)
		_adj_dialog.confirmed.connect(_adjust_confirmed)
		add_child(_adj_dialog)
	_adj_kind = kind
	if Filters.has_filter(kind) and Filters.params(kind).is_empty():
		_run_adjust(kind, {})
		return
	_adj_dialog.title = Filters.title(kind) if Filters.has_filter(kind) else Adjust.title(kind)
	for c in _adj_grid.get_children():
		_adj_grid.remove_child(c)
		c.queue_free()
	_adj_fields.clear()
	for def in (Filters.params(kind) if Filters.has_filter(kind) else Adjust.params(kind)):
		var key := String(def[0])
		_adj_grid.add_child(_small_label(String(def[1])))
		if def[2] is bool:
			var box := CheckBox.new()
			box.button_pressed = bool(def[4])
			_adj_grid.add_child(box)
			_adj_fields[key] = box
		else:
			var spin := SpinBox.new()
			spin.min_value = float(def[2])
			spin.max_value = float(def[3])
			spin.step = float(def[5])
			spin.value = float(def[4])
			spin.custom_minimum_size.x = 120
			_adj_grid.add_child(spin)
			_adj_fields[key] = spin
	_adj_dialog.popup_centered()


func _adjust_confirmed() -> void:
	if _active < 0 or _active >= _layers.size():
		return
	var values := {}
	for key in _adj_fields:
		var f = _adj_fields[key]
		values[key] = f.button_pressed if f is CheckBox else f.value
	_run_adjust(_adj_kind, values)


func _run_adjust(kind: String, values: Dictionary) -> void:
	if _active < 0 or _active >= _layers.size():
		return
	if kind == "feather":
		if _has_sel:
			_set_sel_mask(Select.feather(_current_sel_mask(), float(values.get("sigma", 5.0))))
		return
	_push_undo()
	var layer: Dictionary = _layers[_active]
	if Filters.has_filter(kind):
		Filters.apply(kind, _target(layer), _edit_rect(), values)
	else:
		Adjust.apply(kind, _target(layer), _edit_rect(), values)
	_clip_sel()
	_layer_changed()


func _next_in(ids: Array, current: String) -> String:
	var i := ids.find(current)
	return String(ids[(i + 1) % ids.size()])


func _apply_filter(kind: String) -> void:
	_push_undo()
	var layer: Dictionary = _layers[_active]
	var img: Image = _target(layer)
	var rect := _edit_rect()
	if kind == "blur" or kind == "blur_big":
		var blurred := _box_blur(img, 2 if kind == "blur" else 6)
		img.blit_rect(blurred, rect, rect.position)
	else:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var c := img.get_pixel(x, y)
				match kind:
					"invert":
						c = Color(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, c.a)
					"desat":
						var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
						c = Color(l, l, l, c.a)
					"bright":
						c = Color(minf(1.0, c.r + 0.1), minf(1.0, c.g + 0.1), minf(1.0, c.b + 0.1), c.a)
					"dark":
						c = Color(maxf(0.0, c.r - 0.1), maxf(0.0, c.g - 0.1), maxf(0.0, c.b - 0.1), c.a)
					"contrast":
						c = Color(clampf((c.r - 0.5) * 1.2 + 0.5, 0.0, 1.0), clampf((c.g - 0.5) * 1.2 + 0.5, 0.0, 1.0), clampf((c.b - 0.5) * 1.2 + 0.5, 0.0, 1.0), c.a)
					"flat":
						c = Color((c.r - 0.5) / 1.2 + 0.5, (c.g - 0.5) / 1.2 + 0.5, (c.b - 0.5) / 1.2 + 0.5, c.a)
				img.set_pixel(x, y, c)
	_clip_sel()
	_layer_changed()


func _box_blur(src: Image, radius: int) -> Image:
	var w := src.get_width()
	var h := src.get_height()
	var n := w * h
	var data := src.get_data()
	var r := PackedFloat32Array()
	var g := PackedFloat32Array()
	var b := PackedFloat32Array()
	var a := PackedFloat32Array()
	r.resize(n)
	g.resize(n)
	b.resize(n)
	a.resize(n)
	for i in n:
		var al := float(data[i * 4 + 3]) / 255.0
		a[i] = al
		r[i] = float(data[i * 4]) / 255.0 * al
		g[i] = float(data[i * 4 + 1]) / 255.0 * al
		b[i] = float(data[i * 4 + 2]) / 255.0 * al
	r = _blur_channel(r, w, h, radius)
	g = _blur_channel(g, w, h, radius)
	b = _blur_channel(b, w, h, radius)
	a = _blur_channel(a, w, h, radius)
	var out := PackedByteArray()
	out.resize(n * 4)
	for i in n:
		var al := a[i]
		if al > 0.0001:
			out[i * 4] = int(clampf(r[i] / al, 0.0, 1.0) * 255.0 + 0.5)
			out[i * 4 + 1] = int(clampf(g[i] / al, 0.0, 1.0) * 255.0 + 0.5)
			out[i * 4 + 2] = int(clampf(b[i] / al, 0.0, 1.0) * 255.0 + 0.5)
		out[i * 4 + 3] = int(clampf(al, 0.0, 1.0) * 255.0 + 0.5)
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


func _blur_channel(src: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	var out := PackedFloat32Array()
	out.resize(w * h)
	var win := float(2 * r + 1)
	for y in h:
		var row := y * w
		var sum := 0.0
		for x in range(-r, r + 1):
			sum += src[row + clampi(x, 0, w - 1)]
		for x in w:
			tmp[row + x] = sum / win
			sum += src[row + clampi(x + r + 1, 0, w - 1)] - src[row + clampi(x - r, 0, w - 1)]
	for x in w:
		var sum := 0.0
		for y in range(-r, r + 1):
			sum += tmp[clampi(y, 0, h - 1) * w + x]
		for y in h:
			out[y * w + x] = sum / win
			sum += tmp[clampi(y + r + 1, 0, h - 1) * w + x] - tmp[clampi(y - r, 0, h - 1) * w + x]
	return out


# --- image operations ------------------------------------------------------------------------

func _crop_to_selection() -> void:
	if not _has_sel:
		return
	var r := _sel.intersection(Rect2i(0, 0, _w, _h))
	if r.size.x < 1 or r.size.y < 1:
		return
	for layer in _layers:
		var cropped := (layer["image"] as Image).get_region(r)
		layer["image"] = cropped
		layer["tex"] = ImageTexture.create_from_image(cropped)
		if layer.get("mask") != null:
			layer["mask"] = (layer["mask"] as Image).get_region(r)
			layer["mask_tex"] = null
	_w = r.size.x
	_h = r.size.y
	_has_sel = false
	_sel_mask = null
	_structure_changed()
	_fit()
	_set_status("Cropped to %d x %d px" % [_w, _h])


func _resize_canvas(w: int, h: int) -> void:
	for layer in _layers:
		var old: Image = layer["image"]
		var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		img.blit_rect(old, Rect2i(0, 0, mini(old.get_width(), w), mini(old.get_height(), h)), Vector2i.ZERO)
		layer["image"] = img
		layer["tex"] = ImageTexture.create_from_image(img)
		if layer.get("mask") != null:
			var mimg := Image.create(w, h, false, Image.FORMAT_RGBA8)
			mimg.fill(Color.WHITE)
			var mold: Image = layer["mask"]
			mimg.blit_rect(mold, Rect2i(0, 0, mini(mold.get_width(), w), mini(mold.get_height(), h)), Vector2i.ZERO)
			layer["mask"] = mimg
			layer["mask_tex"] = null
	_w = w
	_h = h
	_has_sel = false
	_sel_mask = null
	_structure_changed()
	_fit()


func _transform_canvas(kind: String) -> void:
	for layer in _layers:
		var img: Image = layer["image"]
		match kind:
			"rot_cw":
				img.rotate_90(CLOCKWISE)
			"rot_ccw":
				img.rotate_90(COUNTERCLOCKWISE)
			"rot_180":
				img.rotate_180()
			"flip_h":
				img.flip_x()
			"flip_v":
				img.flip_y()
		layer["tex"] = ImageTexture.create_from_image(img)
		if layer.get("mask") != null:
			_transform_one(layer["mask"] as Image, kind)
			layer["mask_tex"] = null
	if kind == "rot_cw" or kind == "rot_ccw":
		var t := _w
		_w = _h
		_h = t
	_has_sel = false
	_sel_mask = null
	_structure_changed()
	_fit()


func _flip_layer(horizontal: bool) -> void:
	_push_undo()
	var img: Image = _layers[_active]["image"]
	if horizontal:
		img.flip_x()
	else:
		img.flip_y()
	_layer_changed()


# --- undo (pixel changes of one layer) ---------------------------------------------------------

func _push_undo() -> void:
	var cur_layer: Dictionary = _layers[_active]
	var cur_mask = cur_layer.get("mask")
	_undo.append({"layer": _active, "image": (cur_layer["image"] as Image).duplicate(),
		"mask": (cur_mask as Image).duplicate() if cur_mask != null else null,
		"mask_on": cur_layer.get("mask_on", true), "styles": (cur_layer.get("styles", {}) as Dictionary).duplicate(true)})
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()


func _clear_history() -> void:
	_undo.clear()
	_redo.clear()


func _swap_image(entry: Dictionary, into: Array) -> void:
	var idx: int = entry["layer"]
	if idx < 0 or idx >= _layers.size():
		return
	var layer: Dictionary = _layers[idx]
	var now_mask = layer.get("mask")
	into.append({"layer": idx, "image": (layer["image"] as Image).duplicate(),
		"mask": (now_mask as Image).duplicate() if now_mask != null else null,
		"mask_on": layer.get("mask_on", true), "styles": (layer.get("styles", {}) as Dictionary).duplicate(true)})
	layer["image"] = entry["image"]
	layer["mask"] = entry.get("mask")
	layer["mask_on"] = entry.get("mask_on", true)
	layer["styles"] = entry.get("styles", {})
	layer["mask_tex"] = null
	_upd(layer)
	_apply_layer_look(layer)
	_refresh_thumb(idx)
	_mark_dirty()


func _undo_pressed() -> void:
	if not _undo.is_empty():
		_swap_image(_undo.pop_back(), _redo)


func _redo_pressed() -> void:
	if not _redo.is_empty():
		_swap_image(_redo.pop_back(), _undo)


# --- selection masks, layer masks, styles, text and paths ---------------------------------------

## The image the paint tools edit: the layer mask while it is being edited, else the layer's pixels.
func _target(layer: Dictionary) -> Image:
	if _edit_mask and layer.get("mask") != null:
		return layer["mask"] as Image
	return layer["image"] as Image


func _editing_mask() -> bool:
	return _edit_mask and _active >= 0 and _active < _layers.size() and (_layers[_active] as Dictionary).get("mask") != null


## What the last undo entry says the edited image looked like before the change.
func _undo_target() -> Image:
	var e := _undo.back() as Dictionary
	if _editing_mask() and e.get("mask") != null:
		return e["mask"] as Image
	return e["image"] as Image


## Refreshes a layer's textures from its pixels, mask and styles. Styles are skipped mid-stroke.
func _upd(layer: Dictionary, with_styles: bool = true) -> void:
	var img: Image = layer["image"]
	var tex := layer["tex"] as ImageTexture
	var styles: Dictionary = layer.get("styles", {})
	if with_styles and Styles.active(styles):
		tex.update(Styles.render(img, styles))
	else:
		tex.update(img)
	var m = layer.get("mask")
	if m != null:
		if layer.get("mask_tex") == null:
			layer["mask_tex"] = ImageTexture.create_from_image(m as Image)
		else:
			(layer["mask_tex"] as ImageTexture).update(m as Image)


func _ensure_aux(layer: Dictionary) -> void:
	var m = layer.get("mask")
	if m != null:
		var mt = layer.get("mask_tex")
		if mt == null or Vector2i((mt as ImageTexture).get_size()) != (m as Image).get_size():
			layer["mask_tex"] = ImageTexture.create_from_image(m as Image)
	_upd(layer)


## The layer as it is composited: pixels with the mask applied and the styles drawn in.
func _effective(layer: Dictionary) -> Image:
	var out: Image = layer["image"]
	var mk = layer.get("mask")
	if mk != null and bool(layer.get("mask_on", true)):
		out = LayerMask.bake(out, mk as Image)
	var styles: Dictionary = layer.get("styles", {})
	if Styles.active(styles):
		out = Styles.render(out, styles)
	return out


func _transform_one(img: Image, kind: String) -> void:
	match kind:
		"rot_cw":
			img.rotate_90(CLOCKWISE)
		"rot_ccw":
			img.rotate_90(COUNTERCLOCKWISE)
		"rot_180":
			img.rotate_180()
		"flip_h":
			img.flip_x()
		"flip_v":
			img.flip_y()


func _sel_w(x: int, y: int) -> float:
	if _sel_mask == null:
		return 1.0
	return _sel_mask.get_pixel(x, y).r


## Puts back what a selection mask must not change, after an operation on the whole selection rectangle.
func _clip_sel() -> void:
	if _sel_mask == null or not _has_sel or _undo.is_empty() or _active < 0 or _active >= _layers.size():
		return
	var img := _target(_layers[_active])
	var before := _undo_target()
	if before == null or before.get_size() != img.get_size():
		return
	var r := _edit_rect()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var m := _sel_mask.get_pixel(x, y).r
			if m >= 0.999:
				continue
			img.set_pixel(x, y, before.get_pixel(x, y).lerp(img.get_pixel(x, y), m))


func _sel_mode(mb: InputEventMouseButton) -> String:
	if mb.shift_pressed and mb.alt_pressed:
		return "intersect"
	if mb.shift_pressed:
		return "add"
	if mb.alt_pressed:
		return "sub"
	return _sel_pick


func _current_sel_mask() -> Image:
	if _sel_mask != null:
		return _sel_mask
	if _has_sel:
		return Select.rect(_sel, _w, _h)
	return null


func _apply_selection(m: Image, mode: String) -> void:
	_set_sel_mask(Select.combine(_current_sel_mask() if _has_sel else null, m, mode))


func _set_sel_mask(m: Image) -> void:
	var b := Select.bounds(m)
	if b.size.x <= 0 or b.size.y <= 0:
		_has_sel = false
		_sel_mask = null
		_sel_edges = PackedVector2Array()
	else:
		_sel_mask = m
		_sel = b
		_has_sel = true
		var step := maxi(1, int(ceil(sqrt(float(b.size.x * b.size.y) / 1000000.0))))
		_sel_edges = Select.edges(m, b, step)
	_sync_layer_ui()
	_overlay.queue_redraw()


func _wand_click(p: Vector2, mb: InputEventMouseButton) -> void:
	var layer: Dictionary = _layers[_active]
	var x := clampi(int(floor(p.x)), 0, _w - 1)
	var y := clampi(int(floor(p.y)), 0, _h - 1)
	var everywhere := mb.is_command_or_control_pressed() or not _wand_contig
	_apply_selection(Select.wand(layer["image"] as Image, Vector2i(x, y), _tolerance, not everywhere), _sel_mode(mb))


# layer masks

func _mask_add(from_selection: bool) -> void:
	var layer: Dictionary = _layers[_active]
	if layer.get("mask") != null:
		return
	_push_undo()
	if from_selection and _has_sel:
		layer["mask"] = LayerMask.from_selection(_sel_mask, _sel, _w, _h)
	else:
		layer["mask"] = LayerMask.create(_w, _h, 255)
	layer["mask_on"] = true
	layer["mask_tex"] = null
	_edit_mask = true
	_upd(layer)
	_apply_layer_look(layer)
	_refresh_layer_list()
	_mark_dirty()
	_update_doc_tab()
	_set_status("Editing the layer mask: paint black to hide, white to show. Layer > Edit Mask / Edit Pixels switches back.")


func _mask_del() -> void:
	var layer: Dictionary = _layers[_active]
	_push_undo()
	layer["mask"] = null
	layer["mask_tex"] = null
	_edit_mask = false
	_upd(layer)
	_apply_layer_look(layer)
	_refresh_layer_list()
	_mark_dirty()
	_update_doc_tab()


func _mask_apply() -> void:
	var layer: Dictionary = _layers[_active]
	_push_undo()
	layer["image"] = LayerMask.bake(layer["image"] as Image, layer["mask"] as Image)
	layer["mask"] = null
	layer["mask_tex"] = null
	_edit_mask = false
	_upd(layer)
	_apply_layer_look(layer)
	_refresh_layer_list()
	_refresh_thumb(_active)
	_mark_dirty()
	_update_doc_tab()


func _mask_toggle() -> void:
	var layer: Dictionary = _layers[_active]
	_push_undo()
	layer["mask_on"] = not bool(layer.get("mask_on", true))
	_apply_layer_look(layer)
	_mark_dirty()


func _mask_edit() -> void:
	_edit_mask = not _edit_mask
	_set_status("Editing the layer mask." if _edit_mask else "Editing the layer's pixels.")
	_update_doc_tab()
	_overlay.queue_redraw()


func _mask_invert() -> void:
	var layer: Dictionary = _layers[_active]
	_push_undo()
	LayerMask.invert(layer["mask"] as Image)
	_upd(layer)
	_mark_dirty()


# layer styles

func _show_styles_dialog() -> void:
	if _active < 0 or _active >= _layers.size():
		return
	if _styles_dialog == null:
		_styles_dialog = ConfirmationDialog.new()
		_styles_dialog.title = "Layer Style"
		_styles_dialog.ok_button_text = "Apply"
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(420, 380)
		_styles_box = VBoxContainer.new()
		_styles_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(_styles_box)
		_styles_dialog.add_child(scroll)
		_styles_dialog.confirmed.connect(_styles_confirmed)
		add_child(_styles_dialog)
	for c in _styles_box.get_children():
		_styles_box.remove_child(c)
		c.queue_free()
	_styles_fields.clear()
	var cur: Dictionary = (_layers[_active] as Dictionary).get("styles", {})
	for e in Styles.SCHEMA:
		var key := String(e[0])
		var vals: Dictionary = cur.get(key, Styles.defaults(key))
		var head := CheckBox.new()
		head.text = String(e[1])
		head.button_pressed = bool(vals.get("enabled", false))
		_styles_box.add_child(head)
		var grid := GridContainer.new()
		grid.columns = 2
		_styles_box.add_child(grid)
		var fields := {"enabled": head}
		for f in e[2]:
			var fk := String(f[0])
			grid.add_child(_small_label(String(f[1])))
			if String(f[2]) == "color":
				var cb := ColorPickerButton.new()
				cb.custom_minimum_size = Vector2(80, 24)
				cb.edit_alpha = false
				cb.color = vals.get(fk, f[3])
				grid.add_child(cb)
				fields[fk] = cb
			else:
				var sp := SpinBox.new()
				sp.min_value = float(f[3])
				sp.max_value = float(f[4])
				sp.step = float(f[6])
				sp.value = float(vals.get(fk, f[5]))
				grid.add_child(sp)
				fields[fk] = sp
		_styles_fields[key] = fields
		_styles_box.add_child(HSeparator.new())
	_styles_dialog.popup_centered()


func _styles_confirmed() -> void:
	if _active < 0 or _active >= _layers.size():
		return
	var out := {}
	for key in _styles_fields:
		var fields: Dictionary = _styles_fields[key]
		var d := {}
		for fk in fields:
			var f = fields[fk]
			if f is CheckBox:
				d[fk] = f.button_pressed
			elif f is ColorPickerButton:
				d[fk] = f.color
			else:
				d[fk] = f.value
		out[key] = d
	_push_undo()
	(_layers[_active] as Dictionary)["styles"] = out
	_layer_changed()


# text

# --- typing on the canvas ---------------------------------------------------------------------
# Click with the Type tool and type right on the picture, with a blinking caret. Enter finishes it,
# Shift+Enter starts a new line, Esc cancels. Double-click placed text to edit it again.

func _text_press(p: Vector2, mb: InputEventMouseButton) -> void:
	if mb.double_click:
		var hit := _text_layer_at(p)
		if not hit.is_empty():
			if _te_on:
				if _te_text.strip_edges() == "":
					_te_end()
				else:
					_te_commit()
			_te_begin_edit(hit)
			return
	if _te_on:
		if _te_box().has_point(p):
			_te_caret = _te_caret_at(p)
			_te_blink_t0 = Time.get_ticks_msec()
			_overlay.queue_redraw()
			return
		_te_commit()                       # a click away from the text finishes it, then starts new text here
	_te_start(p)


func _te_start(p: Vector2) -> void:
	_te_on = true
	_te_text = ""
	_te_caret = 0
	_te_layer = {}
	_te_pos = Vector2i(int(floor(p.x)), int(floor(p.y)))
	_te_blink_t0 = Time.get_ticks_msec()
	_te_run_timer(true)
	_view.grab_focus()
	_overlay.queue_redraw()


func _te_run_timer(on: bool) -> void:
	if _te_timer == null:
		_te_timer = Timer.new()
		_te_timer.wait_time = 0.12
		_te_timer.timeout.connect(func() -> void:
			if _te_on:
				_overlay.queue_redraw())
		add_child(_te_timer)
	if on:
		_te_timer.start()
	else:
		_te_timer.stop()


## Leaves typing mode without placing anything (and shows the original layer again if one was hidden).
func _te_end() -> void:
	if _te_on and not _te_layer.is_empty():
		_te_layer["visible"] = _te_was_visible
		_apply_layer_look(_te_layer)
		_refresh_layer_list()
	_te_on = false
	_te_layer = {}
	_te_run_timer(false)
	if _overlay != null:
		_overlay.queue_redraw()


func _te_commit() -> void:
	if not _te_on:
		return
	var txt := _te_text
	var pos := _te_pos
	var relayer := _te_layer
	var vis := _te_was_visible
	_te_on = false
	_te_layer = {}
	_te_run_timer(false)
	_overlay.queue_redraw()
	if txt.strip_edges() == "":
		if not relayer.is_empty():             # text emptied out: keep the original as it was
			relayer["visible"] = vis
			_apply_layer_look(relayer)
			_refresh_layer_list()
		return
	_text_place(txt, pos, relayer, vis)


## Starts editing a text layer that was placed before.
func _te_begin_edit(layer: Dictionary) -> void:
	var src: Dictionary = layer["tsrc"]
	for i in range(_layers.size()):
		if is_same(_layers[i], layer):
			_active = i
	_text_px = int(src["px"])
	_text_col = src["color"] as Color
	_text_style_i = int(src["style_i"])
	_text_align = int(src["align"])
	var fi := _font_list().find(String(src["font"]))
	if fi >= 0:
		_text_font_i = fi
	if _text_panel != null:
		_text_panel.load_fx(src["fx"] as Dictionary, src["custom"] as Array)
	_refresh_font_pickers()
	_sync_pick("text_style", _text_style_i)
	_sync_opts()
	_te_on = true
	_te_text = String(src["text"])
	_te_caret = _te_text.length()
	_te_pos = src["pos"] as Vector2i
	_te_layer = layer
	_te_was_visible = bool(layer["visible"])
	layer["visible"] = false                   # hidden while you type, so it is not drawn twice
	_apply_layer_look(layer)
	_refresh_layer_list()
	_te_blink_t0 = Time.get_ticks_msec()
	_te_run_timer(true)
	_view.grab_focus()
	_overlay.queue_redraw()


## The topmost placed text under a document point, or {}.
func _text_layer_at(p: Vector2) -> Dictionary:
	for i in range(_layers.size() - 1, -1, -1):
		var layer: Dictionary = _layers[i]
		if layer.has("tsrc") and bool(layer["visible"]):
			var rect: Rect2i = (layer["tsrc"] as Dictionary)["rect"]
			if rect.has_point(Vector2i(int(floor(p.x)), int(floor(p.y)))):
				return layer
	return {}


func _input(event: InputEvent) -> void:
	if not _te_on or not (event is InputEventKey) or not is_visible_in_tree():
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var key := event as InputEventKey
	if not key.pressed:
		return
	var handled := true
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if key.shift_pressed:
				_te_insert("\n")
			else:
				_te_commit()
		KEY_ESCAPE:
			_te_end()
		KEY_BACKSPACE:
			if _te_caret > 0:
				_te_text = _te_text.substr(0, _te_caret - 1) + _te_text.substr(_te_caret)
				_te_caret -= 1
		KEY_DELETE:
			if _te_caret < _te_text.length():
				_te_text = _te_text.substr(0, _te_caret) + _te_text.substr(_te_caret + 1)
		KEY_LEFT:
			_te_caret = maxi(0, _te_caret - 1)
		KEY_RIGHT:
			_te_caret = mini(_te_text.length(), _te_caret + 1)
		KEY_UP:
			_te_move_line(-1)
		KEY_DOWN:
			_te_move_line(1)
		KEY_HOME:
			_te_caret = _te_text.rfind("\n", maxi(0, _te_caret - 1)) + 1 if _te_caret > 0 else 0
		KEY_END:
			var nl := _te_text.find("\n", _te_caret)
			_te_caret = _te_text.length() if nl < 0 else nl
		_:
			if key.is_command_or_control_pressed():
				if key.keycode == KEY_V:
					_te_insert(DisplayServer.clipboard_get())
				else:
					handled = false
			elif key.unicode >= 32 and key.unicode != 127:
				_te_insert(String.chr(key.unicode))
			else:
				handled = false
	if handled:
		get_viewport().set_input_as_handled()
		_te_blink_t0 = Time.get_ticks_msec()
		_overlay.queue_redraw()


func _te_insert(s: String) -> void:
	_te_text = _te_text.substr(0, _te_caret) + s + _te_text.substr(_te_caret)
	_te_caret += s.length()


func _te_move_line(dir: int) -> void:
	var lines := _te_text.split("\n")
	var before := _te_text.substr(0, _te_caret)
	var li := before.count("\n")
	var col := _te_caret - (before.rfind("\n") + 1)
	var target := clampi(li + dir, 0, lines.size() - 1)
	if target == li:
		return
	var start := 0
	for i in range(target):
		start += lines[i].length() + 1
	_te_caret = start + mini(col, lines[target].length())


## Font, pixel size and spacing for the text as it is set up now (the same ones the placed text will use).
func _te_metrics() -> Dictionary:
	var fx: Dictionary = _text_panel.fx if _text_panel != null else TextFx.defaults()
	var px := maxi(1, int(round(float(_text_px) * float(_doc_ppi) / 72.0)))
	var base: Font = _make_text_font()
	var f: Font = base
	var letter := float(fx["letter"]) * 0.005 * float(px)
	if absf(letter) >= 0.5:
		var fv := FontVariation.new()
		fv.base_font = base
		fv.spacing_glyph = int(round(letter))
		f = fv
	var lines := (_te_text.to_upper() if bool(fx["upper"]) else _te_text).split("\n")
	var widths: Array[float] = []
	var block := 1.0
	for l in lines:
		var w := f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		widths.append(w)
		block = maxf(block, w)
	return {"fx": fx, "font": f, "px": px, "lines": lines, "widths": widths, "block": block,
		"line_h": f.get_height(px) * maxf(0.2, 1.0 + float(fx["line"]) / 100.0), "ascent": f.get_ascent(px), "descent": f.get_descent(px)}


## Left edge of a line inside the text block, for the current alignment.
func _te_line_x(m: Dictionary, i: int) -> float:
	var w: float = (m["widths"] as Array)[i]
	match maxi(0, _text_align):
		1:
			return (float(m["block"]) - w) * 0.5
		2:
			return float(m["block"]) - w
	return 0.0


func _te_box() -> Rect2:
	var m := _te_metrics()
	return Rect2(Vector2(_te_pos), Vector2(float(m["block"]) + 4.0, float(m["line_h"]) * float((m["lines"] as PackedStringArray).size()) + 4.0))


func _te_caret_at(p: Vector2) -> int:
	var m := _te_metrics()
	var f: Font = m["font"]
	var px: int = m["px"]
	var lines: PackedStringArray = m["lines"]
	var li := clampi(int((p.y - float(_te_pos.y) - 2.0) / float(m["line_h"])), 0, lines.size() - 1)
	var x := p.x - float(_te_pos.x) - 2.0 - _te_line_x(m, li)
	var col := 0
	var best := 1.0e9
	for c in range(lines[li].length() + 1):
		var d := absf(f.get_string_size(lines[li].substr(0, c), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x - x)
		if d < best:
			best = d
			col = c
	var start := 0
	for i in range(li):
		start += _te_text.split("\n")[i].length() + 1
	return start + col


## The typing preview, drawn on the overlay in document coordinates (scaled by the zoom).
func _draw_text_edit() -> void:
	if not _te_on:
		return
	var m := _te_metrics()
	var f: Font = m["font"]
	var px: int = m["px"]
	var fx: Dictionary = m["fx"]
	var lines: PackedStringArray = m["lines"]
	var line_h: float = m["line_h"]
	var ascent: float = m["ascent"]
	var block: float = m["block"]
	var origin := Vector2(_te_pos) + Vector2(2, 2)
	var inv := 1.0 / maxf(_zoom, 0.01)
	_overlay.draw_set_transform(_pan, 0.0, Vector2(_zoom, _zoom))
	for i in range(lines.size()):
		var y := origin.y + ascent + float(i) * line_h
		var x := origin.x + _te_line_x(m, i)
		var w: float = (m["widths"] as Array)[i]
		var spread := false
		if bool(fx["justify"]) and i < lines.size() - 1:
			var words := lines[i].split(" ", false)
			if words.size() > 1:
				var total := 0.0
				for wd in words:
					total += f.get_string_size(wd, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				var gap := (block - total) / float(words.size() - 1)
				var cx := origin.x
				for wd in words:
					_overlay.draw_string(f, Vector2(cx, y), wd, HORIZONTAL_ALIGNMENT_LEFT, -1, px, _text_col)
					cx += f.get_string_size(wd, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + gap
				spread = true
				x = origin.x
				w = block
		if not spread:
			_overlay.draw_string(f, Vector2(x, y), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px, _text_col)
		if bool(fx["underline"]) and lines[i].strip_edges() != "":
			_overlay.draw_line(Vector2(x, y + float(px) * 0.12), Vector2(x + w, y + float(px) * 0.12), _text_col, maxf(1.0, float(px) / 16.0))
	var accent := _ed_color("accent_color", Color(0.25, 0.7, 1.0))
	_overlay.draw_rect(_te_box(), Color(accent.r, accent.g, accent.b, 0.7), false, inv)
	if ((Time.get_ticks_msec() - _te_blink_t0) / 500) % 2 == 0:
		var shown := _te_text.to_upper() if bool(fx["upper"]) else _te_text
		var before := shown.substr(0, mini(_te_caret, shown.length()))
		var li := before.count("\n")
		var col_text := before.substr(before.rfind("\n") + 1)
		var cxp := origin.x + _te_line_x(m, li) + f.get_string_size(col_text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var base_y := origin.y + ascent + float(li) * line_h
		_overlay.draw_line(Vector2(cxp, base_y - ascent), Vector2(cxp, base_y + float(m["descent"])), _text_col, maxf(1.5 * inv, 1.0))
		_overlay.draw_line(Vector2(cxp - inv, base_y - ascent), Vector2(cxp - inv, base_y + float(m["descent"])), Color(1, 1, 1, 0.5), inv)
	_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Renders the text (with Format and Styles) and puts it on a new layer, or back onto the layer being edited.
func _text_place(txt: String, pos: Vector2i, relayer: Dictionary, was_visible: bool) -> void:
	if not _has_doc:
		return
	var col := _text_col
	var font: Font = _make_text_font()
	var px := maxi(1, int(round(float(_text_px) * float(_doc_ppi) / 72.0)))
	var fx: Dictionary = _text_panel.fx if _text_panel != null else TextFx.defaults()
	var shown := txt.to_upper() if bool(fx["upper"]) else txt
	var opts := {"line_mul": 1.0 + float(fx["line"]) / 100.0, "letter": float(fx["letter"]) * 0.005 * float(px),
		"justify": bool(fx["justify"]), "underline": bool(fx["underline"])}
	var align_now := _text_align
	var img: Image = await TextTool.render(self, shown, font, px, col, TEXT_ALIGNS[maxi(0, align_now)], opts)
	if not _has_doc or img == null:
		return
	_text_shape_alpha(img)
	var origin := Vector2i.ZERO
	if TextFx.any_style(fx):
		_set_status("Applying text styles...")
		await get_tree().process_frame
		var res: Dictionary = TextFx.apply(img, fx, col)
		img = res["img"] as Image
		origin = res["origin"] as Vector2i
	var layer: Dictionary
	if relayer.is_empty():
		_add_layer()
		layer = _layers[_active]
	else:
		layer = relayer
		for i in range(_layers.size()):
			if is_same(_layers[i], layer):
				_active = i
		_push_undo()
		(layer["image"] as Image).fill(Color(0, 0, 0, 0))
		layer["visible"] = was_visible
	var first := txt.split("\n")[0]
	layer["name"] = "Text: " + (first.substr(0, 24) if first.length() > 24 else first)
	(layer["image"] as Image).blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), pos - origin)
	var names := _font_list()
	var snap := fx.duplicate(true)
	snap.erase("custom")
	layer["tsrc"] = {"text": txt, "pos": pos, "px": _text_px, "font": names[_text_font_i] if _text_font_i >= 0 and _text_font_i < names.size() else "Default",
		"style_i": _text_style_i, "color": col, "align": align_now, "fx": snap,
		"custom": _text_panel.custom_on_names() if _text_panel != null else [],
		"rect": Rect2i(pos - origin, img.get_size())}
	_upd(layer)
	_apply_layer_look(layer)
	_refresh_layer_list()
	_refresh_thumb(_active)
	_mark_dirty()


# paths

func _path_add(p: Vector2) -> void:
	if _path_closed:
		_path_pts.clear()
		_path_closed = false
	if _path_pts.size() >= 3 and p.distance_to(_path_pts[0]) <= 8.0 / _zoom:
		_path_closed = true
		if _pen_mode == 1:
			_pen_finish()
	else:
		_path_pts.append(p)
	_overlay.queue_redraw()


func _path_poly() -> PackedVector2Array:
	return Paths.flatten(_path_pts, _path_closed, _path_smooth)


func _path_action(kind: String) -> void:
	match kind:
		"close":
			if _path_pts.size() >= 3:
				_path_closed = true
		"smooth":
			_path_smooth = not _path_smooth
			_sync_opts()
		"clear":
			_path_pts.clear()
			_path_closed = false
		"stroke":
			_path_stroke()
		"fill":
			_path_fill()
		"sel":
			_apply_selection(Select.polygon(_path_poly(), _w, _h), "replace")
	_overlay.queue_redraw()


func _path_stroke() -> void:
	if _active < 0 or _active >= _layers.size():
		return
	var pts := _path_poly()
	var layer: Dictionary = _layers[_active]
	if pts.size() < 2 or not bool(layer["visible"]):
		return
	var old_tool := _tool
	_tool = "brush"
	_begin_stroke(pts[0])
	var img := _target(layer)
	for i in range(1, pts.size()):
		_dab_line(img, pts[i])
	_end_stroke(pts[pts.size() - 1])
	_tool = old_tool


func _path_fill() -> void:
	if _active < 0 or _active >= _layers.size():
		return
	var m := Select.polygon(_path_poly(), _w, _h)
	var b := Select.bounds(m).intersection(_edit_rect())
	if b.size.x <= 0 or b.size.y <= 0:
		return
	_push_undo()
	var layer: Dictionary = _layers[_active]
	var img := _target(layer)
	var c := Color(_fg.r, _fg.g, _fg.b)
	if _editing_mask():
		var gl := _fg.get_luminance()
		c = Color(gl, gl, gl)
	var md := m.get_data()
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			if md[y * _w + x] != 0:
				img.set_pixel(x, y, _over(img.get_pixel(x, y), Color(c.r, c.g, c.b, _opacity * _sel_w(x, y))))
	_layer_changed()


# --- flatten / sampling ----------------------------------------------------------------------

static func _blend_px(d: Color, s: Color, opacity: float, blend: String) -> Color:
	var a := s.a * opacity
	if a <= 0.0:
		return d
	if blend == "normal" or d.a <= 0.0:
		return _over(d, Color(s.r, s.g, s.b, a))
	return Blend.composite_px(d, s, opacity, blend)


## Draws one layer onto dst with its opacity and blend mode.
## use_offset applies the timeline's animated Position (tl_pos) and renders opacity with a faster path;
## it is used when exporting frames, never by merges or filters.
func _composite_onto(dst: Image, layer: Dictionary, use_offset: bool = false) -> void:
	if not bool(layer["visible"]):
		return
	if use_offset and _timeline != null and not _timeline.in_range(layer):
		return
	var src: Image = _effective(layer)
	var opacity := float(layer["opacity"])
	var blend := String(layer["blend"])
	var off := Vector2i.ZERO
	if use_offset:
		off = Vector2i((layer.get("tl_pos", Vector2.ZERO) as Vector2).round())
	if blend == "normal" and (is_equal_approx(opacity, 1.0) or use_offset):
		var s2 := src
		if not is_equal_approx(opacity, 1.0):
			s2 = src.duplicate()
			s2.convert(Image.FORMAT_RGBA8)
			var d := s2.get_data()
			var i := 3
			var n := d.size()
			while i < n:
				d[i] = int(float(d[i]) * opacity)
				i += 4
			s2.set_data(s2.get_width(), s2.get_height(), false, Image.FORMAT_RGBA8, d)
		dst.blend_rect(s2, Rect2i(0, 0, _w, _h), off)
		return
	for y in _h:
		var dy := y + off.y
		if dy < 0 or dy >= _h:
			continue
		for x in _w:
			var dx := x + off.x
			if dx < 0 or dx >= _w:
				continue
			var s := src.get_pixel(x, y)
			if s.a * opacity <= 0.0:
				continue
			dst.set_pixel(dx, dy, _blend_px(dst.get_pixel(dx, dy), s, opacity, blend))


func _flatten(use_offset: bool = false) -> Image:
	var out := _blank(Color(0, 0, 0, 0))
	for layer in _layers:
		_composite_onto(out, layer, use_offset)
	return out


## Colour of the visible picture at one pixel.
func _sample(x: int, y: int) -> Color:
	var out := Color(0, 0, 0, 0)
	for layer in _layers:
		if not bool(layer["visible"]):
			continue
		var s := (layer["image"] as Image).get_pixel(x, y)
		var mk = layer.get("mask")
		if mk != null and bool(layer.get("mask_on", true)):
			s.a *= (mk as Image).get_pixel(x, y).r
		out = _blend_px(out, s, float(layer["opacity"]), String(layer["blend"]))
	return out


# --- menu actions ----------------------------------------------------------------------------

func _do(action: String) -> void:
	if not _action_enabled(action):
		return
	match action:
		"new":
			_confirm_discard(_show_new_dialog)
		"open":
			_confirm_discard(_show_open_dialog)
		"place":
			_dialog_mode = "place"
			_show_file_dialog(EditorFileDialog.FILE_MODE_OPEN_FILE, "*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga", "Images")
		"save":
			_save()
		"save_as":
			_save_as()
		"export":
			_dialog_mode = "export"
			_show_file_dialog(EditorFileDialog.FILE_MODE_SAVE_FILE, "*.png", "PNG image", _doc_name + ".png")
		"export_psd":
			_dialog_mode = "export_psd"
			_show_file_dialog(EditorFileDialog.FILE_MODE_SAVE_FILE, "*.psd", "Photoshop document", _doc_name + ".psd")
		"export_kra":
			_dialog_mode = "export_kra"
			_show_file_dialog(EditorFileDialog.FILE_MODE_SAVE_FILE, "*.kra", "Krita document", _doc_name + ".kra")
		"export_ora":
			_dialog_mode = "export_ora"
			_show_file_dialog(EditorFileDialog.FILE_MODE_SAVE_FILE, "*.ora", "OpenRaster image", _doc_name + ".ora")
		"close":
			_confirm_discard(_close_doc)
		"undo":
			_undo_pressed()
		"redo":
			_redo_pressed()
		"fill_fg":
			_fill_selection(_fg)
		"fill_bg":
			_fill_selection(_bg)
		"clear":
			_clear_selection()
		"canvas_size":
			_size_w.value = _w
			_size_h.value = _h
			_size_dialog.popup_centered()
		"crop_sel":
			_crop_to_selection()
		"rot_cw", "rot_ccw", "rot_180":
			_transform_canvas(action)
		"flip_canvas_h":
			_transform_canvas("flip_h")
		"flip_canvas_v":
			_transform_canvas("flip_v")
		"flip_layer_h":
			_flip_layer(true)
		"flip_layer_v":
			_flip_layer(false)
		"layer_new":
			_add_layer()
		"layer_dup":
			_duplicate_layer()
		"layer_del":
			_delete_layer()
		"layer_up":
			_move_layer(1)
		"layer_down":
			_move_layer(-1)
		"layer_merge":
			_merge_down()
		"flatten":
			_flatten_layers()
		"sel_all":
			_sel = Rect2i(0, 0, _w, _h)
			_has_sel = true
			_sel_mask = null
			_sync_layer_ui()
			_overlay.queue_redraw()
		"deselect":
			_has_sel = false
			_sel_mask = null
			_sync_layer_ui()
			_overlay.queue_redraw()
		"sel_invert":
			_set_sel_mask(Select.invert(_current_sel_mask() if _has_sel else Select.empty(_w, _h)))
		"mask_add":
			_mask_add(false)
		"mask_sel":
			_mask_add(true)
		"mask_edit":
			_mask_edit()
		"mask_toggle":
			_mask_toggle()
		"mask_invert":
			_mask_invert()
		"mask_apply":
			_mask_apply()
		"mask_del":
			_mask_del()
		"style_dialog":
			_show_styles_dialog()
		"style_clear":
			_push_undo()
			(_layers[_active] as Dictionary)["styles"] = {}
			_layer_changed()
		"type_tool":
			_set_tool("text")
		"path_tool":
			_set_tool("pen")
		"path_close", "path_smooth", "path_stroke", "path_fill", "path_sel", "path_clear":
			_path_action(action.substr(5))
		"adj_levels", "adj_huesat", "adj_contrast", "adj_posterize", "adj_threshold", "flt_gaussian", "flt_unsharp", "flt_noise", "flt_mosaic", "flt_emboss", "flt_edges", "flt_feather":
			_show_adjust_dialog(action.substr(4))
		"f_invert", "f_desat", "f_bright", "f_dark", "f_contrast", "f_flat", "f_blur", "f_blur_big":
			_apply_filter(action.substr(2))
		"crop_clear":
			_crop_w = 0.0
			_crop_h = 0.0
			_crop_ratio_i = 0
			_has_sel = false
			_sel_mask = null
			_sync_opts()
			_sync_layer_ui()
			_overlay.queue_redraw()
		"select_subject":
			_select_subject_button()
		"zoom_in":
			_set_zoom(_zoom * 1.5, _view.size * 0.5)
		"zoom_out":
			_set_zoom(_zoom / 1.5, _view.size * 0.5)
		"fit":
			_fit()
		"zoom100":
			_set_zoom(1.0, _view.size * 0.5)
		"win_toolbox", "win_options", "win_color", "win_props", "win_layers":
			var n := _window_node(action)
			if n != null:
				n.visible = not n.visible
		"shortcuts":
			_info_dialog.title = "Keyboard Shortcuts"
			_info_dialog.dialog_text = "V Move    M Marquee    C Crop    I Eyedropper\nB Brush    E Eraser    G Gradient\nH Hand    Z Zoom    Space (hold) pan\n\nX swap colours    D default colours\n[ ]  brush size\nEnter apply crop    Esc deselect\nMouse wheel zoom    Shift + wheel pan    Middle drag pan\n\nCtrl+Z undo    Ctrl+Shift+Z / Ctrl+Y redo\nCtrl+N new    Ctrl+O open    Ctrl+S save\n\nL lasso    W object selection    P pen    T type\nS clone stamp (Alt+click source)    J spot healing    Y history brush\nO dodge    R blur    A path selection    U rectangle"
			_info_dialog.popup_centered()
		"about":
			_info_dialog.title = "About PhotoCraft"
			_info_dialog.dialog_text = "PhotoCraft (Zetra Blue)\nA layered paint editor that runs inside the Godot editor.\nProjects are saved as .photocraft files."
			_info_dialog.popup_centered()


# --- files -----------------------------------------------------------------------------------

func _show_file_dialog(mode: int, filter: String, desc: String, file_name: String = "") -> void:
	_file_dialog.file_mode = mode
	_file_dialog.clear_filters()
	_file_dialog.add_filter(filter, desc)
	if file_name != "":
		_file_dialog.current_dir = "res://"
		_file_dialog.current_file = file_name
	_file_dialog.popup_centered_ratio(0.6)


func _show_open_dialog() -> void:
	_dialog_mode = "open"
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.clear_filters()
	_file_dialog.add_filter("*.photocraft, *.psd, *.kra, *.ora, *.gif, *.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga", "All PhotoCraft files and images")
	_file_dialog.add_filter("*.photocraft", "PhotoCraft project")
	_file_dialog.add_filter("*.psd", "Photoshop document")
	_file_dialog.add_filter("*.kra", "Krita document")
	_file_dialog.add_filter("*.ora", "OpenRaster image")
	_file_dialog.add_filter("*.gif", "GIF animation")
	_file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga", "Images")
	_file_dialog.popup_centered_ratio(0.6)


func _save_as() -> void:
	_dialog_mode = "save_as"
	_show_file_dialog(EditorFileDialog.FILE_MODE_SAVE_FILE, "*.photocraft", "PhotoCraft project", _doc_name + ".photocraft")


func _save() -> void:
	if _path == "":
		_save_as()
	else:
		_write_project(_path)


func _on_file_picked(path: String) -> void:
	match _dialog_mode:
		"open":
			_open_path(path)
		"save_as":
			var out := path if path.get_extension() != "" else path + ".photocraft"
			_write_project(out)
		"export":
			var out2 := path if path.get_extension() != "" else path + ".png"
			var err := _flatten(true).save_png(out2)
			_set_status("Exported %s" % out2 if err == OK else "Could not export (error %d)" % err)
			_scan_if_project(out2)
		"export_psd", "export_kra", "export_ora":
			_export_layered(_dialog_mode.trim_prefix("export_"), path)
		"place":
			_place_image(path)


## Layered export (psd, kra or ora). Layers are written as they stand at the timeline's playhead:
## animated Position and Opacity applied, layers outside their start and end hidden.
func _export_layered(kind: String, path: String) -> void:
	var out := path if path.get_extension() != "" else path + "." + kind
	var layers: Array = []
	for layer in _layers:
		var img := _effective(layer).duplicate() as Image
		img.convert(Image.FORMAT_RGBA8)
		var off := Vector2i((layer.get("tl_pos", Vector2.ZERO) as Vector2).round())
		layers.append({"name": String(layer["name"]), "img": img, "opacity": float(layer["opacity"]),
			"visible": bool(layer["visible"]) and _timeline.in_range(layer), "blend": String(layer["blend"]),
			"x": off.x, "y": off.y})
	var merged := _flatten(true)
	var err := ERR_UNAVAILABLE
	match kind:
		"psd":
			err = Exporter.write_psd(out, layers, merged)
		"kra":
			err = Exporter.write_kra(out, _doc_name, layers, merged)
		"ora":
			err = Exporter.write_ora(out, layers, merged)
	_set_status("Exported %s  (%d layers)" % [out, layers.size()] if err == OK else "Could not export (error %d)" % err)
	_scan_if_project(out)


func _scan_if_project(path: String) -> void:
	if path.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()


func _place_image(path: String) -> void:
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		_set_status("Could not read %s" % path)
		return
	img.convert(Image.FORMAT_RGBA8)
	var canvas := _blank(Color(0, 0, 0, 0))
	canvas.blit_rect(img, Rect2i(0, 0, mini(img.get_width(), _w), mini(img.get_height(), _h)), Vector2i.ZERO)
	_layers.insert(_active + 1, _make_layer(path.get_file().get_basename(), canvas))
	_active += 1
	_structure_changed()
	_set_status("Placed %s as a layer (cropped to the canvas, top left)" % path.get_file())


func _open_path(path: String) -> void:
	if path.get_extension().to_lower() == "photocraft":
		_load_project(path)
	elif LAYERED_EXTS.has(path.get_extension().to_lower()):
		_open_layered(path)
	elif IMAGE_EXTS.has(path.get_extension().to_lower()):
		var img := Image.load_from_file(path)
		if img == null or img.is_empty():
			_set_status("Could not read %s" % path)
			return
		img.convert(Image.FORMAT_RGBA8)
		_w = img.get_width()
		_h = img.get_height()
		_doc_name = path.get_file().get_basename()
		_path = ""
		_layers.clear()
		_layers.append(_make_layer("Background", img))
		_layers.append(_make_layer("Layer 1", _blank(Color(0, 0, 0, 0))))
		_active = 1
		_has_sel = false
		_sel_mask = null
		_clear_history()
		_dirty = false
		_begin_doc()
		_add_recent(path)
	else:
		_set_status("PhotoCraft cannot open .%s files." % path.get_extension())


## Opens a Photoshop (.psd), Krita (.kra), OpenRaster (.ora) or animated GIF file as a new document.
## A GIF becomes one layer per picture, each shown for its own stretch of the timeline.
func _open_layered(path: String) -> void:
	_set_status("Opening %s ..." % path.get_file())
	var res: Dictionary = Importer.read(path)
	if not bool(res.get("ok", false)):
		_set_status(String(res.get("msg", "Could not open %s." % path.get_file())))
		return
	_w = int(res["w"])
	_h = int(res["h"])
	_doc_name = path.get_file().get_basename()
	_path = ""
	_layers.clear()
	var is_anim := res.has("length")
	_timeline.doc_from_json({"fps": int(res["fps"]), "length": int(res["length"])} if is_anim else {})
	for d in (res["layers"] as Array):
		var layer := _make_layer(String(d["name"]), d["img"] as Image)
		layer["opacity"] = float(d["opacity"])
		layer["visible"] = bool(d["visible"])
		layer["blend"] = String(d["blend"])
		if int(d.get("in", 0)) > 0:
			layer["tl_in"] = int(d["in"])
		if d.has("out") and int(d["out"]) < int(_timeline.length):
			layer["tl_out"] = int(d["out"])
		_layers.append(layer)
	_active = _layers.size() - 1
	_has_sel = false
	_sel_mask = null
	_clear_history()
	_dirty = false
	_begin_doc()
	_add_recent(path)
	if is_anim and _timeline_btn != null:
		_timeline_btn.button_pressed = true
	var note := String(res.get("note", ""))
	_set_status("%s  %d x %d px, %d layer%s%s" % [_doc_name, _w, _h, _layers.size(), "" if _layers.size() == 1 else "s", ("  -  " + note) if note != "" else ""])


## What a text layer needs to be edited again, as plain JSON data.
func _tsrc_to_json(src: Dictionary) -> Dictionary:
	var fxj := {}
	for k in (src["fx"] as Dictionary):
		var v: Variant = (src["fx"] as Dictionary)[k]
		fxj[k] = (v as Color).to_html(false) if v is Color else v
	var pos: Vector2i = src["pos"]
	var rect: Rect2i = src["rect"]
	return {"text": src["text"], "pos": [pos.x, pos.y], "px": src["px"], "font": src["font"], "style_i": src["style_i"],
		"color": (src["color"] as Color).to_html(false), "align": src["align"], "fx": fxj, "custom": src["custom"],
		"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]}


func _tsrc_from_json(d: Dictionary) -> Dictionary:
	var defaults := TextFx.defaults()
	var fx := {}
	for k in (d.get("fx", {}) as Dictionary):
		if defaults.has(k):
			var v: Variant = (d["fx"] as Dictionary)[k]
			fx[k] = Color(String(v)) if defaults[k] is Color else v
	var pos: Array = d.get("pos", [0, 0])
	var rect: Array = d.get("rect", [0, 0, 1, 1])
	return {"text": String(d.get("text", "")), "pos": Vector2i(int(pos[0]), int(pos[1])), "px": int(d.get("px", 48)),
		"font": String(d.get("font", "Default")), "style_i": int(d.get("style_i", 6)), "color": Color(String(d.get("color", "000000"))),
		"align": int(d.get("align", 0)), "fx": fx, "custom": d.get("custom", []),
		"rect": Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))}


func _write_project(path: String) -> void:
	var layers := []
	for layer in _layers:
		var entry := {"name": layer["name"], "visible": layer["visible"], "opacity": layer["opacity"], "blend": layer["blend"],
			"png": Marshalls.raw_to_base64((layer["image"] as Image).save_png_to_buffer())}
		if layer.get("mask") != null:
			entry["mask"] = LayerMask.encode(layer["mask"] as Image)
			entry["mask_on"] = bool(layer.get("mask_on", true))
		if Styles.active(layer.get("styles", {})):
			entry["styles"] = Styles.to_json(layer["styles"])
		var tl_json: Dictionary = _timeline.layer_to_json(layer)
		if not tl_json.is_empty():
			entry["tl"] = tl_json
		if layer.has("tsrc"):
			entry["tsrc"] = _tsrc_to_json(layer["tsrc"] as Dictionary)
		layers.append(entry)
	var data := {"format": 1, "width": _w, "height": _h, "layers": layers, "timeline": _timeline.doc_to_json()}
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_status("Could not save %s (error %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(JSON.stringify(data))
	f.close()
	_path = path
	_doc_name = path.get_file().get_basename()
	_dirty = false
	_update_doc_tab()
	_add_recent(path)
	_set_status("Saved %s" % path)
	_scan_if_project(path)


func _load_project(path: String) -> void:
	if not FileAccess.file_exists(path):
		_set_status("File not found: %s" % path)
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary) or not (data.get("layers") is Array):
		_set_status("%s is not a PhotoCraft project." % path)
		return
	_w = int(data.get("width", 512))
	_h = int(data.get("height", 512))
	_timeline.doc_from_json(data.get("timeline", {}))
	_layers.clear()
	for entry in data["layers"]:
		var img := Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(String(entry.get("png", "")))) != OK:
			continue
		img.convert(Image.FORMAT_RGBA8)
		var layer := _make_layer(String(entry.get("name", "Layer")), img)
		layer["visible"] = bool(entry.get("visible", true))
		layer["opacity"] = float(entry.get("opacity", 1.0))
		var blend_name := String(entry.get("blend", "normal"))
		layer["blend"] = blend_name if Blend.MODES.has(blend_name) else "normal"
		if entry.has("mask"):
			var loaded_mask := LayerMask.decode(String(entry["mask"]), img.get_width(), img.get_height())
			if loaded_mask != null:
				layer["mask"] = loaded_mask
				layer["mask_on"] = bool(entry.get("mask_on", true))
		layer["styles"] = Styles.from_json(entry.get("styles", {}))
		if entry.has("tl"):
			_timeline.layer_from_json(layer, entry["tl"])
		if entry.has("tsrc"):
			layer["tsrc"] = _tsrc_from_json(entry["tsrc"] as Dictionary)
		_layers.append(layer)
	if _layers.is_empty():
		_new_doc(path.get_file().get_basename(), _w, _h, 0)
		return
	_active = _layers.size() - 1
	_doc_name = path.get_file().get_basename()
	_path = path
	_has_sel = false
	_sel_mask = null
	_clear_history()
	_dirty = false
	_begin_doc()
	_add_recent(path)
	_set_status("Opened %s" % path)


# --- recent files ----------------------------------------------------------------------------

func _load_recent() -> void:
	_recent.clear()
	var cf := ConfigFile.new()
	if cf.load(RECENT_FILE) == OK:
		for p in cf.get_value("recent", "paths", []):
			if FileAccess.file_exists(String(p)):
				_recent.append(String(p))


func _add_recent(path: String) -> void:
	_recent.erase(path)
	_recent.push_front(path)
	while _recent.size() > MAX_RECENT:
		_recent.pop_back()
	var cf := ConfigFile.new()
	cf.set_value("recent", "paths", _recent)
	cf.save(RECENT_FILE)
	_refresh_recent_ui()


func _refresh_recent_menu() -> void:
	if _recent_menu == null:
		return
	_recent_menu.clear()
	if _recent.is_empty():
		_recent_menu.add_item("(none)", 0)
		_recent_menu.set_item_disabled(0, true)
		return
	for i in _recent.size():
		_recent_menu.add_item(_recent[i], i)


func _on_recent_pressed(id: int) -> void:
	if id >= 0 and id < _recent.size():
		var p := _recent[id]
		_confirm_discard(func() -> void: _open_path(p))


# --- tool belt additions: options-bar widgets, brush picker, new tools ------------------------

func _opt_button(bar: Control, text: String, tip: String, cb: Callable, icon_kind: String = "") -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	if icon_kind != "":
		b.icon = _proc_icon(icon_kind)
	else:
		b.text = text
	b.pressed.connect(cb)
	bar.add_child(b)


func _opt_radios(bar: Control, names: Array[String], store: Array, cb: Callable) -> void:
	var group := ButtonGroup.new()
	var btns: Array = []
	for i in names.size():
		var c := CheckBox.new()
		c.text = names[i]
		c.button_group = group
		c.focus_mode = Control.FOCUS_NONE
		c.pressed.connect(cb.bind(i))
		bar.add_child(c)
		btns.append(c)
	store.append(btns)


func _opt_icon_toggles(bar: Control, prefix: String, names: Array[String], store: Array, cb: Callable) -> void:
	var group := ButtonGroup.new()
	var btns: Array = []
	for i in names.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.icon = _proc_icon("%s%d" % [prefix, i])
		b.tooltip_text = names[i]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(cb.bind(i))
		bar.add_child(b)
		btns.append(b)
	store.append(btns)


func _opt_selbtns(bar: Control) -> void:
	var group := ButtonGroup.new()
	var btns: Array = []
	for i in SEL_MODES.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = SEL_SHORT[i]
		b.tooltip_text = SEL_MODE_NAMES[i] + " selection (Shift adds, Alt subtracts)"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_set_sel_pick.bind(i))
		bar.add_child(b)
		btns.append(b)
	_sel_btn_sets.append(btns)


func _set_sel_pick(i: int) -> void:
	_sel_pick = SEL_MODES[i]


func _set_spot_type(i: int) -> void:
	_spot_type = i


func _set_grad_shape(i: int) -> void:
	_grad_shape = i


func _set_grad_type(i: int) -> void:
	_grad_type = i
	_refresh_grad_previews()


func _set_grad_reverse(on: bool) -> void:
	_grad_reverse = on
	_refresh_grad_previews()


func _set_text_align(i: int) -> void:
	_text_align = i


func _on_text_font(i: int) -> void:
	_text_font_i = i


func _on_text_style(i: int) -> void:
	_text_style_i = i
	if _text_panel != null:
		_text_panel.sync()


func _on_text_aa(i: int) -> void:
	_text_aa = i


func _on_crop_grid(on: bool) -> void:
	_crop_grid = on
	if _overlay != null:
		_overlay.queue_redraw()


func _on_crop_ratio(i: int) -> void:
	_crop_ratio_i = i
	var pr: Array = CROP_RATIOS[i]
	if int(pr[0]) < 0:
		_crop_w = float(_w)
		_crop_h = float(_h)
	elif i > 0:
		_crop_w = float(pr[0])
		_crop_h = float(pr[1])
	_sync_opts()


func _swap_marq() -> void:
	var t := _marq_w
	_marq_w = _marq_h
	_marq_h = t
	_sync_opts()


func _swap_crop() -> void:
	var t := _crop_w
	_crop_w = _crop_h
	_crop_h = t
	_sync_opts()


func _opt_color_get(key: String) -> Color:
	match key:
		"shape_fill_col": return _shape_fill_col
		"shape_stroke_col": return _shape_stroke_col
		"text_color": return _text_col
	return Color.BLACK


func _on_opt_color(c: Color, key: String) -> void:
	if _opt_lock:
		return
	match key:
		"shape_fill_col": _shape_fill_col = Color(c.r, c.g, c.b, 1.0)
		"shape_stroke_col": _shape_stroke_col = Color(c.r, c.g, c.b, 1.0)
		"text_color": _text_col = Color(c.r, c.g, c.b, 1.0)


func _opt_color(bar: Control, key: String, tip: String) -> void:
	var cp := ColorPickerButton.new()
	cp.custom_minimum_size = Vector2(34, 22)
	cp.edit_alpha = false
	cp.tooltip_text = tip
	cp.focus_mode = Control.FOCUS_NONE
	cp.color = _opt_color_get(key)
	cp.color_changed.connect(_on_opt_color.bind(key))
	bar.add_child(cp)
	if not _opt_colors.has(key):
		_opt_colors[key] = []
	(_opt_colors[key] as Array).append(cp)


func _opt_grad_preview(bar: Control) -> void:
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(110, 20)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.tooltip_text = "The gradient that will be drawn"
	var tex := GradientTexture1D.new()
	tex.gradient = Gradient.new()
	tex.width = 128
	tr.texture = tex
	bar.add_child(tr)
	_grad_previews.append(tr)


func _refresh_grad_previews() -> void:
	var c0 := _fg
	var c1 := _bg
	if _grad_type == 1:
		c1 = Color(_fg.r, _fg.g, _fg.b, 0.0)
	if _grad_reverse:
		var tmp := c0
		c0 = c1
		c1 = tmp
	for tr in _grad_previews:
		var tex := (tr as TextureRect).texture as GradientTexture1D
		if tex != null and tex.gradient != null:
			tex.gradient.set_color(0, c0)
			tex.gradient.set_color(1, c1)


func _font_list() -> Array[String]:
	if _font_names.is_empty():
		_load_saved_fonts()
		for f in OS.get_system_fonts():
			_system_font_names.append(String(f))
		_system_font_names.sort()
		_rebuild_font_names()
	return _font_names


## Default first, then the fonts you added, then the system fonts.
func _rebuild_font_names() -> void:
	_font_names.clear()
	_font_names.append("Default")
	var mine: Array = _custom_fonts.keys()
	mine.sort()
	for n in mine:
		_font_names.append(String(n))
	for n in _system_font_names:
		if not _custom_fonts.has(n):
			_font_names.append(n)


func _load_saved_fonts() -> void:
	var d := DirAccess.open(FONT_DIR)
	if d == null:
		return
	for f in d.get_files():
		if FONT_EXTS.has(f.get_extension().to_lower()):
			_register_font(FONT_DIR + "/" + f)


## Loads one font file and remembers it by family name. Returns the family, or "" when it is not a usable font.
func _register_font(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 64:
		return ""
	var ff := FontFile.new()
	ff.data = bytes
	var fam := ff.get_font_name().strip_edges()
	if not (ff.has_char(65) or ff.has_char(97) or ff.has_char(48) or fam != ""):
		return ""
	if fam == "":
		fam = path.get_file().get_basename()
	_custom_fonts[fam] = ff
	return fam


## Keeps a long drop-down to a few rows; the rest is reached by scrolling.
func _limit_popup_rows(pm: PopupMenu, rows: int) -> void:
	var font := pm.get_theme_font("font")
	var fs := pm.get_theme_font_size("font_size")
	var row := float(font.get_height(fs) + pm.get_theme_constant("v_separation"))
	var pad := pm.get_theme_stylebox("panel").get_minimum_size().y
	pm.max_size = Vector2i(4096, int(round(row * float(rows) + pad)))


func _refresh_font_pickers() -> void:
	for o in (_opt_pickers.get("text_font", []) as Array):
		var ob := o as OptionButton
		ob.clear()
		for n in _font_names:
			ob.add_item(n)
		ob.select(maxi(0, _text_font_i))


func _import_fonts(paths: PackedStringArray) -> void:
	var names := _font_list()
	var current := names[_text_font_i] if _text_font_i >= 0 and _text_font_i < names.size() else "Default"
	DirAccess.make_dir_recursive_absolute(FONT_DIR)
	var added: Array[String] = []
	var failed := 0
	for src in paths:
		if not FONT_EXTS.has(src.get_extension().to_lower()):
			failed += 1
			continue
		var dst := FONT_DIR + "/" + src.get_file()
		if src != dst and DirAccess.copy_absolute(src, dst) != OK:
			failed += 1
			continue
		var fam := _register_font(dst)
		if fam == "":
			DirAccess.remove_absolute(dst)
			failed += 1
		else:
			added.append(fam)
	if added.is_empty():
		_set_status("No font could be added (%d file%s not readable as a font)." % [failed, "" if failed == 1 else "s"])
		return
	_rebuild_font_names()
	_text_font_i = maxi(0, _font_names.find(added[0] if added.size() > 0 else current))
	_refresh_font_pickers()
	_set_status("Added %d font%s: %s%s" % [added.size(), "" if added.size() == 1 else "s", ", ".join(added), ("  (%d skipped)" % failed) if failed > 0 else ""])


func _ensure_asset_dialog() -> void:
	if _asset_dialog != null:
		return
	_asset_dialog = EditorFileDialog.new()
	_asset_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_asset_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	_asset_dialog.files_selected.connect(_on_asset_files)
	add_child(_asset_dialog)


func _on_asset_files(paths: PackedStringArray) -> void:
	match _asset_mode:
		"fonts":
			_import_fonts(paths)
		"brushes":
			_import_brushes(paths)


func _add_font_pressed() -> void:
	_ensure_asset_dialog()
	_asset_mode = "fonts"
	_asset_dialog.title = "Add fonts"
	_asset_dialog.clear_filters()
	_asset_dialog.add_filter("*.ttf, *.otf, *.ttc, *.woff, *.woff2", "Fonts")
	_asset_dialog.popup_centered_ratio(0.6)


func _style_names() -> Array[String]:
	var out: Array[String] = []
	for w in TEXT_WEIGHTS:
		var nm := String((w as Array)[0])
		out.append(nm)
		out.append("Italic" if nm == "Regular" else nm + " Italic")
	return out


func _opt_text_font(bar: Control) -> void:
	_opt_pick(bar, "text_font", _font_list(), "Font family (Default is the editor font)", _on_text_font)
	var o := (_opt_pickers["text_font"] as Array).back() as OptionButton
	o.custom_minimum_size.x = 150
	o.fit_to_longest_item = false
	o.clip_text = true
	var pm := o.get_popup()
	_limit_popup_rows(pm, FONT_LIST_ROWS)
	pm.about_to_popup.connect(_limit_popup_rows.bind(pm, FONT_LIST_ROWS))
	var plus := Button.new()
	plus.text = "+"
	plus.flat = true
	plus.focus_mode = Control.FOCUS_NONE
	plus.tooltip_text = "Add a font from a file (TTF, OTF, TTC, WOFF, WOFF2). It is kept for next time."
	plus.pressed.connect(_add_font_pressed)
	bar.add_child(plus)


## The Format and Styles buttons in the Type tool's bar; each opens its popup right under the button.
func _opt_text_panel_btn(bar: Control, label: String, tip: String, styles: bool) -> void:
	if _text_panel == null:
		_text_panel = TextPanel.new()
		_text_panel.setup(self)
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	var arrow := EditorInterface.get_editor_theme().get_icon("GuiOptionArrow", "EditorIcons")
	if arrow != null:
		b.icon = arrow
		b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.pressed.connect(func() -> void:
		if styles:
			_text_panel.open_styles(b)
		else:
			_text_panel.open_format(b))
	bar.add_child(b)


func _text_set_bold(on: bool) -> void:
	_text_style_i = (6 if on else 3) * 2 + (_text_style_i % 2)
	_sync_pick("text_style", _text_style_i)


func _text_set_italic(on: bool) -> void:
	_text_style_i = int(_text_style_i / 2) * 2 + (1 if on else 0)
	_sync_pick("text_style", _text_style_i)


func _opt_text_style(bar: Control) -> void:
	_opt_pick(bar, "text_style", _style_names(), "Weight and slant", _on_text_style)
	var o := (_opt_pickers["text_style"] as Array).back() as OptionButton
	o.custom_minimum_size.x = 120
	o.fit_to_longest_item = false
	o.clip_text = true


## The font the Type tool draws with, from the family and style picked in its bar.
func _make_text_font() -> Font:
	var names := _font_list()
	var family := "Default"
	if _text_font_i >= 0 and _text_font_i < names.size():
		family = names[_text_font_i]
	var weight := int((TEXT_WEIGHTS[int(_text_style_i / 2)] as Array)[1])
	var italic := _text_style_i % 2 == 1
	var base: Font = null
	var editor_font := family == "Default" or _custom_fonts.has(family)   # one file: bold and italic are simulated
	if family == "Default":
		base = EditorInterface.get_base_control().get_theme_default_font()
		if base == null:
			base = ThemeDB.fallback_font
	elif _custom_fonts.has(family):
		base = _custom_fonts[family] as Font
	else:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray([family])
		sf.font_weight = weight
		sf.font_italic = italic
		base = sf
	if editor_font and (weight >= 600 or italic):
		var fv := FontVariation.new()
		fv.base_font = base
		if weight >= 600:
			fv.variation_embolden = clampf(float(weight - 500) / 400.0, 0.0, 1.0)
		if italic:
			fv.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(0.2, 1.0), Vector2.ZERO)
		return fv
	return base


## Anti-alias choice for the Type tool, applied to the edge of the finished text.
func _text_shape_alpha(img: Image) -> void:
	if _text_aa == 1 or _text_aa == 4:
		return
	var data := img.get_data()
	for i in range(3, data.size(), 4):
		var a := int(data[i])
		if _text_aa == 0:
			a = 255 if a >= 128 else 0
		elif _text_aa == 2:
			a = clampi(int(round((float(a) - 40.0) * 255.0 / 175.0)), 0, 255)
		elif _text_aa == 3:
			a = mini(255, int(round(float(a) * 1.5)))
		data[i] = a
	img.set_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)


# brush picker (the round preview button in the bar opens this)

func _brush_thumb(px: float, hardness: float) -> Texture2D:
	var scale := maxf(1.0, EditorInterface.get_editor_scale())
	var dim := int(26.0 * scale)
	var img := Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	var half := float(dim) * 0.5
	var rr := clampf(sqrt(maxf(1.0, px)) * 1.5 * scale, 2.0, half - 1.0)
	var edge := rr * (1.0 - clampf(hardness, 0.0, 1.0))
	for y in range(dim):
		for x in range(dim):
			var d := Vector2(float(x) + 0.5, float(y) + 0.5).distance_to(Vector2(half, half))
			if d > rr:
				continue
			var a := 1.0
			if edge > 0.0 and d > rr - edge:
				a = clampf((rr - d) / edge, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.9, 0.92, 0.96, a))
	return ImageTexture.create_from_image(img)


func _opt_brush(bar: Control) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Brush picker: size, hardness and presets"
	b.icon = _brush_btn_icon()
	b.text = str(int(_size))
	b.custom_minimum_size = Vector2(70, 0)
	b.pressed.connect(_show_brush_popup.bind(b))
	bar.add_child(b)
	_brush_btns.append(b)


func _refresh_brush_btns() -> void:
	for bb in _brush_btns:
		var b := bb as Button
		b.icon = _brush_btn_icon()
		b.text = str(int(_size))


func _ensure_brush_popup() -> void:
	if _brush_pop != null:
		return
	_brush_pop = PopupPanel.new()
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(330, 0)
	box.add_theme_constant_override("separation", 6)
	_brush_pop.add_child(box)
	for key in ["size", "hardness"]:
		var spec: Dictionary = OPT_SPECS[key]
		var row := HBoxContainer.new()
		var lab := _small_label(String(spec["label"]))
		lab.custom_minimum_size.x = 70
		row.add_child(lab)
		var sl := HSlider.new()
		sl.min_value = float(spec["lo"])
		sl.max_value = float(spec["hi"])
		sl.step = 1
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value = _opt_get(String(key))
		sl.value_changed.connect(_on_brush_slider.bind(String(key)))
		row.add_child(sl)
		var sp := SpinBox.new()
		sp.min_value = float(spec["lo"])
		sp.max_value = float(spec["hi"])
		sp.step = 1
		sp.suffix = String(spec["suffix"])
		sp.custom_minimum_size.x = 90
		sp.value = _opt_get(String(key))
		sp.value_changed.connect(_on_brush_slider.bind(String(key)))
		row.add_child(sp)
		box.add_child(row)
		_brush_sliders[String(key)] = sl
		_brush_spins[String(key)] = sp
	var search := LineEdit.new()
	search.placeholder_text = "Search Brushes"
	search.clear_button_enabled = true
	search.text_changed.connect(_on_brush_search)
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var search_row := HBoxContainer.new()
	box.add_child(search_row)
	search_row.add_child(search)
	var plus := Button.new()
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	plus.tooltip_text = "Add brushes from image files (PNG, JPG, WebP, BMP, TGA) or Photoshop .abr files. They are kept for next time."
	plus.pressed.connect(_add_brush_pressed)
	search_row.add_child(plus)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 230)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inner)
	_brush_head = Label.new()
	_brush_head.text = "General  %d" % BRUSH_PRESETS.size()
	inner.add_child(_brush_head)
	var grid := GridContainer.new()
	grid.columns = 4
	inner.add_child(grid)
	for i in BRUSH_PRESETS.size():
		var pr: Array = BRUSH_PRESETS[i]
		var pb := Button.new()
		pb.icon = _brush_thumb(float(pr[0]), float(pr[1]))
		pb.text = str(int(pr[0]))
		pb.focus_mode = Control.FOCUS_NONE
		pb.tooltip_text = "%s %d" % ["Hard Round" if float(pr[1]) >= 0.99 else "Soft Round", int(pr[0])]
		pb.pressed.connect(_pick_brush_preset.bind(i))
		grid.add_child(pb)
		_brush_preset_btns.append(pb)
	_brush_tip_head = Label.new()
	inner.add_child(_brush_tip_head)
	_brush_tip_grid = GridContainer.new()
	_brush_tip_grid.columns = 4
	inner.add_child(_brush_tip_grid)
	_load_saved_brushes()
	_rebuild_tip_grid()
	add_child(_brush_pop)


func _show_brush_popup(anchor: Button) -> void:
	_ensure_brush_popup()
	_sync_opts()
	var pos := Vector2i(anchor.get_screen_position()) + Vector2i(0, int(anchor.size.y))
	_brush_pop.popup(Rect2i(pos, Vector2i(350, 380)))


func _on_brush_slider(v: float, key: String) -> void:
	_opt_set(key, v)
	_sync_opts()


func _pick_brush_preset(i: int) -> void:
	_tip = -1
	var pr: Array = BRUSH_PRESETS[i]
	_opt_set("size", float(pr[0]))
	_opt_set("hardness", float(pr[1]) * 100.0)
	_sync_opts()


# --- imported brush tips -----------------------------------------------------------------------

func _load_saved_brushes() -> void:
	if _tips_loaded:
		return
	_tips_loaded = true
	var d := DirAccess.open(BRUSH_DIR)
	if d == null:
		return
	var files := Array(d.get_files())
	files.sort()
	for f in files:
		if String(f).get_extension().to_lower() == "png":
			var img := Image.load_from_file(BRUSH_DIR + "/" + String(f))
			if img != null and not img.is_empty():
				_add_tip(img, String(f).get_basename(), false)


## Adds a tip made from an image. Returns its index, or -1 when the image has no visible shape.
func _add_tip(src: Image, tip_name: String, save: bool) -> int:
	var tip := BrushTips.tip_from_image(src)
	if tip == null:
		return -1
	var base := tip_name.strip_edges()
	if base == "":
		base = "Brush"
	var uniq := base
	var n := 2
	while _tip_name_used(uniq):
		uniq = "%s %d" % [base, n]
		n += 1
	var file := uniq.validate_filename() + ".png"
	if save:
		DirAccess.make_dir_recursive_absolute(BRUSH_DIR)
		tip.save_png(BRUSH_DIR + "/" + file)
	_brush_tips.append({"name": uniq, "file": file, "img": tip, "thumb": _tip_thumb(tip)})
	return _brush_tips.size() - 1


func _tip_name_used(n: String) -> bool:
	for t in _brush_tips:
		if String((t as Dictionary)["name"]) == n:
			return true
	return false


func _tip_thumb(tip: Image) -> Texture2D:
	var scale := maxf(1.0, EditorInterface.get_editor_scale())
	var dim := int(26.0 * scale)
	var m := maxi(tip.get_width(), tip.get_height())
	var k := float(dim - 2) / float(m)
	var t := tip.duplicate() as Image
	t.resize(maxi(1, int(round(float(tip.get_width()) * k))), maxi(1, int(round(float(tip.get_height()) * k))), Image.INTERPOLATE_LANCZOS)
	var out := Image.create(dim, dim, false, Image.FORMAT_RGBA8)
	var col := Color(0.9, 0.92, 0.96)
	var ox := (dim - t.get_width()) / 2
	var oy := (dim - t.get_height()) / 2
	for y in range(t.get_height()):
		for x in range(t.get_width()):
			out.set_pixel(ox + x, oy + y, Color(col.r, col.g, col.b, t.get_pixel(x, y).a))
	return ImageTexture.create_from_image(out)


func _brush_btn_icon() -> Texture2D:
	if _tip >= 0 and _tip < _brush_tips.size():
		return (_brush_tips[_tip] as Dictionary)["thumb"] as Texture2D
	return _brush_thumb(_size, _hardness)


func _rebuild_tip_grid() -> void:
	if _brush_tip_grid == null:
		return
	for c in _brush_tip_grid.get_children():
		_brush_tip_grid.remove_child(c)
		c.queue_free()
	_brush_tip_btns.clear()
	_brush_tip_head.text = "Imported  %d" % _brush_tips.size()
	_brush_tip_head.visible = not _brush_tips.is_empty()
	for i in range(_brush_tips.size()):
		var t: Dictionary = _brush_tips[i]
		var pb := Button.new()
		pb.icon = t["thumb"] as Texture2D
		pb.focus_mode = Control.FOCUS_NONE
		pb.tooltip_text = "%s  (right-click to remove)" % String(t["name"])
		pb.pressed.connect(_pick_brush_tip.bind(i))
		pb.gui_input.connect(_on_tip_btn_input.bind(i))
		_brush_tip_grid.add_child(pb)
		_brush_tip_btns.append(pb)


func _pick_brush_tip(i: int) -> void:
	_tip = i
	_tip_cache_key = ""
	_refresh_brush_btns()
	_sync_opts()


func _on_tip_btn_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
		_remove_tip(i)


func _remove_tip(i: int) -> void:
	if i < 0 or i >= _brush_tips.size():
		return
	DirAccess.remove_absolute(BRUSH_DIR + "/" + String((_brush_tips[i] as Dictionary)["file"]))
	_brush_tips.remove_at(i)
	if _tip == i:
		_tip = -1
	elif _tip > i:
		_tip -= 1
	_tip_cache_key = ""
	_rebuild_tip_grid()
	_refresh_brush_btns()


func _add_brush_pressed() -> void:
	_ensure_asset_dialog()
	_asset_mode = "brushes"
	_asset_dialog.title = "Add brushes"
	_asset_dialog.clear_filters()
	_asset_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga, *.abr", "Brush images and Photoshop brushes")
	_asset_dialog.popup_centered_ratio(0.6)


func _import_brushes(paths: PackedStringArray) -> void:
	_load_saved_brushes()
	var added := 0
	var first := -1
	var failed := 0
	for path in paths:
		var base := path.get_file().get_basename()
		var ext := path.get_extension().to_lower()
		if ext == "abr":
			var tips := BrushTips.read_abr(path)
			if tips.is_empty():
				failed += 1
			var k := 1
			for img in tips:
				if k > 200:
					break
				var idx := _add_tip(img as Image, "%s %d" % [base, k], true)
				k += 1
				if idx >= 0:
					added += 1
					if first < 0:
						first = idx
		else:
			var img2 := Image.load_from_file(path)
			var idx2 := _add_tip(img2, base, true) if img2 != null else -1
			if idx2 >= 0:
				added += 1
				if first < 0:
					first = idx2
			else:
				failed += 1
	if added == 0:
		_set_status("No brush could be added from %d file%s. Use an image with a clear shape, or a Photoshop .abr (version 6 or newer) with sampled brushes." % [failed, "" if failed == 1 else "s"])
		return
	_rebuild_tip_grid()
	_pick_brush_tip(first)
	_set_status("Added %d brush%s%s" % [added, "" if added == 1 else "es", ("  (%d file%s had none)" % [failed, "" if failed == 1 else "s"]) if failed > 0 else ""])


## The current brush tip scaled so its longest side is the brush size: {w, h, a} with a = 0..1 per pixel.
func _tip_scaled() -> Dictionary:
	var sz := maxi(1, int(round(_size)))
	var key := "%d:%d" % [_tip, sz]
	if key == _tip_cache_key:
		return _tip_cache
	var src: Image = (_brush_tips[_tip] as Dictionary)["img"]
	var m := maxi(src.get_width(), src.get_height())
	var sw := maxi(1, int(round(float(src.get_width()) * float(sz) / float(m))))
	var sh := maxi(1, int(round(float(src.get_height()) * float(sz) / float(m))))
	var t := src.duplicate() as Image
	if sw != t.get_width() or sh != t.get_height():
		t.resize(sw, sh, Image.INTERPOLATE_LANCZOS)
	var data := t.get_data()
	var a := PackedFloat32Array()
	a.resize(sw * sh)
	for i in range(sw * sh):
		a[i] = float(data[i * 4 + 3]) / 255.0
	_tip_cache = {"w": sw, "h": sh, "a": a}
	_tip_cache_key = key
	return _tip_cache


func _on_brush_search(text: String) -> void:
	var q := text.strip_edges().to_lower()
	var shown := 0
	for pb in _brush_preset_btns:
		var b := pb as Button
		var hit := q == "" or b.tooltip_text.to_lower().contains(q) or b.text.contains(q)
		b.visible = hit
		if hit:
			shown += 1
	_brush_head.visible = shown > 0
	var tips_shown := 0
	for tb in _brush_tip_btns:
		var b2 := tb as Button
		var hit2 := q == "" or b2.tooltip_text.to_lower().contains(q)
		b2.visible = hit2
		if hit2:
			tips_shown += 1
	_brush_tip_head.visible = tips_shown > 0


# helpers for sampling and syncing

func _sync_pick(key: String, idx: int) -> void:
	for o in (_opt_pickers.get(key, []) as Array):
		(o as OptionButton).select(maxi(0, idx))


func _sync_check(key: String, on: bool) -> void:
	for c in (_opt_checks.get(key, []) as Array):
		(c as CheckBox).set_pressed_no_signal(on)


func _sync_btn_sets(sets: Array, idx: int) -> void:
	for st in sets:
		var arr := st as Array
		for j in arr.size():
			(arr[j] as Button).set_pressed_no_signal(j == idx)


## The picture a tool samples from: 1 = the active layer and the ones under it, 2 = every layer.
func _sample_image(mode: int) -> Image:
	var out := _blank(Color(0, 0, 0, 0))
	for i in _layers.size():
		if mode == 1 and i > _active:
			break
		_composite_onto(out, _layers[i])
	return out


func _snapshot_layers() -> void:
	for layer in _layers:
		var l: Dictionary = layer
		l["snap"] = (l["image"] as Image).duplicate()


func _history_image() -> Image:
	if _active < 0 or _active >= _layers.size() or _editing_mask():
		return null
	var layer: Dictionary = _layers[_active]
	var s: Variant = layer.get("snap")
	if s is Image and (s as Image).get_size() == (layer["image"] as Image).get_size():
		return s as Image
	return null


func _hist_available() -> bool:
	if _history_image() == null:
		_set_status("History Brush: this layer has no saved state to paint back from.")
		return false
	return true


static func _color_dist2(a: Color, b: Color) -> float:
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	var da := a.a - b.a
	return dr * dr + dg * dg + db * db + da * da


## Spot Healing: picks where to copy from on its own, by comparing the ring of pixels around the
## spot with rings at nearby places and taking the one that matches best.
func _spot_prepare(p: Vector2) -> void:
	var layer: Dictionary = _layers[_active]
	var src: Image = _sample_image(2) if _sample_all else _target(layer)
	var r := maxf(4.0, _size * 0.5)
	var ring := r * 1.3
	var mult := PackedFloat32Array()
	if _spot_type == 2:
		mult = PackedFloat32Array([1.2, 1.8])
	elif _spot_type == 1:
		mult = PackedFloat32Array([1.2, 1.8, 2.6])
	else:
		mult = PackedFloat32Array([1.2, 1.8, 2.6, 3.6])
	var best := Vector2(_size, 0.0)
	var best_cost := INF
	for m in mult:
		for k in range(8):
			var ang := float(k) * TAU / 8.0
			var off := Vector2(cos(ang), sin(ang)) * (_size * m)
			var sp := p + off
			if sp.x < r or sp.y < r or sp.x >= float(_w) - r or sp.y >= float(_h) - r:
				continue
			var cost := 0.0
			var n := 0
			for j in range(16):
				var a2 := float(j) * TAU / 16.0
				var qd := p + Vector2(cos(a2), sin(a2)) * ring
				var qs := qd + off
				var dx := int(qd.x)
				var dy := int(qd.y)
				var sx := int(qs.x)
				var sy := int(qs.y)
				if dx < 0 or dy < 0 or dx >= _w or dy >= _h or sx < 0 or sy < 0 or sx >= _w or sy >= _h:
					continue
				cost += _color_dist2(src.get_pixel(dx, dy), src.get_pixel(sx, sy))
				n += 1
			if n < 4:
				continue
			cost = cost / float(n) + m * 0.0005
			if cost < best_cost:
				best_cost = cost
				best = off
	_clone_off = Vector2i(int(round(best.x)), int(round(best.y)))
	_clone_locked = true


## Soft-edged lasso mask: drawn at twice the size and scaled down, then feathered if asked.
func _lasso_mask(pts: PackedVector2Array) -> Image:
	var m: Image
	if _sel_aa and _w * _h <= 6000000:
		var big := PackedVector2Array()
		for q in pts:
			big.append(q * 2.0)
		m = Select.polygon(big, _w * 2, _h * 2)
		m.resize(_w, _h, Image.INTERPOLATE_BILINEAR)
	else:
		m = Select.polygon(pts, _w, _h)
	if _feather_px > 0.0:
		m = Select.feather(m, _feather_px * 0.5)
	return m


## Select Subject by colour: whatever is not like the box's edge colour and not joined to the edge.
func _subject_mask(r: Rect2i) -> Image:
	var rr := r.intersection(Rect2i(0, 0, _w, _h))
	var out := PackedByteArray()
	out.resize(_w * _h)
	if rr.size.x < 3 or rr.size.y < 3 or _active < 0 or _active >= _layers.size():
		return Image.create_from_data(_w, _h, false, Image.FORMAT_L8, out)
	var src: Image
	if _sample_all:
		src = _sample_image(2)
	else:
		src = (_layers[_active]["image"] as Image).duplicate() as Image
	if src.get_format() != Image.FORMAT_RGBA8:
		src.convert(Image.FORMAT_RGBA8)
	var data := src.get_data()
	var rw := rr.size.x
	var rh := rr.size.y
	var border := PackedInt32Array()
	for x in range(rw):
		border.append(x)
		border.append((rh - 1) * rw + x)
	for y in range(1, rh - 1):
		border.append(y * rw)
		border.append(y * rw + rw - 1)
	var sum := Vector3.ZERO
	var cnt := 0
	for bi in border:
		var k := (((rr.position.y + bi / rw) * _w) + rr.position.x + bi % rw) * 4
		if data[k + 3] < 25:
			continue
		sum += Vector3(float(data[k]), float(data[k + 1]), float(data[k + 2]))
		cnt += 1
	var mean := sum / float(maxi(1, cnt))
	var spread := 0.0
	for bi in border:
		var k := (((rr.position.y + bi / rw) * _w) + rr.position.x + bi % rw) * 4
		if data[k + 3] < 25:
			continue
		spread += Vector3(float(data[k]), float(data[k + 1]), float(data[k + 2])).distance_to(mean)
	spread = spread / float(maxi(1, cnt))
	var tol := clampf(spread * 2.0 + 18.0, 30.0, 120.0)
	# background = pixels like the edge colour that connect to the edge
	var bg := PackedByteArray()
	bg.resize(rw * rh)
	var stack := PackedInt32Array()
	for bi in border:
		if bg[bi] == 0 and _bg_like(data, rr, rw, bi, mean, tol):
			bg[bi] = 1
			stack.append(bi)
	while not stack.is_empty():
		var cur: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var cx := cur % rw
		var cy := cur / rw
		for nb in [Vector2i(cx - 1, cy), Vector2i(cx + 1, cy), Vector2i(cx, cy - 1), Vector2i(cx, cy + 1)]:
			var nv: Vector2i = nb
			if nv.x < 0 or nv.y < 0 or nv.x >= rw or nv.y >= rh:
				continue
			var ni := nv.y * rw + nv.x
			if bg[ni] == 0 and _bg_like(data, rr, rw, ni, mean, tol):
				bg[ni] = 1
				stack.append(ni)
	# keep only the biggest connected piece of what is left
	var label := PackedInt32Array()
	label.resize(rw * rh)
	var best_label := 0
	var best_size := 0
	var next_label := 1
	for start in range(rw * rh):
		if bg[start] != 0 or label[start] != 0:
			continue
		var comp_size := 0
		label[start] = next_label
		stack.append(start)
		while not stack.is_empty():
			var cur2: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			comp_size += 1
			var cx2 := cur2 % rw
			var cy2 := cur2 / rw
			for nb2 in [Vector2i(cx2 - 1, cy2), Vector2i(cx2 + 1, cy2), Vector2i(cx2, cy2 - 1), Vector2i(cx2, cy2 + 1)]:
				var nv2: Vector2i = nb2
				if nv2.x < 0 or nv2.y < 0 or nv2.x >= rw or nv2.y >= rh:
					continue
				var ni2 := nv2.y * rw + nv2.x
				if bg[ni2] == 0 and label[ni2] == 0:
					label[ni2] = next_label
					stack.append(ni2)
		if comp_size > best_size:
			best_size = comp_size
			best_label = next_label
		next_label += 1
	if best_label > 0:
		for i in range(rw * rh):
			if label[i] == best_label:
				out[(rr.position.y + i / rw) * _w + rr.position.x + i % rw] = 255
	return Image.create_from_data(_w, _h, false, Image.FORMAT_L8, out)


func _bg_like(data: PackedByteArray, rr: Rect2i, rw: int, local: int, mean: Vector3, tol: float) -> bool:
	var k := (((rr.position.y + local / rw) * _w) + rr.position.x + local % rw) * 4
	if data[k + 3] < 25:
		return true
	return Vector3(float(data[k]), float(data[k + 1]), float(data[k + 2])).distance_to(mean) <= tol


func _select_subject_button() -> void:
	var r := _sel if _has_sel else Rect2i(0, 0, _w, _h)
	_set_status("Finding the subject...")
	var m := _subject_mask(r)
	if Select.bounds(m).size.x > 0:
		_apply_selection(m, "replace")
		_set_status("Subject selected")
	else:
		_set_status("Couldn't find a subject. Try Object Selection and drag a box around it.")


# path selection

func _pathsel_press(p: Vector2) -> void:
	_pathsel_i = -1
	var best := 10.0 / maxf(0.01, _zoom)
	for i in _path_pts.size():
		var d := p.distance_to(_path_pts[i])
		if d <= best:
			best = d
			_pathsel_i = i
	if _pathsel_i >= 0:
		_drag = "pathsel"
		_drag_start = p
	elif _path_pts.size() >= 3 and Geometry2D.is_point_in_polygon(p, PackedVector2Array(_path_pts)):
		_pathsel_i = -2
		_path_base = PackedVector2Array(_path_pts)
		_drag = "pathsel"
		_drag_start = p
	else:
		_set_status("Click a path point to move it, or inside a closed path to move all of it.")


func _pathsel_move(dp: Vector2) -> void:
	if _pathsel_i >= 0 and _pathsel_i < _path_pts.size():
		_path_pts[_pathsel_i] = dp
	elif _pathsel_i == -2 and _path_base.size() == _path_pts.size():
		var delta := dp - _drag_start
		for i in _path_pts.size():
			_path_pts[i] = _path_base[i] + delta


# pen: shape mode

func _pen_finish() -> void:
	if _pen_mode == 1 and _path_pts.size() >= 3:
		_path_closed = true
		_path_fill()
		_path_pts.clear()
		_path_closed = false
		_overlay.queue_redraw()


# rectangle tool

func _rrect_dist(p: Vector2, r: Rect2, rad: float) -> float:
	var c := r.position + r.size * 0.5
	var q := (p - c).abs() - (r.size * 0.5 - Vector2(rad, rad))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - rad


func _make_shape(r: Rect2i) -> void:
	if r.size.x < 1 or r.size.y < 1:
		return
	if _shape_mode == 1:
		var rf := Rect2(r)
		_path_pts.clear()
		_path_pts.append(rf.position)
		_path_pts.append(Vector2(rf.end.x, rf.position.y))
		_path_pts.append(rf.end)
		_path_pts.append(Vector2(rf.position.x, rf.end.y))
		_path_closed = true
		_overlay.queue_redraw()
		_set_status("Rectangle path made. Use the Path menu to fill, stroke or select it.")
		return
	if _active < 0 or _active >= _layers.size():
		return
	var layer: Dictionary = _layers[_active]
	if not bool(layer["visible"]):
		_set_status("The active layer is hidden. Turn it on to edit it.")
		return
	_push_undo()
	var img := _target(layer)
	var pixels := _shape_mode == 2
	var fill_on := true if pixels else _shape_fill_on
	var fc: Color = _fg if pixels else _shape_fill_col
	var sc: Color = _shape_stroke_col
	var sw := 0.0 if pixels else _shape_stroke_w
	if _editing_mask():
		var fl := fc.get_luminance()
		fc = Color(fl, fl, fl)
		var sl := sc.get_luminance()
		sc = Color(sl, sl, sl)
	var rect := Rect2(r)
	var rad := minf(_shape_radius, minf(rect.size.x, rect.size.y) * 0.5)
	var area := _edit_rect().intersection(r)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var d := _rrect_dist(Vector2(float(x) + 0.5, float(y) + 0.5), rect, rad)
			var inside := clampf(0.5 - d, 0.0, 1.0)
			if inside <= 0.0:
				continue
			var px := img.get_pixel(x, y)
			if fill_on:
				px = _over(px, Color(fc.r, fc.g, fc.b, inside))
			if sw > 0.0:
				var band := inside * clampf(d + sw + 0.5, 0.0, 1.0)
				if band > 0.0:
					px = _over(px, Color(sc.r, sc.g, sc.b, band))
			img.set_pixel(x, y, px)
	_clip_sel()
	_layer_changed()
