@tool
extends RefCounted
## Builds the "Open Demo Project" content with no outside files: two generated pictures and a short tone are
## written to user://filmcraft_demo, then a small sequence (pictures, a colour matte, titles, audio) is laid out.

const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const Media := preload("res://addons/zetra_blue/filmcraft/fc_media.gd")

const DIR := "user://filmcraft_demo"


static func _make_picture(path: String, c0: Color, c1: Color, seed_: int) -> void:
	var w := 640
	var h := 360
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	for y in h:
		var t := float(y) / float(h)
		var row := c0.lerp(c1, t)
		for x in w:
			img.set_pixel(x, y, row.lerp(row.lightened(0.15), float(x) / float(w) * 0.6))
	for i in 9:
		var cx := rng.randi_range(40, w - 40)
		var cy := rng.randi_range(30, h - 30)
		var r := rng.randi_range(20, 70)
		var col := Color.from_hsv(rng.randf(), 0.45, 1.0, 0.35)
		for y in range(maxi(0, cy - r), mini(h, cy + r)):
			for x in range(maxi(0, cx - r), mini(w, cx + r)):
				if (x - cx) * (x - cx) + (y - cy) * (y - cy) < r * r:
					img.set_pixel(x, y, (img.get_pixel(x, y) as Color).lerp(col, col.a))
	img.save_png(Media.abs_path(path))


static func _make_tone(path: String, seconds: float) -> void:
	var rate := 44100
	var n := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(n * 4)
	var notes := [220.0, 261.63, 329.63, 392.0, 329.63, 261.63, 293.66, 349.23]
	for i in n:
		var t := float(i) / rate
		var nt := int(t * 2.0) % notes.size()
		var local := fmod(t * 2.0, 1.0)
		var env := minf(1.0, local * 30.0) * (1.0 - local * 0.6)
		var f: float = notes[nt]
		var v := sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.0 * t) * 0.15
		var s := int(clampf(v * env * 0.5, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 4, s)
		data.encode_s16(i * 4 + 2, s)
	var st := AudioStreamWAV.new()
	st.format = AudioStreamWAV.FORMAT_16_BITS
	st.stereo = true
	st.mix_rate = rate
	st.data = data
	st.save_to_wav(Media.abs_path(path))


## Fills `doc` (assumed empty) and returns the new sequence.
static func build(doc: Doc, media: Media) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(Media.abs_path(DIR))
	var pa := DIR + "/sunrise.png"
	var pb := DIR + "/night.png"
	var pt := DIR + "/theme.wav"
	_make_picture(pa, Color("#ff9a4a"), Color("#4a2a6a"), 11)
	_make_picture(pb, Color("#0f2a55"), Color("#2f8ac8"), 29)
	_make_tone(pt, 12.0)
	var ids: Array = []
	for p in [pa, pb, pt]:
		var item := media.probe(String(p))
		ids.append(doc.add_media(item))
	var s := doc.new_sequence("Demo Sequence", 1280, 720, 30.0, 3, 3)
	doc.name = "Demo"
	# V1: picture, picture, matte
	var c1 := doc.make_clip(s, "image", "V1", 0.0, 4.0, int(ids[0]))
	c1["fade_in"] = 0.5
	var c2 := doc.make_clip(s, "image", "V1", 4.0, 4.0, int(ids[1]))
	c2["scale"] = 1.0
	var c3 := doc.make_clip(s, "matte", "V1", 8.0, 2.0)
	c3["name"] = "Color Matte"
	c3["color"] = "#2f6fe0"
	c3["fade_out"] = 1.0
	# V2: titles
	var t1 := doc.make_clip(s, "title", "V2", 0.5, 3.0)
	t1["name"] = "Title"
	t1["text"] = "FilmCraft"
	t1["size"] = 150
	t1["fade_in"] = 0.7
	t1["fade_out"] = 0.7
	var t2 := doc.make_clip(s, "title", "V2", 4.5, 3.0)
	t2["name"] = "Subtitle"
	t2["text"] = "Cut. Trim. Export."
	t2["size"] = 70
	t2["color"] = "#ffe9a8"
	t2["y"] = 230.0
	t2["fade_in"] = 0.5
	t2["fade_out"] = 0.5
	var t3 := doc.make_clip(s, "title", "V3", 8.2, 1.8)
	t3["name"] = "End"
	t3["text"] = "The end"
	t3["size"] = 96
	t3["fade_in"] = 0.4
	# A1: the tone
	var a1 := doc.make_clip(s, "audio", "A1", 0.0, 10.0, int(ids[2]))
	a1["fade_out"] = 1.5
	a1["volume"] = 0.8
	for c in [c1, c2, c3, t1, t2, t3, a1]:
		s["clips"].append(c)
	s["markers"].append({"t": 4.0, "name": "Scene 2"})
	return s
