@tool
extends RefCounted
## Reads Photoshop style libraries (.asl, the "Styles" file Photoshop saves from its Styles panel and
## Preset Manager) and turns each style into PhotoCraft custom effects (see photocraft_texteffects.gd).
##
## Written from Adobe's documented layout of the format: "8BSL" header, an embedded-patterns section (skipped),
## then each style as two serialized Action Descriptors (name and id, then the layer effects).
## Supported effects: Drop Shadow, Inner Shadow, Outer Glow, Inner Glow, Bevel and Emboss, Satin,
## Color Overlay, Gradient Overlay, Stroke. Pattern effects and contours are not supported and are left out.
##
##   var r := Asl.read(path)
##   r["ok"], r["styles"] = [{"name": String, "parts": Array}, ...], r["note"]

const Effects := preload("res://addons/zetra_blue/photocraft/photocraft_texteffects.gd")

const BLEND_IDS := {
	"Nrml": "normal", "Mltp": "multiply", "Scrn": "screen", "Ovrl": "overlay", "Drkn": "darken", "Lghn": "lighten",
	"CDdg": "color_dodge", "CBrn": "color_burn", "linearDodge": "linear_dodge", "linearBurn": "linear_burn",
	"SftL": "soft_light", "HrdL": "hard_light", "Dfrn": "difference", "Xclu": "exclusion",
}


static func read(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() < 16:
		return {"ok": false, "msg": "Could not read %s." % path.get_file()}
	var s := StreamPeerBuffer.new()
	s.big_endian = true
	s.data_array = bytes
	var start := 0
	if bytes.slice(0, 4).get_string_from_ascii() != "8BSL":
		if bytes.slice(2, 6).get_string_from_ascii() == "8BSL":
			start = 2
		else:
			return {"ok": false, "msg": "%s is not a Photoshop styles (.asl) file." % path.get_file()}
	s.seek(start + 4)
	s.get_u16()                                   # patterns sub-version
	var plen := s.get_u32()
	s.seek(s.get_position() + plen)               # embedded patterns: not used
	if s.get_position() + 4 > bytes.size():
		return {"ok": false, "msg": "%s has no styles." % path.get_file()}
	var count := s.get_u32()
	var styles: Array = []
	var skipped := 0
	for i in range(mini(count, 5000)):
		if s.get_position() + 8 > bytes.size():
			break
		var rec := _style(s, bytes)
		if rec.is_empty():
			skipped += 1
			if not _resync(s, bytes):
				break
			continue
		var parts := _parts(rec["info"] as Dictionary)
		if parts.is_empty():
			skipped += 1
		else:
			styles.append({"name": String(rec["name"]), "parts": parts})
	if styles.is_empty():
		return {"ok": false, "msg": "No styles with supported effects were found in %s." % path.get_file()}
	var note := "Read %d style%s from %s." % [styles.size(), "" if styles.size() == 1 else "s", path.get_file()]
	if skipped > 0:
		note += "  %d had no supported effects or could not be read." % skipped
	return {"ok": true, "styles": styles, "note": note}


static func _u32(b: PackedByteArray, q: int) -> int:
	if q + 4 > b.size():
		return -1
	return (int(b[q]) << 24) | (int(b[q + 1]) << 16) | (int(b[q + 2]) << 8) | int(b[q + 3])


## True when a style record plausibly starts at q: the version 16 of a descriptor, or a length followed by it.
static func _looks_like_style(b: PackedByteArray, q: int) -> bool:
	var v := _u32(b, q)
	if v == 16:
		return true
	return v >= 16 and q + 4 + v <= b.size() + 3 and _u32(b, q + 4) == 16


## One style record: [optional length] then the identification and the information descriptors.
static func _style(s: StreamPeerBuffer, bytes: PackedByteArray) -> Dictionary:
	var total := bytes.size()
	var rec_start := s.get_position()
	for skip in range(4):                          # records may be padded to a multiple of 4
		if _looks_like_style(bytes, rec_start + skip):
			rec_start += skip
			break
	s.seek(rec_start)
	var first := s.get_u32()
	var rec_end := -1
	if first != 16:
		if s.get_u32() != 16:
			return {}
		rec_end = rec_start + 4 + first
	var st := {"err": false}
	var ident := _object(s, st)
	if st["err"]:
		return {}
	if s.get_u32() != 16:
		return {}
	var info := _object(s, st)
	if st["err"]:
		return {}
	if rec_end > s.get_position() and rec_end <= total:
		s.seek(rec_end)
	return {"name": String(ident.get("Nm  ", "Style")), "info": info}


## After a bad record, looks for the next place that starts like a style (a length then the version 16).
static func _resync(s: StreamPeerBuffer, bytes: PackedByteArray) -> bool:
	var p := s.get_position()
	for off in range(0, 4096):
		var q := p + off
		if q + 8 > bytes.size():
			return false
		var v := (int(bytes[q + 4]) << 24) | (int(bytes[q + 5]) << 16) | (int(bytes[q + 6]) << 8) | int(bytes[q + 7])
		if v == 16:
			s.seek(q)
			return true
	return false


# --- Action Descriptor reading ------------------------------------------------------------------

static func _uni(s: StreamPeerBuffer, st: Dictionary) -> String:
	var n := s.get_u32()
	if n > 100000 or s.get_position() + n * 2 > s.get_size():
		st["err"] = true
		return ""
	var raw: PackedByteArray = s.get_data(n * 2)[1]
	var le := PackedByteArray()
	var k := 0
	while k + 1 < raw.size():
		le.append(raw[k + 1])
		le.append(raw[k])
		k += 2
	var cut := le.size()
	while cut >= 2 and le[cut - 1] == 0 and le[cut - 2] == 0:
		cut -= 2
	return le.slice(0, cut).get_string_from_utf16()


static func _id(s: StreamPeerBuffer, st: Dictionary) -> String:
	var n := s.get_u32()
	if n == 0:
		n = 4
	if n > 1000 or s.get_position() + n > s.get_size():
		st["err"] = true
		return ""
	return (s.get_data(n)[1] as PackedByteArray).get_string_from_ascii()


static func _object(s: StreamPeerBuffer, st: Dictionary) -> Dictionary:
	_uni(s, st)                                   # class name
	var cls := _id(s, st)
	var n := s.get_u32()
	var d := {"_class": cls}
	if n > 5000:
		st["err"] = true
		return d
	for i in range(n):
		if st["err"]:
			break
		var key := _id(s, st)
		d[key] = _item(s, st)
	return d


static func _item(s: StreamPeerBuffer, st: Dictionary) -> Variant:
	if s.get_position() + 4 > s.get_size():
		st["err"] = true
		return null
	var t := s.get_string(4)
	match t:
		"bool":
			return s.get_u8() != 0
		"long":
			return s.get_32()
		"comp":
			return s.get_64()
		"doub":
			return s.get_double()
		"UntF":
			s.get_string(4)
			return s.get_double()
		"TEXT":
			return _uni(s, st)
		"enum":
			_id(s, st)
			return _id(s, st)
		"Objc", "GlbO":
			return _object(s, st)
		"VlLs":
			var n := s.get_u32()
			var arr: Array = []
			if n > 100000:
				st["err"] = true
				return arr
			for i in range(n):
				if st["err"]:
					break
				arr.append(_item(s, st))
			return arr
		"type", "GlbC":
			_uni(s, st)
			_id(s, st)
			return ""
		"tdta", "alis", "Pth ":
			var ln := s.get_u32()
			if s.get_position() + ln > s.get_size():
				st["err"] = true
				return null
			s.seek(s.get_position() + ln)
			return null
		"obj ":
			var cnt := s.get_u32()
			for i in range(cnt):
				var form := s.get_string(4)
				_uni(s, st)
				_id(s, st)
				match form:
					"Enmr":
						_id(s, st)
						_id(s, st)
					"Idnt", "indx", "rele":
						s.get_u32()
					"name":
						_uni(s, st)
					"prop":
						_id(s, st)
					"Clss":
						pass
					_:
						st["err"] = true
			return null
	st["err"] = true
	return null


# --- descriptor to PhotoCraft parts -------------------------------------------------------------

static func _color(o: Variant) -> Color:
	if not (o is Dictionary):
		return Color.BLACK
	var d: Dictionary = o
	match String(d.get("_class", "")):
		"RGBC":
			return Color(float(d.get("Rd  ", 0.0)) / 255.0, float(d.get("Grn ", 0.0)) / 255.0, float(d.get("Bl  ", 0.0)) / 255.0)
		"HSBC":
			return Color.from_hsv(float(d.get("H   ", 0.0)) / 360.0, float(d.get("Strt", 0.0)) / 100.0, float(d.get("Brgh", 0.0)) / 100.0)
		"CMYC":
			var k := 1.0 - float(d.get("Blck", 0.0)) / 100.0
			return Color((1.0 - float(d.get("Cyn ", 0.0)) / 100.0) * k, (1.0 - float(d.get("Mgnt", 0.0)) / 100.0) * k, (1.0 - float(d.get("Ylw ", 0.0)) / 100.0) * k)
		"Grsc":
			var g := 1.0 - float(d.get("Gry ", 0.0)) / 100.0
			return Color(g, g, g)
		"LbCl":
			var l := float(d.get("Lmnc", 0.0)) / 100.0
			return Color(l, l, l)
	return Color.BLACK


static func _blend(v: Variant, fallback: String) -> String:
	return String(BLEND_IDS.get(String(v).strip_edges(), fallback))


static func _num(d: Dictionary, key: String, fallback: float) -> float:
	return float(d[key]) if d.has(key) and (d[key] is float or d[key] is int) else fallback


## A gradient object as [[position 0..1, colour], ...], at least two stops.
static func _stops(g: Variant) -> Array:
	var out: Array = []
	if g is Dictionary and (g as Dictionary).get("Clrs") is Array:
		for st in ((g as Dictionary)["Clrs"] as Array):
			if st is Dictionary:
				var sd: Dictionary = st
				var c := _color(sd.get("Clr ")) if String(sd.get("Type", "UsrS")).strip_edges() == "UsrS" else (Color.WHITE if String(sd.get("Type", "")).strip_edges() == "BckC" else Color.BLACK)
				out.append([clampf(_num(sd, "Lctn", 0.0) / 4096.0, 0.0, 1.0), c])
	if out.size() < 2:
		return [[0.0, Color.BLACK], [1.0, Color.WHITE]]
	out.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	return out


static func _first_color(o: Dictionary) -> Color:
	if o.has("Clr "):
		return _color(o["Clr "])
	if o.has("Grad"):
		return (_stops(o["Grad"])[0][1]) as Color
	return Color.BLACK


static func _parts(info: Dictionary) -> Array:
	var parts: Array = []
	var fx: Variant = info.get("Lefx")
	if not (fx is Dictionary):
		return parts
	var l: Dictionary = fx
	if l.has("masterFXSwitch") and l["masterFXSwitch"] == false:
		return parts
	for key in ["DrSh", "OrGl", "SoFi", "GrFl", "ChFX", "IrGl", "IrSh", "ebbl", "FrFX"]:
		var o: Variant = l.get(key)
		if not (o is Dictionary):
			continue
		var d: Dictionary = o
		if d.has("enab") and d["enab"] == false:
			continue
		var part := {}
		match key:
			"DrSh":
				part = Effects.new_part("dshadow")
				_fill(part, {"blend": _blend(d.get("Md  "), "multiply"), "color": _first_color(d), "opacity": _num(d, "Opct", 75.0),
					"angle": _num(d, "lagl", 120.0), "distance": _num(d, "Dstn", 5.0), "spread": _num(d, "Ckmt", 0.0), "size": _num(d, "blur", 5.0)})
			"IrSh":
				part = Effects.new_part("ishadow")
				_fill(part, {"blend": _blend(d.get("Md  "), "multiply"), "color": _first_color(d), "opacity": _num(d, "Opct", 75.0),
					"angle": _num(d, "lagl", 120.0), "distance": _num(d, "Dstn", 5.0), "spread": _num(d, "Ckmt", 0.0), "size": _num(d, "blur", 5.0)})
			"OrGl":
				part = Effects.new_part("oglow")
				_fill(part, {"blend": _blend(d.get("Md  "), "screen"), "color": _first_color(d), "opacity": _num(d, "Opct", 75.0),
					"spread": _num(d, "Ckmt", 0.0), "size": _num(d, "blur", 5.0)})
			"IrGl":
				part = Effects.new_part("iglow")
				_fill(part, {"blend": _blend(d.get("Md  "), "screen"), "color": _first_color(d), "opacity": _num(d, "Opct", 75.0),
					"source": "center" if String(d.get("glwS", "SrcE")).strip_edges() == "SrcC" else "edge",
					"spread": _num(d, "Ckmt", 0.0), "size": _num(d, "blur", 5.0)})
			"ebbl":
				var style := "inner"
				match String(d.get("bvlS", "InrB")).strip_edges():
					"OtrB":
						style = "outer"
					"Embs", "strokeEmboss":
						style = "emboss"
					"PlEb":
						style = "pillow"
				part = Effects.new_part("bevel")
				_fill(part, {"style": style, "direction": "down" if String(d.get("bvlD", "In")).strip_edges() == "Out" else "up",
					"depth": _num(d, "srgR", 100.0), "size": _num(d, "blur", 5.0), "soften": _num(d, "Sftn", 0.0),
					"angle": _num(d, "lagl", 120.0), "altitude": _num(d, "Lald", 30.0),
					"hi_color": _color(d.get("hglC")) if d.has("hglC") else Color.WHITE, "hi_opacity": _num(d, "hglO", 75.0),
					"sh_color": _color(d.get("sdwC")) if d.has("sdwC") else Color.BLACK, "sh_opacity": _num(d, "sdwO", 75.0)})
			"ChFX":
				part = Effects.new_part("satin")
				_fill(part, {"blend": _blend(d.get("Md  "), "multiply"), "color": _first_color(d), "opacity": _num(d, "Opct", 50.0),
					"angle": _num(d, "lagl", 19.0), "distance": _num(d, "Dstn", 11.0), "size": _num(d, "blur", 14.0),
					"invert": bool(d.get("Invr", true))})
			"SoFi":
				part = Effects.new_part("coloroverlay")
				_fill(part, {"blend": _blend(d.get("Md  "), "normal"), "color": _first_color(d), "opacity": _num(d, "Opct", 100.0)})
			"GrFl":
				var gs := "linear"
				match String(d.get("Type", "Lnr")).strip_edges():
					"Rdl":
						gs = "radial"
					"Angl":
						gs = "angle"
					"Rflc":
						gs = "reflected"
					"Dmnd":
						gs = "diamond"
				part = Effects.new_part("gradoverlay")
				_fill(part, {"blend": _blend(d.get("Md  "), "normal"), "opacity": _num(d, "Opct", 100.0), "style": gs,
					"angle": _num(d, "Angl", 90.0), "scale": clampf(_num(d, "Scl ", 100.0), 10.0, 150.0), "reverse": bool(d.get("Rvrs", false))})
				(part["p"] as Dictionary)["stops"] = _stops(d.get("Grad"))
			"FrFX":
				var pos := "outside"
				match String(d.get("Styl", "OutF")).strip_edges():
					"InsF":
						pos = "inside"
					"CtrF":
						pos = "center"
				part = Effects.new_part("stroke")
				_fill(part, {"position": pos, "blend": _blend(d.get("Md  "), "normal"), "color": _first_color(d),
					"opacity": _num(d, "Opct", 100.0), "size": _num(d, "Sz  ", 3.0)})
		if not part.is_empty():
			parts.append(part)
	return parts


## Sets values on a part, clamped to the slider ranges so odd values cannot break the sliders.
static func _fill(part: Dictionary, values: Dictionary) -> void:
	var p: Dictionary = part["p"]
	var ranges := {}
	for e in (Effects.SCHEMA[part["type"]] as Array):
		var en: Array = e
		if String(en[2]) == "slider":
			ranges[String(en[0])] = [float(en[3]), float(en[4])]
	for k in values:
		var v: Variant = values[k]
		if ranges.has(k):
			p[k] = clampf(float(v), float((ranges[k] as Array)[0]), float((ranges[k] as Array)[1]))
		else:
			p[k] = v
