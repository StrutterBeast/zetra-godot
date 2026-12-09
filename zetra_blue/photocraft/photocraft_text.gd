@tool
extends RefCounted
## Text for PhotoCraft: draws a string with a Godot font into an image (through a one-shot SubViewport),
## which the editor places on a new layer. `render` waits for frames, so call it with `await`.


class TextCanvas extends Control:
	var lines := PackedStringArray()
	var font: Font
	var font_size := 32
	var color := Color.WHITE
	var line_h := 0.0
	var ascent := 0.0
	var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
	var block_w := 0.0            # width of the widest line: the block that centre, right and justify work inside
	var justify := false
	var underline := false

	func _draw() -> void:
		var last := lines.size() - 1
		for i in lines.size():
			var line := lines[i]
			var y := 2.0 + ascent + float(i) * line_h
			var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var x := 2.0
			var spread := false
			if justify and i < last:
				var words := line.split(" ", false)
				if words.size() > 1:
					# Justified: the words are spread so the line fills the block.
					var total := 0.0
					for wd in words:
						total += font.get_string_size(wd, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
					var gap := (block_w - total) / float(words.size() - 1)
					var cx := 2.0
					for wd in words:
						draw_string(font, Vector2(cx, y), wd, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
						cx += font.get_string_size(wd, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + gap
					spread = true
					w = block_w
			if not spread:
				if align == HORIZONTAL_ALIGNMENT_CENTER:
					x = 2.0 + (block_w - w) * 0.5
				elif align == HORIZONTAL_ALIGNMENT_RIGHT:
					x = 2.0 + block_w - w
				draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
			if underline and line.strip_edges() != "":
				var uy := y + float(font_size) * 0.12
				draw_line(Vector2(x, uy), Vector2(x + w, uy), color, maxf(1.0, float(font_size) / 16.0))


## opts (all optional): "line_mul" line height factor (1 = the font's own), "letter" extra pixels between
## letters, "justify" (spread every line but the last across the widest line), "underline".
static func render(host: Node, text: String, font: Font, size: int, color: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, opts: Dictionary = {}) -> Image:
	var lines := text.split("\n")
	var f: Font = font
	var letter := float(opts.get("letter", 0.0))
	if absf(letter) >= 0.5:
		var fv := FontVariation.new()
		fv.base_font = font
		fv.spacing_glyph = int(round(letter))
		f = fv
	var line_h := f.get_height(size) * maxf(0.2, float(opts.get("line_mul", 1.0)))
	var maxw := 1.0
	for l in lines:
		maxw = maxf(maxw, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var iw := clampi(int(ceil(maxw)) + 4, 1, 8192)
	var ih := clampi(int(ceil(line_h * float(lines.size()))) + 4, 1, 8192)
	var vp := SubViewport.new()
	vp.size = Vector2i(iw, ih)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var canvas := TextCanvas.new()
	canvas.lines = lines
	canvas.font = f
	canvas.font_size = size
	canvas.color = color
	canvas.line_h = line_h
	canvas.ascent = f.get_ascent(size)
	canvas.align = align
	canvas.block_w = maxw
	canvas.justify = bool(opts.get("justify", false))
	canvas.underline = bool(opts.get("underline", false))
	canvas.size = Vector2(iw, ih)
	vp.add_child(canvas)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.convert(Image.FORMAT_RGBA8)
	# One flat colour: set every visible pixel to it so edges carry no dark fringe.
	var data := img.get_data()
	var r := int(roundf(color.r * 255.0))
	var g := int(roundf(color.g * 255.0))
	var b := int(roundf(color.b * 255.0))
	for i in range(0, data.size(), 4):
		if data[i + 3] > 0:
			data[i] = r
			data[i + 1] = g
			data[i + 2] = b
	img.set_data(iw, ih, false, Image.FORMAT_RGBA8, data)
	return img
