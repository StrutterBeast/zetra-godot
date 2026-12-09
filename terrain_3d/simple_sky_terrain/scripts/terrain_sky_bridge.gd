@tool
class_name TerrainSkyBridge
extends Node

## Connects Terrain3D to the sky / cloud / ocean system.
##
## What it does:
##  * Finds your Terrain3D node (or builds a small demo island if the scene has none).
##  * Hides Terrain3D's flat "world background" so the ocean and the sky's distant sea show through.
##  * Gives the terrain the same aerial perspective as the ocean (Environment fog tinted by the sky).
##  * Answers ground_height_at() so the fly camera cannot go through the ground.
##
## Terrain3D is accessed through untyped calls, so this file still parses if the extension is not
## loaded yet (for example before the first editor restart).
##
## Coordinates: the sky shader treats world Y = 0 as sea level, and the ocean plane sits at Y = 0.
## Terrain below 0 is sea floor, terrain above 0 is land.

# ==========================================
# LINKS
# ==========================================
@export_group("Links")
## Leave empty to auto-find the AtmosphereCloudController sibling.
@export var atmosphere_controller: Node
## Leave empty to use the controller's WorldEnvironment.
@export var world_environment: WorldEnvironment
## Leave empty to use the controller's DirectionalLight3D.
@export var sun_light: DirectionalLight3D
@export var camera: Camera3D
## Your Terrain3D node. Leave empty to auto-find the first one in the scene.
@export var terrain: Node

# ==========================================
# ATMOSPHERE ON TERRAIN
# ==========================================
@export_group("Atmosphere on Terrain")
## Fog tinted by the sky colour so distant land fades into the horizon like the ocean does.
@export var aerial_perspective: bool = true
## 1.0 matches the ocean's haze (0.04 per km at atmosphere_density 1.0).
@export_range(0.0, 4.0, 0.05) var haze_strength: float = 1.0
## Sun shadow distance in metres. Terrain shadows cost fill rate, lower this on weak GPUs.
@export_range(50.0, 4000.0, 10.0) var shadow_distance: float = 600.0
## Terrain3D draws a flat background plane at Y = 0 outside its regions. Turn it off so the ocean shows.
@export var hide_terrain_world_background: bool = true

# ==========================================
# DEMO ISLAND (only used when the scene has no Terrain3D node)
# ==========================================
@export_group("Demo Island")
@export var create_demo_terrain_if_missing: bool = true
@export var demo_seed: int = 1337
## Pixels per side of the demo height map. Terrain3D supports 64 / 128 / 256 / 512 / 1024 / 2048.
@export_enum("128:128", "256:256", "512:512", "1024:1024") var demo_region_size: int = 512
## Metres per height-map pixel. Island width = region size * spacing.
@export_range(1.0, 8.0, 0.5) var demo_vertex_spacing: float = 4.0
@export_range(20.0, 400.0, 5.0) var demo_peak_height: float = 150.0
@export_range(10.0, 200.0, 5.0) var demo_seabed_depth: float = 70.0
## Move the camera next to the island the first time it is generated.
@export var demo_place_camera: bool = true

var demo_island_center: Vector3 = Vector3.ZERO
var _sync_timer: float = 0.0
var _demo_built: bool = false


func _ready() -> void:
	add_to_group("terrain_sky_bridge")
	_resolve_links()
	_find_terrain()
	if terrain == null and create_demo_terrain_if_missing and not Engine.is_editor_hint():
		_build_demo_terrain.call_deferred()
	else:
		_configure_terrain()
	_sync_atmosphere()


func _process(delta: float) -> void:
	_sync_timer -= delta
	if _sync_timer > 0.0:
		return
	_sync_timer = 0.25
	if terrain == null or not is_instance_valid(terrain):
		_find_terrain()
		if terrain != null:
			_configure_terrain()
	_sync_atmosphere()


# ==========================================
# PUBLIC API
# ==========================================

## Terrain height in metres at the world position, or NAN when no terrain region covers it.
func ground_height_at(world_pos: Vector3) -> float:
	if terrain == null or not is_instance_valid(terrain):
		return NAN
	var data: Object = terrain.get("data")
	if data == null:
		return NAN
	return float(data.call("get_height", world_pos))


## True when the point is below the ocean surface and above the sea floor.
func is_underwater(world_pos: Vector3) -> bool:
	var h: float = ground_height_at(world_pos)
	return world_pos.y < 0.0 and (is_nan(h) or world_pos.y > h)


# ==========================================
# SETUP
# ==========================================

func _resolve_links() -> void:
	if atmosphere_controller == null:
		atmosphere_controller = get_node_or_null("../AtmosphereCloudController")
	if atmosphere_controller != null:
		if world_environment == null and "world_environment" in atmosphere_controller:
			world_environment = atmosphere_controller.get("world_environment")
		if sun_light == null and "sun_light" in atmosphere_controller:
			sun_light = atmosphere_controller.get("sun_light")
	if camera == null:
		camera = get_viewport().get_camera_3d() if get_viewport() else null


func _find_terrain() -> void:
	if terrain != null and is_instance_valid(terrain):
		return
	terrain = null
	if not ClassDB.class_exists("Terrain3D"):
		return
	var root: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if root == null:
		root = get_parent()
	terrain = _find_class(root, "Terrain3D")


func _find_class(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for child in node.get_children():
		var hit: Node = _find_class(child, cls)
		if hit != null:
			return hit
	return null


func _configure_terrain() -> void:
	if terrain == null:
		return
	var mat: Object = terrain.get("material")
	if mat != null and hide_terrain_world_background and "world_background" in mat:
		mat.set("world_background", 0)  # Terrain3DMaterial.NONE
	if camera != null and terrain.has_method("set_camera") and not Engine.is_editor_hint():
		terrain.call("set_camera", camera)


func _sync_atmosphere() -> void:
	if world_environment != null and world_environment.environment != null:
		var env: Environment = world_environment.environment
		var density: float = 1.0
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var d = (env.sky.sky_material as ShaderMaterial).get_shader_parameter("atmosphere_density")
			if d != null:
				density = float(d)
		env.fog_enabled = aerial_perspective
		if aerial_perspective:
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			# Same falloff as the ocean: 1 - exp(-km * 0.04 * density), expressed per metre.
			env.fog_density = 0.00004 * density * haze_strength
			env.fog_aerial_perspective = 1.0
			env.fog_sky_affect = 0.0
			env.fog_sun_scatter = 0.0
			env.fog_light_energy = 1.0
	if sun_light != null:
		sun_light.directional_shadow_max_distance = shadow_distance


# ==========================================
# DEMO ISLAND
# ==========================================

func _build_demo_terrain() -> void:
	if _demo_built:
		return
	if not ClassDB.class_exists("Terrain3D"):
		push_warning("TerrainSkyBridge: Terrain3D is not loaded. Enable addons/terrain_3d and restart Godot once.")
		return
	_demo_built = true
	var t0 := Time.get_ticks_msec()

	var t: Node = ClassDB.instantiate("Terrain3D") as Node
	t.name = "Terrain3D"
	t.set("region_size", demo_region_size)
	t.set("vertex_spacing", demo_vertex_spacing)
	get_parent().add_child(t)
	terrain = t

	var mat: Object = t.get("material")
	if mat == null and ClassDB.class_exists("Terrain3DMaterial"):
		mat = ClassDB.instantiate("Terrain3DMaterial")
		t.set("material", mat)
	var assets: Object = t.get("assets")
	if assets == null and ClassDB.class_exists("Terrain3DAssets"):
		assets = ClassDB.instantiate("Terrain3DAssets")
		t.set("assets", assets)

	# Textures: ground on flat land, rock on slopes (auto shader). Colours come from the colour map.
	if assets != null and ClassDB.class_exists("Terrain3DTextureAsset"):
		var textures: Array = TerrainDemoGenerator.build_textures(demo_seed)
		for id in textures.size():
			var tex: Array = textures[id]
			var asset: Object = ClassDB.instantiate("Terrain3DTextureAsset")
			asset.set("name", tex[2])
			asset.call("set_albedo_texture", tex[0])
			asset.call("set_normal_texture", tex[1])
			asset.set("uv_scale", tex[3])
			assets.call("set_texture", id, asset)
	if mat != null:
		if "auto_shader" in mat:
			mat.set("auto_shader", true)
		if "show_checkered" in mat:
			mat.set("show_checkered", false)

	# Height + colour maps, imported at the world origin so they land on whole regions.
	var maps: Dictionary = TerrainDemoGenerator.build_maps(demo_seed, demo_region_size, demo_vertex_spacing, demo_peak_height, demo_seabed_depth)
	var images: Array[Image] = []
	images.resize(3)                     # Terrain3DRegion.TYPE_HEIGHT, TYPE_CONTROL, TYPE_COLOR
	images[0] = maps["height"]
	images[2] = maps["color"]
	var data: Object = t.get("data")
	data.call("import_images", images, Vector3.ZERO, 0.0, 1.0)
	if data.has_method("calc_height_range"):
		data.call("calc_height_range", true)

	var width: float = float(demo_region_size) * demo_vertex_spacing
	demo_island_center = Vector3(width * 0.5, 0.0, width * 0.5)
	_configure_terrain()

	if demo_place_camera and camera != null:
		var from := demo_island_center + Vector3(-width * 0.42, 160.0, width * 0.42)
		camera.global_position = from
		camera.look_at(demo_island_center + Vector3(0.0, 40.0, 0.0), Vector3.UP)
		if "_yaw" in camera:                       # keep FreeFlyCamera's mouse-look state in sync
			camera.set("_yaw", camera.rotation.y)
			camera.set("_pitch", camera.rotation.x)

	print("[TerrainSkyBridge] Demo island built in %d ms (%d px, %.1f m spacing, centre %s)." % [
		Time.get_ticks_msec() - t0, demo_region_size, demo_vertex_spacing, str(demo_island_center)])
