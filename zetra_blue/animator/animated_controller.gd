@tool
class_name AnimatedController
extends Node
## Plays a .animated file (made in the Zetra Green > Animator editor) on an AnimationPlayer.
## Works like a Unity Animator / Unreal Anim Blueprint state machine:
##     $AnimatedController.set_param("speed", 3.5)
##     $AnimatedController.set_param("grounded", true)
##     $AnimatedController.trigger("jump")
## Put it next to (or point `animation_player` at) the AnimationPlayer that holds the clips.

@export_file("*.animated") var animated_file: String = ""
@export var animation_player: NodePath = NodePath("../AnimationPlayer")
@export var auto_build: bool = true

var tree: AnimationTree
var params: Dictionary = {}

const Format := preload("res://addons/zetra_blue/animator/animated_format.gd")


func _ready() -> void:
	if Engine.is_editor_hint() or not auto_build:
		return
	build()


func build() -> void:
	var player: AnimationPlayer = get_node_or_null(animation_player) as AnimationPlayer
	if player == null or animated_file == "":
		push_warning("AnimatedController: set animated_file and animation_player.")
		return
	var doc: Dictionary = Format.load_file(animated_file)
	if doc.is_empty():
		push_warning("AnimatedController: could not read %s" % animated_file)
		return
	if tree == null:
		tree = AnimationTree.new()
		tree.name = "AnimatedTree"
		add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = Format.build_state_machine(doc)
	tree.advance_expression_base_node = tree.get_path_to(self)
	tree.active = true
	params.clear()
	for p in doc.get("parameters", []):
		params[String(p.get("name", ""))] = p.get("default", 0)
	_push_conditions()


func set_param(pname: String, value) -> void:
	params[pname] = value
	_push_conditions()


func get_param(pname: String):
	return params.get(pname)


## Triggers are bool conditions that switch themselves off after one frame.
func trigger(pname: String) -> void:
	set_param(pname, true)
	await get_tree().process_frame
	await get_tree().process_frame
	set_param(pname, false)


func _push_conditions() -> void:
	if tree == null:
		return
	for k in params:
		var v = params[k]
		if typeof(v) == TYPE_BOOL:
			tree.set("parameters/conditions/%s" % k, v)


## Variables used by "advance expressions" (number conditions such as speed > 0.1) are read from here.
func _get(property: StringName):
	if params.has(String(property)):
		return params[String(property)]
	return null
