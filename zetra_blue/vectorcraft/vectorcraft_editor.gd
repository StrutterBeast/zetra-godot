@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## VectorCraft: a vector drawing editor in the Zetra Blue tab (the idea behind Illustrator, written from scratch).
##
## Layout: menu bar > document tabs > [ toolbox | canvas | Properties / Layers / Libraries ] > hint bar > status bar.
## The drawing engine lives in vectorcraft/ (vc_math, vc_doc, vc_geo, vc_render, vc_svg), the canvas and tools in
## vc_canvas.gd, the right-hand panels in vc_panels.gd and the object commands in vc_cmds.gd.
##
## Project files are .vectorcraft (JSON, format 2). Format 1 files from earlier versions open as before.

const M := preload("res://addons/zetra_blue/vectorcraft/vc_math.gd")
const D := preload("res://addons/zetra_blue/vectorcraft/vc_doc.gd")
const G := preload("res://addons/zetra_blue/vectorcraft/vc_geo.gd")
const R := preload("res://addons/zetra_blue/vectorcraft/vc_render.gd")
const S := preload("res://addons/zetra_blue/vectorcraft/vc_svg.gd")
const I := preload("res://addons/zetra_blue/vectorcraft/vc_icons.gd")
const W := preload("res://addons/zetra_blue/vectorcraft/vc_widgets.gd")
const Cmds := preload("res://addons/zetra_blue/vectorcraft/vc_cmds.gd")
const Canvas := preload("res://addons/zetra_blue/vectorcraft/vc_canvas.gd")
const Panels := preload("res://addons/zetra_blue/vectorcraft/vc_panels.gd")

const DEFAULT_PATH := "res://craft/untitled.vectorcraft"
const UNDO_LIMIT := 60
const RECENT_FILE := "user://zetra_vectorcraft.cfg"
const MAX_RECENT := 8

## id, icon, tooltip, key (with Shift as a +), cursor
const TOOL_DEFS: Array = [
	["select", "select", "Selection (V)", KEY_V, false],
	["direct", "direct", "Direct Selection (A)", KEY_A, false],
	["lasso", "lasso", "Lasso (Q)", KEY_Q, false],
	["rect", "rect", "Rectangle (M)", KEY_M, false],
	["ellipse", "ellipse", "Ellipse (L)", KEY_L, false],
	["polygon", "polygon", "Polygon", 0, false],
	["star", "star", "Star", 0, false],
	["line", "line", "Line Segment (\\)", KEY_BACKSLASH, false],
	["pen", "pen", "Pen (P)", KEY_P, false],
	["addpt", "addpt", "Add Anchor Point (+)", KEY_EQUAL, false],
	["delpt", "delpt", "Delete Anchor Point (-)", KEY_MINUS, false],
	["convert", "convert", "Anchor Point / Convert (Shift+C)", KEY_C, true],
	["pencil", "pencil", "Pencil (N)", KEY_N, false],
	["brush", "brush", "Paintbrush (B)", KEY_B, false],
	["blob", "blob", "Blob Brush (Shift+B)", KEY_B, true],
	["eraser", "eraser", "Eraser (Shift+E)", KEY_E, true],
	["scissors", "scissors", "Scissors (C)", KEY_C, false],
	["rotate", "rotate", "Rotate (R)", KEY_R, false],
	["scale", "scale", "Scale (S)", KEY_S, false],
	["reflect", "reflect", "Reflect (O)", KEY_O, false],
	["type", "type", "Type (T)", KEY_T, false],
	["dim", "dim", "Dimension (Shift+D)", KEY_D, true],
	["gradient", "gradient", "Gradient (G)", KEY_G, false],
	["mesh", "mesh", "Gradient Mesh (U)", KEY_U, false],
	["eyedrop", "eyedrop", "Eyedropper (I)", KEY_I, false],
	["blend", "blend", "Blend (W)", KEY_W, false],
	["persp", "persp", "Perspective Grid (Shift+P)", KEY_P, true],
	["pselect", "pselect", "Perspective Selection (Shift+V)", KEY_V, true],
	["builder", "shapebuilder", "Shape Builder (Shift+M)", KEY_M, true],
	["artboard", "artboard", "Artboard (Shift+O)", KEY_O, true],
	["zoom", "zoom", "Zoom (Z)", KEY_Z, false],
	["hand", "hand", "Hand (H)", KEY_H, false],
	["rview", "rview", "Rotate View (Shift+H)", KEY_H, true],
]

const TOOL_NAMES := {
	"select": "Selection", "direct": "Direct Selection", "lasso": "Lasso", "rect": "Rectangle", "ellipse": "Ellipse", "polygon": "Polygon",
	"star": "Star", "line": "Line Segment", "pen": "Pen", "addpt": "Add Anchor Point", "delpt": "Delete Anchor Point", "convert": "Anchor Point",
	"pencil": "Pencil", "brush": "Paintbrush", "blob": "Blob Brush", "eraser": "Eraser", "scissors": "Scissors", "rotate": "Rotate", "scale": "Scale",
	"reflect": "Reflect", "type": "Type", "dim": "Dimension", "gradient": "Gradient", "mesh": "Gradient Mesh", "eyedrop": "Eyedropper", "blend": "Blend",
	"persp": "Perspective Grid", "pselect": "Perspective Selection", "builder": "Shape Builder", "artboard": "Artboard", "zoom": "Zoom", "hand": "Hand",
	"rview": "Rotate View",
}

const TOOL_HINTS := {
	"select": "Click the object to select  |  Shift+Click to select multiple objects  |  Alt+Drag the object to duplicate",
	"direct": "Click an anchor or path segment to select it  |  Drag to move  |  Shift+Click to add  |  Alt+Click an anchor to switch corner / smooth",
	"lasso": "Drag a loop around the objects to select them  |  Shift adds to the selection",
	"rect": "Drag to draw a rectangle  |  Shift for a square  |  Alt to draw from the centre  |  Click for exact size",
	"ellipse": "Drag to draw an ellipse  |  Shift for a circle  |  Alt to draw from the centre  |  Click for exact size",
	"polygon": "Drag from the centre  |  Up / Down arrows change the number of sides  |  Click for exact values",
	"star": "Drag from the centre  |  Up / Down arrows change the number of points  |  Click for exact values",
	"line": "Drag to draw a line  |  Shift snaps to 45 degrees",
	"pen": "Click to add a corner point  |  Drag to make a curve  |  Click the first point to close  |  Enter or right click to finish  |  Esc cancels",
	"addpt": "Click a path segment to add an anchor point",
	"delpt": "Click an anchor point to remove it",
	"convert": "Click an anchor to switch corner / smooth  |  Drag from an anchor to pull out handles",
	"pencil": "Drag to draw a freehand path  |  Release near the start to close it",
	"brush": "Drag to paint a smooth brush stroke",
	"blob": "Drag to paint a filled shape  |  Painting over a shape with the same fill merges into it",
	"eraser": "Drag across objects to erase parts of them",
	"scissors": "Click on a path to cut it there",
	"rotate": "Drag to rotate around the centre  |  Alt+Click sets a new origin  |  Shift snaps to 15 degrees  |  Alt+Drag copies",
	"scale": "Drag to scale around the centre  |  Alt+Click sets a new origin  |  Shift keeps proportions",
	"reflect": "Drag to set the mirror axis through the origin  |  Alt+Click sets a new origin  |  Alt+Drag copies",
	"type": "Click to type text  |  Click on text to edit it  |  Esc finishes",
	"dim": "Drag out from a highlighted edge, or click two points, then click to place",
	"gradient": "Drag over the selected object to set the gradient direction  |  Drag the handles to adjust",
	"mesh": "Click a shape to turn it into a gradient mesh  |  Click a mesh point to select it, drag to move  |  Shift+Click paints it",
	"eyedrop": "Click an object to copy its fill and stroke to the selection  |  Alt+Click applies the current style",
	"blend": "Click the first object, then the second object to blend them",
	"persp": "Drag the handles to shape the perspective grid  |  Click the cube to choose the active plane",
	"pselect": "Drag to move in perspective  |  Alt+Drag to copy  |  Drag a handle to scale in perspective",
	"builder": "Drag across the regions to merge them  |  Alt+Drag to delete regions",
	"artboard": "Drag an artboard to move it  |  Drag its edges to resize  |  Drag on empty space to create one  |  Delete removes it",
	"zoom": "Click to zoom in  |  Alt+Click to zoom out  |  Drag to zoom to an area",
	"hand": "Drag to pan  |  Hold Space to pan with any tool",
	"rview": "Drag to rotate the view  |  Shift snaps to 15 degrees  |  Reset in the status bar",
}

# --- document state ------------------------------------------------------------------------------

var doc: Dictionary = {}
var idx: Dictionary = {}
var sel: Array = []
var asel: Dictionary = {}
var active_layer := 0
var isolate := -1
var path := ""
var dirty := false
var undo_stack: Array = []
var redo_stack: Array = []
var rev := 0

# --- view and settings ---------------------------------------------------------------------------------

var zoom := 1.0
var pan := Vector2(60, 60)
var vrot := 0.0
var tool := "select"
var show_rulers := false
var show_grid := false
var show_guides := true
var lock_guides := false
var snap_point := true
var snap_grid := false
var snap_guides := true
var show_bbox := true
var outline_mode := false
var scale_strokes := false
var key_inc := 1.0
var grid_size := 10.0
var edit_artboards := false
var persp_snap := false
var fill_style: Dictionary = D.solid("#4f8cff")
var stroke_style: Dictionary = D.stroke_def("#10131a", 1.0)
var last_fx: Dictionary = {}
var opt := {"sides": 6, "star_points": 5, "star_ratio": 0.5, "corner_r": 12.0, "brush_w": 6.0, "blob_w": 24.0, "eraser_w": 18.0,
	"pencil_tol": 2.5, "mesh_rows": 4, "mesh_cols": 4, "blend_steps": 10, "dim_kind": "linear", "dim_orient": "aligned",
	"gradient_kind": "lin", "text_size": 32.0, "text_font": "default", "align_to": "selection", "repeat_n": 8}

# --- tabs and files ---------------------------------------------------------------------------------------

var tabs: Array = []
var cur := -1
var recent: Array[String] = []
var images: Dictionary = {}
var clipboard: Array = []
var libs := {"swatches": [], "gradients": [], "strokes": []}
var _dialog_mode := ""
var _confirm_action := Callable()
var _panels_dirty := false

# --- ui ----------------------------------------------------------------------------------------------------

var canvas: Control
var panels: RefCounted
var _menu_items: Array = []
var _recent_menu: PopupMenu
var _tool_buttons: Dictionary = {}
var _tab_row: HBoxContainer
var _tab_buttons: Array = []
var _status_left: Label
var _hint: Label
var _zoom_spin: SpinBox
var _rot_spin: SpinBox
var _artboard_opt: OptionButton
var _coords: Label
var _tool_label: Label
var _perf: Label
var _toolbox: Control
var _right: Control
var _right_tabs: Array = []
var _right_pages: Array = []
var _fill_chip: W.Chip
var _stroke_chip: W.Chip
var _file_dialog: EditorFileDialog
var _info: AcceptDialog
var _confirm: ConfirmationDialog
var _new_dialog: ConfirmationDialog
var _new_fields: Dictionary = {}
var _setup_dialog: ConfirmationDialog
var _setup_fields: Dictionary = {}
var _menu_check_state: Dictionary = {}
var _last_frame_ms := 0.0
var _window_nodes: Dictionary = {}


func _get_id() -> String:
	return "vectorcraft"


func _get_title() -> String:
	return "VectorCraft"


func _get_icon_name() -> String:
	return "Curve2D"


func _register() -> void:
	_load_settings()
	_init_theme_bits()
	_build_ui()
	new_document(800.0, 600.0, "pt", "Untitled-1")
	set_tool("select")


func _open(_extra = null) -> void:
	if canvas != null:
		canvas.queue_redraw()
		_open_later()


func _open_later() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_fit_if_needed()
	if panels != null:
		panels.refresh_all()
	refresh_chips()


func _save_changes() -> void:
	_save_settings()


func _fit_if_needed() -> void:
	if canvas != null and canvas.size.x > 50.0 and bool(_tab_meta().get("fit_pending", false)):
		_tab_meta()["fit_pending"] = false
		fit_artboard()


func _tab_meta() -> Dictionary:
	if cur < 0 or cur >= tabs.size():
		return {}
	return tabs[cur]


# --- theme helpers -------------------------------------------------------------------------------------------------

func _ed_color(color_name: String, fallback: Color) -> Color:
	var t := EditorInterface.get_editor_theme()
	if t != null and t.has_color(color_name, "Editor"):
		return t.get_color(color_name, "Editor")
	return fallback


func _init_theme_bits() -> void:
	var t := EditorInterface.get_editor_theme()
	I.accent = _ed_color("accent_color", Color(0.30, 0.55, 0.95))
	if t != null and t.has_color("font_color", "Editor"):
		I.icon_color = t.get_color("font_color", "Editor")
	I.panel_bg = _ed_color("dark_color_2", Color(0.2, 0.22, 0.26))
	if t != null:
		if t.has_font("main", "EditorFonts"):
			G.font_main = t.get_font("main", "EditorFonts")
		if t.has_font("source", "EditorFonts"):
			G.font_code = t.get_font("source", "EditorFonts")


func pasteboard_color() -> Color:
	return _ed_color("dark_color_2", Color(0.17, 0.18, 0.2)).darkened(0.15)


# --- settings and recent files --------------------------------------------------------------------------------------------

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(RECENT_FILE) != OK:
		return
	for p in cf.get_value("recent", "files", []):
		recent.append(String(p))
	show_rulers = bool(cf.get_value("view", "rulers", false))
	snap_point = bool(cf.get_value("view", "snap_point", true))
	snap_grid = bool(cf.get_value("view", "snap_grid", false))
	key_inc = float(cf.get_value("prefs", "key_inc", 1.0))
	scale_strokes = bool(cf.get_value("prefs", "scale_strokes", false))
	libs = cf.get_value("libs", "data", libs)


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("recent", "files", recent)
	cf.set_value("view", "rulers", show_rulers)
	cf.set_value("view", "snap_point", snap_point)
	cf.set_value("view", "snap_grid", snap_grid)
	cf.set_value("prefs", "key_inc", key_inc)
	cf.set_value("prefs", "scale_strokes", scale_strokes)
	cf.set_value("libs", "data", libs)
	cf.save(RECENT_FILE)


func _add_recent(p: String) -> void:
	recent.erase(p)
	recent.push_front(p)
	while recent.size() > MAX_RECENT:
		recent.pop_back()
	_save_settings()


# --- UI build ----------------------------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var menu_panel := PanelContainer.new()
	add_child(menu_panel)
	var menu_row := HBoxContainer.new()
	menu_panel.add_child(menu_row)
	_build_menus(menu_row)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_row.add_child(spacer)
	var essentials := Label.new()
	essentials.text = "Essentials"
	essentials.modulate = Color(1, 1, 1, 0.6)
	menu_row.add_child(essentials)

	var tab_panel := PanelContainer.new()
	add_child(tab_panel)
	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 4)
	tab_panel.add_child(_tab_row)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 0)
	add_child(middle)

	var tb_panel := PanelContainer.new()
	_toolbox = tb_panel
	middle.add_child(tb_panel)
	tb_panel.add_child(_build_toolbox())

	var center := PanelContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var cbg := StyleBoxFlat.new()
	cbg.bg_color = pasteboard_color()
	center.add_theme_stylebox_override("panel", cbg)
	middle.add_child(center)
	canvas = Canvas.new()
	canvas.ed = self
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(canvas)

	var right_panel := PanelContainer.new()
	right_panel.custom_minimum_size.x = 330
	_right = right_panel
	middle.add_child(right_panel)
	var right_v := VBoxContainer.new()
	right_v.add_theme_constant_override("separation", 4)
	right_panel.add_child(right_v)
	var tab_bar := HBoxContainer.new()
	right_v.add_child(tab_bar)
	panels = Panels.new()
	panels.ed = self
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_v.add_child(stack)
	var names: Array[String] = ["Properties", "Layers", "Libraries"]
	var roots: Array = panels.build()
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.flat = true
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(show_right_tab.bind(i))
		tab_bar.add_child(b)
		_right_tabs.append(b)
		var page: Control = roots[i]
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		stack.add_child(page)
		_right_pages.append(page)
	show_right_tab(0)

	var hint_panel := PanelContainer.new()
	add_child(hint_panel)
	var hrow := HBoxContainer.new()
	hint_panel.add_child(hrow)
	var q := W.IcoButton.new("", "", Vector2(22, 22))
	q.label = "?"
	hrow.add_child(q)
	_hint = Label.new()
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.clip_text = true
	hrow.add_child(_hint)
	_status_left = Label.new()
	_status_left.modulate = Color(1, 1, 1, 0.65)
	hrow.add_child(_status_left)

	var status_panel := PanelContainer.new()
	add_child(status_panel)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	status_panel.add_child(srow)
	_zoom_spin = SpinBox.new()
	_zoom_spin.min_value = 2.0
	_zoom_spin.max_value = 6400.0
	_zoom_spin.step = 0.01
	_zoom_spin.suffix = "%"
	_zoom_spin.custom_minimum_size.x = 96
	_zoom_spin.value = 100.0
	_zoom_spin.value_changed.connect(func(v: float) -> void: _set_zoom_center(v / 100.0))
	srow.add_child(_zoom_spin)
	_rot_spin = SpinBox.new()
	_rot_spin.min_value = -360.0
	_rot_spin.max_value = 360.0
	_rot_spin.step = 1.0
	_rot_spin.suffix = "°"
	_rot_spin.custom_minimum_size.x = 80
	_rot_spin.value_changed.connect(func(v: float) -> void:
		vrot = deg_to_rad(v)
		canvas.queue_redraw())
	srow.add_child(_rot_spin)
	var prev := W.IcoButton.new("", "Previous artboard", Vector2(22, 22))
	prev.label = "<"
	prev.pressed.connect(func() -> void: go_artboard(-1))
	srow.add_child(prev)
	_artboard_opt = OptionButton.new()
	_artboard_opt.custom_minimum_size.x = 120
	_artboard_opt.item_selected.connect(func(i: int) -> void: fit_artboard(i))
	srow.add_child(_artboard_opt)
	var nxt := W.IcoButton.new("", "Next artboard", Vector2(22, 22))
	nxt.label = ">"
	nxt.pressed.connect(func() -> void: go_artboard(1))
	srow.add_child(nxt)
	_tool_label = Label.new()
	_tool_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tool_label.modulate = Color(1, 1, 1, 0.8)
	srow.add_child(_tool_label)
	_coords = Label.new()
	_coords.modulate = Color(1, 1, 1, 0.6)
	srow.add_child(_coords)
	_perf = Label.new()
	_perf.modulate = Color(1, 1, 1, 0.4)
	srow.add_child(_perf)

	_file_dialog = EditorFileDialog.new()
	_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_selected.connect(_on_file_picked)
	add_child(_file_dialog)
	_info = AcceptDialog.new()
	add_child(_info)
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void:
		if _confirm_action.is_valid():
			_confirm_action.call())
	add_child(_confirm)
	_build_new_dialog()
	_build_setup_dialog()


func show_right_tab(i: int) -> void:
	for k in _right_tabs.size():
		(_right_tabs[k] as Button).set_pressed_no_signal(k == i)
		(_right_pages[k] as Control).visible = k == i
	if panels != null:
		panels.refresh_all()


func _build_toolbox() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 1)
	grid.add_theme_constant_override("v_separation", 1)
	box.add_child(grid)
	for def in TOOL_DEFS:
		var d: Array = def
		var b := W.IcoButton.new(String(d[1]), String(d[2]), Vector2(30, 28))
		b.pressed.connect(set_tool.bind(String(d[0])))
		grid.add_child(b)
		_tool_buttons[String(d[0])] = b
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.custom_minimum_size.y = 6
	box.add_child(sp)
	var chips := Control.new()
	chips.custom_minimum_size = Vector2(60, 56)
	box.add_child(chips)
	_stroke_chip = W.Chip.new(Vector2(30, 30))
	_stroke_chip.ring = true
	_stroke_chip.position = Vector2(22, 22)
	_stroke_chip.tooltip_text = "Stroke (click to edit)"
	_stroke_chip.clicked.connect(func() -> void: panels.popup_color("stroke", _stroke_chip))
	chips.add_child(_stroke_chip)
	_fill_chip = W.Chip.new(Vector2(30, 30))
	_fill_chip.position = Vector2(2, 2)
	_fill_chip.tooltip_text = "Fill (click to edit)"
	_fill_chip.clicked.connect(func() -> void: panels.popup_color("fill", _fill_chip))
	chips.add_child(_fill_chip)
	var mini := HBoxContainer.new()
	mini.add_theme_constant_override("separation", 0)
	box.add_child(mini)
	var swap := W.IcoButton.new("swap", "Swap fill and stroke (Shift+X)", Vector2(20, 20))
	swap.pressed.connect(swap_fill_stroke)
	mini.add_child(swap)
	var defb := W.IcoButton.new("", "Default fill and stroke (D)", Vector2(20, 20))
	defb.label = "D"
	defb.pressed.connect(default_colors)
	mini.add_child(defb)
	var nob := W.IcoButton.new("", "None (/)", Vector2(20, 20))
	nob.label = "/"
	nob.pressed.connect(func() -> void: set_fill(D.no_fill()))
	mini.add_child(nob)
	return box


func refresh_chips() -> void:
	if _fill_chip == null:
		return
	var fc: Dictionary = fill_style
	var sc: Dictionary = stroke_style
	var nodes: Array = sel_nodes()
	if not nodes.is_empty():
		var st: Dictionary = G.top_style(nodes[nodes.size() - 1], dctx())
		fc = st["fill"]
		sc = st["stroke"]
	_fill_chip.is_none = String(fc.get("k", "none")) == "none"
	_fill_chip.color = D.fill_color(fc)
	_fill_chip.gradient = fc.get("stops", []) if String(fc.get("k", "")) in ["lin", "rad"] else []
	_fill_chip.queue_redraw()
	_stroke_chip.is_none = String(sc.get("k", "none")) == "none"
	_stroke_chip.color = M.col(sc.get("c", "#000000"))
	_stroke_chip.queue_redraw()


# --- menus -------------------------------------------------------------------------------------------------------------------------

func _build_menus(bar: HBoxContainer) -> void:
	var ctrl := KEY_MASK_CMD_OR_CTRL
	var shift := KEY_MASK_SHIFT
	var alt := KEY_MASK_ALT
	var defs: Array = [
		["File", [
			["New...", "new", ctrl | KEY_N],
			["Open...", "open", ctrl | KEY_O],
			["@recent"],
			["Place...", "place", ctrl | shift | KEY_P],
			"-",
			["Save", "save", ctrl | KEY_S],
			["Save As...", "save_as", ctrl | shift | KEY_S],
			["Export SVG...", "export_svg", ctrl | alt | KEY_S],
			["Export PNG...", "export_png", ctrl | shift | KEY_E],
			["Export SVG: all artboards...", "export_svg_all", 0],
			"-",
			["Document Setup...", "setup", ctrl | alt | KEY_P],
			"-",
			["Close", "close", ctrl | KEY_W],
		]],
		["Edit", [
			["Undo", "undo", ctrl | KEY_Z],
			["Redo", "redo", ctrl | shift | KEY_Z],
			"-",
			["Cut", "cut", ctrl | KEY_X],
			["Copy", "copy", ctrl | KEY_C],
			["Paste", "paste", ctrl | KEY_V],
			["Paste in Place", "paste_place", ctrl | shift | KEY_V],
			["Paste in Front", "paste_front", ctrl | KEY_F],
			["Paste in Back", "paste_back", ctrl | KEY_B],
			["Clear", "delete", KEY_DELETE],
			"-",
			["Duplicate", "duplicate", ctrl | KEY_J],
			["Recolor...", "recolor", 0],
			"-",
			["Preferences...", "prefs", ctrl | KEY_K],
		]],
		["Object", [
			["Transform", "@sub_transform"],
			["Arrange", "@sub_arrange"],
			"-",
			["Group", "group", ctrl | KEY_G],
			["Ungroup", "ungroup", ctrl | shift | KEY_G],
			["Lock", "lock", ctrl | KEY_2],
			["Unlock All", "unlock_all", ctrl | alt | KEY_2],
			["Hide", "hide", ctrl | KEY_3],
			["Show All", "show_all", ctrl | alt | KEY_3],
			"-",
			["Path", "@sub_path"],
			["Compound Path", "@sub_compound"],
			["Clipping Mask", "@sub_clip"],
			["Pathfinder", "@sub_pathfinder"],
			"-",
			["Blend", "@sub_blend"],
			["Envelope Distort", "@sub_envelope"],
			["Perspective", "@sub_persp"],
			["Repeat", "@sub_repeat"],
			["Gradient Mesh", "@sub_mesh"],
			"-",
			["Expand Appearance", "expand_appearance", 0],
			["Artboards", "@sub_artboards"],
		]],
		["Type", [
			["Font", "@sub_font"],
			["Size", "@sub_size"],
			["Align", "@sub_align"],
			"-",
			["Bold", "text_bold", ctrl | alt | KEY_B],
			["Italic", "text_italic", ctrl | alt | KEY_I],
			"-",
			["Create Outlines", "text_outlines", ctrl | shift | KEY_O],
		]],
		["Select", [
			["All", "sel_all", ctrl | KEY_A],
			["All on Active Artboard", "sel_artboard", ctrl | alt | KEY_A],
			["Deselect", "deselect", ctrl | shift | KEY_A],
			["Inverse", "sel_inverse", 0],
			"-",
			["Next Object Above", "sel_above", ctrl | alt | KEY_BRACKETRIGHT],
			["Next Object Below", "sel_below", ctrl | alt | KEY_BRACKETLEFT],
			"-",
			["Same Fill Colour", "sel_same_fill", 0],
			["Same Stroke Colour", "sel_same_stroke", 0],
			["Same Stroke Weight", "sel_same_weight", 0],
			["Same Opacity", "sel_same_opacity", 0],
		]],
		["Effect", [
			["Warp", "@sub_warp"],
			["3D: Revolve...", "fx_revolve", 0],
			["Drop Shadow...", "fx_shadow", 0],
			["Round Corners...", "fx_round", 0],
			["Zig Zag...", "fx_zigzag", 0],
			"-",
			["Remove Effects", "fx_clear", 0],
		]],
		["View", [
			["Outline / Preview", "outline", ctrl | KEY_Y],
			["Zoom In", "zoom_in", ctrl | KEY_EQUAL],
			["Zoom Out", "zoom_out", ctrl | KEY_MINUS],
			["Fit Artboard in Window", "fit_artboard", ctrl | KEY_0],
			["Fit All in Window", "fit_all", ctrl | alt | KEY_0],
			["Actual Size", "zoom100", ctrl | KEY_1],
			["Reset View Rotation", "reset_rot", 0],
			"-",
			["Rulers", "rulers", ctrl | KEY_R],
			["Show Grid", "grid", ctrl | KEY_APOSTROPHE],
			["Snap to Grid", "snap_grid", ctrl | shift | KEY_APOSTROPHE],
			["Snap to Point", "snap_point", ctrl | alt | KEY_APOSTROPHE],
			["Show Bounding Box", "bbox", ctrl | shift | KEY_B],
			"-",
			["Show Guides", "guides", ctrl | KEY_SEMICOLON],
			["Lock Guides", "lock_guides", ctrl | alt | KEY_SEMICOLON],
			["Make Guides", "make_guides", ctrl | KEY_5],
			["Release Guides", "release_guides", ctrl | alt | KEY_5],
			["Clear Guides", "clear_guides", 0],
			"-",
			["Show Perspective Grid", "persp_grid", ctrl | shift | KEY_I],
			["Define Perspective Grid...", "persp_define", 0],
		]],
		["Window", [
			["Toolbox", "win_toolbox", 0],
			["Properties", "win_props", 0],
			["Layers", "win_layers", 0],
			["Libraries", "win_libs", 0],
			["Hint Bar", "win_hint", 0],
		]],
		["Help", [
			["Keyboard Shortcuts", "shortcuts", 0],
			["About VectorCraft", "about", 0],
		]],
	]
	var subs: Dictionary = _sub_menu_defs()
	for def in defs:
		var mb := MenuButton.new()
		mb.text = String(def[0])
		mb.flat = true
		mb.switch_on_hover = true
		bar.add_child(mb)
		var popup := mb.get_popup()
		_fill_popup(popup, def[1], subs)
		popup.id_pressed.connect(_on_menu_id)
		popup.about_to_popup.connect(_refresh_menu_state)


func _sub_menu_defs() -> Dictionary:
	var ctrl := KEY_MASK_CMD_OR_CTRL
	var shift := KEY_MASK_SHIFT
	var alt := KEY_MASK_ALT
	var warps: Array = []
	for st in M.WARP_STYLES:
		warps.append([String(M.WARP_NAMES[st]) + "...", "warp_" + st, 0])
	return {
		"@sub_transform": [
			["Move...", "xf_move", ctrl | shift | KEY_M],
			["Rotate...", "xf_rotate", 0],
			["Scale...", "xf_scale", 0],
			["Reflect Horizontal", "flip_h", 0],
			["Reflect Vertical", "flip_v", 0],
			["Reset Rotation of Text", "text_unrotate", 0],
		],
		"@sub_arrange": [
			["Bring to Front", "arr_front", ctrl | shift | KEY_BRACKETRIGHT],
			["Bring Forward", "arr_forward", ctrl | KEY_BRACKETRIGHT],
			["Send Backward", "arr_backward", ctrl | KEY_BRACKETLEFT],
			["Send to Back", "arr_back", ctrl | shift | KEY_BRACKETLEFT],
		],
		"@sub_path": [
			["Join", "path_join", ctrl | KEY_J | 0],
			["Outline Stroke", "outline_stroke", 0],
			["Offset Path...", "offset_path", 0],
			["Simplify...", "simplify", 0],
			["Add Anchor Points", "path_add_pts", 0],
			["Remove Anchor Points", "path_remove_pts", 0],
			["Reverse Path Direction", "path_reverse", 0],
		],
		"@sub_compound": [
			["Make", "compound_make", ctrl | KEY_8],
			["Release", "compound_release", ctrl | alt | shift | KEY_8],
		],
		"@sub_clip": [
			["Make", "clip_make", ctrl | KEY_7],
			["Release", "clip_release", ctrl | alt | KEY_7],
		],
		"@sub_pathfinder": [
			["Unite", "pf_unite", 0],
			["Minus Front", "pf_minus_front", 0],
			["Intersect", "pf_intersect", 0],
			["Exclude", "pf_exclude", 0],
			["Divide", "pf_divide", 0],
			["Trim", "pf_trim", 0],
			["Merge", "pf_merge", 0],
			["Crop", "pf_crop", 0],
			["Outline", "pf_outline", 0],
			["Minus Back", "pf_minus_back", 0],
		],
		"@sub_blend": [
			["Make", "blend_make", ctrl | alt | KEY_B],
			["Release", "blend_release", ctrl | alt | shift | KEY_B],
			["Expand", "blend_expand", 0],
			["Blend Options...", "blend_options", 0],
			["Replace Spine", "blend_spine", 0],
		],
		"@sub_envelope": [
			["Make with Warp...", "env_warp", ctrl | alt | shift | KEY_W],
			["Make with Mesh...", "env_mesh", 0],
			["Release", "env_release", 0],
			["Expand", "env_expand", 0],
		],
		"@sub_persp": [
			["Attach to Active Plane", "persp_attach", 0],
			["Release with Perspective", "persp_release", 0],
			["Active Plane: Left", "plane_left", 0],
			["Active Plane: Right", "plane_right", 0],
			["Active Plane: Floor", "plane_floor", 0],
		],
		"@sub_repeat": [
			["Make Radial", "rep_radial", 0],
			["Make Grid", "rep_grid", 0],
			["Make Mirror", "rep_mirror", 0],
			["Repeat Options...", "rep_options", 0],
			["Release", "rep_release", 0],
		],
		"@sub_mesh": [
			["Create Gradient Mesh...", "mesh_create", 0],
			["Release Mesh Colours to Shape", "mesh_release", 0],
		],
		"@sub_artboards": [
			["Add New Artboard", "ab_add", 0],
			["Delete Active Artboard", "ab_delete", 0],
			["Rearrange All", "ab_rearrange", 0],
			["Fit to Artwork Bounds", "ab_fit", 0],
			["Edit Artboards", "ab_edit", ctrl | shift | KEY_O | 0],
		],
		"@sub_font": [
			["Default", "font_default", 0],
			["Monospace", "font_mono", 0],
		],
		"@sub_size": [
			["Larger", "text_bigger", ctrl | shift | KEY_PERIOD],
			["Smaller", "text_smaller", ctrl | shift | KEY_COMMA],
		],
		"@sub_align": [
			["Align Left", "text_left", 0],
			["Align Center", "text_center", 0],
			["Align Right", "text_right", 0],
		],
		"@sub_warp": warps,
	}


func _fill_popup(popup: PopupMenu, entries: Array, subs: Dictionary) -> void:
	for entry in entries:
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
		var key: String = String(item[1])
		if key.begins_with("@sub_"):
			var sp := PopupMenu.new()
			sp.name = key.substr(1)
			popup.add_child(sp)
			popup.add_submenu_node_item(String(item[0]), sp)
			_fill_popup(sp, subs.get(key, []), subs)
			sp.id_pressed.connect(_on_menu_id)
			continue
		var id := _menu_items.size()
		var action := key
		var accel: int = int(item[2]) if item.size() > 2 else 0
		if action in ["outline", "rulers", "grid", "snap_grid", "snap_point", "bbox", "guides", "lock_guides", "persp_grid", "win_toolbox", "win_props", "win_layers", "win_libs", "win_hint"]:
			popup.add_check_item(String(item[0]), id)
		else:
			popup.add_item(String(item[0]), id, accel as Key)
		_menu_items.append({"popup": popup, "idx": popup.get_item_index(id), "action": action})


func _on_menu_id(id: int) -> void:
	if id >= 0 and id < _menu_items.size():
		do_action(String(_menu_items[id]["action"]))


func _refresh_menu_state() -> void:
	_refresh_recent_menu()
	var has_sel: bool = not sel.is_empty()
	for entry in _menu_items:
		var popup: PopupMenu = entry["popup"]
		var i: int = entry["idx"]
		var action: String = entry["action"]
		var enabled := true
		match action:
			"undo":
				enabled = not undo_stack.is_empty()
			"redo":
				enabled = not redo_stack.is_empty()
			"cut", "copy", "delete", "duplicate", "recolor", "group", "lock", "hide", "flip_h", "flip_v", "xf_move", "xf_rotate", "xf_scale", "expand_appearance", \
			"arr_front", "arr_forward", "arr_backward", "arr_back", "outline_stroke", "offset_path", "simplify", "path_add_pts", "path_remove_pts", "path_reverse", \
			"compound_make", "clip_make", "fx_revolve", "fx_shadow", "fx_round", "fx_zigzag", "fx_clear", "env_warp", "env_mesh", "mesh_create", "rep_radial", \
			"rep_grid", "rep_mirror", "persp_attach", "text_outlines", "text_bold", "text_italic":
				enabled = has_sel
			"ungroup", "compound_release", "clip_release", "blend_release", "blend_expand", "blend_options", "env_release", "env_expand", "rep_release", "rep_options", \
			"persp_release", "mesh_release":
				enabled = has_sel
			"path_join":
				enabled = has_sel
			"pf_unite", "pf_minus_front", "pf_intersect", "pf_exclude", "pf_divide", "pf_trim", "pf_merge", "pf_crop", "pf_outline", "pf_minus_back", "blend_make":
				enabled = sel.size() >= (1 if action == "pf_outline" else 2)
			"paste", "paste_place", "paste_front", "paste_back":
				enabled = not clipboard.is_empty()
			"ab_delete":
				enabled = (doc["artboards"] as Array).size() > 1
		popup.set_item_disabled(i, not enabled)
		match action:
			"outline":
				popup.set_item_checked(i, outline_mode)
			"rulers":
				popup.set_item_checked(i, show_rulers)
			"grid":
				popup.set_item_checked(i, show_grid)
			"snap_grid":
				popup.set_item_checked(i, snap_grid)
			"snap_point":
				popup.set_item_checked(i, snap_point)
			"bbox":
				popup.set_item_checked(i, show_bbox)
			"guides":
				popup.set_item_checked(i, show_guides)
			"lock_guides":
				popup.set_item_checked(i, lock_guides)
			"persp_grid":
				popup.set_item_checked(i, bool((doc.get("persp", {}) as Dictionary).get("show", false)))
			"win_toolbox", "win_props", "win_layers", "win_libs", "win_hint":
				popup.set_item_checked(i, _window_visible(action))


func _window_visible(action: String) -> bool:
	match action:
		"win_toolbox":
			return _toolbox.visible
		"win_props":
			return _right.visible and (_right_pages[0] as Control).visible
		"win_layers":
			return _right.visible and (_right_pages[1] as Control).visible
		"win_libs":
			return _right.visible and (_right_pages[2] as Control).visible
		"win_hint":
			return _hint.get_parent().get_parent().visible
	return true


func _refresh_recent_menu() -> void:
	if _recent_menu == null:
		return
	_recent_menu.clear()
	for i in recent.size():
		_recent_menu.add_item(recent[i].get_file(), i)
		_recent_menu.set_item_tooltip(i, recent[i])
	if recent.is_empty():
		_recent_menu.add_item("(empty)", 0)
		_recent_menu.set_item_disabled(0, true)


func _on_recent_pressed(i: int) -> void:
	if i >= 0 and i < recent.size():
		open_path(recent[i])


# --- tools ---------------------------------------------------------------------------------------------------------------------------

func set_tool(id: String) -> void:
	if not _tool_buttons.has(id):
		return
	if canvas != null and canvas.has_method("tool_leaving"):
		canvas.tool_leaving(tool, id)
	tool = id
	for k in _tool_buttons:
		(_tool_buttons[k] as W.IcoButton).set_on(k == id)
	if _hint != null:
		_hint.text = String(TOOL_HINTS.get(id, ""))
	if _tool_label != null:
		_tool_label.text = String(TOOL_NAMES.get(id, id))
	if canvas != null:
		canvas.tool_entered(id)
		canvas.queue_redraw()
	if panels != null:
		panels.refresh_props()


# --- views --------------------------------------------------------------------------------------------------------------------------------

func view_xf() -> Transform2D:
	var c: float = cos(vrot) * zoom
	var s: float = sin(vrot) * zoom
	return Transform2D(Vector2(c, s), Vector2(-s, c), pan)


func to_doc(p: Vector2) -> Vector2:
	return view_xf().affine_inverse() * p


func to_screen(p: Vector2) -> Vector2:
	return view_xf() * p


func _set_zoom_center(z: float) -> void:
	if canvas == null:
		return
	zoom_at(canvas.size * 0.5, z / zoom)


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before: Vector2 = to_doc(screen_pos)
	zoom = clampf(zoom * factor, 0.02, 64.0)
	var after: Vector2 = to_screen(before)
	pan += screen_pos - after
	_after_view_change()


func _after_view_change() -> void:
	if _zoom_spin != null:
		_zoom_spin.set_value_no_signal(zoom * 100.0)
	if _rot_spin != null:
		_rot_spin.set_value_no_signal(rad_to_deg(vrot))
	if canvas != null:
		canvas.queue_redraw()
	_update_tab_titles()


func fit_rect(r: Rect2, margin: float = 40.0) -> void:
	if canvas == null or canvas.size.x < 20.0:
		_tab_meta()["fit_pending"] = true
		return
	var avail: Vector2 = canvas.size - Vector2(margin, margin) * 2.0
	zoom = clampf(minf(avail.x / maxf(r.size.x, 1.0), avail.y / maxf(r.size.y, 1.0)), 0.02, 64.0)
	vrot = 0.0
	pan = canvas.size * 0.5 - r.get_center() * zoom
	_after_view_change()


func fit_artboard(i: int = -1) -> void:
	var abs_: Array = doc["artboards"]
	if i < 0:
		i = int(doc.get("active_ab", 0))
	i = clampi(i, 0, abs_.size() - 1)
	doc["active_ab"] = i
	var a: Dictionary = abs_[i]
	fit_rect(Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"])))
	_refresh_artboard_opt()


func fit_all() -> void:
	var have := false
	var r := Rect2()
	for a in doc["artboards"]:
		var ar := Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
		r = ar if not have else r.merge(ar)
		have = true
	fit_rect(r)


func go_artboard(dir: int) -> void:
	var n: int = (doc["artboards"] as Array).size()
	fit_artboard(posmod(int(doc.get("active_ab", 0)) + dir, n))


func _refresh_artboard_opt() -> void:
	if _artboard_opt == null:
		return
	_artboard_opt.clear()
	var abs_: Array = doc["artboards"]
	for i in abs_.size():
		_artboard_opt.add_item("%d  %s" % [i + 1, String(abs_[i]["name"])], i)
	_artboard_opt.select(clampi(int(doc.get("active_ab", 0)), 0, abs_.size() - 1))


# --- documents and tabs ---------------------------------------------------------------------------------------------------------------------

func _snapshot_tab() -> void:
	if cur < 0 or cur >= tabs.size():
		return
	var t: Dictionary = tabs[cur]
	t["doc"] = doc
	t["path"] = path
	t["dirty"] = dirty
	t["undo"] = undo_stack
	t["redo"] = redo_stack
	t["zoom"] = zoom
	t["pan"] = pan
	t["vrot"] = vrot
	t["sel"] = sel
	t["active_layer"] = active_layer
	t["isolate"] = isolate


func _load_tab(i: int) -> void:
	cur = i
	var t: Dictionary = tabs[i]
	doc = t["doc"]
	path = String(t["path"])
	dirty = bool(t["dirty"])
	undo_stack = t["undo"]
	redo_stack = t["redo"]
	zoom = float(t["zoom"])
	pan = t["pan"]
	vrot = float(t["vrot"])
	sel = t["sel"]
	active_layer = int(t["active_layer"])
	isolate = int(t["isolate"])
	asel.clear()
	_load_images()
	touch()
	_after_view_change()
	_refresh_artboard_opt()
	_rebuild_tabs()


func switch_tab(i: int) -> void:
	if i == cur or i < 0 or i >= tabs.size():
		return
	_snapshot_tab()
	_load_tab(i)


func new_document(w: float, h: float, units: String, doc_name: String) -> void:
	_snapshot_tab()
	var d: Dictionary = D.new_doc(w, h, units)
	var tab := {"doc": d, "path": "", "dirty": false, "undo": [], "redo": [], "zoom": 1.0, "pan": Vector2(60, 60), "vrot": 0.0, "sel": [],
		"active_layer": 0, "isolate": -1, "name": doc_name, "fit_pending": true}
	tabs.append(tab)
	_load_tab(tabs.size() - 1)
	fit_artboard(0)


func close_tab(i: int) -> void:
	if i < 0 or i >= tabs.size():
		return
	_snapshot_tab()
	var t: Dictionary = tabs[i]
	if bool(t["dirty"]):
		_confirm.dialog_text = "%s has unsaved changes. Close it anyway?" % String(t["name"])
		_confirm_action = func() -> void: _do_close_tab(i)
		_confirm.popup_centered()
		return
	_do_close_tab(i)


func _do_close_tab(i: int) -> void:
	tabs.remove_at(i)
	if tabs.is_empty():
		cur = -1
		new_document(800.0, 600.0, "pt", "Untitled-1")
		return
	var ni: int = clampi(i - 1 if i >= cur else cur, 0, tabs.size() - 1)
	if i < cur:
		ni = cur - 1
	cur = -1
	_load_tab(ni)


func _tab_title(i: int) -> String:
	var t: Dictionary = tabs[i]
	var nm: String = String(t["name"])
	if String(t["path"]) != "":
		nm = String(t["path"]).get_file()
	var z: float = zoom if i == cur else float(t["zoom"])
	return "%s%s @ %s %% (RGB/%s)" % [nm, "*" if (dirty if i == cur else bool(t["dirty"])) else "", String.num(z * 100.0, 2), "Outline" if outline_mode else "Preview"]


func _rebuild_tabs() -> void:
	if _tab_row == null:
		return
	for c in _tab_row.get_children():
		_tab_row.remove_child(c)
		c.queue_free()
	_tab_buttons.clear()
	for i in tabs.size():
		var b := Button.new()
		b.toggle_mode = true
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = i == cur
		b.text = _tab_title(i)
		b.pressed.connect(switch_tab.bind(i))
		_tab_row.add_child(b)
		var x := W.IcoButton.new("", "Close", Vector2(20, 20))
		x.label = "×"
		x.pressed.connect(close_tab.bind(i))
		_tab_row.add_child(x)
		_tab_buttons.append(b)
	var plus := W.IcoButton.new("plus", "New document", Vector2(24, 24))
	plus.pressed.connect(do_action.bind("new"))
	_tab_row.add_child(plus)


func _update_tab_titles() -> void:
	for i in _tab_buttons.size():
		if i < tabs.size():
			(_tab_buttons[i] as Button).text = _tab_title(i)


# --- change tracking, undo -----------------------------------------------------------------------------------------------------------------------

func dctx() -> Dictionary:
	return {"units": String(doc.get("units", "pt")), "persp": doc.get("persp", {})}


func snapshot() -> String:
	return JSON.stringify(doc)


func push_undo() -> void:
	undo_stack.append(snapshot())
	if undo_stack.size() > UNDO_LIMIT:
		undo_stack.pop_front()
	redo_stack.clear()
	dirty = true


func do_undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(snapshot())
	_restore(undo_stack.pop_back())


func do_redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(snapshot())
	_restore(redo_stack.pop_back())


func _restore(text: String) -> void:
	var data: Variant = JSON.parse_string(text)
	if data is Dictionary:
		doc = data
		dirty = true
		asel.clear()
		_load_images()
		touch()
		_refresh_artboard_opt()


## Call after any change to the document. Rebuilds the index, redraws and refreshes the panels.
func touch() -> void:
	rev += 1
	idx = D.build_index(doc)
	var kept: Array = []
	for id in sel:
		if idx.has(int(id)):
			kept.append(int(id))
	sel = kept
	if isolate >= 0 and not idx.has(isolate):
		isolate = -1
	active_layer = clampi(active_layer, 0, maxi(0, (doc["layers"] as Array).size() - 1))
	if canvas != null:
		canvas.queue_redraw()
	if not _panels_dirty:
		_panels_dirty = true
		call_deferred("_flush_panels")
	_update_tab_titles()


func _flush_panels() -> void:
	_panels_dirty = false
	if panels != null:
		panels.refresh_all()
	refresh_chips()


func _process(_delta: float) -> void:
	if _perf != null and visible:
		_perf.text = "render %.1f ms" % _last_frame_ms


func note_frame_ms(ms: float) -> void:
	_last_frame_ms = lerpf(_last_frame_ms, ms, 0.2)


func set_status(text: String) -> void:
	if _status_left != null:
		_status_left.text = text


func show_info(title: String, text: String) -> void:
	_info.title = title
	_info.dialog_text = text
	_info.popup_centered(Vector2i(520, 0))


# --- selection ------------------------------------------------------------------------------------------------------------------------------------

func node_of(id: int) -> Dictionary:
	var e: Variant = idx.get(id)
	return (e as Dictionary)["node"] if e != null else {}


func sel_nodes() -> Array:
	var out: Array = []
	for id in sel:
		var n: Dictionary = node_of(int(id))
		if not n.is_empty():
			out.append(n)
	return out


func select_ids(ids: Array, additive: bool = false) -> void:
	if not additive:
		sel = []
		asel.clear()
	for id in ids:
		if idx.has(int(id)) and not sel.has(int(id)):
			sel.append(int(id))
	if canvas != null:
		canvas.queue_redraw()
	if panels != null:
		panels.refresh_all()
	refresh_chips()


func deselect() -> void:
	select_ids([])


func scope_items() -> Array:
	## The nodes that clicks and marquees can select: the contents of the isolated group, or the items of all open layers.
	var out: Array = []
	if isolate >= 0:
		return D.kids_of(node_of(isolate)).duplicate()
	for layer in doc["layers"]:
		if bool(layer.get("vis", true)) and not bool(layer.get("lock", false)):
			for n in layer["items"]:
				out.append(n)
	return out


func selectable(node: Dictionary) -> bool:
	return bool(node.get("vis", true)) and not bool(node.get("lock", false))


func pick(p: Vector2, deep: bool = false) -> int:
	var tol: float = 4.0 / zoom
	var dc: Dictionary = dctx()
	var layers: Array = doc["layers"]
	for li in range(layers.size() - 1, -1, -1):
		var layer: Dictionary = layers[li]
		if not bool(layer.get("vis", true)) or bool(layer.get("lock", false)):
			continue
		var items: Array = layer["items"]
		for k in range(items.size() - 1, -1, -1):
			var item: Dictionary = items[k]
			if not selectable(item):
				continue
			var hp: Array = G.hit(item, p, tol, dc)
			if hp.is_empty():
				continue
			if deep:
				var last: int = int(hp[hp.size() - 1])
				var cand: Dictionary = node_of(last)
				if not cand.is_empty() and selectable(cand):
					return last
				continue
			if isolate >= 0:
				var at: int = hp.find(isolate)
				if at >= 0 and at + 1 < hp.size():
					var cid: int = int(hp[at + 1])
					if selectable(node_of(cid)):
						return cid
				continue
			return int(hp[0])
	return -1


func bounds_of_nodes(nodes: Array, with_stroke: bool = false) -> Rect2:
	var have := false
	var r := Rect2()
	var dc: Dictionary = dctx()
	for n in nodes:
		var leaves: Array = G.leaves_of(_top_of(n), dc) if n != null else []
		var b: Rect2 = Rect2()
		var got := false
		var nid_: int = D.nid(n)
		for leaf in leaves:
			if bool(leaf.get("shadow", false)):
				continue
			var path_ids: Array = leaf["path"]
			if not path_ids.has(nid_):
				continue
			var lb: Rect2 = G.leaf_bounds(leaf, with_stroke)
			b = lb if not got else b.merge(lb)
			got = true
		if got:
			r = b if not have else r.merge(b)
			have = true
	return r


func _top_of(node: Dictionary) -> Dictionary:
	var id: int = D.nid(node)
	var e: Variant = idx.get(id)
	if e == null:
		return node
	var cur_id: int = id
	var guard := 0
	while guard < 64:
		guard += 1
		var ent: Dictionary = idx[cur_id]
		if int(ent["parent"]) < 0:
			return ent["node"]
		cur_id = int(ent["parent"])
	return node


func sel_bounds(with_stroke: bool = false) -> Rect2:
	return bounds_of_nodes(sel_nodes(), with_stroke)


# --- inserting nodes -------------------------------------------------------------------------------------------------------------------------------------

func add_node(node: Dictionary, select_it: bool = true) -> void:
	var layers: Array = doc["layers"]
	var li: int = clampi(active_layer, 0, layers.size() - 1)
	var target: Array = (layers[li] as Dictionary)["items"]
	if isolate >= 0:
		var iso: Dictionary = node_of(isolate)
		if not iso.is_empty() and iso.has("kids"):
			target = iso["kids"]
	target.append(node)
	touch()
	if select_it:
		select_ids([D.nid(node)])


func insert_after(ref_id: int, node: Dictionary) -> void:
	var e: Variant = idx.get(ref_id)
	if e == null:
		add_node(node)
		return
	var arr: Array = (e as Dictionary)["arr"]
	var i: int = D.index_in(arr, ref_id)
	arr.insert(i + 1, node)


func new_style_fill() -> Dictionary:
	return fill_style.duplicate(true)


func new_style_stroke() -> Dictionary:
	return stroke_style.duplicate(true)


func set_fill(f: Dictionary) -> void:
	fill_style = f.duplicate(true)
	if not sel.is_empty():
		push_undo()
		for n in sel_nodes():
			_apply_style_deep(n, "fill", fill_style)
		touch()
	refresh_chips()
	if panels != null:
		panels.refresh_props()


func set_stroke(s: Dictionary) -> void:
	stroke_style = s.duplicate(true)
	if not sel.is_empty():
		push_undo()
		for n in sel_nodes():
			_apply_style_deep(n, "stroke", stroke_style)
		touch()
	refresh_chips()
	if panels != null:
		panels.refresh_props()


func _apply_style_deep(node: Dictionary, key: String, value: Dictionary) -> void:
	if node.has("kids"):
		for k in node["kids"]:
			_apply_style_deep(k, key, value)
		return
	if String(node.get("type", "")) in ["path", "rect", "ellipse", "text"]:
		if key == "fill":
			node["fill"] = value.duplicate(true)
		else:
			var old: Dictionary = node.get("stroke", {})
			var ns: Dictionary = value.duplicate(true)
			if String(old.get("k", "none")) != "none" and String(ns.get("k", "none")) != "none":
				ns["w"] = old.get("w", ns.get("w", 1.0))
				ns["cap"] = old.get("cap", "butt")
				ns["join"] = old.get("join", "miter")
				ns["dash"] = old.get("dash", [])
			node["stroke"] = ns


func swap_fill_stroke() -> void:
	var fc: Color = D.fill_color(fill_style)
	var sc: Color = M.col(stroke_style.get("c", "#000000"))
	var none_f: bool = String(fill_style.get("k", "none")) == "none"
	var none_s: bool = String(stroke_style.get("k", "none")) == "none"
	fill_style = D.no_fill() if none_s else D.solid(sc)
	var w: float = float(stroke_style.get("w", 1.0))
	stroke_style = D.stroke_def(null if none_f else fc, w)
	refresh_chips()
	if panels != null:
		panels.refresh_props()


func default_colors() -> void:
	fill_style = D.solid("#ffffff")
	stroke_style = D.stroke_def("#000000", float(stroke_style.get("w", 1.0)))
	refresh_chips()
	if panels != null:
		panels.refresh_props()


# --- images ------------------------------------------------------------------------------------------------------------------------------------------------

func _load_images() -> void:
	images.clear()
	for key in (doc.get("images", {}) as Dictionary):
		var bytes: PackedByteArray = Marshalls.base64_to_raw(String(doc["images"][key]))
		var img := Image.new()
		if img.load_png_from_buffer(bytes) == OK:
			images[key] = ImageTexture.create_from_image(img)


func add_image_from_file(p: String) -> void:
	var img := Image.load_from_file(p)
	if img == null:
		set_status("Could not read image %s" % p)
		return
	var key: String = "img%d" % D.new_id(doc)
	if not doc.has("images"):
		doc["images"] = {}
	push_undo()
	doc["images"][key] = Marshalls.raw_to_base64(img.save_png_to_buffer())
	images[key] = ImageTexture.create_from_image(img)
	var node: Dictionary = D.base_node(doc, "image", p.get_file().get_basename())
	node["x"] = 40.0
	node["y"] = 40.0
	node["w"] = float(img.get_width())
	node["h"] = float(img.get_height())
	if node["w"] > 600.0:
		var k: float = 600.0 / float(node["w"])
		node["w"] = float(node["w"]) * k
		node["h"] = float(node["h"]) * k
	node["img"] = key
	add_node(node)


# --- files ---------------------------------------------------------------------------------------------------------------------------------------------------

func _doc_json() -> String:
	var d: Dictionary = doc.duplicate(false)
	d["format"] = D.FORMAT
	return JSON.stringify(d, "\t")


func save_project(to: String = "") -> void:
	var target: String = to if to != "" else path
	if target == "":
		_open_dialog("save_as", EditorFileDialog.FILE_MODE_SAVE_FILE, ["*.vectorcraft ; VectorCraft project"], DEFAULT_PATH)
		return
	if target.get_extension() == "":
		target += ".vectorcraft"
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var f := FileAccess.open(target, FileAccess.WRITE)
	if f == null:
		set_status("Could not save %s (error %d)" % [target, FileAccess.get_open_error()])
		return
	f.store_string(_doc_json())
	f.close()
	path = target
	dirty = false
	if cur >= 0:
		tabs[cur]["name"] = target.get_file()
	_add_recent(target)
	_rebuild_tabs()
	set_status("Saved %s" % target)
	if target.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()


func open_path(p: String) -> void:
	if not FileAccess.file_exists(p):
		set_status("File not found: %s" % p)
		return
	var ext: String = p.get_extension().to_lower()
	if ext == "svg":
		_open_svg_as_document(p)
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (data is Dictionary):
		set_status("%s is not a VectorCraft project." % p)
		return
	_snapshot_tab()
	var d: Dictionary = D.migrate(data)
	var tab := {"doc": d, "path": p, "dirty": false, "undo": [], "redo": [], "zoom": 1.0, "pan": Vector2(60, 60), "vrot": 0.0, "sel": [],
		"active_layer": 0, "isolate": -1, "name": p.get_file(), "fit_pending": true}
	tabs.append(tab)
	_load_tab(tabs.size() - 1)
	fit_artboard(0)
	_add_recent(p)
	set_status("Opened %s" % p)


func _open_svg_as_document(p: String) -> void:
	var res: Dictionary = S.import_svg(D.new_doc(), FileAccess.get_file_as_string(p))
	new_document(maxf(1.0, float(res["w"])), maxf(1.0, float(res["h"])), "px", p.get_file().get_basename())
	_import_nodes_into_doc(res, p)
	dirty = false


func _import_nodes_into_doc(res: Dictionary, src: String) -> void:
	# Nodes were built with ids from a scratch document; give them fresh ids from this one.
	var layer: Dictionary = (doc["layers"] as Array)[active_layer]
	var added: Array = []
	for n in res["nodes"]:
		var node: Dictionary = n
		D.fresh_ids(doc, node)
		(layer["items"] as Array).append(node)
		added.append(D.nid(node))
	touch()
	select_ids(added)
	set_status("Imported %d objects from %s" % [added.size(), src.get_file()])


func place_file(p: String) -> void:
	var ext: String = p.get_extension().to_lower()
	if ext == "svg":
		var tmp: Dictionary = D.new_doc()
		var res: Dictionary = S.import_svg(tmp, FileAccess.get_file_as_string(p))
		if (tmp.get("images", {}) as Dictionary).size() > 0:
			if not doc.has("images"):
				doc["images"] = {}
			for k in tmp["images"]:
				doc["images"][k] = tmp["images"][k]
			_load_images()
		push_undo()
		_import_nodes_into_doc(res, p)
	elif ext in ["png", "jpg", "jpeg", "webp", "bmp", "tga"]:
		add_image_from_file(p)
	elif ext == "vectorcraft":
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
		if data is Dictionary:
			var other: Dictionary = D.migrate(data)
			push_undo()
			var nodes: Array = []
			for layer in other["layers"]:
				for n in layer["items"]:
					nodes.append(n)
			_import_nodes_into_doc({"nodes": nodes}, p)


func _open_dialog(mode: String, file_mode: int, filters: Array, current: String = "") -> void:
	_dialog_mode = mode
	_file_dialog.clear_filters()
	for f in filters:
		_file_dialog.add_filter(String(f))
	_file_dialog.file_mode = file_mode as EditorFileDialog.FileMode
	if current != "":
		_file_dialog.current_path = current
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_picked(p: String) -> void:
	match _dialog_mode:
		"open":
			open_path(p)
		"save_as":
			save_project(p)
		"place":
			place_file(p)
		"export_svg":
			_write_text(p, S.to_svg(doc, int(doc.get("active_ab", 0))), "svg")
		"export_svg_all":
			_write_text(p, S.to_svg(doc, -1), "svg")
		"export_png":
			export_png(p)


func _write_text(p: String, text: String, ext: String) -> void:
	var out: String = p if p.get_extension() != "" else p + "." + ext
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f == null:
		set_status("Could not write %s (error %d)" % [out, FileAccess.get_open_error()])
		return
	f.store_string(text)
	f.close()
	set_status("Exported %s" % out)
	if out.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()


## Old API kept from the first VectorCraft: the drawing as SVG text.
func to_svg() -> String:
	return S.to_svg(doc, int(doc.get("active_ab", 0)))


func export_png(p: String, scale: float = 1.0) -> void:
	var out: String = p if p.get_extension() != "" else p + ".png"
	var abs_: Array = doc["artboards"]
	var a: Dictionary = abs_[clampi(int(doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	var box := Rect2(float(a["x"]), float(a["y"]), float(a["w"]), float(a["h"]))
	var vp := SubViewport.new()
	vp.size = Vector2i(maxi(1, int(box.size.x * scale)), maxi(1, int(box.size.y * scale)))
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.msaa_2d = Viewport.MSAA_4X
	var holder: Control = Canvas.ExportView.new()
	holder.ed = self
	holder.box = box
	holder.scale_f = scale
	holder.size = Vector2(vp.size)
	vp.add_child(holder)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	vp.queue_free()
	if img == null or img.is_empty():
		set_status("PNG export failed (no renderer).")
		return
	var err: int = img.save_png(out)
	set_status("Exported %s" % out if err == OK else "Could not write %s" % out)
	if out.begins_with("res://"):
		EditorInterface.get_resource_filesystem().scan()


# --- dialogs ------------------------------------------------------------------------------------------------------------------------------------------------------

func _spin(parent: Control, label: String, lo: float, hi: float, value: float, step: float = 1.0, suffix: String = "") -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 110
	row.add_child(l)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.suffix = suffix
	s.custom_minimum_size.x = 140
	s.allow_greater = true
	row.add_child(s)
	return s


func _build_new_dialog() -> void:
	_new_dialog = ConfirmationDialog.new()
	_new_dialog.title = "New Document"
	var v := VBoxContainer.new()
	_new_dialog.add_child(v)
	var name_row := HBoxContainer.new()
	v.add_child(name_row)
	var nl := Label.new()
	nl.text = "Name"
	nl.custom_minimum_size.x = 110
	name_row.add_child(nl)
	var ne := LineEdit.new()
	ne.text = "Untitled"
	ne.custom_minimum_size.x = 200
	name_row.add_child(ne)
	_new_fields["name"] = ne
	var preset := OptionButton.new()
	var presets: Array = [["Web 800 x 600 px", 800, 600, "px"], ["Letter", 612, 792, "pt"], ["A4", 595.28, 841.89, "pt"], ["A3", 841.89, 1190.55, "pt"],
		["1920 x 1080 px", 1920, 1080, "px"], ["Square 1000 px", 1000, 1000, "px"], ["Icon 512 px", 512, 512, "px"]]
	for p in presets:
		preset.add_item(String(p[0]))
	v.add_child(preset)
	_new_fields["preset"] = preset
	_new_fields["w"] = _spin(v, "Width", 1, 20000, 800, 1)
	_new_fields["h"] = _spin(v, "Height", 1, 20000, 600, 1)
	var units := OptionButton.new()
	for u in D.UNIT_ORDER:
		units.add_item(String(D.UNIT_NAMES[u]))
	v.add_child(units)
	_new_fields["units"] = units
	_new_fields["abs"] = _spin(v, "Artboards", 1, 20, 1, 1)
	preset.item_selected.connect(func(i: int) -> void:
		(_new_fields["w"] as SpinBox).value = float(presets[i][1])
		(_new_fields["h"] as SpinBox).value = float(presets[i][2])
		units.select(D.UNIT_ORDER.find(String(presets[i][3]))))
	_new_dialog.confirmed.connect(func() -> void:
		var u: String = D.UNIT_ORDER[(_new_fields["units"] as OptionButton).selected]
		new_document((_new_fields["w"] as SpinBox).value, (_new_fields["h"] as SpinBox).value, u, (_new_fields["name"] as LineEdit).text)
		var extra: int = int((_new_fields["abs"] as SpinBox).value) - 1
		for k in extra:
			Cmds.add_artboard(self)
		fit_all())
	add_child(_new_dialog)


func _build_setup_dialog() -> void:
	_setup_dialog = ConfirmationDialog.new()
	_setup_dialog.title = "Document Setup"
	var v := VBoxContainer.new()
	_setup_dialog.add_child(v)
	var units := OptionButton.new()
	for u in D.UNIT_ORDER:
		units.add_item(String(D.UNIT_NAMES[u]))
	v.add_child(units)
	_setup_fields["units"] = units
	_setup_fields["w"] = _spin(v, "Artboard width", 1, 20000, 800, 1, " pt")
	_setup_fields["h"] = _spin(v, "Artboard height", 1, 20000, 600, 1, " pt")
	_setup_fields["bleed"] = _spin(v, "Grid size", 1, 500, 10, 1, " pt")
	_setup_dialog.confirmed.connect(func() -> void:
		push_undo()
		doc["units"] = D.UNIT_ORDER[(_setup_fields["units"] as OptionButton).selected]
		var abs_: Array = doc["artboards"]
		var a: Dictionary = abs_[clampi(int(doc.get("active_ab", 0)), 0, abs_.size() - 1)]
		a["w"] = (_setup_fields["w"] as SpinBox).value
		a["h"] = (_setup_fields["h"] as SpinBox).value
		grid_size = (_setup_fields["bleed"] as SpinBox).value
		touch())
	add_child(_setup_dialog)


func open_setup_dialog() -> void:
	(_setup_fields["units"] as OptionButton).select(maxi(0, D.UNIT_ORDER.find(String(doc.get("units", "pt")))))
	var abs_: Array = doc["artboards"]
	var a: Dictionary = abs_[clampi(int(doc.get("active_ab", 0)), 0, abs_.size() - 1)]
	(_setup_fields["w"] as SpinBox).value = float(a["w"])
	(_setup_fields["h"] as SpinBox).value = float(a["h"])
	(_setup_fields["bleed"] as SpinBox).value = grid_size
	_setup_dialog.popup_centered()


func confirm(text: String, action: Callable) -> void:
	_confirm.dialog_text = text
	_confirm_action = action
	_confirm.popup_centered()


# --- shortcuts ---------------------------------------------------------------------------------------------------------------------------------------------------

func _shortcut_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	if canvas != null and canvas.has_method("key_event"):
		if canvas.key_event(k):
			get_viewport().set_input_as_handled()
			return
	if not k.pressed or k.echo:
		return
	if k.is_command_or_control_pressed() or k.alt_pressed:
		return
	for def in TOOL_DEFS:
		var d: Array = def
		if int(d[3]) != 0 and k.keycode == int(d[3]) and k.shift_pressed == bool(d[4]):
			set_tool(String(d[0]))
			get_viewport().set_input_as_handled()
			return
	match k.keycode:
		KEY_X:
			swap_fill_stroke()
			get_viewport().set_input_as_handled()
		KEY_SLASH:
			set_fill(D.no_fill())
			get_viewport().set_input_as_handled()


# --- actions --------------------------------------------------------------------------------------------------------------------------------------------------------------

func do_action(action: String) -> void:
	match action:
		"new":
			(_new_fields["name"] as LineEdit).text = "Untitled-%d" % (tabs.size() + 1)
			_new_dialog.popup_centered()
		"open":
			_open_dialog("open", EditorFileDialog.FILE_MODE_OPEN_FILE, ["*.vectorcraft ; VectorCraft project", "*.svg ; SVG image"], "res://craft/")
		"place":
			_open_dialog("place", EditorFileDialog.FILE_MODE_OPEN_FILE, ["*.svg, *.png, *.jpg, *.jpeg, *.webp, *.vectorcraft ; Images, SVG and projects"])
		"save":
			save_project()
		"save_as":
			_open_dialog("save_as", EditorFileDialog.FILE_MODE_SAVE_FILE, ["*.vectorcraft ; VectorCraft project"], path if path != "" else DEFAULT_PATH)
		"export_svg":
			_open_dialog("export_svg", EditorFileDialog.FILE_MODE_SAVE_FILE, ["*.svg ; SVG image"])
		"export_svg_all":
			_open_dialog("export_svg_all", EditorFileDialog.FILE_MODE_SAVE_FILE, ["*.svg ; SVG image"])
		"export_png":
			_open_dialog("export_png", EditorFileDialog.FILE_MODE_SAVE_FILE, ["*.png ; PNG image"])
		"close":
			close_tab(cur)
		"setup":
			open_setup_dialog()
		"undo":
			do_undo()
		"redo":
			do_redo()
		"prefs":
			panels.show_prefs()
		"sel_all":
			var ids: Array = []
			for n in scope_items():
				if selectable(n):
					ids.append(D.nid(n))
			select_ids(ids)
		"sel_artboard":
			Cmds.select_on_artboard(self)
		"deselect":
			deselect()
		"sel_inverse":
			var keep: Array = []
			for n in scope_items():
				if selectable(n) and not sel.has(D.nid(n)):
					keep.append(D.nid(n))
			select_ids(keep)
		"sel_above", "sel_below":
			Cmds.select_neighbor(self, 1 if action == "sel_above" else -1)
		"sel_same_fill", "sel_same_stroke", "sel_same_weight", "sel_same_opacity":
			Cmds.select_same(self, action.trim_prefix("sel_same_"))
		"outline":
			outline_mode = not outline_mode
			canvas.queue_redraw()
			_update_tab_titles()
		"zoom_in":
			zoom_at(canvas.size * 0.5, 1.25)
		"zoom_out":
			zoom_at(canvas.size * 0.5, 0.8)
		"fit_artboard":
			fit_artboard()
		"fit_all":
			fit_all()
		"zoom100":
			_set_zoom_center(1.0)
		"reset_rot":
			vrot = 0.0
			_after_view_change()
		"rulers":
			show_rulers = not show_rulers
			canvas.queue_redraw()
		"grid":
			show_grid = not show_grid
			canvas.queue_redraw()
		"snap_grid":
			snap_grid = not snap_grid
			panels.refresh_props()
		"snap_point":
			snap_point = not snap_point
			panels.refresh_props()
		"bbox":
			show_bbox = not show_bbox
			canvas.queue_redraw()
		"guides":
			show_guides = not show_guides
			canvas.queue_redraw()
		"lock_guides":
			lock_guides = not lock_guides
		"make_guides":
			Cmds.make_guides(self)
		"release_guides":
			Cmds.release_guides(self)
		"clear_guides":
			push_undo()
			doc["guides"] = []
			touch()
		"persp_grid":
			Cmds.persp_toggle(self)
		"persp_define":
			Cmds.persp_define(self)
		"win_toolbox":
			_toolbox.visible = not _toolbox.visible
		"win_props":
			_right.visible = true
			show_right_tab(0)
		"win_layers":
			_right.visible = true
			show_right_tab(1)
		"win_libs":
			_right.visible = true
			show_right_tab(2)
		"win_hint":
			var hp: Control = _hint.get_parent().get_parent()
			hp.visible = not hp.visible
		"shortcuts":
			show_info("Keyboard Shortcuts", _shortcut_text())
		"about":
			show_info("About VectorCraft", "VectorCraft (Zetra Blue)\n\nA vector editor written from scratch for the Godot editor: Bezier paths, Pathfinder, gradients and gradient meshes, blends, repeat, envelope distort, perspective grid, dimensions and 3D revolve, with SVG import and export.\n\nProjects are .vectorcraft files (JSON). No code or files from any commercial program are used.")
		_:
			Cmds.run(self, action)


func _shortcut_text() -> String:
	return "Tools: V Selection, A Direct Selection, Q Lasso, M Rectangle, L Ellipse, P Pen, + / - Add / Delete anchor, Shift+C Anchor, N Pencil, B Paintbrush, Shift+B Blob brush, Shift+E Eraser, C Scissors,\nR Rotate, S Scale, O Reflect, T Type, Shift+D Dimension, G Gradient, U Gradient mesh, I Eyedropper, W Blend, Shift+P Perspective grid, Shift+V Perspective selection,\nShift+M Shape builder, Shift+O Artboard, Z Zoom, H Hand (Space pans), Shift+H Rotate view.\n\nEdit: Ctrl+Z / Ctrl+Shift+Z undo / redo, Ctrl+C / X / V, Ctrl+F / B paste in front / back, Ctrl+G group, Ctrl+Shift+G ungroup, Ctrl+7 clipping mask, Ctrl+8 compound path, Ctrl+J duplicate,\nCtrl+2 lock, Ctrl+3 hide, Ctrl+[ ] arrange, Ctrl+A select all, arrows nudge (Shift = x10).\n\nView: Ctrl+R rulers, Ctrl+' grid, Ctrl+Y outline, Ctrl+0 fit artboard, Ctrl+1 actual size, Ctrl+= / Ctrl+- zoom, X swap fill / stroke, D default colours, / none."
