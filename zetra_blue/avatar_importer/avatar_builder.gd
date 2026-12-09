@tool
extends RefCounted
## Builds a playable character scene (and a small test world) around an imported 3D model.

const CONTROLLER_PATH := "res://addons/zetra_blue/avatar_importer/player_controller.gd"


static func build(model_path: String, anim_paths: PackedStringArray) -> Dictionary:
	var packed := load(model_path) as PackedScene
	if packed == null:
		return _fail("Godot couldn't load '%s' as a scene. Select it in the FileSystem dock and check the Import dock for errors, then try again." % model_path)

	var instance := packed.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	if instance == null:
		return _fail("'%s' imported, but its root isn't a 3D node, so it can't be used as an avatar." % model_path)

	var base := model_path.get_file().get_basename()
	var dir := model_path.get_base_dir()
	var avatar_path := dir.path_join("%s_player.tscn" % base)
	var test_path := dir.path_join("%s_test.tscn" % base)

	# Measure the model so the collision capsule and camera fit it.
	var state := {"aabb": AABB(), "has": false}
	_collect_aabb(instance, Transform3D.IDENTITY, state)
	if not state["has"]:
		instance.free()
		return _fail("No meshes were found in '%s', so there's nothing to build a character around." % model_path)
	var aabb: AABB = state["aabb"]
	var height := aabb.size.y

	# --- Character scene ---------------------------------------------------
	var root := CharacterBody3D.new()
	root.name = base.validate_node_name()
	root.set_script(load(CONTROLLER_PATH))
	root.set("animation_sources", anim_paths)

	var holder := Node3D.new()
	holder.name = "Model"
	root.add_child(holder)
	holder.owner = root

	holder.add_child(instance)
	instance.owner = root  # Saved as an instance of the imported file, not copied.

	var capsule := CapsuleShape3D.new()
	var radius := clampf(height * 0.14, 0.05, 0.5)
	capsule.radius = radius
	capsule.height = maxf(height, radius * 2.0 + 0.01)
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = capsule
	collision.position = Vector3(0.0, aabb.position.y + height * 0.5, 0.0)
	root.add_child(collision)
	collision.owner = root

	var pivot := Node3D.new()
	pivot.name = "CameraPivot"
	pivot.position = Vector3(0.0, aabb.position.y + height * 0.85, 0.0)
	root.add_child(pivot)
	pivot.owner = root

	var arm := SpringArm3D.new()
	arm.name = "SpringArm3D"
	arm.spring_length = clampf(height * 2.2, 1.5, 8.0)
	var probe := SphereShape3D.new()
	probe.radius = 0.2
	arm.shape = probe
	pivot.add_child(arm)
	arm.owner = root

	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	arm.add_child(camera)
	camera.owner = root

	var scene := PackedScene.new()
	var err := scene.pack(root)
	if err != OK:
		root.free()
		return _fail("Couldn't pack the character scene (error %d)." % err)
	scene.take_over_path(avatar_path)
	err = ResourceSaver.save(scene, avatar_path)
	root.free()
	if err != OK:
		return _fail("Couldn't save '%s' (error %d). Is the folder writable?" % [avatar_path, err])

	# --- Test world --------------------------------------------------------
	err = _build_test_scene(scene, test_path)
	if err != OK:
		return _fail("The character scene was saved to %s, but the test world failed to save (error %d)." % [avatar_path, err])

	var notes := ""
	if height > 6.0 or height < 0.2:
		notes = "\n\nHeads up: the model is %.2f units tall, which looks off. It's probably the wrong scale. Check the import settings (root scale) for the model file." % height

	var anim_note := ""
	if anim_paths.is_empty():
		anim_note = "\nNo extra animation files were added, so only animations baked into the model will play."
	else:
		anim_note = "\nAdded %d extra animation file(s). Bone names must match the avatar's skeleton, and mismatches are reported in the Output panel when you run the game." % anim_paths.size()

	return {
		"ok": true,
		"avatar_path": avatar_path,
		"test_path": test_path,
		"message": "Built a playable avatar (%.2f units tall).\n\nCharacter: %s\nTest world: %s\n\nOpen the test world and press F6 to run it. Controls: WASD move, Shift run, Space jump, mouse look, Esc frees the mouse.%s%s" % [height, avatar_path, test_path, anim_note, notes],
	}


static func _build_test_scene(avatar_scene: PackedScene, test_path: String) -> Error:
	var world := Node3D.new()
	world.name = "TestWorld"

	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	world.add_child(floor_body)
	floor_body.owner = world

	var floor_size := Vector3(80.0, 1.0, 80.0)
	var floor_shape := BoxShape3D.new()
	floor_shape.size = floor_size
	var floor_collision := CollisionShape3D.new()
	floor_collision.name = "CollisionShape3D"
	floor_collision.shape = floor_shape
	floor_body.add_child(floor_collision)
	floor_collision.owner = world

	var floor_mesh := BoxMesh.new()
	floor_mesh.size = floor_size
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.45, 0.5, 0.55)
	var floor_visual := MeshInstance3D.new()
	floor_visual.name = "MeshInstance3D"
	floor_visual.mesh = floor_mesh
	floor_visual.material_override = floor_material
	floor_body.add_child(floor_visual)
	floor_visual.owner = world
	floor_body.position = Vector3(0.0, -0.5, 0.0)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.shadow_enabled = true
	world.add_child(sun)
	sun.owner = world

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.7, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.ambient_light_energy = 0.8
	var env_node := WorldEnvironment.new()
	env_node.name = "WorldEnvironment"
	env_node.environment = env
	world.add_child(env_node)
	env_node.owner = world

	var avatar := avatar_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	avatar.name = "Avatar"
	avatar.position = Vector3(0.0, 0.05, 0.0)
	world.add_child(avatar)
	avatar.owner = world

	var packed_world := PackedScene.new()
	var err := packed_world.pack(world)
	if err == OK:
		err = ResourceSaver.save(packed_world, test_path)
	world.free()
	return err


static func _collect_aabb(node: Node, xform: Transform3D, state: Dictionary) -> void:
	for child in node.get_children():
		var child_xform := xform
		if child is Node3D:
			child_xform = xform * (child as Node3D).transform
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			if mi.mesh != null:
				var box: AABB = child_xform * mi.mesh.get_aabb()
				if state["has"]:
					state["aabb"] = (state["aabb"] as AABB).merge(box)
				else:
					state["aabb"] = box
					state["has"] = true
		_collect_aabb(child, child_xform, state)


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}
