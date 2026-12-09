@tool
class_name Terrain3DSky
extends Terrain3D

## Terrain3D with the sky, volumetric clouds and ocean built in. One node, one folder.
##
## Add a "Terrain3DSky" node (or attach this script to an existing Terrain3D node) and you get:
##  * the atmosphere / cloud sky, sun light and WorldEnvironment,
##  * an infinite ocean at world Y = 0 plus underwater optics,
##  * aerial-perspective haze on the terrain, a shadow distance, and no flat background plane,
##  * ground_height_at() / is_underwater() helpers.
## The rig is created at runtime as internal children, so it is never saved into your scene and your
## Terrain3D data stays exactly as Terrain3D writes it.
##
## Sea level is world Y = 0: sculpt below it for sea floor, above it for land.
## Do not add your own WorldEnvironment or sun to the same scene (turn off Sky Enabled if you must).

const SKY_RIG: PackedScene = preload("res://addons/terrain_3d/simple_sky_terrain/scenes/sky_rig.tscn")

# ==========================================
# SKY & OCEAN
# ==========================================
@export_group("Sky & Ocean")
@export var sky_enabled: bool = true
@export var ocean_enabled: bool = true:
	set(v):
		ocean_enabled = v
		_apply_ocean_enabled()
@export_range(0.0, 24.0, 0.05) var time_of_day: float = 12.95:
	set(v):
		time_of_day = v
		_push(_sky_atmosphere, "time_of_day", v)
@export_range(0.0, 1.0, 0.01) var cloud_coverage: float = 0.36:
	set(v):
		cloud_coverage = v
		_push(_sky_atmosphere, "cloud_coverage", v)
@export_range(0.1, 4.0, 0.05) var cloud_density: float = 0.7:
	set(v):
		cloud_density = v
		_push(_sky_atmosphere, "cloud_density", v)
## Every other sky / cloud setting lives on this node (select it in the Remote tab while the game runs).
var sky_atmosphere_controller: Node:
	get: return _sky_atmosphere
## Every other ocean setting (waves, foam, underwater) lives on this node.
var sky_ocean_controller: Node:
	get: return _sky_ocean

# ==========================================
# ATMOSPHERE ON TERRAIN
# ==========================================
@export_group("Atmosphere on Terrain")
## Fog tinted by the sky so distant land fades into the horizon the way the ocean does.
@export var aerial_perspective: bool = true
## 1.0 matches the ocean haze (0.04 per km at atmosphere density 1.0).
@export_range(0.0, 4.0, 0.05) var haze_strength: float = 1.0
## Sun shadow distance in metres. Lower it on weak GPUs.
@export_range(50.0, 4000.0, 10.0) var shadow_distance: float = 600.0
## Terrain3D draws a flat background at Y = 0 outside its regions. Off lets the ocean show.
@export var hide_world_background: bool = true

# ==========================================
# DEMO ISLAND (only when the terrain has no regions)
# ==========================================
@export_group("Demo Island")
## At run time, build a procedural island if this terrain has no regions yet.
@export var auto_demo_island: bool = true
## Tick in the editor to generate the island now (then set Data Directory and save it if you like).
@export var generate_demo_island: bool = false:
	set(v):
		if v and is_inside_tree():
			_build_demo_island.call_deferred()
@export var demo_seed: int = 1337
@export_enum("128:128", "256:256", "512:512", "1024:1024") var demo_region_size: int = 512
@export_range(1.0, 8.0, 0.5) var demo_vertex_spacing: float = 4.0
@export_range(20.0, 400.0, 5.0) var demo_peak_height: float = 150.0
@export_range(10.0, 200.0, 5.0) var demo_seabed_depth: float = 70.0
@export var demo_place_camera: bool = true

var demo_island_center: Vector3 = Vector3.ZERO
var _rig: Node
var _sky_atmosphere: Node
var _sky_ocean: Node
var _sky_env: WorldEnvironment
var _sky_sun: DirectionalLight3D
var _timer: float = 0.0


func _ready() -> void:
	add_to_group("terrain_3d_sky")
	set_process(true)
	if sky_enabled:
		_build_rig()
	_configure_terrain()
	_sync_atmosphere()
	if auto_demo_island and not Engine.is_editor_hint():
		_build_demo_island.call_deferred()


func _exit_tree() -> void:
	if _rig != null and is_instance_valid(_rig):
		_rig.queue_free()
	_rig = null
	_sky_atmosphere = null
	_sky_ocean = null
	_sky_env = null
	_sky_sun = null


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 0.25
	_sync_atmosphere()


# ==========================================
# PUBLIC API
# ==========================================

## Terrain height in metres at the world position, or NAN when no region covers it.
func ground_height_at(world_pos: Vector3) -> float:
	if data == null:
		return NAN
	return data.get_height(world_pos)


## True when the point is below the sea surface and above the sea floor.
func is_underwater(world_pos: Vector3) -> bool:
	var h: float = ground_height_at(world_pos)
	return world_pos.y < 0.0 and (is_nan(h) or world_pos.y > h)


# ==========================================
# RIG
# ==========================================

func _build_rig() -> void:
	if _rig != null:
		return
	var root: Node = get_tree().edited_scene_root if Engine.is_editor_hint() else get_tree().current_scene
	if root != null:
		for other in root.find_children("*", "WorldEnvironment", true, false):
			push_warning("Terrain3DSky: the scene already has a WorldEnvironment (%s). Remove it, or turn off Sky Enabled." % other.name)
			return
	_rig = SKY_RIG.instantiate()
	_rig.name = "SkyRig"
	add_child(_rig, false, Node.INTERNAL_MODE_BACK)
	_sky_env = _rig.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_sky_sun = _rig.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	_sky_atmosphere = _rig.get_node_or_null("AtmosphereCloudController")
	_sky_ocean = _rig.get_node_or_null("OceanController")
	if _sky_atmosphere != null:
		_sky_atmosphere.add_to_group("atmosphere_controller")
		_push(_sky_atmosphere, "time_of_day", time_of_day)
		_push(_sky_atmosphere, "cloud_coverage", cloud_coverage)
		_push(_sky_atmosphere, "cloud_density", cloud_density)
	if _sky_ocean != null:
		_sky_ocean.add_to_group("ocean_controller")
	_apply_ocean_enabled()


func _apply_ocean_enabled() -> void:
	if _sky_ocean == null:
		return
	_sky_ocean.process_mode = Node.PROCESS_MODE_INHERIT if ocean_enabled else Node.PROCESS_MODE_DISABLED
	_sky_ocean.set("visible", ocean_enabled)


func _push(target: Node, prop: String, value) -> void:
	if target != null and is_instance_valid(target):
		target.set(prop, value)


func _configure_terrain() -> void:
	var mat: Object = material
	if mat != null and hide_world_background and "world_background" in mat:
		mat.set("world_background", 0)  # Terrain3DMaterial.NONE


func _sync_atmosphere() -> void:
	if _sky_env != null and _sky_env.environment != null:
		var env: Environment = _sky_env.environment
		var density: float = 1.0
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var d = (env.sky.sky_material as ShaderMaterial).get_shader_parameter("atmosphere_density")
			if d != null:
				density = float(d)
		env.fog_enabled = aerial_perspective
		if aerial_perspective:
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			# Same falloff as the ocean: 1 - exp(-km * 0.04 * density), written per metre.
			env.fog_density = 0.00004 * density * haze_strength
			env.fog_aerial_perspective = 1.0
			env.fog_sky_affect = 0.0
			env.fog_sun_scatter = 0.0
			env.fog_light_energy = 1.0
	if _sky_sun != null:
		_sky_sun.directional_shadow_max_distance = shadow_distance


# ==========================================
# DEMO ISLAND
# ==========================================

func _build_demo_island() -> void:
	if data == null or data.get_region_count() > 0:
		return
	var t0 := Time.get_ticks_msec()
	set("region_size", demo_region_size)
	set("vertex_spacing", demo_vertex_spacing)

	var mat: Object = material
	if mat == null and ClassDB.class_exists("Terrain3DMaterial"):
		mat = ClassDB.instantiate("Terrain3DMaterial")
		set("material", mat)
	var asset_list: Object = assets
	if asset_list == null and ClassDB.class_exists("Terrain3DAssets"):
		asset_list = ClassDB.instantiate("Terrain3DAssets")
		set("assets", asset_list)

	# Ground on flat land, rock on slopes (auto shader); the colour map supplies the colours.
	if asset_list != null and ClassDB.class_exists("Terrain3DTextureAsset"):
		var textures: Array = TerrainDemoGenerator.build_textures(demo_seed)
		for id in textures.size():
			var tex: Array = textures[id]
			var asset: Object = ClassDB.instantiate("Terrain3DTextureAsset")
			asset.set("name", tex[2])
			asset.call("set_albedo_texture", tex[0])
			asset.call("set_normal_texture", tex[1])
			asset.set("uv_scale", tex[3])
			asset_list.call("set_texture", id, asset)
	if mat != null:
		if "auto_shader" in mat:
			mat.set("auto_shader", true)
		if "show_checkered" in mat:
			mat.set("show_checkered", false)
	_configure_terrain()

	var maps: Dictionary = TerrainDemoGenerator.build_maps(demo_seed, demo_region_size, demo_vertex_spacing, demo_peak_height, demo_seabed_depth)
	var images: Array[Image] = []
	images.resize(3)                     # height, control, colour
	images[0] = maps["height"]
	images[2] = maps["color"]
	data.import_images(images, Vector3.ZERO, 0.0, 1.0)   # at the origin so it lands on whole regions
	data.calc_height_range(true)

	var width: float = float(demo_region_size) * demo_vertex_spacing
	demo_island_center = Vector3(width * 0.5, 0.0, width * 0.5)

	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	if demo_place_camera and cam != null and not Engine.is_editor_hint():
		cam.global_position = demo_island_center + Vector3(-width * 0.42, 160.0, width * 0.42)
		cam.look_at(demo_island_center + Vector3(0.0, 40.0, 0.0), Vector3.UP)
		if "_yaw" in cam:                # keep the fly camera's mouse-look state in sync
			cam.set("_yaw", cam.rotation.y)
			cam.set("_pitch", cam.rotation.x)
	print("[Terrain3DSky] Demo island built in %d ms (%d px, %.1f m spacing, centre %s)." % [
		Time.get_ticks_msec() - t0, demo_region_size, demo_vertex_spacing, str(demo_island_center)])
