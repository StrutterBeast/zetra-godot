@tool
extends Node
## PaintCraft document (original code): layers, painting images, undo, and compositing.
##
## Every layer owns up to five RGBA8 images, one per material channel:
##   0 base colour, 1 roughness, 2 metallic, 3 height, 4 emission.
## Scalar channels keep their value in the red/green/blue bytes and "how much was painted" in alpha.
## Each channel has a hidden SubViewport where the layers are stacked by the GPU (opacity and blend
## mode). The result is read back into ImageTextures that the 3D material uses. A sixth viewport turns
## the height result into a normal map.

signal composite_updated
signal textures_created
signal layers_changed

const CHANNELS := 5
const CH_NAMES: PackedStringArray = ["Base color", "Roughness", "Metallic", "Height", "Emission"]
const DEFAULTS: Array = [Color(0.8, 0.8, 0.8, 1.0), Color(0.5, 0.5, 0.5, 1.0), Color(0.0, 0.0, 0.0, 1.0), Color(0.5, 0.5, 0.5, 1.0), Color(0.0, 0.0, 0.0, 1.0)]
const BLEND_NAMES: PackedStringArray = ["Normal", "Add", "Subtract", "Multiply"]
const BLEND_MODES: Array = [CanvasItemMaterial.BLEND_MODE_MIX, CanvasItemMaterial.BLEND_MODE_ADD, CanvasItemMaterial.BLEND_MODE_SUB, CanvasItemMaterial.BLEND_MODE_MUL]
const MAX_UNDO := 16
const NORMAL_INDEX := 5

const NORMAL_SHADER := """shader_type canvas_item;
uniform sampler2D height_tex : filter_nearest;
uniform float strength = 8.0;
void fragment() {
	vec2 px = 1.0 / vec2(textureSize(height_tex, 0));
	float l = texture(height_tex, UV - vec2(px.x, 0.0)).r;
	float r = texture(height_tex, UV + vec2(px.x, 0.0)).r;
	float u = texture(height_tex, UV - vec2(0.0, px.y)).r;
	float d = texture(height_tex, UV + vec2(0.0, px.y)).r;
	vec3 n = normalize(vec3((l - r) * strength, (d - u) * strength, 1.0));
	COLOR = vec4(n * 0.5 + 0.5, 1.0);
}
"""


class Layer extends RefCounted:
	var name: String = "Layer"
	var visible: bool = true
	var opacity: float = 1.0
	var blend: int = 0
	var images: Array = [null, null, null, null, null]
	var textures: Array = [null, null, null, null, null]
	var rects: Array = [null, null, null, null, null]


var res: int = 1024
var layers: Array = []
## Last composited result per channel (0..4) and the normal map (5). Image or null.
var final_images: Array = [null, null, null, null, null, null]
## ImageTextures for the 3D material, same indexing as final_images.
var display: Array = [null, null, null, null, null, null]
var normal_strength: float = 8.0:
	set(v):
		normal_strength = v
		if _nrect != null:
			(_nrect.material as ShaderMaterial).set_shader_parameter("strength", v)
		_dirty[NORMAL_INDEX] = true

var _vps: Array = []
var _bgs: Array = []
var _nvp: SubViewport
var _nrect: ColorRect
var _dirty: Array = [false, false, false, false, false, false]
var _busy: bool = false
var _built: bool = false
var _cool: float = 0.0
var _undo: Array = []
var _redo: Array = []
var _stroke: Array = []


func _ready() -> void:
	_build()


## Creates the hidden compositing viewports (once; safe to call early).
func _build() -> void:
	if _built:
		return
	_built = true
	for ch in CHANNELS:
		var vp := _make_viewport()
		var bg := ColorRect.new()
		bg.color = DEFAULTS[ch]
		bg.size = Vector2(res, res)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vp.add_child(bg)
		add_child(vp)
		_vps.append(vp)
		_bgs.append(bg)
	_nvp = _make_viewport()
	_nrect = ColorRect.new()
	_nrect.size = Vector2(res, res)
	_nrect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = NORMAL_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("height_tex", (_vps[3] as SubViewport).get_texture())
	mat.set_shader_parameter("strength", normal_strength)
	_nrect.material = mat
	_nvp.add_child(_nrect)
	add_child(_nvp)
	mark_all_dirty()


func _make_viewport() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(res, res)
	vp.transparent_bg = false
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	return vp


# --- document -----------------------------------------------------------------------------------

func new_document(resolution: int) -> void:
	_build()
	for l in layers:
		_free_layer(l)
	layers.clear()
	res = resolution
	_apply_size()
	_clear_history()
	final_images = [null, null, null, null, null, null]
	display = [null, null, null, null, null, null]
	add_layer("Layer 1")
	mark_all_dirty()


func _apply_size() -> void:
	for i in _vps.size():
		(_vps[i] as SubViewport).size = Vector2i(res, res)
		(_bgs[i] as ColorRect).size = Vector2(res, res)
	if _nvp != null:
		_nvp.size = Vector2i(res, res)
		_nrect.size = Vector2(res, res)


func set_resolution(n: int) -> void:
	if n == res:
		return
	res = n
	_apply_size()
	for l in layers:
		var layer: Layer = l
		for ch in CHANNELS:
			var img: Image = layer.images[ch]
			if img == null:
				continue
			img.resize(n, n, Image.INTERPOLATE_BILINEAR)
			layer.textures[ch] = ImageTexture.create_from_image(img)
			var rect: TextureRect = layer.rects[ch]
			rect.texture = layer.textures[ch]
			rect.size = Vector2(n, n)
	final_images = [null, null, null, null, null, null]
	display = [null, null, null, null, null, null]
	_clear_history()
	mark_all_dirty()


# --- layers -------------------------------------------------------------------------------------

func add_layer(layer_name: String = "", at: int = -1) -> Layer:
	var l := Layer.new()
	l.name = layer_name if layer_name != "" else "Layer %d" % (layers.size() + 1)
	if at < 0 or at > layers.size():
		at = layers.size()
	layers.insert(at, l)
	_clear_history()
	layers_changed.emit()
	return l


func remove_layer(l: Layer) -> void:
	if layers.size() <= 1:
		return
	layers.erase(l)
	_free_layer(l)
	_clear_history()
	mark_all_dirty()
	layers_changed.emit()


func duplicate_layer(l: Layer) -> Layer:
	var nl := add_layer(l.name + " copy", layers.find(l) + 1)
	nl.visible = l.visible
	nl.opacity = l.opacity
	nl.blend = l.blend
	for ch in CHANNELS:
		if l.images[ch] != null:
			var img: Image = ensure_channel(nl, ch)
			img.copy_from(l.images[ch])
			touch(nl, ch)
	apply_layer(nl)
	return nl


## dir = +1 moves the layer up the stack, -1 down.
func move_layer(l: Layer, dir: int) -> void:
	var i: int = layers.find(l)
	var j: int = i + dir
	if i < 0 or j < 0 or j >= layers.size():
		return
	layers[i] = layers[j]
	layers[j] = l
	for ch in CHANNELS:
		_order_rects(ch)
	mark_all_dirty()
	layers_changed.emit()


func clear_channel(l: Layer, ch: int) -> void:
	if l.images[ch] == null:
		return
	begin_stroke(l, [ch])
	(l.images[ch] as Image).fill(Color(0, 0, 0, 0))
	touch(l, ch)
	end_stroke()


func _free_layer(l: Layer) -> void:
	for ch in CHANNELS:
		var rect: TextureRect = l.rects[ch]
		if rect != null and is_instance_valid(rect):
			rect.get_parent().remove_child(rect)
			rect.queue_free()


## Returns the layer's image for a channel, creating it (and its place in the composite) on first use.
func ensure_channel(l: Layer, ch: int, source: Image = null) -> Image:
	if l.images[ch] != null:
		return l.images[ch]
	var img: Image = source
	if img == null:
		img = Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
	l.images[ch] = img
	l.textures[ch] = ImageTexture.create_from_image(img)
	var rect := TextureRect.new()
	rect.texture = l.textures[ch]
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = CanvasItemMaterial.new()
	(_vps[ch] as SubViewport).add_child(rect)
	rect.size = Vector2(res, res)
	l.rects[ch] = rect
	_order_rects(ch)
	apply_layer(l)
	return img


func _order_rects(ch: int) -> void:
	var idx: int = 1  # 0 is the background
	for l in layers:
		var rect: TextureRect = (l as Layer).rects[ch]
		if rect != null:
			(_vps[ch] as SubViewport).move_child(rect, idx)
			idx += 1


## Pushes name-independent layer settings (visibility, opacity, blend mode) to the compositor.
func apply_layer(l: Layer) -> void:
	for ch in CHANNELS:
		var rect: TextureRect = l.rects[ch]
		if rect == null:
			continue
		rect.visible = l.visible
		rect.modulate = Color(1, 1, 1, l.opacity)
		(rect.material as CanvasItemMaterial).blend_mode = BLEND_MODES[clampi(l.blend, 0, BLEND_MODES.size() - 1)]
		mark_dirty(ch)


## Call after the pixels of l.images[ch] changed.
func touch(l: Layer, ch: int) -> void:
	(l.textures[ch] as ImageTexture).update(l.images[ch])
	mark_dirty(ch)


func mark_dirty(ch: int) -> void:
	_dirty[ch] = true
	if ch == 3:
		_dirty[NORMAL_INDEX] = true


func mark_all_dirty() -> void:
	for i in _dirty.size():
		_dirty[i] = true


# --- undo ---------------------------------------------------------------------------------------

func begin_stroke(l: Layer, chans: Array) -> void:
	_stroke = []
	for ch in chans:
		var img: Image = ensure_channel(l, int(ch))
		_stroke.append({"layer": l, "ch": int(ch), "img": img.duplicate()})


func end_stroke() -> void:
	if _stroke.is_empty():
		return
	_undo.push_back(_stroke)
	_stroke = []
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()


func undo() -> bool:
	return _swap(_undo, _redo)


func redo() -> bool:
	return _swap(_redo, _undo)


func _swap(from: Array, to: Array) -> bool:
	if from.is_empty():
		return false
	var entry: Array = from.pop_back()
	for e in entry:
		var l: Layer = e["layer"]
		var ch: int = e["ch"]
		var cur: Image = (l.images[ch] as Image).duplicate()
		(l.images[ch] as Image).copy_from(e["img"] as Image)
		e["img"] = cur
		touch(l, ch)
	to.push_back(entry)
	return true


func _clear_history() -> void:
	_undo.clear()
	_redo.clear()
	_stroke = []


# --- compositing --------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_cool -= delta
	if _busy or _cool > 0.0 or not is_inside_tree():
		return
	if _any_dirty():
		_refresh()


func _any_dirty() -> bool:
	for d in _dirty:
		if d:
			return true
	return false


func _refresh() -> void:
	_busy = true
	var todo: Array = []
	for ch in CHANNELS:
		if _dirty[ch]:
			todo.append(ch)
			_dirty[ch] = false
			(_vps[ch] as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	var want_normal: bool = _dirty[NORMAL_INDEX]
	_dirty[NORMAL_INDEX] = false
	if not todo.is_empty():
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		for ch in todo:
			_readback(int(ch), _vps[ch])
	if want_normal:
		_nvp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		_readback(NORMAL_INDEX, _nvp)
	_cool = 0.04
	_busy = false
	composite_updated.emit()


func _readback(slot: int, vp: SubViewport) -> void:
	var img: Image = vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	final_images[slot] = img
	var tex: ImageTexture = display[slot]
	if tex == null or tex.get_width() != img.get_width():
		display[slot] = ImageTexture.create_from_image(img)
		textures_created.emit()
	else:
		tex.update(img)


## Re-renders everything now and waits for it (used before export and picking).
func refresh_all() -> void:
	mark_all_dirty()
	while _busy or _any_dirty():
		if not _busy:
			_cool = 0.0
			await _refresh()
		else:
			await get_tree().process_frame


# --- save / load --------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out: Array = []
	for l in layers:
		var layer: Layer = l
		var imgs: Dictionary = {}
		for ch in CHANNELS:
			if layer.images[ch] != null:
				imgs[ch] = (layer.images[ch] as Image).save_png_to_buffer()
		out.append({"name": layer.name, "visible": layer.visible, "opacity": layer.opacity, "blend": layer.blend, "images": imgs})
	return {"res": res, "layers": out, "normal_strength": normal_strength}


func from_dict(d: Dictionary) -> void:
	new_document(int(d.get("res", 1024)))
	for l in layers:
		_free_layer(l)
	layers.clear()
	normal_strength = float(d.get("normal_strength", 8.0))
	for ld in d.get("layers", []):
		var data: Dictionary = ld
		var layer := add_layer(String(data.get("name", "Layer")))
		layer.visible = bool(data.get("visible", true))
		layer.opacity = float(data.get("opacity", 1.0))
		layer.blend = int(data.get("blend", 0))
		var imgs: Dictionary = data.get("images", {})
		for key in imgs:
			var img := Image.new()
			if img.load_png_from_buffer(imgs[key]) != OK:
				continue
			img.convert(Image.FORMAT_RGBA8)
			if img.get_width() != res or img.get_height() != res:
				img.resize(res, res, Image.INTERPOLATE_BILINEAR)
			ensure_channel(layer, int(key), img)
		apply_layer(layer)
	if layers.is_empty():
		add_layer("Layer 1")
	mark_all_dirty()
	layers_changed.emit()
