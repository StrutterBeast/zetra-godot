extends CharacterBody3D
## Zero-setup demo. Put this script on an empty CharacterBody3D standing on a
## floor (StaticBody3D with a collision shape), run the scene, and press M.
## It builds the capsule, camera, GogoLoco and menu in code.

@export var mouse_sensitivity := 0.0025

var _head: Node3D
var _pitch := 0.0


func _ready() -> void:
	var shape_node := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.8
	shape_node.shape = capsule
	add_child(shape_node)

	_head = Node3D.new()
	add_child(_head)
	var camera := Camera3D.new()
	_head.add_child(camera)

	var loco := GogoLoco.new()
	loco.body = self
	loco.collision_shape = shape_node
	loco.head = _head
	add_child(loco)

	var layer := CanvasLayer.new()
	add_child(layer)
	var menu := GogoLocoMenu.new()
	menu.loco = loco
	layer.add_child(menu)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -1.5, 1.5)
		_head.rotation.x = _pitch
