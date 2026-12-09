@tool
class_name SpsSocket
extends Node3D
## The "socket" half of SPS: an entry point that attracts SpsPlug nodes and
## stretches the surrounding body mesh open around them.
##
## Place the node at the opening. Its `inward_axis` (default +Z) points into the
## body. Assign `body_mesh` to get the stretch; leave it empty for a socket that
## only guides plugs (for example one built into a toy or a prop).

enum Axis { POS_Z, NEG_Z, POS_X, NEG_X, POS_Y, NEG_Y }

@export var enabled := true
## Local axis pointing from the opening into the body.
@export var inward_axis: Axis = Axis.POS_Z
## Only plugs that share a channel with this socket will bend toward it.
@export_flags("1", "2", "3", "4", "5", "6", "7", "8") var channel_mask := 1
## How far in a plug may travel, in world metres.
@export var depth := 0.15
## Resting radius of the opening in world metres.
@export var ring_radius := 0.015

@export_group("Body deformation")
## The mesh to stretch. Leave empty to skip deformation.
@export var body_mesh: MeshInstance3D
## World metres around the opening that are affected.
@export var deform_reach := 0.06
## 0..1: how much the rim is dragged inward along with the plug.
@export_range(0.0, 1.0) var rim_pull := 0.5
## Never stretch beyond this multiple of the resting radius.
@export var max_stretch := 3.0
@export var convert_materials := true

## 0..1 how open the socket is right now.
var openness := 0.0

var _was_open := false


func _ready() -> void:
	process_priority = 1 # after plugs, so we read this frame's values
	add_to_group(&"sps_sockets")
	if body_mesh != null and convert_materials and not Engine.is_editor_hint():
		SpsMaterials.upgrade_mesh_instance(body_mesh)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if body_mesh == null:
		warnings.append("No body_mesh set: plugs will still bend toward this socket, but nothing will stretch.")
	return warnings


func _process(_delta: float) -> void:
	var best_plug: SpsPlug = null
	var best := 0.0
	for node in get_tree().get_nodes_in_group(&"sps_plugs"):
		var plug := node as SpsPlug
		if plug == null or plug.active_socket != self:
			continue
		if plug.insertion > best:
			best = plug.insertion
			best_plug = plug
	openness = best

	if body_mesh == null or not enabled:
		return
	if best_plug == null or best <= 0.0001:
		if _was_open:
			SpsMaterials.set_param(body_mesh, &"sps_sock_open", 0.0)
			_was_open = false
		return
	_was_open = true

	var inv := body_mesh.global_transform.affine_inverse()
	var mscale := SpsAxis.mean_scale(body_mesh)
	var dir_world := global_transform.basis * SpsAxis.vector_for(inward_axis)
	var dir_local := (body_mesh.global_transform.basis.inverse() * dir_world).normalized()

	var plug_radius := minf(best_plug.world_radius, ring_radius * max_stretch)
	SpsMaterials.set_param(body_mesh, &"sps_sock_pos", inv * global_position)
	SpsMaterials.set_param(body_mesh, &"sps_sock_dir", dir_local)
	SpsMaterials.set_param(body_mesh, &"sps_sock_ring", ring_radius / mscale)
	SpsMaterials.set_param(body_mesh, &"sps_sock_reach", deform_reach / mscale)
	SpsMaterials.set_param(body_mesh, &"sps_sock_plug_radius", plug_radius / mscale)
	SpsMaterials.set_param(body_mesh, &"sps_sock_pull", rim_pull)
	SpsMaterials.set_param(body_mesh, &"sps_sock_open", best)
