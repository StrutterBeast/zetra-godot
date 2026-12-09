@tool
class_name SpsPlug
extends MeshInstance3D
## The "plug" half of SPS: a mesh that bends to follow a nearby SpsSocket.
##
## Authoring rules (same as SPS):
##  * the mesh origin is the base of the plug
##  * the plug runs away from the origin along `mesh_axis`
## Move the node near a SpsSocket and the mesh curves toward the entry and
## continues straight into the socket.

enum Axis { POS_Z, NEG_Z, POS_X, NEG_X, POS_Y, NEG_Y }

@export var enabled := true
## Local axis the plug extends along, measured from the mesh origin.
@export var mesh_axis: Axis = Axis.POS_Z:
	set(value):
		mesh_axis = value
		_measured = false
		update_configuration_warnings()
## Length in mesh units. 0 = measure from the mesh bounds.
@export var plug_length := 0.0
## Radius in mesh units. 0 = measure from the mesh bounds.
@export var plug_radius := 0.0
## Only sockets that share at least one channel with this plug will attract it.
@export_flags("1", "2", "3", "4", "5", "6", "7", "8") var channel_mask := 1

@export_group("Engagement")
## World metres beyond the plug's length where it starts bending toward a socket.
@export var engage_margin := 0.15
## Fraction of the plug length at which it is fully bent (0.8 = when the entry is 80% of the length away).
@export_range(0.1, 1.0) var full_engage_at := 0.8
## The entry must be within this angle of the plug's axis to attract it.
@export_range(5.0, 180.0) var max_angle_degrees := 75.0

@export_group("Materials")
## Replace StandardMaterial3D surfaces with SPS-capable ones (as overrides; the mesh resource is untouched).
@export var convert_materials := true

## Socket this plug is currently bending toward, or null.
var active_socket: SpsSocket
## 0..1 how bent the plug is right now.
var engage := 0.0
## 0..1 how far the tip has gone in; sockets read this to open up.
var insertion := 0.0
## Plug radius in world metres (sockets read this to know how far to stretch).
var world_radius := 0.03

var _measured := false
var _length := 0.2
var _radius := 0.03
var _base_offset := 0.0


func _ready() -> void:
	process_priority = 0
	add_to_group(&"sps_plugs")
	_measure()
	if convert_materials and not Engine.is_editor_hint():
		SpsMaterials.upgrade_mesh_instance(self)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if mesh == null:
		warnings.append("Assign a mesh. The mesh origin must be the base of the plug.")
	else:
		var along := _along(mesh.get_aabb().position)
		var end := _along(mesh.get_aabb().end)
		if minf(along, end) < -_aabb_length() * 0.25:
			warnings.append("Most of the mesh sits behind its origin along the chosen axis. Move the origin to the base of the plug or change mesh_axis.")
	return warnings


func _measure() -> void:
	if mesh == null:
		return
	var box := mesh.get_aabb()
	var axis := SpsAxis.vector_for(mesh_axis)
	var a := box.position.dot(axis)
	var b := box.end.dot(axis)
	_length = plug_length if plug_length > 0.0 else maxf(maxf(a, b), 0.001)
	if plug_radius > 0.0:
		_radius = plug_radius
	else:
		var side := box.size - box.size * Vector3(absf(axis.x), absf(axis.y), absf(axis.z))
		_radius = maxf(maxf(side.x, side.y), side.z) * 0.5
	_measured = true


func _aabb_length() -> float:
	var box := mesh.get_aabb()
	return absf((box.end - box.position).dot(SpsAxis.vector_for(mesh_axis)))


func _along(v: Vector3) -> float:
	return v.dot(SpsAxis.vector_for(mesh_axis))


func _process(_delta: float) -> void:
	if mesh == null:
		return
	if not _measured:
		_measure()
	if not enabled:
		_release()
		return

	var best: SpsSocket = null
	var best_engage := 0.0
	var inv := global_transform.affine_inverse()
	var mscale := SpsAxis.mean_scale(self)
	var axis := SpsAxis.vector_for(mesh_axis)
	var cos_max := cos(deg_to_rad(max_angle_degrees))
	var margin_local := engage_margin / mscale

	for node in get_tree().get_nodes_in_group(&"sps_sockets"):
		var socket := node as SpsSocket
		if socket == null or not socket.is_inside_tree() or not socket.enabled:
			continue
		if (socket.channel_mask & channel_mask) == 0:
			continue
		var entry: Vector3 = inv * socket.global_position
		var dist := entry.length()
		if dist < 0.0001:
			dist = 0.0001
		var cos_angle := entry.dot(axis) / dist
		if cos_angle < cos_max - 0.2:
			continue
		var near := smoothstep(_length + margin_local, _length * full_engage_at, dist)
		var angle_ok := smoothstep(cos_max, minf(cos_max + 0.3, 1.0), cos_angle)
		var e := near * angle_ok
		if e > best_engage:
			best_engage = e
			best = socket

	if best == null or best_engage <= 0.0001:
		_release()
		return

	active_socket = best
	engage = best_engage
	var entry_local: Vector3 = inv * best.global_position
	var dir_world := best.global_transform.basis * SpsAxis.vector_for(best.inward_axis)
	var dir_local := (global_transform.basis.inverse() * dir_world).normalized()
	var depth_local := best.depth * SpsAxis.mean_scale(best) / mscale

	var dist_now := entry_local.length()
	var penetration := clampf(_length - dist_now, 0.0, depth_local)
	insertion = smoothstep(0.0, maxf(_radius * 2.0, 0.0001), penetration) * engage
	world_radius = _radius * mscale

	SpsMaterials.set_param(self, &"sps_engage", engage)
	SpsMaterials.set_param(self, &"sps_entry", entry_local)
	SpsMaterials.set_param(self, &"sps_dir", dir_local)
	SpsMaterials.set_param(self, &"sps_length", _length)
	SpsMaterials.set_param(self, &"sps_depth", depth_local)
	SpsMaterials.set_param(self, &"sps_axis", float(mesh_axis))


func _release() -> void:
	if engage == 0.0 and active_socket == null:
		return
	active_socket = null
	engage = 0.0
	insertion = 0.0
	SpsMaterials.set_param(self, &"sps_engage", 0.0)
