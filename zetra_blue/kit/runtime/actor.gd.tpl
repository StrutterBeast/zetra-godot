extends CharacterBody2D
## Actor (written by ActorCraft). The scenes ActorCraft creates use this script.
## Stats come from res://actorcraft/actors.json by actor_id. Signals: died, damaged(amount).
## Behaviours: idle, wander, chase (follows the first node in the group "player"), flee.

signal died
signal damaged(amount: int)

const DATA_PATH := "res://actorcraft/actors.json"

@export var actor_id := ""

var data: Dictionary = {}
var hp := 10
var _dir := Vector2.ZERO
var _timer := 0.0


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			data = ((parsed as Dictionary).get("records", {}) as Dictionary).get(actor_id, {})
	hp = int(data.get("hp", 10))


func take_damage(amount: int) -> void:
	hp -= amount
	damaged.emit(amount)
	if hp <= 0:
		died.emit()
		queue_free()


func attack_power() -> int:
	return int(data.get("attack", 1))


func _physics_process(delta: float) -> void:
	var speed := float(data.get("speed", 60.0))
	var mode := String(data.get("behavior", "idle"))
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if mode == "chase" and player != null and global_position.distance_to(player.global_position) <= float(data.get("sight", 200.0)):
		velocity = global_position.direction_to(player.global_position) * speed
	elif mode == "flee" and player != null and global_position.distance_to(player.global_position) <= float(data.get("sight", 200.0)):
		velocity = player.global_position.direction_to(global_position) * speed
	elif mode == "wander" or mode == "chase" or mode == "flee":
		_timer -= delta
		if _timer <= 0.0:
			_timer = randf_range(1.0, 3.0)
			_dir = Vector2.from_angle(randf() * TAU) if randf() < 0.7 else Vector2.ZERO
		velocity = _dir * speed * 0.5
	else:
		velocity = Vector2.ZERO
	move_and_slide()
