@tool
extends RefCounted
## EffectCraft's renderer. A composition is turned into real Godot nodes inside a SubViewport (CompView):
## one LayerNode per layer, with transforms from the layer's properties at the current time.
##
## - A layer without effects is drawn straight into the composition (blend modes use CanvasItemMaterial).
## - A layer with effects is drawn into its own transparent SubViewport, and every effect is one more
##   SubViewport that reads the one before (nested so Godot renders them in order). The result is blended in.
## - A nested composition is a CompView inside the layer, drawn as a texture.
## Viewports hold premultiplied colour; see ec_fx.gd.
##
## The same code draws the viewer, the RAM preview and the final render, so they always match.

const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")
const Txt := preload("res://addons/zetra_blue/effectcraft/ec_text.gd")
const Shp := preload("res://addons/zetra_blue/effectcraft/ec_shapes.gd")
const Geo := preload("res://addons/zetra_blue/effectcraft/ec_geom.gd")

const MAX_DEPTH := 6


# --- nodes ----------------------------------------------------------------------------------------------

class Bg extends Node2D:
	var color := Color.BLACK
	var area := Vector2(1920, 1080)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, area), color)


class Blit extends Node2D:
	var tex: Texture2D
	var area := Vector2(1920, 1080)

	func _draw() -> void:
		if tex != null:
			draw_texture_rect(tex, Rect2(Vector2.ZERO, area), false)


class Content extends Node2D:
	var layer: Dictionary = {}
	var ev: Dictionary = {}
	var anims: Array = []
	var tex: Texture2D = null
	var tex_size := Vector2.ZERO

	func _draw() -> void:
		if layer.is_empty():
			return
		match String(layer["type"]):
			"solid":
				draw_rect(Rect2(0, 0, float(layer["w"]), float(layer["h"])), ev["color"])
			"shape":
				Shp.draw(self, layer, ev)
			"text":
				Txt.draw(self, layer, anims)
			"image", "comp":
				if tex != null:
					draw_texture_rect(tex, Rect2(Vector2.ZERO, tex_size), false)


class LayerNode extends Node2D:
	var view: SubViewport
	var content: Content
	var nested: Node = null          # CompView for composition layers
	var _vps: Array = []             # effect pipeline viewports, [0] draws the content
	var _out: Blit = null
	var _out_mat: ShaderMaterial = null
	var _out_blend := ""
	var _fx_mats: Array = []
	var _content_mat: ShaderMaterial = null
	var _sig := ""

	func _init(v: SubViewport) -> void:
		view = v
		content = Content.new()
		add_child(content)

	func sync(doc, chain: Array, layer: Dictionary, ev: Dictionary, world: Transform2D, t: float) -> void:
		var type := String(layer["type"])
		visible = true
		content.layer = layer
		content.ev = ev
		content.transform = world
		var csize := Vector2(view.size_2d_override if view.size_2d_override != Vector2i.ZERO else view.size)
		match type:
			"text":
				content.anims = _animators(doc, layer, t)
			"comp":
				_sync_comp(doc, chain, layer, t)
			"image":
				var f: Dictionary = doc.item(int(layer["source"]))
				content.tex = doc.texture_for(String(f["path"])) if not f.is_empty() else null
				content.tex_size = content.tex.get_size() if content.tex != null else Vector2.ZERO
		var opacity := clampf(float(ev["opacity"]) / 100.0, 0.0, 1.0)
		var blend := String(layer["blend"])
		var effs: Array = []
		if bool(layer["fx"]):
			for e in layer["effects"]:
				if bool(e["enabled"]):
					effs.append(e)
		var sig := ""
		for e in effs:
			sig += String(e["type"]) + ","
		sig += "%s" % [view.size]
		if effs.is_empty():
			if not _vps.is_empty():
				_clear_pipe()
			content.modulate = Color(1, 1, 1, opacity)
			if type == "comp":
				if _content_mat == null:
					_content_mat = ShaderMaterial.new()
				if _content_mat.shader != Fx.blend_shader(blend):
					_content_mat.shader = Fx.blend_shader(blend)
				_content_mat.set_shader_parameter("opacity", opacity)
				content.modulate = Color.WHITE
				content.material = _content_mat
			else:
				content.material = Fx.canvas_material(blend)
		else:
			if sig != _sig or _vps.is_empty():
				_build_pipe(effs, csize)
				_sig = sig
			content.modulate = Color.WHITE
			if type == "comp":
				if _content_mat == null:
					_content_mat = ShaderMaterial.new()
				_content_mat.shader = Fx.blend_shader("normal")
				_content_mat.set_shader_parameter("opacity", 1.0)
				content.material = _content_mat
			else:
				content.material = null
			for i in effs.size():
				var e: Dictionary = effs[i]
				var m: ShaderMaterial = _fx_mats[i]
				m.set_shader_parameter("comp_size", csize)
				var reg: Dictionary = Fx.REG[String(e["type"])]
				for p in reg["params"]:
					var pname := String(p["name"])
					m.set_shader_parameter(pname, Doc.value_at(e["props"][pname], t))
			if _out_blend != blend or _out_mat == null:
				_out_mat = ShaderMaterial.new()
				_out_mat.shader = Fx.blend_shader(blend)
				_out_blend = blend
				_out.material = _out_mat
			_out_mat.set_shader_parameter("opacity", opacity)
		content.queue_redraw()

	func _animators(doc, layer: Dictionary, t: float) -> Array:
		var out: Array = []
		for a in layer.get("animators", []):
			out.append(doc.eval_props(a["props"], t))
		return out

	func _sync_comp(doc, chain: Array, layer: Dictionary, t: float) -> void:
		var src_id := int(layer["source"])
		var src: Dictionary = doc.item(src_id)
		if src.is_empty() or chain.has(src_id) or chain.size() > MAX_DEPTH:
			content.tex = null
			return
		if nested == null:
			nested = CompView.new()
			add_child(nested)
		var nv: CompView = nested
		var nchain := chain.duplicate()
		nchain.append(src_id)
		nv.configure(doc, src_id, (view as CompView).res, true, nchain)
		nv.update_frame(t - float(layer["start"]))
		content.tex = nv.get_texture()
		content.tex_size = Vector2(float(src["w"]), float(src["h"]))

	func _make_vp() -> SubViewport:
		var vp := SubViewport.new()
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.size = view.size
		if view.size_2d_override != Vector2i.ZERO:
			vp.size_2d_override = view.size_2d_override
			vp.size_2d_override_stretch = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return vp

	func _build_pipe(effs: Array, csize: Vector2) -> void:
		_clear_pipe()
		var vp0 := _make_vp()
		content.reparent(vp0, false)
		_vps = [vp0]
		var prev: SubViewport = vp0
		for e in effs:
			var vp := _make_vp()
			var b := Blit.new()
			b.area = csize
			b.tex = prev.get_texture()
			var m := ShaderMaterial.new()
			m.shader = Fx.shader_for(String(e["type"]))
			b.material = m
			_fx_mats.append(m)
			vp.add_child(b)
			vp.add_child(prev)
			_vps.append(vp)
			prev = vp
		_out = Blit.new()
		_out.area = csize
		_out.tex = prev.get_texture()
		_out_mat = null
		_out_blend = ""
		add_child(_out)
		add_child(prev)

	func _clear_pipe() -> void:
		if _vps.is_empty():
			return
		if content.get_parent() != self:
			content.reparent(self, false)
		var top: SubViewport = _vps[_vps.size() - 1]
		top.queue_free()
		if _out != null:
			_out.queue_free()
		_out = null
		_vps = []
		_fx_mats = []
		_sig = ""

	func request() -> void:
		for vp in _vps:
			(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
		if nested != null and visible:
			(nested as CompView).request_render()


class CompView extends SubViewport:
	var doc
	var comp_id := 0
	var res := 1.0
	var transparent := false
	var chain: Array = []
	var only_layer := 0
	var _bg: Bg
	var _nodes: Dictionary = {}

	func _init() -> void:
		disable_3d = true
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		_bg = Bg.new()
		add_child(_bg)

	func configure(d, cid: int, resolution: float, transp: bool, ancestors: Array) -> void:
		doc = d
		comp_id = cid
		res = resolution
		transparent = transp
		chain = ancestors

	func update_frame(t: float) -> void:
		var c: Dictionary = doc.item(comp_id)
		if c.is_empty():
			return
		var w := int(c["w"])
		var h := int(c["h"])
		var sz := Vector2i(maxi(1, int(round(float(w) * res))), maxi(1, int(round(float(h) * res))))
		if size != sz:
			size = sz
		var stretch := sz != Vector2i(w, h)
		size_2d_override = Vector2i(w, h) if stretch else Vector2i.ZERO
		size_2d_override_stretch = stretch
		var bg: Color = c["bg"]
		transparent_bg = transparent or bg.a < 1.0
		_bg.visible = not transparent
		_bg.color = bg
		_bg.area = Vector2(w, h)
		_bg.queue_redraw()
		var layers: Array = c["layers"]
		var solo := Geo.any_solo(c)
		var seen: Dictionary = {}
		for l in layers:
			var id := int(l["id"])
			seen[id] = true
			var type := String(l["type"])
			var node: LayerNode = _nodes.get(id)
			var active := Geo.layer_active(l, t, solo) and not (type in ["null", "audio"])
			if only_layer != 0 and id != only_layer:
				active = false
			if node == null:
				if not active:
					continue
				node = LayerNode.new(self)
				_nodes[id] = node
				add_child(node)
			if not active:
				node.visible = false
				continue
			var ev: Dictionary = doc.eval_layer(l, t)
			node.sync(doc, chain, l, ev, Geo.world_xf(doc, c, l, t), t)
		for id in _nodes.keys():
			if not seen.has(id):
				(_nodes[id] as Node).queue_free()
				_nodes.erase(id)
		var idx := 1
		for i in range(layers.size() - 1, -1, -1):
			var nd: LayerNode = _nodes.get(int(layers[i]["id"]))
			if nd == null:
				continue
			if nd.get_index() != idx:
				move_child(nd, mini(idx, get_child_count() - 1))
			idx += 1

	## Ask every viewport that matters to draw once more (next frame).
	func request_render() -> void:
		render_target_update_mode = SubViewport.UPDATE_ONCE
		for id in _nodes.keys():
			var nd: LayerNode = _nodes[id]
			if nd.visible:
				nd.request()

	func release() -> void:
		for id in _nodes.keys():
			(_nodes[id] as Node).queue_free()
		_nodes.clear()


