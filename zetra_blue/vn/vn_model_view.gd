@tool
class_name VNModelView
extends SubViewport
## Shows one 3D model (.glb, .gltf, .fbx, .tscn, .scn) on a transparent background, so a visual novel
## character can be a model instead of a sprite. The viewport's texture is used like a sprite.
##
## FBX behaves like an FBX should: it is loaded through Godot's own FBX importer (ufbx), keeps its
## skeleton, skin, materials, units and animations, and falls back to FBXDocument when the file has not
## been imported yet. The model is framed automatically, so centimetre-sized FBX files (Mixamo, Maya,
## 3ds Max) and metre-sized glTF files both fill the same space.
##
## The "expression" of a model character picks what to show:
##   an animation name       -> that animation plays (looping, unless its name contains "once")
##   a blend shape name      -> that shape goes to 1, the others to 0 (morph targets / shape keys)
##   "Talk|Smile"            -> several at once: the first animation found plays, every shape named is set
##   anything else / empty   -> the idle animation (a name containing "idle") or the first animation
## A character's "animations" dictionary can map an expression to those names.

const MODEL_EXTENSIONS: Array[String] = ["glb", "gltf", "fbx", "tscn", "scn"]
const FOV := 30.0

var model_path: String = ""
var model_scale: float = 1.0   ## above 1 = closer (crops), below 1 = further away
var model_yaw: float = 0.0     ## degrees, turn the model around the vertical axis
var load_error: String = ""

var _world_root: Node3D
var _camera: Camera3D
var _holder: Node3D
var _model: Node3D
var _player: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _pending: Array = []   ## [path, scale, yaw, expression, mapping] waiting for the viewport to enter the tree


func _init() -> void:
	size = Vector2i(512, 1024)
	transparent_bg = true
	own_world_3d = true
	handle_input_locally = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = Viewport.MSAA_4X
	_world_root = Node3D.new()
	add_child(_world_root)
	_holder = Node3D.new()
	_world_root.add_child(_holder)
	_camera = Camera3D.new()
	_camera.fov = FOV
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.95)
	env.ambient_light_energy = 0.45
	_camera.environment = env
	_world_root.add_child(_camera)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 25, 0)
	key.light_energy = 0.8
	_world_root.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, -140, 0)
	fill.light_energy = 0.25
	_world_root.add_child(fill)


func _enter_tree() -> void:
	if not _pending.is_empty():
		var p := _pending
		_pending = []
		show_model(String(p[0]), float(p[1]), float(p[2]))
		if p.size() > 3:
			apply_expression(String(p[3]), p[4])


static func is_model_path(path: String) -> bool:
	return MODEL_EXTENSIONS.has(path.get_extension().to_lower())


## Loads a model file into a node tree. Returns null and sets `error[0]` when it cannot.
static func load_model_node(path: String, error: Array = []) -> Node3D:
	var ext := path.get_extension().to_lower()
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is PackedScene:
			var inst = (res as PackedScene).instantiate()
			if inst is Node3D:
				return inst
			if inst != null:
				inst.queue_free()
			error.append("%s is not a 3D scene." % path)
			return null
	# Not imported (yet): read the file directly.
	if FileAccess.file_exists(path):
		var doc: GLTFDocument = null
		var state: GLTFState = null
		if ext == "fbx" and ClassDB.class_exists("FBXDocument") and ClassDB.class_exists("FBXState"):
			doc = ClassDB.instantiate("FBXDocument")
			state = ClassDB.instantiate("FBXState")
		elif ext == "glb" or ext == "gltf":
			doc = GLTFDocument.new()
			state = GLTFState.new()
		if doc != null and state != null:
			if doc.append_from_file(path, state, 0, path.get_base_dir()) == OK:
				var generated := doc.generate_scene(state)
				if generated is Node3D:
					return generated
				if generated != null:
					generated.queue_free()
	error.append("Could not load the 3D model %s. For .fbx / .glb files, let Godot import them first (see the FileSystem dock), or check the file." % path)
	return null


## Shows the model. Returns false (and sets load_error) when it fails; the previous model stays.
func show_model(path: String, scale_factor: float = 1.0, yaw_degrees: float = 0.0) -> bool:
	model_scale = maxf(0.05, scale_factor)
	model_yaw = yaw_degrees
	if not is_inside_tree():
		# Sizes are only known inside the tree: do it when the viewport is added.
		_pending = [path, scale_factor, yaw_degrees]
		return true
	if path == model_path and _model != null:
		_frame()
		return true
	var err: Array = []
	var node := load_model_node(path, err)
	if node == null:
		load_error = String(err[0]) if not err.is_empty() else "Could not load %s" % path
		return false
	load_error = ""
	if _model != null:
		_holder.remove_child(_model)
		_model.queue_free()
	_model = node
	model_path = path
	_holder.add_child(_model)
	_meshes.clear()
	_collect(_model)
	_player = _find_player(_model)
	_prepare_animations()
	_frame()
	apply_expression("")
	return true


func _collect(n: Node) -> void:
	if n is MeshInstance3D:
		_meshes.append(n)
	for c in n.get_children():
		_collect(c)


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r != null:
			return r
	return null


func _prepare_animations() -> void:
	if _player == null:
		return
	for lib_name in _player.get_animation_library_list():
		var lib := _player.get_animation_library(lib_name)
		for a in lib.get_animation_list():
			var anim := lib.get_animation(a)
			if anim != null and anim.loop_mode == Animation.LOOP_NONE and String(a).to_lower().find("once") < 0:
				anim.loop_mode = Animation.LOOP_LINEAR


## World-space box around everything visible.
func model_bounds() -> AABB:
	var box := AABB()
	var first := true
	for mi in _meshes:
		if not is_instance_valid(mi) or not mi.visible or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		if first:
			box = b
			first = false
		else:
			box = box.merge(b)
	return box


func _frame() -> void:
	if _model == null:
		return
	_holder.rotation_degrees = Vector3(0, model_yaw, 0)
	var box := model_bounds()
	if box.size.length() < 0.000001:
		return
	var center := box.get_center()
	var half_h := box.size.y * 0.5
	var half_w := maxf(box.size.x, box.size.z) * 0.5
	var aspect := float(size.x) / float(maxi(size.y, 1))
	var t := tan(deg_to_rad(FOV) * 0.5)
	var dist := maxf(half_h / t, half_w / (t * aspect)) * 1.08 / model_scale
	dist += box.size.z * 0.5
	_camera.position = center + Vector3(0, 0, dist)
	_camera.look_at_from_position(_camera.position, center, Vector3.UP)
	_camera.near = maxf(dist * 0.02, 0.001)
	_camera.far = dist + box.size.length() * 4.0 + 10.0


## Re-frame after the viewport size changed.
func refit() -> void:
	if is_inside_tree():
		_frame()


func animation_names() -> PackedStringArray:
	var out := PackedStringArray()
	if _player == null:
		return out
	for a in _player.get_animation_list():
		if String(a) != "RESET":
			out.append(String(a))
	return out


func blend_shape_names() -> PackedStringArray:
	var out := PackedStringArray()
	for mi in _meshes:
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_blend_shape_count():
			var n := String(mi.mesh.get_blend_shape_name(i))
			if not out.has(n):
				out.append(n)
	return out


func current_animation() -> String:
	return String(_player.current_animation) if _player != null else ""


## See the class comment for what `expression` can be. `mapping` is a character's "animations" dictionary.
func apply_expression(expression: String, mapping: Dictionary = {}) -> void:
	if not is_inside_tree():
		if _pending.size() >= 3:
			_pending = [_pending[0], _pending[1], _pending[2], expression, mapping]
		return
	if _model == null:
		return
	var target := String(mapping.get(expression, expression))
	var animations := animation_names()
	var shapes := blend_shape_names()
	var chosen_anim := ""
	var shape_hits := PackedStringArray()
	for token in target.split("|", false):
		var tok := token.strip_edges()
		var a := _match(animations, tok)
		if a != "" and chosen_anim == "":
			chosen_anim = a
			continue
		var sh := _match(shapes, tok)
		if sh != "":
			shape_hits.append(sh)
	if chosen_anim == "" and (shape_hits.is_empty() or _player != null and _player.current_animation == ""):
		chosen_anim = _default_animation(animations)
	if _player != null and chosen_anim != "" and _player.current_animation != chosen_anim:
		_player.play(chosen_anim, 0.2)
	if not shapes.is_empty():
		for mi in _meshes:
			if mi.mesh == null:
				continue
			for i in mi.mesh.get_blend_shape_count():
				var nm := String(mi.mesh.get_blend_shape_name(i))
				mi.set_blend_shape_value(i, 1.0 if shape_hits.has(nm) else 0.0)


static func _match(names: PackedStringArray, wanted: String) -> String:
	if wanted == "":
		return ""
	if names.has(wanted):
		return wanted
	var lw := wanted.to_lower()
	for n in names:
		if n.to_lower() == lw:
			return n
	# Exporters add prefixes such as "Armature|" or "mixamo.com|": match on the tail.
	for n in names:
		var tail := n.get_slice("|", n.get_slice_count("|") - 1).to_lower()
		if tail == lw:
			return n
	return ""


static func _default_animation(animations: PackedStringArray) -> String:
	for n in animations:
		if n.to_lower().find("idle") >= 0:
			return n
	return animations[0] if not animations.is_empty() else ""
