@tool
extends RefCounted
## Builds the controls for one property (stopwatch, name, value fields). Used by the timeline and the Properties panel.

const UI := preload("res://addons/zetra_blue/effectcraft/ec_ui.gd")
const Doc := preload("res://addons/zetra_blue/effectcraft/ec_doc.gd")
const Fx := preload("res://addons/zetra_blue/effectcraft/ec_fx.gd")


## Label, kind, range ... of any property path ("position", "fx3.radius", "an1.a_opacity").
static func meta(layer: Dictionary, path: String) -> Dictionary:
	if path.find(".") < 0:
		return Doc.PMETA.get(path, {"label": path, "kind": "float", "step": 0.1})
	var parts := path.split(".")
	if parts[0].begins_with("fx"):
		var id := int(parts[0].substr(2))
		for e in layer["effects"]:
			if int(e["id"]) == id:
				var m := Fx.param_meta(String(e["type"]), parts[1])
				if not m.is_empty():
					return m
	return Doc.PMETA.get(parts[1], {"label": parts[1], "kind": "float", "step": 0.1})


static func animatable(m: Dictionary) -> bool:
	return String(m.get("kind", "float")) in ["float", "vec2", "angle", "color"]


## Returns {box, update}. `update` refreshes the widgets from the document at the editor's current time.
static func make(ed, lid: int, path: String, with_label: bool = true, label_w: float = 110.0) -> Dictionary:
	var layer: Dictionary = ed.doc.find_layer(ed.comp(), lid)
	var m := meta(layer, path)
	var kind := String(m.get("kind", "float"))
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var sw: UI.IcoBtn = null
	if animatable(m):
		sw = UI.IcoBtn.new("stopwatch", "Stopwatch: turn animation on / off for this property", Vector2(22, 22))
		sw.toggle = true
		sw.icon_color = UI.MUTED
		sw.on_color = UI.ACCENT
		sw.pad = 3.0
		sw.pressed.connect(func() -> void: ed.toggle_stopwatch(lid, path))
		box.add_child(sw)
	else:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(22, 22)
		box.add_child(sp)
	var label: Label = null
	if with_label:
		label = Label.new()
		label.text = String(m.get("label", path))
		label.custom_minimum_size.x = label_w
		label.clip_text = true
		box.add_child(label)

	var scrubs: Array = []
	var cp: ColorPickerButton = null
	var opt: OptionButton = null
	var chk: CheckBox = null
	var link := [true]
	var cur := func() -> Dictionary:
		var l: Dictionary = ed.doc.find_layer(ed.comp(), lid)
		return Doc.resolve(l, path) if not l.is_empty() else {}
	match kind:
		"float", "angle":
			var s := UI.Scrub.new(64.0)
			s.step = float(m.get("step", 0.1))
			s.min_v = float(m.get("min", -1.0e9))
			s.max_v = float(m.get("max", 1.0e9))
			s.suffix = String(m.get("suffix", ""))
			s.mode = "angle" if kind == "angle" else "float"
			if float(m.get("step", 0.1)) >= 1.0 and kind == "float":
				s.mode = "int" if absf(float(m.get("step", 1.0)) - 1.0) < 0.001 else "float"
			s.changed.connect(func(v: float) -> void: ed.set_prop(lid, path, v))
			s.committed.connect(func() -> void: ed.commit_edit())
			box.add_child(s)
			scrubs.append(s)
		"vec2":
			var sx := UI.Scrub.new(52.0)
			var sy := UI.Scrub.new(52.0)
			for s in [sx, sy]:
				s.step = float(m.get("step", 0.1))
				s.min_v = float(m.get("min", -1.0e9))
				s.suffix = String(m.get("suffix", ""))
			if bool(m.get("link", false)):
				var lk := UI.IcoBtn.new("link", "Constrain proportions", Vector2(20, 20))
				lk.toggle = true
				lk.on = true
				lk.pad = 3.0
				lk.icon_color = UI.MUTED
				lk.pressed.connect(func() -> void: link[0] = lk.on)
				box.add_child(lk)
			box.add_child(sx)
			box.add_child(sy)
			sx.changed.connect(func(v: float) -> void:
				var p: Dictionary = cur.call()
				var old: Vector2 = Doc.value_at(p, ed.time) if not p.is_empty() else Vector2.ZERO
				var ny := old.y
				if link[0] and absf(old.x) > 0.0001:
					ny = old.y * v / old.x
				elif link[0]:
					ny = v
				ed.set_prop(lid, path, Vector2(v, ny)))
			sy.changed.connect(func(v: float) -> void:
				var p: Dictionary = cur.call()
				var old: Vector2 = Doc.value_at(p, ed.time) if not p.is_empty() else Vector2.ZERO
				var nx := old.x
				if link[0] and absf(old.y) > 0.0001:
					nx = old.x * v / old.y
				elif link[0]:
					nx = v
				ed.set_prop(lid, path, Vector2(nx, v)))
			sx.committed.connect(func() -> void: ed.commit_edit())
			sy.committed.connect(func() -> void: ed.commit_edit())
			scrubs = [sx, sy]
		"color":
			cp = ColorPickerButton.new()
			cp.custom_minimum_size = Vector2(48, 18)
			cp.edit_alpha = true
			cp.focus_mode = Control.FOCUS_NONE
			cp.color_changed.connect(func(c: Color) -> void: ed.set_prop(lid, path, c))
			box.add_child(cp)
		"choice":
			opt = OptionButton.new()
			for o in m.get("options", []):
				opt.add_item(String(o))
			opt.focus_mode = Control.FOCUS_NONE
			opt.item_selected.connect(func(i: int) -> void: ed.set_prop(lid, path, i))
			box.add_child(opt)
		"bool":
			chk = CheckBox.new()
			chk.focus_mode = Control.FOCUS_NONE
			chk.toggled.connect(func(on: bool) -> void: ed.set_prop(lid, path, on))
			box.add_child(chk)

	var update := func() -> void:
		var p: Dictionary = cur.call()
		if p.is_empty():
			return
		var v = Doc.value_at(p, ed.time)
		if sw != null:
			sw.set_on(Doc.is_animated(p))
		if scrubs.size() == 1 and (v is float or v is int):
			(scrubs[0] as UI.Scrub).set_value_silent(float(v))
		elif scrubs.size() == 2 and v is Vector2:
			(scrubs[0] as UI.Scrub).set_value_silent((v as Vector2).x)
			(scrubs[1] as UI.Scrub).set_value_silent((v as Vector2).y)
		elif cp != null and v is Color:
			cp.color = v
		elif opt != null:
			opt.select(int(v))
		elif chk != null:
			chk.set_pressed_no_signal(bool(v))
	update.call()
	return {"box": box, "update": update, "label": label}
