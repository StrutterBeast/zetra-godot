@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Blecraft (Zetra Blue tab): a Blender-style workspace, as its own drop-in tool (was "Blender").
##
## The screen follows Blender's default layout: top menu + workspace tabs, a tool column and 3D viewport,
## the Outliner and Properties on the right, the Timeline under the viewport and a status bar.
## The viewport is a small Godot scene (grid, Cube, Camera, Light): middle mouse orbits, shift + middle
## mouse pans, the wheel zooms, left click selects, and the tool column moves / rotates / scales.
##
## This file is optional. studio_main.gd looks for it (DROP_INS) every time the editor starts: if
## the file exists, a "Blecraft" button appears in the Zetra Blue tab; if you delete it, the button
## is gone and nothing else changes.
##
## Blender itself is a large GPL v3 C/C++ program, so it is not compiled into Godot. The File menu opens the
## Blender Bridge, which runs the Blender you installed, in the background, with Blender's own glTF 2.0 add-on:
##   - finds your Blender (or you browse to it), shows its version
##   - lists every .blend file in the project
##   - Open in Blender, Convert to .glb / .gltf (Godot imports the result), Scene info
##   - Model -> .blend: turn a .glb / .gltf / .fbx into a .blend you can edit in Blender
##   - Auto-convert: when a .blend is saved, its .glb is rebuilt
##   - optional: let Godot's own importer read .blend files with the same Blender
## The Python that Blender runs is blecraft_bridge.py, next to this file.
## .blend files are opened with --disable-autoexec, so scripts inside an untrusted file do not run.

const BRIDGE := "res://addons/zetra_blue/blecraft/blecraft_bridge.py"
const SET_PATH := "zetra_blue/blender/path"
const SET_AUTO := "zetra_blue/blender/auto_convert"
const SET_FORMAT := "zetra_blue/blender/format"
const FORMATS := [
	["GLB (single file)", "GLB", "glb"],
	["glTF (separate files)", "GLTF_SEPARATE", "gltf"],
	["glTF (embedded)", "GLTF_EMBEDDED", "gltf"],
]
const POLL_SECONDS := 2.0

var _exe: String = ""
var _path_edit: LineEdit
var _version_label: Label
var _filter: LineEdit
var _list: ItemList
var _log: RichTextLabel
var _format: OptionButton
var _opt_yup: CheckBox
var _opt_apply: CheckBox
var _opt_anim: CheckBox
var _opt_sel: CheckBox
var _opt_cam: CheckBox
var _opt_light: CheckBox
var _opt_over: CheckBox
var _auto: CheckBox
var _exe_dialog: EditorFileDialog
var _model_dialog: EditorFileDialog
var _buttons: Array[Button] = []
var _timer: Timer
var _thread: Thread
var _busy: bool = false
var _queue: Array = []              # pending jobs: Dictionary {args, label, done}
var _mtimes: Dictionary = {}        # .blend path -> last seen modified time
var _paths: PackedStringArray = PackedStringArray()


func _get_id() -> String:
	return "blecraft"


func _get_title() -> String:
	return "Blecraft"


func _get_icon_name() -> String:
	return "Node3D"


# --- Blender-style layout ----------------------------------------------------------------------
# Same screen plan as Blender's default window:
#   top menu + workspace tabs / tool column + 3D viewport / Outliner / Properties / Timeline / status bar

const WORKSPACE_NAMES := ["Layout", "Modeling", "Sculpting", "UV Editing", "Texture Paint", "Shading", "Animation", "Rendering", "Compositing", "Geometry Nodes", "Scripting"]
const WORKSPACE_MODES := ["object", "edit", "sculpt", "edit", "paint", "object", "pose", "object", "object", "object", "object"]
# Each workspace's extra editor: [script key, where it sits]. "left" and "bottom" share the screen with the
# 3D viewport; "full" replaces the viewport (Rendering and Compositing are not 3D screens in Blender either).
const WORKSPACE_AREAS := [["", ""], ["", ""], ["", ""], ["ws_uv", "left"], ["ws_paintview", "left"], ["ws_shading", "bottom"], ["ws_animation", "bottom"], ["ws_rendering", "full"], ["ws_compositing", "full"], ["ws_geonodes", "bottom"], ["ws_scripting", "left"]]
const MODE_LABELS := {"object": "Object Mode", "edit": "Edit Mode", "sculpt": "Sculpt Mode", "paint": "Texture Paint", "pose": "Pose Mode"}
const MODE_ORDER := ["object", "edit", "sculpt", "paint", "pose"]
const MODE_TOOLS := {"edit": "mode_edit", "sculpt": "mode_sculpt", "paint": "mode_paint"}
const WS_DIR := "res://addons/zetra_blue/blecraft/"
const MESH_SCRIPT := "res://addons/zetra_blue/blecraft/bc_mesh.gd"
const VERSION_TEXT := "Blecraft 1.1"
const GRID_HALF := 10

var _ws_buttons: Array[Button] = []
var _ws_index: int = 0
var _mode_button: MenuButton
var _hint_label: Label
var _vp_info: Label
var _vp: SubViewport
var _cam: Camera3D
var _objects: Array = []            # {name, node, mesh, kind}
var _selected: int = -1
var _mat_norm: StandardMaterial3D
var _mat_sel: StandardMaterial3D
var _yaw: float = deg_to_rad(40.0)
var _pitch: float = deg_to_rad(28.0)
var _dist: float = 11.0
var _target: Vector3 = Vector3.ZERO
var _tool: String = "select"
var _tool_buttons: Dictionary = {}
var _outliner: Tree
var _outliner_panel: Control
var _timeline_panel: Control
var _props_panel: Control
var _sections: Dictionary = {}      # title -> body VBox
var _tf: Dictionary = {}            # "loc_x" ... -> SpinBox
var _tf_name: Label
var _syncing: bool = false
var _frame: int = 1
var _sp_frame: SpinBox
var _sp_start: SpinBox
var _sp_end: SpinBox
var _ruler: HSlider
var _play_btn: Button
var _play_timer: Timer
var _bridge_dialog: AcceptDialog
var _bridge_root: VBoxContainer
var _ctx_menu: PopupMenu
var _vp_holder: Control
var _vp_area: Control
var _mode_opts: HFlowContainer
var _area_left: PanelContainer
var _area_bottom: PanelContainer
var _bottom_box: VBoxContainer
var _area_current: Control
var _mode: String = "object"
var _mode_tool: Control
var _panels: Dictionary = {}        # script key -> panel instance (kept so work survives tab switches)
var _mesh_script: GDScript
var anim_interp: String = "linear"   # read by the Animation tab
var gn_eval: Callable = Callable()   # set by the Geometry Nodes tab: (object index, BCMesh) -> BCMesh
var last_job_text: String = ""
var last_job_result: Dictionary = {}


func _register() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 0)
	_make_materials()
	_build_top_bar()
	var body := HSplitContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var left := VSplitContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(left)
	var mid := HSplitContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(mid)
	_area_left = PanelContainer.new()
	_area_left.custom_minimum_size = Vector2(380, 0)
	_area_left.visible = false
	mid.add_child(_area_left)
	_vp_area = _build_viewport_area()
	mid.add_child(_vp_area)
	_bottom_box = VBoxContainer.new()
	left.add_child(_bottom_box)
	_area_bottom = PanelContainer.new()
	_area_bottom.custom_minimum_size = Vector2(0, 250)
	_area_bottom.visible = false
	_bottom_box.add_child(_area_bottom)
	_timeline_panel = _build_timeline()
	_bottom_box.add_child(_timeline_panel)
	var right := VSplitContainer.new()
	right.custom_minimum_size = Vector2(300, 0)
	body.add_child(right)
	_outliner_panel = _build_outliner()
	right.add_child(_outliner_panel)
	_props_panel = _build_properties()
	right.add_child(_props_panel)
	_build_status_bar()
	_build_bridge_dialog()
	_build_default_scene()
	_set_workspace(0)
	_select_object(_find_object("Cube"))


func _make_materials() -> void:
	_mat_norm = StandardMaterial3D.new()
	_mat_norm.albedo_color = Color(0.8, 0.8, 0.8)
	_mat_norm.roughness = 0.6
	# The selection tint is an overlay on top of the object's own material (so Shading and Texture Paint can
	# change the material without losing the highlight).
	_mat_sel = StandardMaterial3D.new()
	_mat_sel.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_sel.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_sel.albedo_color = Color(1.0, 0.55, 0.1, 0.22)


func _icon(icon_name: String) -> Texture2D:
	# Our own drawn icon first (the same style as PhotoCraft's), so a missing Godot icon never turns into a letter.
	var drawn := preload("res://addons/zetra_blue/studio/zb_icons.gd").make(icon_name)
	if drawn != null:
		return drawn
	var et := EditorInterface.get_editor_theme()
	if et != null and et.has_icon(icon_name, "EditorIcons"):
		return et.get_icon(icon_name, "EditorIcons")
	return null


func _menu(title: String, items: Array, handler: Callable) -> MenuButton:
	var mb := MenuButton.new()
	mb.text = title
	mb.flat = true
	var pm := mb.get_popup()
	for i in items.size():
		if String(items[i]) == "-":
			pm.add_separator()
		else:
			pm.add_item(String(items[i]), i)
	pm.id_pressed.connect(func(id: int) -> void: handler.call(String(items[id])))
	return mb


func _panel(title: String, content: Control) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	pc.add_child(v)
	if title != "":
		var l := Label.new()
		l.text = title
		l.modulate = Color(1, 1, 1, 0.7)
		v.add_child(l)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(content)
	return pc


# Top menu (File Edit Render Window Help) and the workspace tabs sit on one row, like Blender.
func _build_top_bar() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	bar.add_child(_menu("File", ["Blender Bridge...", "-", "Open .blend in Blender", "Convert to glTF for Godot", "Model -> .blend..."], _on_file_menu))
	bar.add_child(_menu("Edit", ["Frame Selected", "Reset View", "-", "Deselect All"], _on_edit_menu))
	bar.add_child(_menu("Render", ["Render Properties"], _on_render_menu))
	bar.add_child(_menu("Window", ["Toggle Outliner", "Toggle Properties", "Toggle Timeline"], _on_window_menu))
	bar.add_child(_menu("Help", ["About Blecraft"], _on_help_menu))
	bar.add_child(VSeparator.new())
	var group := ButtonGroup.new()
	for i in WORKSPACE_NAMES.size():
		var b := Button.new()
		b.text = WORKSPACE_NAMES[i]
		b.toggle_mode = true
		b.flat = true
		b.button_group = group
		b.pressed.connect(_set_workspace.bind(i))
		bar.add_child(b)
		_ws_buttons.append(b)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var scene := Label.new()
	scene.text = "Scene"
	scene.modulate = Color(1, 1, 1, 0.7)
	bar.add_child(scene)


func _set_workspace(i: int) -> void:
	_ws_index = clampi(i, 0, WORKSPACE_NAMES.size() - 1)
	if _ws_index < _ws_buttons.size():
		_ws_buttons[_ws_index].set_pressed_no_signal(true)
	var area: Array = WORKSPACE_AREAS[_ws_index]
	_show_area(String(area[0]), String(area[1]))
	_set_mode(String(WORKSPACE_MODES[_ws_index]))
	# Animation gives the timeline more room.
	if _timeline_panel != null:
		_timeline_panel.custom_minimum_size = Vector2(0, 190 if _ws_index == 6 else 90)
	if _hint_label != null:
		_hint_label.text = "%s workspace" % WORKSPACE_NAMES[_ws_index] if _ws_index != 0 else _default_hint()


## Loads a panel script (workspace editor or mode tool) by key. A script error only loses that one panel.
func _get_panel(key: String) -> Control:
	if _panels.has(key):
		return _panels[key] as Control
	var made: Control = null
	var scr: Variant = load(WS_DIR + ("ws/%s.gd" % key))
	if scr is GDScript and (scr as GDScript).can_instantiate():
		var inst: Variant = (scr as GDScript).new()
		if inst is Control:
			made = inst as Control
			made.set("host", self)
			made.call("setup")
	if made == null:
		var msg := Label.new()
		msg.text = "This tab could not load (%s). Open the Output panel to see the script error." % key
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		made = msg
	_panels[key] = made
	return made


func _show_area(key: String, place: String) -> void:
	if _area_current != null:
		if _area_current.has_method("leave"):
			_area_current.call("leave")
		if _area_current.get_parent() != null:
			_area_current.get_parent().remove_child(_area_current)
		_area_current = null
	_area_left.visible = false
	_area_bottom.visible = false
	_area_left.size_flags_horizontal = Control.SIZE_FILL
	_vp_area.visible = true
	_bottom_box.visible = true
	if key == "":
		return
	var panel := _get_panel(key)
	var holder: PanelContainer = _area_bottom if place == "bottom" else _area_left
	holder.add_child(panel)
	holder.visible = true
	_area_current = panel
	if place == "full":
		_area_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_vp_area.visible = false
		_bottom_box.visible = false
	if panel.has_method("enter"):
		panel.call("enter")


func _set_mode(m: String) -> void:
	if _mode_tool != null:
		if _mode_tool.has_method("leave"):
			_mode_tool.call("leave")
		if _mode_tool.get_parent() != null:
			_mode_tool.get_parent().remove_child(_mode_tool)
		_mode_tool = null
	_mode = m
	if _mode_button != null:
		_mode_button.text = String(MODE_LABELS.get(m, "Object Mode"))
	if _mode_opts == null:
		return
	_mode_opts.visible = false
	if MODE_TOOLS.has(m):
		var t := _get_panel(String(MODE_TOOLS[m]))
		_mode_opts.add_child(t)
		_mode_opts.visible = true
		_mode_tool = t
		if t.has_method("enter"):
			t.call("enter")


func _on_mode_menu(id: int) -> void:
	_set_mode(String(MODE_ORDER[id]))


func _notify(method: String) -> void:
	for c in [_mode_tool, _area_current]:
		if c != null and is_instance_valid(c) and c.has_method(method):
			c.call(method)


func _redraw_overlays() -> void:
	if _vp_holder == null:
		return
	for c in _vp_holder.get_children():
		if c.has_meta("bc_overlay"):
			(c as Control).queue_redraw()


func _default_hint() -> String:
	return "Select (left click)      Rotate View (middle mouse)      Object Context Menu (right click)"


# 3D viewport: left tool column, header menus, the scene itself.
func _build_viewport_area() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.custom_minimum_size = Vector2(300, 240)

	var header := HBoxContainer.new()
	box.add_child(header)
	_mode_button = MenuButton.new()
	_mode_button.text = "Object Mode"
	_mode_button.flat = false
	header.add_child(_mode_button)
	var mp := _mode_button.get_popup()
	for i in MODE_ORDER.size():
		mp.add_item(String(MODE_LABELS[MODE_ORDER[i]]), i)
	mp.id_pressed.connect(_on_mode_menu)
	header.add_child(_menu("View", ["Frame Selected", "Reset View"], _on_edit_menu))
	header.add_child(_menu("Select", ["Deselect All"], _on_edit_menu))
	header.add_child(_menu("Add", ["Cube", "Sphere", "High-res Sphere", "Cylinder", "Plane"], _on_add_menu))
	header.add_child(_menu("Object", ["Delete", "Shade Smooth", "Shade Flat"], _on_object_menu))
	_mode_opts = HFlowContainer.new()
	_mode_opts.visible = false
	box.add_child(_mode_opts)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(row)

	var tools := VBoxContainer.new()
	row.add_child(tools)
	var group := ButtonGroup.new()
	for spec in [["select", "Select", "ToolSelect"], ["move", "Move", "ToolMove"], ["rotate", "Rotate", "ToolRotate"], ["scale", "Scale", "ToolScale"]]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.tooltip_text = String(spec[1])
		b.icon = _icon(String(spec[2]))
		if b.icon == null:
			b.text = String(spec[1]).left(1)
		b.pressed.connect(func() -> void: _tool = String(spec[0]))
		tools.add_child(b)
		_tool_buttons[String(spec[0])] = b
	(_tool_buttons["select"] as Button).set_pressed_no_signal(true)

	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	row.add_child(holder)
	_vp_holder = holder
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	svc.gui_input.connect(_on_vp_input)
	holder.add_child(svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(_vp)
	_vp_info = Label.new()
	_vp_info.position = Vector2(10, 6)
	_vp_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_vp_info)

	_cam = Camera3D.new()
	_cam.current = true
	_vp.add_child(_cam)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.24, 0.24, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.55)
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	_vp.add_child(_make_grid())
	_update_cam()

	_ctx_menu = PopupMenu.new()
	_ctx_menu.add_item("Frame Selected", 0)
	_ctx_menu.add_item("Reset View", 1)
	_ctx_menu.add_separator()
	_ctx_menu.add_item("Delete", 2)
	_ctx_menu.id_pressed.connect(_on_ctx_menu)
	box.add_child(_ctx_menu)
	return box


func _on_play_tick() -> void:
	var nxt := _frame + 1
	_set_frame(int(_sp_start.value) if nxt > int(_sp_end.value) else nxt)


func _on_ctx_menu(id: int) -> void:
	if id == 0:
		_frame_selected()
	elif id == 1:
		_reset_view()
	elif id == 2:
		_delete_selected()


func _make_grid() -> MeshInstance3D:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	for i in range(-GRID_HALF, GRID_HALF + 1):
		var c := Color(0.32, 0.32, 0.32)
		if i == 0:
			c = Color(0.55, 0.2, 0.2)   # X axis line (red)
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(-GRID_HALF, 0, i))
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(GRID_HALF, 0, i))
		c = Color(0.32, 0.32, 0.32)
		if i == 0:
			c = Color(0.3, 0.55, 0.2)   # depth axis line (green)
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(i, 0, -GRID_HALF))
		im.surface_set_color(c)
		im.surface_add_vertex(Vector3(i, 0, GRID_HALF))
	im.surface_end()
	var mi := MeshInstance3D.new()
	mi.mesh = im
	mi.layers = 2   # the grid is on layer 2 so a render (layer 1 only) leaves it out
	return mi


func _update_cam() -> void:
	if _cam == null:
		return
	var offset := Vector3(cos(_pitch) * sin(_yaw), sin(_pitch), cos(_pitch) * cos(_yaw)) * _dist
	_cam.look_at_from_position(_target + offset, _target, Vector3.UP)
	_redraw_overlays()


func _reset_view() -> void:
	_yaw = deg_to_rad(40.0)
	_pitch = deg_to_rad(28.0)
	_dist = 11.0
	_target = Vector3.ZERO
	_update_cam()


func _frame_selected() -> void:
	if _selected >= 0 and _selected < _objects.size():
		_target = (_objects[_selected]["node"] as Node3D).global_position
		_dist = 8.0
		_update_cam()


func _on_vp_input(event: InputEvent) -> void:
	if _mode_tool != null and _mode_tool.has_method("vp_input") and bool(_mode_tool.call("vp_input", event)):
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if (mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0:
			if mm.shift_pressed:
				var right := _cam.global_transform.basis.x
				var up := _cam.global_transform.basis.y
				_target += (-right * mm.relative.x + up * mm.relative.y) * _dist * 0.0015
			else:
				_yaw -= mm.relative.x * 0.008
				_pitch = clampf(_pitch + mm.relative.y * 0.008, deg_to_rad(-85.0), deg_to_rad(85.0))
			_update_cam()
		elif (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and _selected >= 0 and _tool != "select":
			_drag_tool(mm.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_dist = maxf(1.5, _dist * 0.9)
				_update_cam()
			MOUSE_BUTTON_WHEEL_DOWN:
				_dist = minf(80.0, _dist * 1.1)
				_update_cam()
			MOUSE_BUTTON_LEFT:
				_select_object(_pick(mb.position))
			MOUSE_BUTTON_RIGHT:
				_ctx_menu.popup_on_parent(Rect2i(Vector2i(mb.global_position), Vector2i(1, 1)))


func _drag_tool(rel: Vector2) -> void:
	var node := _objects[_selected]["node"] as Node3D
	match _tool:
		"move":
			var right := _cam.global_transform.basis.x
			var fwd := -_cam.global_transform.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			node.global_position += (right * rel.x - fwd * rel.y) * _dist * 0.002
		"rotate":
			node.rotate_y(rel.x * 0.01)
		"scale":
			node.scale = (node.scale * (1.0 - rel.y * 0.005)).clamp(Vector3(0.05, 0.05, 0.05), Vector3(50, 50, 50))
	_sync_transform()


# Returns the index of the nearest object under the mouse, or -1.
func _pick(pos: Vector2) -> int:
	var from := _cam.project_ray_origin(pos)
	var dir := _cam.project_ray_normal(pos)
	var best := -1
	var best_d := INF
	for i in _objects.size():
		var mesh := _objects[i]["mesh"] as MeshInstance3D
		if mesh == null or not mesh.is_visible_in_tree():
			continue
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		var hit: Variant = box.intersects_ray(from, dir)
		if hit != null:
			var d := from.distance_to(hit as Vector3)
			if d < best_d:
				best_d = d
				best = i
	return best


# --- scene objects ---------------------------------------------------------------------------

func _build_default_scene() -> void:
	var cube := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2, 2, 2)
	cube.mesh = bm
	_register_object("Camera", _make_camera_marker(), "camera")
	_register_object("Cube", cube, "mesh")
	_register_object("Light", _make_light_marker(), "light")
	_refresh_outliner()


func _make_camera_marker() -> Node3D:
	var root := Node3D.new()
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = 0.7
	cm.height = 1.0
	cone.mesh = cm
	cone.rotation.x = deg_to_rad(-90.0)   # the cone tip points along the camera's view direction
	root.add_child(cone)
	root.set_meta("mesh", cone)
	return root


func _make_light_marker() -> Node3D:
	var root := OmniLight3D.new()
	root.omni_range = 40.0
	root.light_energy = 2.0
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	ball.mesh = sm
	root.add_child(ball)
	root.set_meta("mesh", ball)
	return root


func _register_object(obj_name: String, node: Node3D, kind: String) -> void:
	_vp.add_child(node)
	var mesh: MeshInstance3D = node as MeshInstance3D
	if node.has_meta("mesh"):
		mesh = node.get_meta("mesh") as MeshInstance3D
	var own_mat: StandardMaterial3D = _mat_norm.duplicate() as StandardMaterial3D
	if mesh != null:
		mesh.material_override = own_mat
		if kind != "mesh":
			mesh.layers = 2   # camera and light markers are not part of a render
	match kind:
		"camera":
			node.position = Vector3(7.4, 5.0, 6.9)
			node.look_at(Vector3.ZERO, Vector3.UP)
		"light":
			node.position = Vector3(4.1, 5.9, -1.0)
	_objects.append({"name": _unique_name(obj_name), "node": node, "mesh": mesh, "kind": kind, "mat": own_mat, "bm": null,
			"keys": {"loc": {}, "rot": {}, "scl": {}}})


func _unique_name(base: String) -> String:
	var n := base
	var k := 0
	while _find_object(n) >= 0:
		k += 1
		n = "%s.%03d" % [base, k]
	return n


func _find_object(obj_name: String) -> int:
	for i in _objects.size():
		if String(_objects[i]["name"]) == obj_name:
			return i
	return -1


func _select_object(i: int) -> void:
	_selected = i if i >= 0 and i < _objects.size() else -1
	for k in _objects.size():
		var mesh := _objects[k]["mesh"] as MeshInstance3D
		if mesh != null:
			mesh.material_overlay = _mat_sel if k == _selected else null
	if _outliner != null:
		_outliner_select(_selected)
	_sync_transform()
	if _vp_info != null:
		_vp_info.text = "User Perspective\n(1) Collection | %s" % (String(_objects[_selected]["name"]) if _selected >= 0 else "")
	_notify("on_select")
	_redraw_overlays()


func _delete_selected() -> void:
	if _selected < 0:
		return
	var node := _objects[_selected]["node"] as Node
	_objects.remove_at(_selected)
	node.queue_free()
	_selected = -1
	_refresh_outliner()
	_select_object(-1)


func _on_add_menu(item: String) -> void:
	var bm: Variant = ws_new_mesh()
	if bm == null:
		ws_say("The mesh script could not load. Check the Output panel.")
		return
	if item == "Sphere":
		bm.make_sphere(1.0, 24, 12)
	elif item == "High-res Sphere":
		bm.make_sphere(1.0, 40, 20)
	elif item == "Cylinder":
		bm.make_cylinder(1.0, 2.0, 24)
	elif item == "Plane":
		bm.make_grid(Vector2(4, 4), 8, 8)
	else:
		bm.make_box(Vector3(2, 2, 2))
	ws_add_object(item, bm)


func _on_object_menu(item: String) -> void:
	if item == "Delete":
		_delete_selected()
	elif item == "Shade Smooth" or item == "Shade Flat":
		var bm: Variant = ws_mesh_of(_selected)
		if bm != null:
			bm.smooth = item == "Shade Smooth"
			ws_commit(_selected)


# --- outliner ----------------------------------------------------------------------------------

func _build_outliner() -> Control:
	_outliner = Tree.new()
	_outliner.columns = 2
	_outliner.hide_root = true
	_outliner.set_column_expand(1, false)
	_outliner.set_column_custom_minimum_width(1, 34)
	_outliner.item_selected.connect(_on_outliner_selected)
	_outliner.item_edited.connect(_on_outliner_edited)
	var p := _panel("Outliner", _outliner)
	p.custom_minimum_size = Vector2(0, 140)
	return p


func _refresh_outliner() -> void:
	if _outliner == null:
		return
	_outliner.clear()
	var root := _outliner.create_item()
	var scene := _outliner.create_item(root)
	scene.set_text(0, "Scene Collection")
	scene.set_icon(0, _icon("Node"))
	scene.set_selectable(0, false)
	scene.set_selectable(1, false)
	var coll := _outliner.create_item(scene)
	coll.set_text(0, "Collection")
	coll.set_icon(0, _icon("Folder"))
	coll.set_selectable(0, false)
	coll.set_selectable(1, false)
	for i in _objects.size():
		var o: Dictionary = _objects[i]
		var it := _outliner.create_item(coll)
		it.set_text(0, String(o["name"]))
		var icon_name := "MeshInstance3D"
		if String(o["kind"]) == "camera":
			icon_name = "Camera3D"
		elif String(o["kind"]) == "light":
			icon_name = "OmniLight3D"
		it.set_icon(0, _icon(icon_name))
		it.set_metadata(0, i)
		it.set_cell_mode(1, TreeItem.CELL_MODE_CHECK)
		it.set_checked(1, (o["node"] as Node3D).visible)
		it.set_editable(1, true)
		it.set_tooltip_text(1, "Show in viewport")
	scene.set_collapsed(false)
	coll.set_collapsed(false)


func _outliner_select(i: int) -> void:
	if _outliner == null:
		return
	var root := _outliner.get_root()
	if root == null:
		return
	var stack: Array = [root]
	while not stack.is_empty():
		var it := stack.pop_back() as TreeItem
		if it.get_metadata(0) != null and int(it.get_metadata(0)) == i:
			it.select(0)
			return
		for c in it.get_children():
			stack.append(c)
	_outliner.deselect_all()


func _on_outliner_selected() -> void:
	var it := _outliner.get_selected()
	if it != null and it.get_metadata(0) != null:
		var idx := int(it.get_metadata(0))
		if idx != _selected:
			_select_object(idx)


func _on_outliner_edited() -> void:
	var it := _outliner.get_edited()
	if it != null and it.get_metadata(0) != null:
		var idx := int(it.get_metadata(0))
		if idx >= 0 and idx < _objects.size():
			(_objects[idx]["node"] as Node3D).visible = it.is_checked(1)


# --- properties --------------------------------------------------------------------------------

func _build_properties() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)

	var scene := _section(v, "Scene", true)
	var eng := HBoxContainer.new()
	scene.add_child(eng)
	var el := Label.new()
	el.text = "Render Engine"
	el.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eng.add_child(el)
	var ob := OptionButton.new()
	for e in ["Eevee", "Cycles", "Workbench"]:
		ob.add_item(e)
	eng.add_child(ob)

	var samp := _section(v, "Sampling", true)
	for spec in [["Render", 64], ["Viewport", 16]]:
		var r := HBoxContainer.new()
		samp.add_child(r)
		var l := Label.new()
		l.text = String(spec[0])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(l)
		var sb := SpinBox.new()
		sb.min_value = 1
		sb.max_value = 4096
		sb.value = int(spec[1])
		r.add_child(sb)
	var dn := CheckBox.new()
	dn.text = "Viewport Denoising"
	dn.button_pressed = true
	samp.add_child(dn)

	var tr := _section(v, "Transform", true)
	_tf_name = Label.new()
	tr.add_child(_tf_name)
	for group in [["Location", "loc", 0.1], ["Rotation", "rot", 1.0], ["Scale", "scl", 0.05]]:
		var gl := Label.new()
		gl.text = String(group[0])
		tr.add_child(gl)
		var row := HBoxContainer.new()
		tr.add_child(row)
		for axis in ["x", "y", "z"]:
			var sb := SpinBox.new()
			sb.min_value = -10000.0
			sb.max_value = 10000.0
			sb.step = float(group[2])
			sb.prefix = axis.to_upper()
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.value_changed.connect(_on_tf_changed)
			row.add_child(sb)
			_tf["%s_%s" % [group[1], axis]] = sb

	var br := _section(v, "Blender Bridge", false)
	var bl := Label.new()
	bl.text = "Open, convert and export .blend files with the real Blender."
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	br.add_child(bl)
	br.add_child(_btn("Open Blender Bridge...", _open_bridge, false))
	return _panel("Properties", scroll)


# A collapsible block: a flat button header that shows or hides its body.
func _section(parent: VBoxContainer, title: String, expanded: bool) -> VBoxContainer:
	var head := Button.new()
	head.flat = true
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.toggle_mode = true
	head.button_pressed = expanded
	parent.add_child(head)
	var body := VBoxContainer.new()
	body.visible = expanded
	parent.add_child(body)
	head.text = ("v " if expanded else "> ") + title
	head.toggled.connect(func(on: bool) -> void:
		body.visible = on
		head.text = ("v " if on else "> ") + title)
	_sections[title] = body
	return body


func _sync_transform() -> void:
	if _tf.is_empty():
		return
	_syncing = true
	var has := _selected >= 0 and _selected < _objects.size()
	_tf_name.text = String(_objects[_selected]["name"]) if has else "(nothing selected)"
	for key in _tf:
		(_tf[key] as SpinBox).editable = has
	if has:
		var n := _objects[_selected]["node"] as Node3D
		var rot := n.rotation_degrees
		for a in 3:
			var axis: String = ["x", "y", "z"][a]
			(_tf["loc_" + axis] as SpinBox).value = n.position[a]
			(_tf["rot_" + axis] as SpinBox).value = rot[a]
			(_tf["scl_" + axis] as SpinBox).value = n.scale[a]
	_syncing = false


func _on_tf_changed(_v: float) -> void:
	if _syncing or _selected < 0 or _selected >= _objects.size():
		return
	var n := _objects[_selected]["node"] as Node3D
	n.position = Vector3((_tf["loc_x"] as SpinBox).value, (_tf["loc_y"] as SpinBox).value, (_tf["loc_z"] as SpinBox).value)
	n.rotation_degrees = Vector3((_tf["rot_x"] as SpinBox).value, (_tf["rot_y"] as SpinBox).value, (_tf["rot_z"] as SpinBox).value)
	n.scale = Vector3((_tf["scl_x"] as SpinBox).value, (_tf["scl_y"] as SpinBox).value, (_tf["scl_z"] as SpinBox).value)


# --- timeline ----------------------------------------------------------------------------------

func _build_timeline() -> Control:
	var box := VBoxContainer.new()
	var bar := HBoxContainer.new()
	box.add_child(bar)
	for spec in [["|<", "start"], ["<", "prev"], ["Play", "play"], [">", "next"], [">|", "end"]]:
		var b := Button.new()
		b.text = String(spec[0])
		b.pressed.connect(_on_tl.bind(String(spec[1])))
		bar.add_child(b)
		if String(spec[1]) == "play":
			_play_btn = b
	_sp_frame = _spin(1, 1, 100000)
	_sp_frame.value_changed.connect(func(v: float) -> void: _set_frame(int(v)))
	bar.add_child(_sp_frame)
	var sl := Label.new()
	sl.text = "Start"
	bar.add_child(sl)
	_sp_start = _spin(1, 0, 100000)
	_sp_start.value_changed.connect(func(_v: float) -> void: _ruler.min_value = _sp_start.value)
	bar.add_child(_sp_start)
	var el := Label.new()
	el.text = "End"
	bar.add_child(el)
	_sp_end = _spin(250, 1, 100000)
	_sp_end.value_changed.connect(func(_v: float) -> void: _ruler.max_value = _sp_end.value)
	bar.add_child(_sp_end)
	_ruler = HSlider.new()
	_ruler.min_value = 1
	_ruler.max_value = 250
	_ruler.step = 1
	_ruler.value = 1
	_ruler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ruler.value_changed.connect(func(v: float) -> void: _set_frame(int(v)))
	box.add_child(_ruler)
	_play_timer = Timer.new()
	_play_timer.wait_time = 1.0 / 24.0
	_play_timer.timeout.connect(_on_play_tick)
	box.add_child(_play_timer)
	var p := _panel("Timeline", box)
	p.custom_minimum_size = Vector2(0, 90)
	return p


func _spin(value: float, lo: float, hi: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.step = 1
	return s


func _on_tl(kind: String) -> void:
	match kind:
		"start": _set_frame(int(_sp_start.value))
		"end": _set_frame(int(_sp_end.value))
		"prev": _set_frame(_frame - 1)
		"next": _set_frame(_frame + 1)
		"play":
			if _play_timer.is_stopped():
				_play_timer.start()
				_play_btn.text = "Pause"
			else:
				_play_timer.stop()
				_play_btn.text = "Play"


func _set_frame(f: int) -> void:
	_frame = clampi(f, int(_sp_start.value), int(_sp_end.value))
	_sp_frame.set_value_no_signal(_frame)
	_ruler.set_value_no_signal(_frame)
	_apply_keys()
	_notify("on_frame")


## Sets every animated object to its keyframed transform for the current frame.
func _apply_keys() -> void:
	for o in _objects:
		var od: Dictionary = o
		var keys: Dictionary = od.get("keys", {})
		var node := od["node"] as Node3D
		for ch in ["loc", "rot", "scl"]:
			var ks: Dictionary = keys.get(ch, {})
			if ks.is_empty():
				continue
			var v := _sample_keys(ks, _frame)
			if ch == "loc":
				node.position = v
			elif ch == "rot":
				node.rotation_degrees = v
			else:
				node.scale = v
	_sync_transform()


func _sample_keys(ks: Dictionary, f: int) -> Vector3:
	var frames: Array = ks.keys()
	frames.sort()
	var first: int = int(frames[0])
	var last: int = int(frames[frames.size() - 1])
	if f <= first:
		return ks[first] as Vector3
	if f >= last:
		return ks[last] as Vector3
	for i in frames.size() - 1:
		var f0: int = int(frames[i])
		var f1: int = int(frames[i + 1])
		if f >= f0 and f <= f1:
			var t: float = float(f - f0) / float(f1 - f0)
			if anim_interp == "smooth":
				t = t * t * (3.0 - 2.0 * t)
			elif anim_interp == "constant":
				t = 0.0
			return (ks[f0] as Vector3).lerp(ks[f1] as Vector3, t)
	return ks[first] as Vector3


# --- status bar and menus ---------------------------------------------------------------------

func _build_status_bar() -> void:
	var bar := HBoxContainer.new()
	add_child(bar)
	_hint_label = Label.new()
	_hint_label.text = _default_hint()
	_hint_label.modulate = Color(1, 1, 1, 0.65)
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_hint_label)
	var v := Label.new()
	v.text = VERSION_TEXT
	v.modulate = Color(1, 1, 1, 0.65)
	bar.add_child(v)


func _on_file_menu(item: String) -> void:
	match item:
		"Blender Bridge...": _open_bridge()
		"Open .blend in Blender": _on_open()
		"Convert to glTF for Godot": _on_convert()
		"Model -> .blend...": _model_dialog.popup_centered_ratio(0.7)


func _on_edit_menu(item: String) -> void:
	match item:
		"Frame Selected": _frame_selected()
		"Reset View": _reset_view()
		"Deselect All": _select_object(-1)


func _on_render_menu(_item: String) -> void:
	_set_workspace(7)


func _on_window_menu(item: String) -> void:
	match item:
		"Toggle Outliner": _outliner_panel.visible = not _outliner_panel.visible
		"Toggle Properties": _props_panel.visible = not _props_panel.visible
		"Toggle Timeline": _timeline_panel.visible = not _timeline_panel.visible


func _on_help_menu(_item: String) -> void:
	var d := AcceptDialog.new()
	d.title = "About Blecraft"
	d.dialog_text = "Blecraft: a Blender-style workspace for Zetra Blue.\nThe layout follows Blender's default window. It does not contain Blender's code; the Blender Bridge (File menu) runs the Blender you installed."
	d.confirmed.connect(d.queue_free)
	d.canceled.connect(d.queue_free)
	EditorInterface.get_base_control().add_child(d)
	d.popup_centered()


func _build_bridge_dialog() -> void:
	_bridge_dialog = AcceptDialog.new()
	_bridge_dialog.title = "Blender Bridge"
	_bridge_dialog.ok_button_text = "Close"
	_bridge_root = VBoxContainer.new()
	_bridge_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bridge_dialog.add_child(_bridge_root)
	EditorInterface.get_base_control().add_child(_bridge_dialog)
	_build_bridge(_bridge_root)


func _open_bridge() -> void:
	_refresh_list()
	_bridge_dialog.popup_centered(Vector2i(980, 640))



# --- Blender Bridge panel (File > Blender Bridge...) -------------------------------------------

func _build_bridge(root: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	root.add_child(top)
	var lbl := Label.new()
	lbl.text = "Blender program:"
	top.add_child(lbl)
	_path_edit = LineEdit.new()
	_path_edit.placeholder_text = "Path to blender / blender.exe (Detect looks in the usual places)"
	_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path_edit.text_submitted.connect(_on_path_submitted)
	top.add_child(_path_edit)
	top.add_child(_btn("Browse...", func(): _exe_dialog.popup_centered_ratio(0.6), false))
	top.add_child(_btn("Detect", _on_detect, false))
	_version_label = Label.new()
	_version_label.modulate = Color(1, 1, 1, 0.7)
	top.add_child(_version_label)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)

	# Left: the .blend files of the project.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(300, 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(left)
	var lh := HBoxContainer.new()
	left.add_child(lh)
	var ll := Label.new()
	ll.text = ".blend files in this project"
	ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lh.add_child(ll)
	lh.add_child(_btn("Refresh", _refresh_list, false))
	_filter = LineEdit.new()
	_filter.placeholder_text = "filter"
	_filter.text_changed.connect(func(_t: String): _refresh_list())
	left.add_child(_filter)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.select_mode = ItemList.SELECT_MULTI
	_list.item_activated.connect(func(_i: int): _on_open())
	left.add_child(_list)

	# Right: actions and options.
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(320, 0)
	split.add_child(side)

	var h1 := Label.new()
	h1.text = "Selected .blend file(s)"
	side.add_child(h1)
	side.add_child(_btn("Open in Blender", _on_open))
	side.add_child(_btn("Convert to glTF for Godot", _on_convert))
	side.add_child(_btn("Scene info", _on_info))

	side.add_child(HSeparator.new())
	var h2 := Label.new()
	h2.text = "Export options"
	side.add_child(h2)
	_format = OptionButton.new()
	for f in FORMATS:
		_format.add_item(String(f[0]))
	_format.item_selected.connect(func(i: int): _set_es(SET_FORMAT, i))
	side.add_child(_format)
	_opt_yup = _check("+Y up (Godot's convention)", true)
	side.add_child(_opt_yup)
	_opt_apply = _check("Apply modifiers", true)
	side.add_child(_opt_apply)
	_opt_anim = _check("Export animations", true)
	side.add_child(_opt_anim)
	_opt_sel = _check("Selected objects only (as saved in the file)", false)
	side.add_child(_opt_sel)
	_opt_cam = _check("Cameras", false)
	side.add_child(_opt_cam)
	_opt_light = _check("Lights", false)
	side.add_child(_opt_light)
	_opt_over = _check("Overwrite an existing output file", true)
	side.add_child(_opt_over)

	side.add_child(HSeparator.new())
	var h3 := Label.new()
	h3.text = "Other directions"
	side.add_child(h3)
	side.add_child(_btn("Model -> .blend  (.glb / .gltf / .fbx)...", func(): _model_dialog.popup_centered_ratio(0.7)))
	side.add_child(_btn("Let Godot import .blend files with this Blender", _on_godot_native))
	_auto = _check("Auto-convert: rebuild the glTF when a .blend is saved", false)
	_auto.toggled.connect(_on_auto_toggled)
	side.add_child(_auto)

	var lh2 := HBoxContainer.new()
	root.add_child(lh2)
	var logl := Label.new()
	logl.text = "Log"
	logl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lh2.add_child(logl)
	lh2.add_child(_btn("Clear", func(): _log.clear(), false))
	_log = RichTextLabel.new()
	_log.custom_minimum_size = Vector2(0, 150)
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.bbcode_enabled = false
	root.add_child(_log)

	_exe_dialog = EditorFileDialog.new()
	_exe_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_exe_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_exe_dialog.title = "Pick the Blender program"
	_exe_dialog.file_selected.connect(_on_exe_picked)
	EditorInterface.get_base_control().add_child(_exe_dialog)

	_model_dialog = EditorFileDialog.new()
	_model_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_model_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
	_model_dialog.title = "Pick model file(s) to turn into .blend"
	_model_dialog.add_filter("*.glb, *.gltf, *.fbx", "Models")
	_model_dialog.files_selected.connect(_on_models_picked)
	EditorInterface.get_base_control().add_child(_model_dialog)

	_timer = Timer.new()
	_timer.wait_time = POLL_SECONDS
	_timer.one_shot = false
	_timer.timeout.connect(_poll)
	add_child(_timer)

	_load_settings()
	_refresh_list()
	if not FileAccess.file_exists(BRIDGE):
		_say("The helper script %s is missing. Put blecraft_bridge.py back next to blecraft_editor.gd." % BRIDGE)


func _exit_tree() -> void:
	if _timer != null:
		_timer.stop()
	if _play_timer != null:
		_play_timer.stop()
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	for d in [_exe_dialog, _model_dialog, _bridge_dialog]:
		if is_instance_valid(d):
			d.queue_free()


func _btn(text: String, cb: Callable, needs_blender: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	if needs_blender:
		_buttons.append(b)
	return b


func _check(text: String, on: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	return c


func _open(_extra = null) -> void:
	_refresh_list()


func _say(text: String) -> void:
	print("[Zetra Blue / Blecraft] ", text)
	if _hint_label != null:
		_hint_label.text = text.get_slice("\n", 0)
	if _log != null:
		_log.add_text(text + "\n")


# --- settings (kept in the editor settings: they belong to this computer, not the project) -----

func _get_es(key: String, default_value: Variant) -> Variant:
	var es := EditorInterface.get_editor_settings()
	if es.has_setting(key):
		return es.get_setting(key)
	return default_value


func _set_es(key: String, value: Variant) -> void:
	EditorInterface.get_editor_settings().set_setting(key, value)


func _load_settings() -> void:
	_exe = String(_get_es(SET_PATH, ""))
	if _exe == "" or not FileAccess.file_exists(_exe):
		_exe = _detect()
	_path_edit.text = _exe
	_format.select(clampi(int(_get_es(SET_FORMAT, 0)), 0, FORMATS.size() - 1))
	_auto.set_pressed_no_signal(bool(_get_es(SET_AUTO, false)))
	_apply_exe()
	if _auto.button_pressed and _exe != "":
		_start_watching()


func _on_path_submitted(text: String) -> void:
	_exe = text.strip_edges()
	_apply_exe()


func _on_exe_picked(path: String) -> void:
	_exe = path
	_path_edit.text = path
	_apply_exe()


func _on_detect() -> void:
	var found := _detect()
	if found == "":
		_say("Blender was not found in the usual places. Install it from blender.org, or use Browse... to pick the program.")
		return
	_exe = found
	_path_edit.text = found
	_apply_exe()


## Saves the path, checks it and shows the version. Buttons that need Blender stay off until it works.
func _apply_exe() -> void:
	_set_es(SET_PATH, _exe)
	var ok := false
	_version_label.text = "not set"
	if _exe != "" and FileAccess.file_exists(_exe):
		var out: Array = []
		var code: int = OS.execute(_exe, PackedStringArray(["--version"]), out, true)
		var first := ""
		if out.size() > 0:
			first = String(out[0]).strip_edges().get_slice("\n", 0)
		if code == 0 and first.begins_with("Blender"):
			_version_label.text = first
			ok = true
		else:
			_version_label.text = "this does not look like Blender"
	for b in _buttons:
		b.disabled = not ok
	if ok:
		_say("Using %s  (%s)" % [_exe, _version_label.text])


## Sort helper: "Blender 5.2" before "Blender 4.5" before "Blender 3.6" (plain text order breaks at version 10).
func _newest_first(a: String, b: String) -> bool:
	return a.naturalnocasecmp_to(b) > 0


## Looks in the places Blender normally installs to. Returns "" when nothing is found.
func _detect() -> String:
	var candidates: PackedStringArray = PackedStringArray()
	match OS.get_name():
		"Windows":
			for root in ["C:/Program Files/Blender Foundation", "C:/Program Files (x86)/Blender Foundation"]:
				var d := DirAccess.open(root)
				if d == null:
					continue
				var names: Array = Array(d.get_directories())
				names.sort_custom(_newest_first)
				for n in names:
					candidates.append("%s/%s/blender.exe" % [root, n])
			candidates.append(OS.get_environment("LOCALAPPDATA") + "/Programs/Blender Foundation/Blender/blender.exe")
			candidates.append("C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe")
			candidates.append("C:/Program Files/Steam/steamapps/common/Blender/blender.exe")
		"macOS":
			candidates.append("/Applications/Blender.app/Contents/MacOS/Blender")
			candidates.append(OS.get_environment("HOME") + "/Applications/Blender.app/Contents/MacOS/Blender")
		_:
			candidates.append("/usr/bin/blender")
			candidates.append("/usr/local/bin/blender")
			candidates.append("/snap/bin/blender")
			candidates.append("/var/lib/flatpak/exports/bin/org.blender.Blender")
			candidates.append(OS.get_environment("HOME") + "/.local/share/flatpak/exports/bin/org.blender.Blender")
			candidates.append(OS.get_environment("HOME") + "/blender/blender")
	for c in candidates:
		if c != "" and FileAccess.file_exists(c):
			return c
	return ""


# --- the .blend list ----------------------------------------------------------------------------

func _refresh_list() -> void:
	if _list == null:
		return
	var found: PackedStringArray = PackedStringArray()
	_scan("res://", found)
	found.sort()
	var f := _filter.text.strip_edges().to_lower()
	_list.clear()
	_paths = PackedStringArray()
	for p in found:
		if f != "" and p.to_lower().find(f) == -1:
			continue
		_paths.append(p)
		var item := _list.add_item(p.trim_prefix("res://"))
		_list.set_item_metadata(item, p)
	if _paths.is_empty():
		_list.add_item("(no .blend files found in this project)")
		_list.set_item_disabled(0, true)


func _scan(dir_path: String, into: PackedStringArray) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for sub in d.get_directories():
		if sub.begins_with(".") or (dir_path == "res://" and sub == "addons"):
			continue
		_scan(dir_path.path_join(sub), into)
	for file in d.get_files():
		if file.get_extension().to_lower() == "blend":
			into.append(dir_path.path_join(file))


func _selected_blends() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for i in _list.get_selected_items():
		var meta: Variant = _list.get_item_metadata(i)
		if meta != null:
			out.append(String(meta))
	if out.is_empty():
		_say("Pick one or more .blend files in the list first.")
	return out


func _abs(res_path: String) -> String:
	return ProjectSettings.globalize_path(res_path)


# --- actions ------------------------------------------------------------------------------------

func _on_open() -> void:
	if _exe == "" or not FileAccess.file_exists(_exe):
		_say("Set the Blender program first (Detect or Browse...).")
		return
	for p in _selected_blends():
		var pid: int = OS.create_process(_exe, PackedStringArray([_abs(p)]))
		if pid > 0:
			_say("Opened %s in Blender." % p)
		else:
			_say("Could not start Blender for %s." % p)


func _on_convert() -> void:
	for p in _selected_blends():
		_enqueue_export(p)


func _on_info() -> void:
	for p in _selected_blends():
		var args := _base_args(_abs(p))
		args.append_array(_script_args({"mode": "info"}))
		_enqueue(args, "Scene info: " + p, Callable())


func _on_models_picked(paths: PackedStringArray) -> void:
	for p in paths:
		var out := p.get_basename() + ".blend"
		if FileAccess.file_exists(out) and not _opt_over.button_pressed:
			_say("%s already exists (tick 'Overwrite' to replace it)." % out)
			continue
		var args := _base_args("")
		args.append_array(_script_args({"mode": "import", "src": _abs(p), "out": _abs(out)}))
		_enqueue(args, "Model -> .blend: " + p.get_file(), _rescan)


func _on_godot_native() -> void:
	var es := EditorInterface.get_editor_settings()
	# Godot's own .blend importer (Editor Settings > FileSystem > Import > Blender).
	es.set_setting("filesystem/import/blender/blender_path", _exe.get_base_dir())
	es.set_setting("filesystem/import/blender/enabled", true)
	_say("Godot's built-in .blend importer now points at this Blender. If a .blend is not picked up, restart Godot once. Note: with this on, Godot imports each .blend itself, so you may not need the glTF conversion.")


func _on_auto_toggled(on: bool) -> void:
	_set_es(SET_AUTO, on)
	if on:
		_start_watching()
	else:
		_timer.stop()
		_say("Auto-convert off.")


# --- running Blender ----------------------------------------------------------------------------

func _base_args(blend_abs: String) -> PackedStringArray:
	# --disable-autoexec: scripts and drivers inside a .blend must not run on their own.
	var a := PackedStringArray(["-b", "--factory-startup", "--disable-autoexec"])
	if blend_abs != "":
		a.append(blend_abs)
	a.append_array(PackedStringArray(["--python-exit-code", "1", "--python", _abs(BRIDGE)]))
	return a


func _script_args(cfg: Dictionary) -> PackedStringArray:
	return PackedStringArray(["--", JSON.stringify(cfg)])


func _enqueue_export(res_blend: String, force: bool = false) -> void:
	var fmt_index: int = _format.selected
	var fmt: Array = FORMATS[fmt_index]
	var out := res_blend.get_basename() + "." + String(fmt[2])
	if FileAccess.file_exists(out) and not force and not _opt_over.button_pressed:
		_say("%s already exists (tick 'Overwrite' to replace it)." % out)
		return
	var cfg := {
		"mode": "export",
		"out": _abs(out),
		"format": String(fmt[1]),
		"yup": _opt_yup.button_pressed,
		"apply": _opt_apply.button_pressed,
		"anim": _opt_anim.button_pressed,
		"selection": _opt_sel.button_pressed,
		"cameras": _opt_cam.button_pressed,
		"lights": _opt_light.button_pressed,
	}
	var args := _base_args(_abs(res_blend))
	args.append_array(_script_args(cfg))
	_enqueue(args, "Convert: %s -> %s" % [res_blend.get_file(), out.get_file()], _rescan)


func _enqueue(args: PackedStringArray, label: String, done: Callable) -> void:
	_queue.append({"args": args, "label": label, "done": done})
	_next_job()


func _next_job() -> void:
	if _busy or _queue.is_empty():
		return
	var job: Dictionary = _queue.pop_front()
	_busy = true
	_say("... " + String(job["label"]))
	_thread = Thread.new()
	_thread.start(_run_job.bind(job))


## Runs on the worker thread: Blender can take a while, and the editor must stay usable.
func _run_job(job: Dictionary) -> void:
	var out: Array = []
	var code: int = OS.execute(_exe, job["args"] as PackedStringArray, out, true)
	_job_finished.call_deferred(job, code, out)


func _job_finished(job: Dictionary, code: int, out: Array) -> void:
	if _thread != null:
		_thread.wait_to_finish()
	_busy = false
	var text := ""
	if out.size() > 0:
		text = String(out[0])
	var result: Dictionary = {}
	last_job_text = text
	for line in text.split("\n"):
		if line.begins_with("ZETRA_JSON:"):
			var parsed: Variant = JSON.parse_string(line.trim_prefix("ZETRA_JSON:"))
			if parsed is Dictionary:
				result = parsed
	last_job_result = result
	if code == 0 and bool(result.get("ok", false)):
		_say("Done: " + String(job["label"]))
		if String(result.get("mode", "")) == "info":
			_say(_format_info(result))
		var done: Callable = job["done"]
		if done.is_valid():
			done.call()
	else:
		var failed: Callable = job.get("failed", Callable())
		if failed.is_valid():
			failed.call()
		_say("FAILED (%d): %s" % [code, String(job["label"])])
		if result.has("error"):
			_say("  " + String(result["error"]))
		else:
			# Blender's own message, last lines only.
			var lines := text.strip_edges().split("\n")
			for l in lines.slice(maxi(0, lines.size() - 8)):
				_say("  " + l)
	_next_job()


func _format_info(r: Dictionary) -> String:
	var kinds: Array = []
	for k in (r.get("object_types", {}) as Dictionary):
		kinds.append("%s %d" % [k, int(r["object_types"][k])])
	return "  Blender %s | objects %d (%s) | meshes %d | materials %d | images %d | armatures %d | actions %d | scenes: %s" % [
		String(r.get("blender", "?")), int(r.get("objects", 0)), ", ".join(PackedStringArray(kinds)), int(r.get("meshes", 0)),
		int(r.get("materials", 0)), int(r.get("images", 0)), int(r.get("armatures", 0)),
		int(r.get("actions", 0)), ", ".join(PackedStringArray(r.get("scenes", [])))]


func _rescan() -> void:
	EditorInterface.get_resource_filesystem().scan()
	_refresh_list()


# --- auto-convert -------------------------------------------------------------------------------

func _start_watching() -> void:
	_mtimes.clear()
	var found: PackedStringArray = PackedStringArray()
	_scan("res://", found)
	for p in found:
		_mtimes[p] = FileAccess.get_modified_time(p)  # existing files are the baseline
	_timer.start()
	_say("Auto-convert on: watching %d .blend file(s)." % found.size())


func _poll() -> void:
	if _busy or _exe == "":
		return
	var found: PackedStringArray = PackedStringArray()
	_scan("res://", found)
	for p in found:
		var t: int = FileAccess.get_modified_time(p)
		if not _mtimes.has(p):
			_mtimes[p] = t   # a new file: remember it, convert on its next save
			continue
		if int(_mtimes[p]) != t:
			_mtimes[p] = t
			_say("%s changed." % p)
			_enqueue_export(p, true)


# --- API used by the workspace tabs and mode tools (ws/*.gd) -------------------------------------
# Those scripts talk to this editor only through the ws_* functions below.

func ws_cam() -> Camera3D:
	return _cam


func ws_vp() -> SubViewport:
	return _vp


func ws_holder() -> Control:
	return _vp_holder


func ws_count() -> int:
	return _objects.size()


func ws_selected() -> int:
	return _selected


func ws_obj(i: int) -> Dictionary:
	return _objects[i]


func ws_node(i: int) -> Node3D:
	return _objects[i]["node"] as Node3D


func ws_mode() -> String:
	return _mode


func ws_frame() -> int:
	return _frame


func ws_frame_range() -> Vector2i:
	return Vector2i(int(_sp_start.value), int(_sp_end.value))


func ws_set_frame(f: int) -> void:
	_set_frame(f)


func ws_say(text: String) -> void:
	_say(text)


func ws_select(i: int) -> void:
	_select_object(i)


func ws_refresh_outliner() -> void:
	_refresh_outliner()


func ws_new_mesh() -> Variant:
	if _mesh_script == null:
		_mesh_script = load(MESH_SCRIPT) as GDScript
	if _mesh_script == null or not _mesh_script.can_instantiate():
		return null
	return _mesh_script.new()


## The editable mesh of a mesh object (made from its current mesh the first time it is asked for).
func ws_mesh_of(i: int) -> Variant:
	if i < 0 or i >= _objects.size():
		return null
	var o: Dictionary = _objects[i]
	if String(o["kind"]) != "mesh":
		return null
	if o.get("bm") == null:
		var bm: Variant = ws_new_mesh()
		var mi := o["mesh"] as MeshInstance3D
		if bm == null or mi == null:
			return null
		bm.from_mesh(mi.mesh)
		o["bm"] = bm
	return o["bm"]


## Rebuilds what the viewport shows from the editable mesh (and the Geometry Nodes result, if there is one).
func ws_commit(i: int) -> void:
	if i < 0 or i >= _objects.size():
		return
	var o: Dictionary = _objects[i]
	var mi := o["mesh"] as MeshInstance3D
	var bm: Variant = o.get("bm")
	if mi == null or bm == null:
		return
	var shown: Variant = bm
	if gn_eval.is_valid():
		var r: Variant = gn_eval.call(i, bm)
		if r != null:
			shown = r
	mi.mesh = shown.to_mesh()
	_redraw_overlays()


func ws_add_object(obj_name: String, bm: Variant) -> int:
	var mi := MeshInstance3D.new()
	mi.mesh = bm.to_mesh()
	_register_object(obj_name, mi, "mesh")
	var idx := _objects.size() - 1
	(_objects[idx] as Dictionary)["bm"] = bm
	_refresh_outliner()
	_select_object(idx)
	return idx


## A mouse position in the viewport turned into a ray in the object's own space: [origin, direction].
func ws_ray(i: int, pos: Vector2) -> Array:
	var node := _objects[i]["node"] as Node3D
	var inv := node.global_transform.affine_inverse()
	var from := _cam.project_ray_origin(pos)
	var dir := _cam.project_ray_normal(pos)
	return [inv * from, (inv.basis * dir).normalized()]


## Screen position of a point in the object's own space, or (-100000, -100000) if it is behind the camera.
func ws_project(i: int, local: Vector3) -> Vector2:
	var node := _objects[i]["node"] as Node3D
	var world := node.global_transform * local
	if _cam.is_position_behind(world):
		return Vector2(-100000, -100000)
	return _cam.unproject_position(world)


func ws_blender_ready() -> bool:
	return _exe != "" and FileAccess.file_exists(_exe)


func ws_blend_files() -> PackedStringArray:
	var found := PackedStringArray()
	_scan("res://", found)
	found.sort()
	return found


func ws_abs(res_path: String) -> String:
	return _abs(res_path)


## Runs the Blender bridge in the background. blend_res may be "" (no file). done() is called when it works.
func ws_run_blender(blend_res: String, cfg: Dictionary, label: String, done: Callable, failed: Callable = Callable()) -> bool:
	if not ws_blender_ready():
		_say("Set the Blender program first: File > Blender Bridge > Detect.")
		return false
	var args := _base_args(_abs(blend_res) if blend_res != "" else "")
	args.append_array(_script_args(cfg))
	_queue.append({"args": args, "label": label, "done": done, "failed": failed})
	_next_job()
	return true


## Another tab's panel (loaded on first use), so tabs can cooperate (Texture Paint's image view uses the paint tool).
func ws_panel(key: String) -> Control:
	return _get_panel(key)
