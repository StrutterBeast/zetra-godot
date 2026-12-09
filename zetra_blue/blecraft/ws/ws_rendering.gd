extends VBoxContainer
## Rendering tab: make a picture of the scene.
##  - "Render Image" uses Godot to draw the scene (camera object, lights, materials) at the size you pick.
##  - "Render with Blender" runs your real Blender on a .blend file (Eevee, Cycles or Workbench) through the bridge.
## The result is shown here, can be saved as a PNG and feeds the Compositing tab.

const UI := preload("res://addons/zetra_blue/blecraft/ws/bc_ui.gd")
const OUT_DIR := "res://blecraft_renders"
const ENGINES := [["Eevee", "EEVEE"], ["Cycles", "CYCLES"], ["Workbench", "WORKBENCH"]]

var host
var _rx: SpinBox
var _ry: SpinBox
var _bg: ColorPickerButton
var _transparent: CheckBox
var _blend: OptionButton
var _engine: OptionButton
var _samples: SpinBox
var _view: TextureRect
var _status: Label
var _result: Image
var _busy := false


func setup() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var row := UI.flow(self)
	UI.lbl(row, "Resolution")
	_rx = UI.spin(row, 1280, 16, 8192, 16)
	_ry = UI.spin(row, 720, 16, 8192, 16)
	UI.lbl(row, "Background")
	_bg = UI.color(row, Color(0.24, 0.24, 0.24))
	_transparent = UI.check(row, "Transparent", false)
	UI.btn(row, "Render Image", _render_godot)
	UI.btn(row, "Save Image", _save)
	var row2 := UI.flow(self)
	UI.lbl(row2, "Blender:")
	_blend = UI.opt(row2, ["(refresh to list .blend files)"])
	UI.btn(row2, "Refresh", _refresh_blends)
	var names: Array = []
	for e in ENGINES:
		names.append(String(e[0]))
	_engine = UI.opt(row2, names)
	UI.lbl(row2, "Samples")
	_samples = UI.spin(row2, 64, 1, 4096, 1)
	UI.btn(row2, "Render with Blender", _render_blender)
	_status = UI.lbl(self, "No render yet.")
	_view = TextureRect.new()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.custom_minimum_size = Vector2(400, 260)
	add_child(_view)


func enter() -> void:
	_refresh_blends()
	host.ws_say("Rendering: Render Image draws the scene with Godot; Render with Blender uses your Blender on a .blend.")


func result_image() -> Variant:
	return _result


func _camera_index() -> int:
	var sel: int = host.ws_selected()
	if sel >= 0 and String(host.ws_obj(sel)["kind"]) == "camera":
		return sel
	for i in host.ws_count():
		if String(host.ws_obj(i)["kind"]) == "camera":
			return i
	return -1


func _render_godot() -> void:
	if _busy:
		return
	var ci := _camera_index()
	if ci < 0:
		_status.text = "No camera object in the scene."
		return
	_busy = true
	_status.text = "Rendering..."
	var vp := SubViewport.new()
	vp.size = Vector2i(int(_rx.value), int(_ry.value))
	vp.world_3d = (host.ws_vp() as SubViewport).world_3d
	vp.transparent_bg = _transparent.button_pressed
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 39.6
	cam.cull_mask = 1
	cam.current = true
	vp.add_child(cam)
	add_child(vp)
	cam.global_transform = (host.ws_node(ci) as Node3D).global_transform
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if _transparent.button_pressed else Environment.BG_COLOR
	env.background_color = _bg.color
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.55)
	cam.environment = env
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	vp.queue_free()
	_busy = false
	if img == null or img.is_empty():
		_status.text = "The render came back empty."
		return
	_show(img)
	_status.text = "Rendered %d x %d with Godot." % [img.get_width(), img.get_height()]


func _show(img: Image) -> void:
	_result = img
	_view.texture = ImageTexture.create_from_image(img)


func _save() -> void:
	if _result == null:
		_status.text = "Nothing to save yet."
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var path := "%s/render_%d.png" % [OUT_DIR, int(Time.get_unix_time_from_system())]
	if _result.save_png(ProjectSettings.globalize_path(path)) == OK:
		EditorInterface.get_resource_filesystem().scan()
		_status.text = "Saved %s" % path
	else:
		_status.text = "Could not save the PNG."


func _refresh_blends() -> void:
	_blend.clear()
	var files: PackedStringArray = host.ws_blend_files()
	if files.is_empty():
		_blend.add_item("(no .blend files in the project)")
		return
	for f in files:
		_blend.add_item(f)


var _blender_out := ""


func _render_blender() -> void:
	if _blend.item_count == 0 or not String(_blend.get_item_text(_blend.selected)).ends_with(".blend"):
		_status.text = "Pick a .blend file first."
		return
	var blend := _blend.get_item_text(_blend.selected)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_blender_out = "%s/blender_render.png" % OUT_DIR
	var cfg := {"mode": "render", "out": ProjectSettings.globalize_path(_blender_out), "engine": String(ENGINES[_engine.selected][1]),
			"samples": int(_samples.value), "res_x": int(_rx.value), "res_y": int(_ry.value)}
	if host.ws_run_blender(blend, cfg, "Render with Blender: " + blend.get_file(), _blender_done):
		_status.text = "Blender is rendering (this can take a while)..."


func _blender_done() -> void:
	var path := ProjectSettings.globalize_path(_blender_out)
	if not FileAccess.file_exists(path):
		_status.text = "Blender finished but no picture was written."
		return
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		_status.text = "Could not read Blender's picture."
		return
	_show(img)
	EditorInterface.get_resource_filesystem().scan()
	_status.text = "Rendered with Blender: %d x %d (%s)." % [img.get_width(), img.get_height(), _blender_out]
