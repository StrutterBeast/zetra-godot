extends CharacterBody3D
## Third-person controller for an imported avatar.
## Expects this node layout (created by the Avatar Importer plugin):
##   CharacterBody3D (this script)
##   ├─ Model            (Node3D holding the imported avatar scene)
##   ├─ CollisionShape3D
##   └─ CameraPivot / SpringArm3D / Camera3D
##
## Toon shading, extra animations, clip detection and spring bones are set up
## at runtime in _ready(), so you'll see them when you run the scene.

const TOON_SHADER_PATH := "res://addons/zetra_blue/avatar_importer/toon.gdshader"

const ALIASES := {
	"idle": ["idle", "stand", "breath", "wait"],
	"walk": ["walk"],
	"run": ["run", "jog", "sprint"],
	"jump": ["jump"],
	"fall": ["fall"],
}

@export_group("Movement")
@export var walk_speed := 2.5
@export var run_speed := 5.0
@export var jump_velocity := 4.5
@export var acceleration := 25.0
@export var turn_speed := 10.0
## Most models face +Z. If yours walks sideways or backwards, try 90, 180 or -90.
@export var model_forward_offset_degrees := 0.0

@export_group("Camera")
@export var mouse_sensitivity := 0.003

@export_group("Animation")
## Extra FBX/GLB files whose animations get merged in (e.g. separate walk/run files).
@export var animation_sources: PackedStringArray = PackedStringArray()
## Leave blank to auto-detect by name. Set to force a specific clip.
@export var anim_idle := ""
@export var anim_walk := ""
@export var anim_run := ""
@export var anim_jump := ""
@export var anim_fall := ""
@export var anim_blend_time := 0.2

@export_group("Look")
@export var toon_shading := true
@export var toon_shadow_color := Color(0.6, 0.55, 0.7)

@export_group("Spring Bones")
@export var spring_bones := true
## Bones whose names start/end with these words become jiggle chains.
@export var spring_keywords: PackedStringArray = PackedStringArray(["tail", "ear", "hair", "wing", "ribbon"])
@export var spring_stiffness := 0.8
@export var spring_drag := 0.3
@export var spring_radius := 0.02

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _holder: Node3D
var _model_root: Node3D
var _skeleton: Skeleton3D
var _anim: AnimationPlayer
var _pivot: Node3D
var _arm: SpringArm3D
var _clips := {}
var _state := ""


func _ready() -> void:
	_holder = get_node_or_null("Model") as Node3D
	if _holder == null or _holder.get_child_count() == 0:
		push_warning("AvatarController: expected a 'Model' node with the avatar inside it.")
		set_physics_process(false)
		return
	_model_root = _holder.get_child(0) as Node3D
	_skeleton = _find_by_class(_model_root, "Skeleton3D") as Skeleton3D
	_anim = _find_by_class(_model_root, "AnimationPlayer") as AnimationPlayer
	if _anim == null:
		_anim = AnimationPlayer.new()
		_anim.name = "AnimationPlayer"
		_model_root.add_child(_anim)

	_pivot = get_node_or_null("CameraPivot") as Node3D
	_arm = get_node_or_null("CameraPivot/SpringArm3D") as SpringArm3D
	if _arm != null:
		_arm.add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if toon_shading:
		_apply_toon()
	_import_extra_animations()
	_resolve_clips()
	if spring_bones:
		_setup_spring_bones()
	_play("idle")


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and _pivot != null:
		_pivot.rotation.y -= motion.relative.x * mouse_sensitivity
		_pivot.rotation.x = clampf(_pivot.rotation.x - motion.relative.y * mouse_sensitivity, deg_to_rad(-70.0), deg_to_rad(30.0))
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = jump_velocity

	var input_dir := Vector2(
		_key(KEY_D) + _key(KEY_RIGHT) - _key(KEY_A) - _key(KEY_LEFT),
		_key(KEY_S) + _key(KEY_DOWN) - _key(KEY_W) - _key(KEY_UP)
	).limit_length(1.0)

	var yaw := _pivot.rotation.y if _pivot != null else 0.0
	var dir := Basis(Vector3.UP, yaw) * Vector3(input_dir.x, 0.0, input_dir.y)
	var moving := dir.length() > 0.01
	var running := Input.is_physical_key_pressed(KEY_SHIFT)
	var speed := run_speed if running else walk_speed

	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * delta)
	move_and_slide()

	if moving:
		var target_yaw := atan2(dir.x, dir.z) + deg_to_rad(model_forward_offset_degrees)
		_holder.rotation.y = lerp_angle(_holder.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))

	if not is_on_floor():
		_play("jump" if velocity.y > 0.1 else "fall")
	elif moving:
		_play("run" if running else "walk")
	else:
		_play("idle")


func _key(k: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(k) else 0.0


# --- Animation -------------------------------------------------------------

func _play(state: String) -> void:
	if state == _state:
		return
	_state = state
	var clip: String = _clips.get(state, "")
	if clip != "" and _anim != null and _anim.has_animation(clip):
		_anim.play(clip, anim_blend_time)


func _import_extra_animations() -> void:
	if animation_sources.is_empty() or _skeleton == null:
		return
	var lib := _anim.get_animation_library("")
	if lib == null:
		lib = AnimationLibrary.new()
		_anim.add_animation_library("", lib)

	var dst_root := _anim.get_node(_anim.root_node)
	var dst_skel_path := str(dst_root.get_path_to(_skeleton))

	for path in animation_sources:
		var scene := load(path) as PackedScene
		if scene == null:
			push_warning("AvatarController: couldn't load animation file '%s'." % path)
			continue
		var source := scene.instantiate()
		var src_player := _find_by_class(source, "AnimationPlayer") as AnimationPlayer
		var src_skel := _find_by_class(source, "Skeleton3D") as Skeleton3D
		if src_player == null:
			push_warning("AvatarController: '%s' has no animations." % path)
			source.free()
			continue

		var src_skel_path := ""
		if src_skel != null:
			var src_root := src_player.get_node(src_player.root_node)
			src_skel_path = str(src_root.get_path_to(src_skel))

		var names: Array[String] = []
		for n in src_player.get_animation_list():
			if not String(n).to_lower().contains("reset"):
				names.append(String(n))

		var base := path.get_file().get_basename()
		for n in names:
			var clip := src_player.get_animation(n).duplicate() as Animation
			_retarget(clip, src_skel_path, dst_skel_path, base)
			# Single-clip files (like Mixamo exports) are named after the file.
			var clip_name := base if names.size() == 1 else n
			if lib.has_animation(clip_name):
				clip_name = "%s_%s" % [base, n]
			lib.add_animation(clip_name, clip)
		source.free()


func _retarget(clip: Animation, src_skel_path: String, dst_skel_path: String, label: String) -> void:
	var missing := {}
	for i in clip.get_track_count():
		var p := str(clip.track_get_path(i))
		if src_skel_path != "" and p.begins_with(src_skel_path + ":"):
			p = dst_skel_path + p.substr(src_skel_path.length())
			clip.track_set_path(i, NodePath(p))
		var t := clip.track_get_type(i)
		var is_bone_track := t == Animation.TYPE_POSITION_3D or t == Animation.TYPE_ROTATION_3D or t == Animation.TYPE_SCALE_3D
		if is_bone_track and _skeleton != null and p.begins_with(dst_skel_path + ":"):
			var bone := p.substr(dst_skel_path.length() + 1)
			if _skeleton.find_bone(bone) == -1:
				missing[bone] = true
	if not missing.is_empty():
		push_warning("AvatarController: animation '%s' targets %d bone(s) not found on this avatar (e.g. %s). Bone names need to match for it to play." % [label, missing.size(), str(missing.keys()[0])])


func _resolve_clips() -> void:
	var overrides := {
		"idle": anim_idle,
		"walk": anim_walk,
		"run": anim_run,
		"jump": anim_jump,
		"fall": anim_fall,
	}
	var all: Array[String] = []
	for n in _anim.get_animation_list():
		if not String(n).to_lower().contains("reset"):
			all.append(String(n))

	for state in ALIASES:
		var chosen: String = overrides.get(state, "")
		if chosen == "" or not _anim.has_animation(chosen):
			chosen = ""
			for alias in ALIASES[state]:
				for n in all:
					if n.to_lower().contains(alias):
						chosen = n
						break
				if chosen != "":
					break
		_clips[state] = chosen

	if _clips["idle"] == "" and not all.is_empty():
		_clips["idle"] = all[0]
	if _clips["walk"] == "":
		_clips["walk"] = _clips["run"]
	if _clips["run"] == "":
		_clips["run"] = _clips["walk"]
	if _clips["jump"] == "":
		_clips["jump"] = _clips["idle"]
	if _clips["fall"] == "":
		_clips["fall"] = _clips["jump"]

	for state in ["idle", "walk", "run"]:
		var clip_name: String = _clips[state]
		if clip_name != "" and _anim.has_animation(clip_name):
			_anim.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR

	print("[Avatar] Animations found: ", all)
	print("[Avatar] Using: ", _clips)
	if all.is_empty():
		push_warning("AvatarController: no animations found on this avatar. Add animation files via 'animation_sources' on the root node.")


# --- Toon shading ----------------------------------------------------------

func _apply_toon() -> void:
	var shader := load(TOON_SHADER_PATH) as Shader
	if shader == null:
		return
	for node in _find_all(_model_root, "MeshInstance3D"):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s) as StandardMaterial3D
			# Skip transparent or double-sided materials; the toon shader doesn't handle them.
			if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			if src.cull_mode == BaseMaterial3D.CULL_DISABLED:
				continue
			var mat := ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("albedo_texture", src.albedo_texture)
			mat.set_shader_parameter("albedo_color", src.albedo_color)
			mat.set_shader_parameter("shadow_color", toon_shadow_color)
			mi.set_surface_override_material(s, mat)


# --- Spring bones ----------------------------------------------------------

func _setup_spring_bones() -> void:
	if _skeleton == null:
		return
	if not ClassDB.class_exists("SpringBoneSimulator3D"):
		push_warning("AvatarController: SpringBoneSimulator3D isn't available in this Godot version, so tail/ear physics are skipped.")
		return
	var chains := _find_spring_chains()
	if chains.is_empty():
		print("[Avatar] No spring-bone chains found (looked for: ", spring_keywords, ")")
		return

	var sim = ClassDB.instantiate("SpringBoneSimulator3D")
	sim.name = "AutoSpringBones"
	_skeleton.add_child(sim)
	if not sim.has_method("set_setting_count"):
		push_warning("AvatarController: SpringBoneSimulator3D API differs from what this script expects. Spring bones skipped.")
		return
	sim.call("set_setting_count", chains.size())
	for i in chains.size():
		_cfg(sim, "set_root_bone_name", i, chains[i]["root"])
		_cfg(sim, "set_end_bone_name", i, chains[i]["end"])
		_cfg(sim, "set_extend_end_bone", i, true)
		_cfg(sim, "set_end_bone_length", i, 0.05)
		_cfg(sim, "set_radius", i, spring_radius)
		_cfg(sim, "set_stiffness", i, spring_stiffness)
		_cfg(sim, "set_drag", i, spring_drag)
	print("[Avatar] Spring chains: ", chains)


func _cfg(sim: Object, method: String, index: int, value: Variant) -> void:
	if sim.has_method(method):
		sim.call(method, index, value)


func _find_spring_chains() -> Array:
	var chains: Array = []
	var count := _skeleton.get_bone_count()
	var matches: Array[bool] = []
	for b in count:
		matches.append(_matches_spring(_skeleton.get_bone_name(b)))
	for b in count:
		if not matches[b]:
			continue
		var parent := _skeleton.get_bone_parent(b)
		if parent != -1 and matches[parent]:
			continue  # Not the root of its chain.
		var end := b
		while true:
			var kids := _skeleton.get_bone_children(end)
			if kids.is_empty():
				break
			end = kids[0]
		if end == b:
			continue  # Single-bone chains can't be simulated this way.
		chains.append({"root": _skeleton.get_bone_name(b), "end": _skeleton.get_bone_name(end)})
	return chains


func _matches_spring(bone_name: String) -> bool:
	var lower := bone_name.to_lower()
	for sep in [".", ":", "-", " "]:
		lower = lower.replace(sep, "_")
	for token in lower.split("_"):
		if token == "":
			continue
		for keyword in spring_keywords:
			var k := keyword.to_lower()
			if token.begins_with(k) or (k.length() >= 4 and token.ends_with(k)):
				return true
	return false


# --- Helpers ---------------------------------------------------------------

func _find_by_class(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for child in node.get_children():
		var found := _find_by_class(child, cls)
		if found != null:
			return found
	return null


func _find_all(node: Node, cls: String, out: Array = []) -> Array:
	if node.is_class(cls):
		out.append(node)
	for child in node.get_children():
		_find_all(child, cls, out)
	return out
