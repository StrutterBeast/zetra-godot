@tool
extends RefCounted
## Layered exports for PhotoCraft: Photoshop (.psd), Krita (.kra) and OpenRaster (.ora, which Krita,
## GIMP and MyPaint open). All three keep the layers, names, opacity, visibility and blend mode.
##
## layers: Array of Dictionary, bottom layer first:
##   {"name": String, "img": Image (RGBA8, canvas size), "opacity": 0..1, "visible": bool,
##    "blend": PhotoCraft blend id, "x": int, "y": int}      x, y = where the layer sits (timeline Position)
## merged: the flattened picture (RGBA8, canvas size).

const TILE := 64

const PSD_BLEND := {
	"normal": "norm", "darken": "dark", "multiply": "mul ", "color_burn": "idiv", "linear_burn": "lbrn",
	"darker_color": "dkCl", "lighten": "lite", "screen": "scrn", "color_dodge": "div ", "add": "lddg",
	"lighter_color": "lgCl", "overlay": "over", "soft_light": "sLit", "hard_light": "hLit",
	"vivid_light": "vLit", "linear_light": "lLit", "pin_light": "pLit", "hard_mix": "hMix",
	"difference": "diff", "exclusion": "smud", "subtract": "fsub", "divide": "fdiv",
	"hue": "hue ", "saturation": "sat ", "color": "colr", "luminosity": "lum ",
}

const KRA_BLEND := {
	"normal": "normal", "darken": "darken", "multiply": "multiply", "color_burn": "burn", "linear_burn": "linear_burn",
	"lighten": "lighten", "screen": "screen", "color_dodge": "dodge", "add": "add", "overlay": "overlay",
	"soft_light": "soft_light_ps", "hard_light": "hard_light", "vivid_light": "vivid_light",
	"linear_light": "linear_light", "pin_light": "pin_light", "difference": "diff", "exclusion": "exclusion",
	"subtract": "subtract", "divide": "divide", "hue": "hue", "saturation": "saturation", "color": "color",
	"luminosity": "luminize",
}

const ORA_BLEND := {
	"normal": "svg:src-over", "darken": "svg:darken", "multiply": "svg:multiply", "color_burn": "svg:color-burn",
	"lighten": "svg:lighten", "screen": "svg:screen", "color_dodge": "svg:color-dodge", "add": "svg:plus",
	"overlay": "svg:overlay", "soft_light": "svg:soft-light", "hard_light": "svg:hard-light",
	"difference": "svg:difference", "exclusion": "svg:exclusion", "hue": "svg:hue",
	"saturation": "svg:saturation", "color": "svg:color", "luminosity": "svg:luminosity",
}


# --- PSD --------------------------------------------------------------------------------------

static func write_psd(path: String, layers: Array, merged: Image) -> int:
	var w := merged.get_width()
	var h := merged.get_height()
	var b := StreamPeerBuffer.new()
	b.big_endian = true
	b.put_data("8BPS".to_ascii_buffer())
	b.put_u16(1)
	b.put_data(PackedByteArray([0, 0, 0, 0, 0, 0]))
	b.put_u16(4)               # channels: R, G, B and the transparency of the merged picture
	b.put_u32(h)
	b.put_u32(w)
	b.put_u16(8)               # bits per channel
	b.put_u16(3)               # colour mode: RGB
	b.put_u32(0)               # colour mode data
	b.put_u32(0)               # image resources

	var info := StreamPeerBuffer.new()
	info.big_endian = true
	info.put_16(-layers.size())   # negative: the first alpha channel is the merged picture's transparency
	var planes: Array = []
	for l in layers:
		planes.append(_planes(l["img"] as Image))
	for i in range(layers.size()):
		var l: Dictionary = layers[i]
		var img: Image = l["img"]
		var lw := img.get_width()
		var lh := img.get_height()
		var left := int(l.get("x", 0))
		var top := int(l.get("y", 0))
		info.put_32(top)
		info.put_32(left)
		info.put_32(top + lh)
		info.put_32(left + lw)
		info.put_u16(4)
		for ch in [0, 1, 2, -1]:
			info.put_16(ch)
			info.put_u32(2 + lw * lh)
		info.put_data("8BIM".to_ascii_buffer())
		info.put_data(String(PSD_BLEND.get(String(l["blend"]), "norm")).to_ascii_buffer())
		info.put_u8(clampi(int(round(float(l["opacity"]) * 255.0)), 0, 255))
		info.put_u8(0)
		info.put_u8(0 if bool(l["visible"]) else 2)
		info.put_u8(0)
		var extra := StreamPeerBuffer.new()
		extra.big_endian = true
		extra.put_u32(0)           # layer mask data
		extra.put_u32(0)           # blending ranges
		var nm := String(l["name"])
		var ascii := PackedByteArray()
		for k in range(mini(nm.length(), 255)):
			var code := nm.unicode_at(k)
			ascii.append(code if code >= 32 and code < 127 else 63)
		var pas := PackedByteArray([ascii.size()])
		pas.append_array(ascii)
		while pas.size() % 4 != 0:
			pas.append(0)
		extra.put_data(pas)
		var u16 := nm.to_utf16_buffer()      # little endian; Photoshop wants big endian
		var ub := PackedByteArray()
		var k2 := 0
		while k2 + 1 < u16.size():
			ub.append(u16[k2 + 1])
			ub.append(u16[k2])
			k2 += 2
		var luni := StreamPeerBuffer.new()
		luni.big_endian = true
		luni.put_u32(ub.size() / 2)
		luni.put_data(ub)
		var lb := luni.data_array
		if lb.size() % 2 != 0:
			lb.append(0)
		extra.put_data("8BIM".to_ascii_buffer())
		extra.put_data("luni".to_ascii_buffer())
		extra.put_u32(lb.size())
		extra.put_data(lb)
		info.put_u32(extra.data_array.size())
		info.put_data(extra.data_array)
	for i in range(layers.size()):
		for pl in (planes[i] as Array):
			info.put_u16(0)                  # raw, no compression
			info.put_data(pl as PackedByteArray)
	var ib := info.data_array
	if ib.size() % 2 != 0:
		ib.append(0)
	var lm := StreamPeerBuffer.new()
	lm.big_endian = true
	lm.put_u32(ib.size())
	lm.put_data(ib)
	lm.put_u32(0)                            # global layer mask info
	b.put_u32(lm.data_array.size())
	b.put_data(lm.data_array)

	b.put_u16(0)                             # merged image, raw
	var mp := _planes(merged)
	for pl in [mp[0], mp[1], mp[2], mp[3]]:
		b.put_data(pl as PackedByteArray)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_buffer(b.data_array)
	f.close()
	return OK


## One byte array per channel, in R, G, B, A order.
static func _planes(img: Image) -> Array:
	var data := img.get_data()
	var n := img.get_width() * img.get_height()
	var r := PackedByteArray()
	var g := PackedByteArray()
	var bl := PackedByteArray()
	var a := PackedByteArray()
	r.resize(n)
	g.resize(n)
	bl.resize(n)
	a.resize(n)
	for i in range(n):
		var p := i * 4
		r[i] = data[p]
		g[i] = data[p + 1]
		bl[i] = data[p + 2]
		a[i] = data[p + 3]
	return [r, g, bl, a]


# --- Krita (.kra) -----------------------------------------------------------------------------

static func write_kra(path: String, doc_name: String, layers: Array, merged: Image) -> int:
	var w := merged.get_width()
	var h := merged.get_height()
	var nm := _safe_name(doc_name)
	var zp := ZIPPacker.new()
	var err := zp.open(path)
	if err != OK:
		return err
	_zip_text(zp, "mimetype", "application/x-krita", true)
	var xml := '<?xml version="1.0" encoding="UTF-8"?>\n'
	xml += "<!DOCTYPE DOC PUBLIC '-//KDE//DTD krita 2.0//EN' 'http://www.calligra.org/DTD/krita-2.0.dtd'>\n"
	xml += '<DOC xmlns="http://www.calligra.org/DTD/krita" kritaVersion="5.2.0" editor="Krita" syntaxVersion="2.0">\n'
	xml += ' <IMAGE width="%d" height="%d" name="%s" mime="application/x-kra" colorspacename="RGBA" profile="sRGB-elle-V2-srgbtrc.icc" x-res="100" y-res="100" description="">\n  <layers>\n' % [w, h, nm]
	# Krita lists the top layer first.
	for i in range(layers.size() - 1, -1, -1):
		var l: Dictionary = layers[i]
		var file := "layer%d" % (i + 2)
		xml += '   <layer name="%s" nodetype="paintlayer" filename="%s" visible="%d" locked="0" opacity="%d" compositeop="%s" colorspacename="RGBA" channelflags="" x="0" y="0" collapsed="0" colorlabel="0" intimeline="0" onionskin="0" uuid="{%s}"/>\n' % [
			_xml(String(l["name"])), file, 1 if bool(l["visible"]) else 0,
			clampi(int(round(float(l["opacity"]) * 255.0)), 0, 255),
			String(KRA_BLEND.get(String(l["blend"]), "normal")), _uuid(i)]
		_zip_bytes(zp, "%s/layers/%s" % [nm, file], _kra_tiles(l["img"] as Image, int(l.get("x", 0)), int(l.get("y", 0))))
		_zip_bytes(zp, "%s/layers/%s.defaultpixel" % [nm, file], PackedByteArray([0, 0, 0, 0]))
	xml += "  </layers>\n </IMAGE>\n</DOC>\n"
	_zip_text(zp, "maindoc.xml", xml)
	_zip_text(zp, "documentinfo.xml", '<?xml version="1.0" encoding="UTF-8"?>\n<document-info xmlns="http://www.calligra.org/DTD/document-info">\n <about>\n  <title>%s</title>\n  <generator>PhotoCraft (Zetra Blue)</generator>\n </about>\n</document-info>\n' % _xml(doc_name))
	_zip_bytes(zp, "mergedimage.png", merged.save_png_to_buffer())
	_zip_bytes(zp, "preview.png", _thumb(merged, 256).save_png_to_buffer())
	zp.close()
	return OK


## Krita's own layer format: 64x64 tiles, each stored with its colour channels one after the other (B, G, R, A).
static func _kra_tiles(img: Image, ox: int, oy: int) -> PackedByteArray:
	var w := img.get_width()
	var h := img.get_height()
	var data := img.get_data()
	var tx0 := _floor_div(ox, TILE)
	var ty0 := _floor_div(oy, TILE)
	var tx1 := _floor_div(ox + w - 1, TILE)
	var ty1 := _floor_div(oy + h - 1, TILE)
	var body := PackedByteArray()
	var count := 0
	var n := TILE * TILE
	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			var bl := PackedByteArray()
			var gr := PackedByteArray()
			var rd := PackedByteArray()
			var al := PackedByteArray()
			bl.resize(n)
			gr.resize(n)
			rd.resize(n)
			al.resize(n)
			var any := false
			for j in range(TILE):
				var sy := ty * TILE + j - oy
				if sy < 0 or sy >= h:
					continue
				for i in range(TILE):
					var sx := tx * TILE + i - ox
					if sx < 0 or sx >= w:
						continue
					var p := (sy * w + sx) * 4
					var a := data[p + 3]
					if a == 0:
						continue
					any = true
					var k := j * TILE + i
					rd[k] = data[p]
					gr[k] = data[p + 1]
					bl[k] = data[p + 2]
					al[k] = a
			if not any:
				continue
			count += 1
			body.append_array(("%d,%d,LZF,%d\n" % [tx * TILE, ty * TILE, n * 4 + 1]).to_ascii_buffer())
			body.append(0)                   # this tile is stored uncompressed
			body.append_array(bl)
			body.append_array(gr)
			body.append_array(rd)
			body.append_array(al)
	var head := ("VERSION 2\nTILEWIDTH %d\nTILEHEIGHT %d\nPIXELSIZE 4\nDATA %d\n" % [TILE, TILE, count]).to_ascii_buffer()
	head.append_array(body)
	return head


# --- OpenRaster (.ora) ------------------------------------------------------------------------

static func write_ora(path: String, layers: Array, merged: Image) -> int:
	var zp := ZIPPacker.new()
	var err := zp.open(path)
	if err != OK:
		return err
	_zip_text(zp, "mimetype", "image/openraster", true)
	var xml := "<?xml version='1.0' encoding='UTF-8'?>\n"
	xml += '<image version="0.0.3" w="%d" h="%d">\n <stack>\n' % [merged.get_width(), merged.get_height()]
	for i in range(layers.size() - 1, -1, -1):     # the first layer in the list is the top one
		var l: Dictionary = layers[i]
		var src := "data/layer%d.png" % i
		xml += '  <layer name="%s" src="%s" x="%d" y="%d" opacity="%.4f" visibility="%s" composite-op="%s"/>\n' % [
			_xml(String(l["name"])), src, int(l.get("x", 0)), int(l.get("y", 0)), float(l["opacity"]),
			"visible" if bool(l["visible"]) else "hidden", String(ORA_BLEND.get(String(l["blend"]), "svg:src-over"))]
		_zip_bytes(zp, src, (l["img"] as Image).save_png_to_buffer())
	xml += " </stack>\n</image>\n"
	_zip_text(zp, "stack.xml", xml)
	_zip_bytes(zp, "mergedimage.png", merged.save_png_to_buffer())
	_zip_bytes(zp, "Thumbnails/thumbnail.png", _thumb(merged, 256).save_png_to_buffer())
	zp.close()
	return OK


# --- helpers ----------------------------------------------------------------------------------

static func _zip_bytes(zp: ZIPPacker, name: String, bytes: PackedByteArray, stored: bool = false) -> void:
	if stored and "compression_level" in zp:
		zp.set("compression_level", 0)
	zp.start_file(name)
	zp.write_file(bytes)
	zp.close_file()
	if stored and "compression_level" in zp:
		zp.set("compression_level", -1)


static func _zip_text(zp: ZIPPacker, name: String, text: String, stored: bool = false) -> void:
	_zip_bytes(zp, name, text.to_utf8_buffer(), stored)


static func _thumb(img: Image, m: int) -> Image:
	var t := img.duplicate() as Image
	var big := maxi(t.get_width(), t.get_height())
	if big > m:
		var k := float(m) / float(big)
		t.resize(maxi(1, int(round(float(t.get_width()) * k))), maxi(1, int(round(float(t.get_height()) * k))), Image.INTERPOLATE_LANCZOS)
	return t


static func _floor_div(a: int, b: int) -> int:
	return int(floor(float(a) / float(b)))


static func _xml(s: String) -> String:
	return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


static func _safe_name(s: String) -> String:
	var out := ""
	for i in range(s.length()):
		var c := s.substr(i, 1)
		out += c if (c.unicode_at(0) < 127 and (c == "_" or c == "-" or c.is_valid_identifier() or c.is_valid_int())) else "_"
	return out if out != "" else "image"


static func _uuid(i: int) -> String:
	return "%08x-0000-4000-8000-%012x" % [0x5a000000 + i, 0x7a3e00000000 + i]
