@tool
extends RefCounted
## OpenSeeFace packet reader used by the VTuberCraft editor (the game copy lives in vtuber_tracker.gd).

const FRAME_SIZE := 1785
const FEATURE_NAMES := ["eye_left", "eye_right", "brow_steep_left", "brow_updown_left", "brow_quirk_left", "brow_steep_right", "brow_updown_right", "brow_quirk_right", "mouth_corner_updown_left", "mouth_corner_inout_left", "mouth_corner_updown_right", "mouth_corner_inout_right", "mouth_open", "mouth_wide"]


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
