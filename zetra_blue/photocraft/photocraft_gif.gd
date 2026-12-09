@tool
extends RefCounted
## Minimal GIF89a writer for the PhotoCraft timeline (Godot has no GIF encoder of its own).
## One shared 256-colour palette for the whole animation (median cut), colour 0 reserved for
## transparent pixels, LZW compression, no dithering. Alpha is 1-bit: pixels under 50% alpha are transparent.
##
##   var bytes := Gif.encode(frames, 30, true)     # frames: Array of Image, all the same size

var _out := PackedByteArray()
var _lz := PackedByteArray()
var _bits := 0
var _nbits := 0
var _pal_r := PackedInt32Array()
var _pal_g := PackedInt32Array()
var _pal_b := PackedInt32Array()
var _pal_n := 1
var _map := {}


static func encode(frames: Array, fps: int, loop: bool) -> PackedByteArray:
	var w = load("res://addons/zetra_blue/photocraft/photocraft_gif.gd").new()
	return w._encode(frames, fps, loop)


func _encode(frames: Array, fps: int, loop: bool) -> PackedByteArray:
	if frames.is_empty():
		return PackedByteArray()
	var first: Image = frames[0]
	var w := first.get_width()
	var h := first.get_height()
	_build_palette(frames)

	_out.append_array("GIF89a".to_ascii_buffer())
	_w16(w)
	_w16(h)
	_out.append(0xF7)     # global colour table, 256 entries
	_out.append(0)        # background colour index
	_out.append(0)        # pixel aspect ratio
	for i in range(256):
		_out.append(_pal_r[i])
		_out.append(_pal_g[i])
		_out.append(_pal_b[i])
	if loop:
		_out.append_array(PackedByteArray([0x21, 0xFF, 0x0B]))
		_out.append_array("NETSCAPE2.0".to_ascii_buffer())
		_out.append_array(PackedByteArray([0x03, 0x01, 0x00, 0x00, 0x00]))   # loop forever

	var delay := maxi(2, int(round(100.0 / float(maxi(1, fps)))))
	for img in frames:
		var im: Image = img
		_out.append_array(PackedByteArray([0x21, 0xF9, 0x04, 0x09]))   # disposal: restore to background, transparency on
		_w16(delay)
		_out.append(0)         # transparent colour index
		_out.append(0)
		_out.append(0x2C)
		_w16(0)
		_w16(0)
		_w16(w)
		_w16(h)
		_out.append(0)         # no local colour table
		_out.append(8)         # minimum LZ code size
		var lz := _lzw(_indices(im), 8)
		var i := 0
		while i < lz.size():
			var n := mini(255, lz.size() - i)
			_out.append(n)
			_out.append_array(lz.slice(i, i + n))
			i += n
		_out.append(0)
	_out.append(0x3B)
	return _out


func _w16(v: int) -> void:
	_out.append(v & 0xFF)
	_out.append((v >> 8) & 0xFF)


# --- palette ----------------------------------------------------------------------------------

func _build_palette(frames: Array) -> void:
	var hist := {}
	for img in frames:
		var im: Image = img
		var data := im.get_data()
		var px := im.get_width() * im.get_height()
		var stride := maxi(1, px / 40000)
		var i := 0
		while i < px:
			var p := i * 4
			if data[p + 3] >= 128:
				var key := ((data[p] >> 3) << 10) | ((data[p + 1] >> 3) << 5) | (data[p + 2] >> 3)
				hist[key] = int(hist.get(key, 0)) + 1
			i += stride
	_pal_r.resize(256)
	_pal_g.resize(256)
	_pal_b.resize(256)
	_pal_r.fill(0)
	_pal_g.fill(0)
	_pal_b.fill(0)
	_pal_n = 1
	if hist.is_empty():
		return
	var boxes: Array = []
	var all_keys: Array = hist.keys()
	boxes.append(_box(all_keys, hist))
	while boxes.size() < 255:
		var best := -1
		var best_score := 0.0
		for bi in range(boxes.size()):
			var sc := float((boxes[bi] as Dictionary)["score"])
			if sc > best_score:
				best_score = sc
				best = bi
		if best < 0:
			break
		var b: Dictionary = boxes[best]
		var keys: Array = b["keys"]
		var shift: int = [10, 5, 0][int(b["ch"])]
		keys.sort_custom(func(a: int, c: int) -> bool: return ((a >> shift) & 31) < ((c >> shift) & 31))
		var total := 0
		for k in keys:
			total += int(hist[k])
		var acc := 0
		var cut := 1
		for i in range(keys.size()):
			acc += int(hist[keys[i]])
			if acc * 2 >= total:
				cut = clampi(i + 1, 1, keys.size() - 1)
				break
		boxes[best] = _box(keys.slice(0, cut), hist)
		boxes.append(_box(keys.slice(cut), hist))
	for b in boxes:
		var keys2: Array = (b as Dictionary)["keys"]
		var sr := 0.0
		var sg := 0.0
		var sb := 0.0
		var cnt := 0.0
		for k in keys2:
			var c := float(hist[k])
			sr += float((k >> 10) & 31) * c
			sg += float((k >> 5) & 31) * c
			sb += float(k & 31) * c
			cnt += c
		_pal_r[_pal_n] = clampi(int(round(sr / cnt * 255.0 / 31.0)), 0, 255)
		_pal_g[_pal_n] = clampi(int(round(sg / cnt * 255.0 / 31.0)), 0, 255)
		_pal_b[_pal_n] = clampi(int(round(sb / cnt * 255.0 / 31.0)), 0, 255)
		_pal_n += 1


## A palette box: its colour keys, the channel with the widest spread and a score (spread times population).
func _box(keys: Array, hist: Dictionary) -> Dictionary:
	var mn := [31, 31, 31]
	var mx := [0, 0, 0]
	var pop := 0
	for k in keys:
		var c: Array = [(k >> 10) & 31, (k >> 5) & 31, k & 31]
		for j in range(3):
			mn[j] = mini(mn[j], c[j])
			mx[j] = maxi(mx[j], c[j])
		pop += int(hist[k])
	var ch := 0
	var spread := 0
	for j in range(3):
		if mx[j] - mn[j] > spread:
			spread = mx[j] - mn[j]
			ch = j
	var score := 0.0
	if keys.size() >= 2 and spread > 0:
		score = float(spread) * float(pop)
	return {"keys": keys, "ch": ch, "score": score}


func _nearest(key: int) -> int:
	var r := (((key >> 10) & 31) * 255) / 31
	var g := (((key >> 5) & 31) * 255) / 31
	var b := ((key & 31) * 255) / 31
	var best := 1
	var best_d := 1 << 30
	for i in range(1, _pal_n):
		var dr := _pal_r[i] - r
		var dg := _pal_g[i] - g
		var db := _pal_b[i] - b
		var d := dr * dr + dg * dg + db * db
		if d < best_d:
			best_d = d
			best = i
	return best


func _indices(img: Image) -> PackedByteArray:
	var data := img.get_data()
	var px := img.get_width() * img.get_height()
	var idx := PackedByteArray()
	idx.resize(px)
	for i in range(px):
		var p := i * 4
		if data[p + 3] < 128:
			idx[i] = 0
			continue
		var key := ((data[p] >> 3) << 10) | ((data[p + 1] >> 3) << 5) | (data[p + 2] >> 3)
		var m: int = _map.get(key, -1)
		if m < 0:
			m = _nearest(key)
			_map[key] = m
		idx[i] = m
	return idx


# --- LZW --------------------------------------------------------------------------------------

func _emit(code: int, size: int) -> void:
	_bits |= code << _nbits
	_nbits += size
	while _nbits >= 8:
		_lz.append(_bits & 0xFF)
		_bits >>= 8
		_nbits -= 8


func _lzw(indices: PackedByteArray, min_code: int) -> PackedByteArray:
	_lz = PackedByteArray()
	_bits = 0
	_nbits = 0
	var clear := 1 << min_code
	var eoi := clear + 1
	var code_size := min_code + 1
	var next_code := eoi + 1
	var dict := {}
	_emit(clear, code_size)
	var prefix := int(indices[0])
	for i in range(1, indices.size()):
		var c := int(indices[i])
		var key := (prefix << 8) | c
		if dict.has(key):
			prefix = dict[key]
			continue
		_emit(prefix, code_size)
		dict[key] = next_code
		next_code += 1
		if next_code - 1 == (1 << code_size):
			code_size += 1
		if next_code >= 4094:
			_emit(clear, code_size)
			dict.clear()
			code_size = min_code + 1
			next_code = eoi + 1
		prefix = c
	_emit(prefix, code_size)
	_emit(eoi, code_size)
	if _nbits > 0:
		_lz.append(_bits & 0xFF)
		_bits = 0
		_nbits = 0
	return _lz
