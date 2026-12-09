extends Node
## VTuberCraft runtime (written by VTuberCraft, installed as the autoload "VTuberTracker").
## Listens for OpenSeeFace face-tracking data (run OpenSeeFace's tracker separately; it sends UDP to
## 127.0.0.1:11573) and turns it into head rotation, blinks and mouth values.
##     VTuberTracker.bind_head($Model/Head)         # a Node3D that follows your head
##     VTuberTracker.bind_mesh($Model/Face)         # a MeshInstance3D with blend shapes (names in VTuberCraft)
##     VTuberTracker.head_euler, eye_open_left, eye_open_right, mouth_open, mouth_wide   # raw values
## Signals: tracking_updated (every packet), tracking_lost (no packet for half a second).

signal tracking_updated
signal tracking_lost

const SETTINGS_PATH := "res://vtubercraft/settings.json"
const FRAME_SIZE := 1785
const FEATURE_NAMES := ["eye_left", "eye_right", "brow_steep_left", "brow_updown_left", "brow_quirk_left", "brow_steep_right", "brow_updown_right", "brow_quirk_right", "mouth_corner_updown_left", "mouth_corner_inout_left", "mouth_corner_updown_right", "mouth_corner_inout_right", "mouth_open", "mouth_wide"]

var settings := {"port": 11573, "smoothing": 0.5, "head_gain": 1.0, "mouth_gain": 1.0, "invert_yaw": false, "invert_pitch": false,
		"invert_roll": false, "swap_eyes": false, "auto_listen": true,
		"blink_left": "eyeBlinkLeft", "blink_right": "eyeBlinkRight", "mouth_open_shape": "jawOpen", "mouth_wide_shape": "mouthSmile"}
var listening := false
var tracking := false
var head_euler := Vector3.ZERO        # degrees (pitch, yaw, roll) after smoothing and the invert / gain settings
var head_translation := Vector3.ZERO
var extra_euler := Vector3.ZERO       # added to the head each frame (DropCraft uses it to bonk the head)
var eye_open_left := 1.0
var eye_open_right := 1.0
var mouth_open := 0.0
var mouth_wide := 0.0
var features: Dictionary = {}

var _udp: PacketPeerUDP
var _last_msec := 0
var _head: Node3D
var _head_base := Vector3.ZERO
var _mesh: MeshInstance3D


func _ready() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if parsed is Dictionary:
			for k in (parsed as Dictionary):
				settings[k] = parsed[k]
	if bool(settings["auto_listen"]):
		start()


func start() -> bool:
	stop()
	_udp = PacketPeerUDP.new()
	if _udp.bind(int(settings["port"]), "127.0.0.1") != OK:
		push_warning("VTuberTracker: could not listen on port %d (is another program using it?)" % int(settings["port"]))
		_udp = null
		return false
	listening = true
	return true


func stop() -> void:
	if _udp != null:
		_udp.close()
		_udp = null
	listening = false
	tracking = false


func bind_head(node: Node3D) -> void:
	_head = node
	_head_base = node.rotation_degrees if node != null else Vector3.ZERO


func bind_mesh(mesh: MeshInstance3D) -> void:
	_mesh = mesh


func _exit_tree() -> void:
	stop()


func _process(_delta: float) -> void:
	if _udp == null:
		return
	var got := false
	while _udp.get_available_packet_count() > 0:
		var data := parse(_udp.get_packet())
		if data.is_empty():
			continue
		_take(data)
		got = true
	if got:
		_last_msec = Time.get_ticks_msec()
		if not tracking:
			tracking = true
		tracking_updated.emit()
	elif tracking and Time.get_ticks_msec() - _last_msec > 500:
		tracking = false
		tracking_lost.emit()
	if tracking:
		_apply()


func _take(d: Dictionary) -> void:
	var s := clampf(float(settings["smoothing"]), 0.0, 0.95)
	var e: Vector3 = d["euler"]
	var g := float(settings["head_gain"])
	var target := Vector3(e.x * (-g if bool(settings["invert_pitch"]) else g), e.y * (-g if bool(settings["invert_yaw"]) else g), e.z * (-g if bool(settings["invert_roll"]) else g))
	head_euler = head_euler.lerp(target, 1.0 - s)
	head_translation = d["translation"]
	var l := float(d["eye_left"])
	var r := float(d["eye_right"])
	if bool(settings["swap_eyes"]):
		var t := l
		l = r
		r = t
	eye_open_left = lerpf(eye_open_left, clampf(l, 0.0, 1.0), 1.0 - s)
	eye_open_right = lerpf(eye_open_right, clampf(r, 0.0, 1.0), 1.0 - s)
	features = d["features"]
	var mg := float(settings["mouth_gain"])
	mouth_open = lerpf(mouth_open, clampf(float(features.get("mouth_open", 0.0)) * mg, 0.0, 1.0), 1.0 - s)
	mouth_wide = lerpf(mouth_wide, clampf(float(features.get("mouth_wide", 0.0)), 0.0, 1.0), 1.0 - s)


func _apply() -> void:
	if _head != null and is_instance_valid(_head):
		_head.rotation_degrees = _head_base + head_euler + extra_euler
	if _mesh != null and is_instance_valid(_mesh):
		_set_shape(String(settings["blink_left"]), 1.0 - eye_open_left)
		_set_shape(String(settings["blink_right"]), 1.0 - eye_open_right)
		_set_shape(String(settings["mouth_open_shape"]), mouth_open)
		_set_shape(String(settings["mouth_wide_shape"]), mouth_wide)


func _set_shape(shape_name: String, value: float) -> void:
	if shape_name == "":
		return
	var i := _mesh.find_blend_shape_by_name(shape_name)
	if i >= 0:
		_mesh.set_blend_shape_value(i, value)


## Reads one OpenSeeFace tracking packet (the UDP data its tracker sends, default 127.0.0.1:11573).
## One face is FRAME_SIZE bytes, little-endian. Returns {} when the packet is not that size.
## Layout (bytes): 0 time (double), 8 face id (int), 12 width, 16 height, 20 right eye open, 24 left eye open,
## 28 got 3D points (byte), 29 3D fit error, 33 quaternion x4, 49 euler x3, 61 translation x3,
## 73 landmark confidence x68, 345 landmarks x68 x2, 889 3D points x70 x3, 1729 features x14 (all float32).
static func parse(buf: PackedByteArray) -> Dictionary:
	if buf.size() < FRAME_SIZE or buf.size() % FRAME_SIZE != 0:
		return {}
	var f := {}
	for i in FEATURE_NAMES.size():
		f[FEATURE_NAMES[i]] = buf.decode_float(1729 + 4 * i)
	return {
		"faces": buf.size() / FRAME_SIZE,
		"time": buf.decode_double(0),
		"id": buf.decode_s32(8),
		"eye_right": buf.decode_float(20),
		"eye_left": buf.decode_float(24),
		"got_3d": buf.decode_u8(28) != 0,
		"euler": Vector3(buf.decode_float(49), buf.decode_float(53), buf.decode_float(57)),
		"translation": Vector3(buf.decode_float(61), buf.decode_float(65), buf.decode_float(69)),
		"features": f,
	}
