extends Node3D
## {{TITLE}}: a first-person block sandbox starter made with Zetra Templates.
## WASD move, Space jump, mouse look (click the window first), left click breaks, right click places,
## 1-6 or the mouse wheel picks a block, F5 saves the world, F9 loads it, Esc frees the mouse.
##
## The world is one big byte array (one byte per block). It is meshed in 16x16 chunks and only the chunk
## you change is rebuilt. Blocks are plain colours: add textures by giving the material an atlas and
## adding UVs in _build_chunk. Add block types by extending NAMES and COLORS.

const CS := 16                       # chunk width and depth in blocks
const WORLD_H := 32                  # world height in blocks
const CHUNKS := {{CHUNKS}}           # chunks per side
const SEED := {{SEED}}
const HILLS := {{HILLS}}
const TREES := {{TREES}}
const WALK := {{SPEED}}
const REACH := 6.0
const GRAVITY := 24.0
const JUMP := 8.5
const SAVE_PATH := "user://blockgame.save"

const SX := CHUNKS * CS
const SZ := CHUNKS * CS

# Block ids: 0 is air. NAMES / COLORS are indexed by id.
const GRASS := 1
const DIRT := 2
const STONE := 3
const SAND := 4
const WOOD := 5
const LEAVES := 6
const NAMES := ["Air", "Grass", "Dirt", "Stone", "Sand", "Wood", "Leaves"]
const COLORS := [
	Color(0, 0, 0), Color("5fae3f"), Color("8a5a2b"), Color("8a8a90"),
	Color("e3d49a"), Color("7a5230"), Color("3f8f3a"),
]

# Face directions (+X, -X, +Y, -Y, +Z, -Z), their corner points, and how bright each face is.
const DIRS := [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0),
	Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]
const FACES := [
	[Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)],
	[Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0)],
	[Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0)],
	[Vector3(0, 0, 1), Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1)],
	[Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1)],
	[Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0)],
]
const SHADE := [0.85, 0.85, 1.0, 0.6, 0.75, 0.75]

var blocks := PackedByteArray()
var heights := PackedInt32Array()
var chunk_nodes := {}                # Vector2i -> {"mi": MeshInstance3D, "cs": CollisionShape3D}
var material: StandardMaterial3D
var player: CharacterBody3D
var head: Node3D
var ray: RayCast3D
var marker: MeshInstance3D
var hud: Label
var selected := GRASS


func _ready() -> void:
	material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED   # safe: lighting uses the normals we give

	_build_environment()
	_generate_world()
	for cz in CHUNKS:
		for cx in CHUNKS:
			_make_chunk(Vector2i(cx, cz))
	_build_player()
	_build_ui()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.shadow_enabled = true
	add_child(sun)


# --- world data -------------------------------------------------------------------------------------

func _idx(x: int, y: int, z: int) -> int:
	return (y * SZ + z) * SX + x


func get_block(x: int, y: int, z: int) -> int:
	if y < 0:
		return STONE          # the bottom is solid: no faces are drawn under the world
	if y >= WORLD_H or x < 0 or z < 0 or x >= SX or z >= SZ:
		return 0
	return blocks[_idx(x, y, z)]


func set_block(x: int, y: int, z: int, id: int) -> void:
	if y < 0 or y >= WORLD_H or x < 0 or z < 0 or x >= SX or z >= SZ:
		return
	blocks[_idx(x, y, z)] = id


func _generate_world() -> void:
	blocks.resize(SX * SZ * WORLD_H)
	blocks.fill(0)
	heights.resize(SX * SZ)
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.02
	for z in SZ:
		for x in SX:
			var n := noise.get_noise_2d(x, z)
			var h := clampi(int(10.0 + n * HILLS), 2, WORLD_H - 9)
			heights[z * SX + x] = h
			var sandy := h <= 7
			for y in range(h + 1):
				var id := STONE
				if y == h:
					id = SAND if sandy else GRASS
				elif y >= h - 3:
					id = SAND if sandy else DIRT
				set_block(x, y, z, id)
	if TREES:
		var rng := RandomNumberGenerator.new()
		rng.seed = SEED
		for z in range(3, SZ - 3):
			for x in range(3, SX - 3):
				if get_block(x, heights[z * SX + x], z) == GRASS and rng.randf() < 0.012:
					_plant_tree(x, heights[z * SX + x] + 1, z, rng.randi_range(4, 5))


func _plant_tree(x: int, y: int, z: int, trunk: int) -> void:
	for i in trunk:
		set_block(x, y + i, z, WOOD)
	for dy in range(trunk - 2, trunk + 1):
		var reach := 2 if dy < trunk else 1
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				if get_block(x + dx, y + dy, z + dz) == 0:
					set_block(x + dx, y + dy, z + dz, LEAVES)


# --- meshing ----------------------------------------------------------------------------------------

func _make_chunk(c: Vector2i) -> void:
	var mi := MeshInstance3D.new()
	mi.material_override = material
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	body.add_child(cs)
	add_child(body)
	chunk_nodes[c] = {"mi": mi, "cs": cs}
	_build_chunk(c)


func _build_chunk(c: Vector2i) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any := false
	for y in WORLD_H:
		for z in CS:
			for x in CS:
				var wx := c.x * CS + x
				var wz := c.y * CS + z
				var id := get_block(wx, y, wz)
				if id == 0:
					continue
				var base: Color = COLORS[id]
				for f in 6:
					var n: Vector3i = DIRS[f]
					if get_block(wx + n.x, y + n.y, wz + n.z) != 0:
						continue
					var s: float = SHADE[f]
					st.set_color(Color(base.r * s, base.g * s, base.b * s))
					st.set_normal(Vector3(n))
					var o := Vector3(wx, y, wz)
					var q: Array = FACES[f]
					for i in [0, 2, 1, 0, 3, 2]:
						st.add_vertex(o + (q[i] as Vector3))
					any = true
	var node: Dictionary = chunk_nodes[c]
	var mi: MeshInstance3D = node["mi"]
	var cs: CollisionShape3D = node["cs"]
	if not any:
		mi.mesh = null
		cs.shape = null
		return
	var mesh := st.commit()
	mi.mesh = mesh
	cs.shape = mesh.create_trimesh_shape()


func _rebuild_around(x: int, z: int) -> void:
	var cx := x / CS
	var cz := z / CS
	var todo := {Vector2i(cx, cz): true}
	if x % CS == 0 and cx > 0:
		todo[Vector2i(cx - 1, cz)] = true
	if x % CS == CS - 1 and cx < CHUNKS - 1:
		todo[Vector2i(cx + 1, cz)] = true
	if z % CS == 0 and cz > 0:
		todo[Vector2i(cx, cz - 1)] = true
	if z % CS == CS - 1 and cz < CHUNKS - 1:
		todo[Vector2i(cx, cz + 1)] = true
	for c in todo:
		_build_chunk(c)


# --- player -----------------------------------------------------------------------------------------

func _build_player() -> void:
	player = CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	player.add_child(cs)
	head = Node3D.new()
	head.position = Vector3(0, 0.7, 0)
	player.add_child(head)
	var cam := Camera3D.new()
	head.add_child(cam)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -REACH)
	ray.add_exception(player)
	head.add_child(ray)
	var sx := SX / 2
	var sz := SZ / 2
	player.position = Vector3(sx + 0.5, heights[sz * SX + sx] + 3.0, sz + 0.5)
	add_child(player)
	cam.make_current()

	marker = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 1.01
	marker.mesh = box
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.albedo_color = Color(1, 1, 1, 0.25)
	marker.material_override = mm
	marker.top_level = true
	marker.visible = false
	add_child(marker)


func _physics_process(delta: float) -> void:
	var dir := Vector3.ZERO
	var fwd := -player.global_transform.basis.z
	var right := player.global_transform.basis.x
	if Input.is_physical_key_pressed(KEY_W):
		dir += fwd
	if Input.is_physical_key_pressed(KEY_S):
		dir -= fwd
	if Input.is_physical_key_pressed(KEY_D):
		dir += right
	if Input.is_physical_key_pressed(KEY_A):
		dir -= right
	dir.y = 0.0
	dir = dir.normalized() * WALK
	player.velocity.x = dir.x
	player.velocity.z = dir.z
	if player.is_on_floor():
		if Input.is_physical_key_pressed(KEY_SPACE):
			player.velocity.y = JUMP
	else:
		player.velocity.y -= GRAVITY * delta
	player.move_and_slide()
	if player.position.y < -20.0:
		var sx := SX / 2
		var sz := SZ / 2
		player.position = Vector3(sx + 0.5, heights[sz * SX + sx] + 3.0, sz + 0.5)
		player.velocity = Vector3.ZERO


func _process(_delta: float) -> void:
	if ray != null and ray.is_colliding():
		var cell := Vector3((ray.get_collision_point() - ray.get_collision_normal() * 0.01).floor())
		marker.global_position = cell + Vector3(0.5, 0.5, 0.5)
		marker.visible = true
	elif marker != null:
		marker.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * 0.003)
		head.rotation.x = clampf(head.rotation.x - event.relative.y * 0.003, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_edit(false)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_edit(true)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select(selected - 1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select(selected + 1)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_6:
			_select(event.keycode - KEY_1 + 1)
		elif event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_F5:
			_save()
		elif event.keycode == KEY_F9:
			_load()


func _select(id: int) -> void:
	selected = wrapi(id, 1, NAMES.size())
	_hud()


func _edit(place: bool) -> void:
	ray.force_raycast_update()
	if not ray.is_colliding():
		return
	var p := ray.get_collision_point()
	var n := ray.get_collision_normal()
	if not place:
		var c := Vector3i((p - n * 0.01).floor())
		if get_block(c.x, c.y, c.z) != 0:
			set_block(c.x, c.y, c.z, 0)
			_rebuild_around(c.x, c.z)
		return
	var cell := Vector3i((p + n * 0.01).floor())
	if cell.x < 0 or cell.z < 0 or cell.x >= SX or cell.z >= SZ or cell.y < 0 or cell.y >= WORLD_H:
		return
	if get_block(cell.x, cell.y, cell.z) != 0:
		return
	var body_box := AABB(player.position - Vector3(0.4, 0.9, 0.4), Vector3(0.8, 1.8, 0.8))
	if AABB(Vector3(cell), Vector3.ONE).intersects(body_box):
		return                      # do not build inside yourself
	set_block(cell.x, cell.y, cell.z, selected)
	_rebuild_around(cell.x, cell.z)


# --- save / load ------------------------------------------------------------------------------------

func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_32(CHUNKS)
	f.store_buffer(blocks)
	f.close()
	hud.text = "World saved to " + SAVE_PATH


func _load() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		hud.text = "No saved world yet (press F5 to save)."
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var size := f.get_32()
	if size != CHUNKS:
		hud.text = "That save is for a different world size (%d chunks)." % size
		return
	blocks = f.get_buffer(SX * SZ * WORLD_H)
	f.close()
	for c in chunk_nodes:
		_build_chunk(c)
	_hud()


# --- interface --------------------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	layer.add_child(hud)
	var cross := Label.new()
	cross.text = "+"
	layer.add_child(cross)
	cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_hud()


func _hud() -> void:
	var parts: PackedStringArray = []
	for id in range(1, NAMES.size()):
		parts.append(("[%d %s]" if id == selected else "%d %s") % [id, NAMES[id]])
	hud.text = "  ".join(parts) + "\nLeft click break, right click place, F5 save, F9 load"
