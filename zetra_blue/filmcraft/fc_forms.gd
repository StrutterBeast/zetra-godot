@tool
extends RefCounted
## Form-style panels: Properties, Effect Controls, Text, Essential Graphics, Audio Clip Mixer, Metadata.
## They rebuild when the selection changes and refresh their values when the project changes.
## All edits go through the editor (ed.set_prop and friends) so undo, linking and redraw happen in one place.

const UI := preload("res://addons/zetra_blue/filmcraft/fc_ui.gd")
const W := preload("res://addons/zetra_blue/filmcraft/fc_widgets.gd")
const Doc := preload("res://addons/zetra_blue/filmcraft/fc_doc.gd")
const Panels := preload("res://addons/zetra_blue/filmcraft/fc_panels.gd")
const Fx := preload("res://addons/zetra_blue/filmcraft/fc_fx.gd")


## Base: a scrolling column. Subclasses implement build(clips) and update_values(clips).
class Form extends ScrollContainer:
	var ed
	var _box := VBoxContainer.new()
	var _fields: Dictionary = {}       # key -> {"ctl": SpinBox, "scale": float}
	var _labels: Dictionary = {}       # key -> Label
	var _sig := "?"
	var _empty_text := ""

	func setup(editor, empty_text: String) -> Form:
		ed = editor
		_empty_text = empty_text
		horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_box.add_theme_constant_override("separation", 5)
		var m := UI.margin(_box, 8)
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(m)
		refresh()
		return self

	func _wipe() -> void:
		for c in _box.get_children():
			_box.remove_child(c)
			c.queue_free()
		_fields.clear()
		_labels.clear()

	func header(text: String, reset_keys: Array = []) -> void:
		var h := HBoxContainer.new()
		h.add_child(UI.label(text, Color.WHITE, 13))
		h.add_child(UI.spacer())
		if not reset_keys.is_empty():
			var b := W.IconButton.new("stepb", "Reset " + text)
			b.pressed.connect(func() -> void: ed.reset_props(reset_keys))
			h.add_child(b)
		_box.add_child(h)
		_box.add_child(HSeparator.new())

	func row(label: String, ctl: Control) -> void:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		var l := UI.label(label, Color("#b4b4b4"), 12)
		l.custom_minimum_size.x = 96
		h.add_child(l)
		ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(ctl)
		_box.add_child(h)

	func num(label: String, key: String, min_v: float, max_v: float, step: float, suffix: String = "", scale_: float = 1.0) -> void:
		var sb := W.spin(min_v, max_v, step, suffix)
		sb.value_changed.connect(func(v: float) -> void: ed.set_prop(key, v / scale_))
		row(label, sb)
		_fields[key] = {"ctl": sb, "scale": scale_}

	func info_row(label: String, key: String) -> void:
		var l := UI.label("", UI.TEXT, 12)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row(label, l)
		_labels[key] = l

	func note(text: String) -> void:
		var l := UI.label(text, Color("#9a9a9a"), 12)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(l)

	func refresh() -> void:
		var clips: Array = ed.selected_clips()
		var sig := _signature(clips)
		if sig != _sig:
			_sig = sig
			_wipe()
			if clips.is_empty() and not _shows_without_clip():
				var c := W.centered_note(_empty_text)
				c.custom_minimum_size.y = 120
				_box.add_child(c)
			else:
				build(clips)
		update_values(clips)
		_load_fields(clips)

	func _signature(clips: Array) -> String:
		if clips.is_empty():
			return "none" if not _shows_without_clip() else "nosel:%d" % int(ed.doc.current_seq)
		var c: Dictionary = clips[0]
		return "%d:%s:%d" % [int(c["id"]), String(c["kind"]), clips.size()]

	func _shows_without_clip() -> bool:
		return false

	func build(_clips: Array) -> void:
		pass

	func update_values(_clips: Array) -> void:
		pass

	func _load_fields(clips: Array) -> void:
		if clips.is_empty():
			return
		var c: Dictionary = clips[0]
		for k in _fields.keys():
			var f: Dictionary = _fields[k]
			var sb: SpinBox = f["ctl"]
			if sb.get_line_edit().has_focus() or not c.has(k):
				continue
			sb.set_value_no_signal(float(c[k]) * float(f["scale"]))


## Properties (right): what the clip is and where it sits.
class PropsForm extends Form:
	var _name_edit: LineEdit
	var _enabled_chk: CheckBox

	func build(clips: Array) -> void:
		var c: Dictionary = clips[0]
		header("Clip" if clips.size() == 1 else "%d clips" % clips.size())
		_name_edit = LineEdit.new()
		_name_edit.text_submitted.connect(func(t: String) -> void: ed.set_prop("name", t))
		_name_edit.focus_exited.connect(func() -> void:
			if _name_edit.text != "":
				ed.set_prop("name", _name_edit.text))
		row("Name", _name_edit)
		info_row("Type", "kind")
		info_row("Track", "track")
		info_row("Start", "start")
		info_row("Duration", "dur")
		info_row("Source in", "in")
		info_row("Source", "src")
		num("Speed", "speed", 5.0, 1000.0, 1.0, " %", 100.0)
		var en := CheckBox.new()
		en.text = "Enabled"
		en.toggled.connect(func(on: bool) -> void: ed.set_prop("enabled", on))
		row("", en)
		_enabled_chk = en
		info_row("Linked", "link")
		if String(c["kind"]) == "image" or String(c["kind"]) == "matte" or String(c["kind"]) == "title":
			note("Stills, mattes and titles can be stretched on the timeline to any length.")

	func update_values(clips: Array) -> void:
		if clips.is_empty():
			return
		var c: Dictionary = clips[0]
		var fps: float = ed.fps()
		if _name_edit != null and not _name_edit.has_focus():
			_name_edit.text = String(c["name"])
		var m: Dictionary = ed.doc.find_media(int(c["media"]))
		var vals := {
			"kind": String(c["kind"]).capitalize(), "track": String(c["track"]),
			"start": Doc.timecode(float(c["start"]), fps), "dur": Doc.timecode(float(c["dur"]), fps),
			"in": Doc.timecode(float(c["in"]), fps), "src": String(m.get("path", "(generated)")),
			"link": "yes" if int(c["link"]) != 0 else "no",
		}
		for k in vals.keys():
			if _labels.has(k):
				(_labels[k] as Label).text = String(vals[k])
		if _enabled_chk != null and is_instance_valid(_enabled_chk):
			_enabled_chk.set_pressed_no_signal(bool(c["enabled"]))
		if _labels.has("src"):
			(_labels["src"] as Label).tooltip_text = String(m.get("path", ""))


## Effect Controls (left): the things you can change on a clip.
class EffectForm extends Form:
	var _fxc: Dictionary = {}            # "id:index" -> SpinBox of an effect setting

	func _signature(clips: Array) -> String:
		var base := super._signature(clips)
		if clips.is_empty():
			return base
		return base + ":" + Fx.signature(clips[0])

	func build(clips: Array) -> void:
		_fxc.clear()
		var c: Dictionary = clips[0]
		var kind := String(c["kind"])
		var visual := kind != "audio"
		var top := HBoxContainer.new()
		top.add_child(UI.label(String(c["name"]), UI.ACCENT_TEXT, 13))
		top.add_child(UI.spacer())
		var ra := Button.new()
		ra.text = "Reset all"
		ra.pressed.connect(func() -> void: ed.reset_props(["x", "y", "scale", "rot", "opacity", "volume", "fade_in", "fade_out", "bright", "contrast", "sat"]))
		top.add_child(ra)
		_box.add_child(top)
		if visual:
			header("Motion", ["x", "y", "scale", "rot"])
			num("Position X", "x", -8000.0, 8000.0, 1.0, " px")
			num("Position Y", "y", -8000.0, 8000.0, 1.0, " px")
			num("Scale", "scale", 1.0, 1000.0, 1.0, " %", 100.0)
			num("Rotation", "rot", -3600.0, 3600.0, 0.5, " °")
			header("Opacity", ["opacity"])
			num("Opacity", "opacity", 0.0, 100.0, 1.0, " %", 100.0)
			header("Color", ["bright", "contrast", "sat"])
			num("Brightness", "bright", -100.0, 100.0, 1.0, " %", 100.0)
			num("Contrast", "contrast", 0.0, 300.0, 1.0, " %", 100.0)
			num("Saturation", "sat", 0.0, 300.0, 1.0, " %", 100.0)
			if Fx.kind_supported(kind):
				_build_fx(c)
			else:
				header("Effects")
				note("Effects (Sci-Fi, Horror, Psychological) work on video, picture and colour matte clips.")
		if kind == "audio":
			header("Audio", ["volume"])
			num("Volume", "volume", 0.0, 400.0, 1.0, " %", 100.0)
		header("Fades", ["fade_in", "fade_out"])
		num("Fade in", "fade_in", 0.0, 60.0, 0.1, " s")
		num("Fade out", "fade_out", 0.0, 60.0, 0.1, " s")
		if kind == "video":
			header("Audio", ["volume"])
			note("The sound of a video file is its own linked clip on an audio track.")


	## The Effects section: one block per effect on the clip, with its settings.
	func _build_fx(c: Dictionary) -> void:
		header("Effects")
		var list: Array = c.get("fx", [])
		if list.is_empty():
			note("Open the Effects tab in the Project panel and double-click an effect from Sci-Fi, Horror or Psychological. It is added here with its settings.")
			return
		for inst in list:
			var id := String((inst as Dictionary)["id"])
			var d := Fx.def(id)
			if d.is_empty():
				continue
			var top := HBoxContainer.new()
			var cb := CheckBox.new()
			cb.text = String(d["name"])
			cb.button_pressed = bool((inst as Dictionary).get("on", true))
			cb.toggled.connect(func(on: bool) -> void: ed.set_fx_on(id, on))
			match String(d["export"]):
				"approx":
					cb.tooltip_text = "The preview is exact; the export is an approximation made with ffmpeg filters."
				"none":
					cb.tooltip_text = "Shown in the preview only. It is left out of the export."
			top.add_child(cb)
			top.add_child(UI.spacer())
			var rm := Button.new()
			rm.text = "x"
			rm.flat = true
			rm.tooltip_text = "Remove this effect"
			rm.pressed.connect(func() -> void: ed.remove_fx(id))
			top.add_child(rm)
			_box.add_child(top)
			var prs: Array = d["p"]
			for k in range(prs.size()):
				var pr: Array = prs[k]
				var raw: bool = pr[4]
				var sb := W.spin(float(pr[2]), float(pr[3]), 1.0, "" if raw else " %")
				sb.value_changed.connect(func(v: float) -> void: ed.set_fx_param(id, k, v))
				row(String(pr[0]), sb)
				_fxc["%s:%d" % [id, k]] = sb

	func update_values(clips: Array) -> void:
		if clips.is_empty():
			return
		var list: Array = (clips[0] as Dictionary).get("fx", [])
		for inst in list:
			var id := String((inst as Dictionary)["id"])
			var ps: Array = (inst as Dictionary)["p"]
			for k in range(ps.size()):
				var key := "%s:%d" % [id, k]
				if _fxc.has(key):
					var sb: SpinBox = _fxc[key]
					if is_instance_valid(sb) and not sb.get_line_edit().has_focus():
						sb.set_value_no_signal(float(ps[k]))


## Text: edit the selected title.
class TextForm extends Form:
	var _te: TextEdit
	var _color: ColorPickerButton

	func build(clips: Array) -> void:
		var c: Dictionary = clips[0]
		if String(c["kind"]) != "title":
			var cc := W.centered_note("Select a title clip, or pick the Type tool (T) and click a video track.")
			cc.custom_minimum_size.y = 90
			_box.add_child(cc)
			var nb := Button.new()
			nb.text = "New Title"
			nb.pressed.connect(func() -> void: ed.add_preset("Title - Center"))
			_box.add_child(nb)
			return
		header("Text")
		_te = TextEdit.new()
		_te.custom_minimum_size.y = 90
		_te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_te.text_changed.connect(func() -> void: ed.set_prop("text", _te.text))
		_box.add_child(_te)
		num("Size", "size", 8.0, 800.0, 1.0, " px")
		_color = ColorPickerButton.new()
		_color.custom_minimum_size = Vector2(80, 26)
		_color.color_changed.connect(func(col: Color) -> void: ed.set_prop("color", col.to_html(false)))
		row("Color", _color)
		var al := HBoxContainer.new()
		for e in [["Top", -330.0], ["Center", 0.0], ["Bottom", 330.0]]:
			var b := Button.new()
			b.text = String(e[0])
			var yy := float(e[1])
			b.pressed.connect(func() -> void: ed.set_prop("y", yy))
			al.add_child(b)
		row("Place", al)

	func update_values(clips: Array) -> void:
		if clips.is_empty() or _te == null or String((clips[0] as Dictionary)["kind"]) != "title":
			return
		var c: Dictionary = clips[0]
		if not _te.has_focus() and _te.text != String(c["text"]):
			_te.text = String(c["text"])
		_color.color = Color.from_string(String(c["color"]), Color.WHITE)


## Essential Graphics: browse presets.
class GraphicsForm extends Form:
	func _shows_without_clip() -> bool:
		return true

	func build(_clips: Array) -> void:
		header("Browse")
		note("Double-click a preset to add it at the playhead on the top video track.")
		var l := ItemList.new()
		l.custom_minimum_size.y = 260
		l.icon_mode = ItemList.ICON_MODE_LEFT
		l.fixed_icon_size = Vector2i(48, 27)
		for p in Panels.PRESETS:
			var pd: Dictionary = p
			var i := l.add_item(String(pd["name"]), W.glyph(String(pd["kind"]), Color.from_string(String(pd.get("color", "#ffffff")), Color.WHITE)))
			l.set_item_metadata(i, String(pd["name"]))
		l.item_activated.connect(func(i: int) -> void: ed.add_preset(String(l.get_item_metadata(i))))
		_box.add_child(l)


## Audio Clip Mixer: one fader per audio track of the sequence.
class MixerForm extends Form:
	var _sliders: Dictionary = {}

	func _shows_without_clip() -> bool:
		return true

	func _signature(_clips: Array) -> String:
		var s: Dictionary = ed.seq
		return "mix:%d:%d" % [int(s.get("id", 0)), int(s.get("atracks", 0))]

	func build(_clips: Array) -> void:
		_sliders.clear()
		var s: Dictionary = ed.seq
		if s.is_empty():
			var c := W.centered_note("(no sequences)")
			c.custom_minimum_size.y = 100
			_box.add_child(c)
			return
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 14)
		for i in range(1, int(s["atracks"]) + 1):
			var tn := "A%d" % i
			var st := Doc.track_state(s, tn)
			var col := VBoxContainer.new()
			col.add_theme_constant_override("separation", 4)
			col.add_child(UI.label(tn, Color("#6fd0a2"), 13))
			var vs := VSlider.new()
			vs.min_value = 0.0
			vs.max_value = 1.5
			vs.step = 0.01
			vs.custom_minimum_size = Vector2(24, 120)
			vs.value = float(st["gain"])
			var db := UI.label("", Color("#b4b4b4"), 11)
			vs.value_changed.connect(func(v: float) -> void:
				db.text = "%.1f dB" % (20.0 * log(maxf(v, 0.0001)) / log(10.0))
				ed.set_track_prop(tn, "gain", v))
			db.text = "%.1f dB" % (20.0 * log(maxf(float(st["gain"]), 0.0001)) / log(10.0))
			col.add_child(vs)
			col.add_child(db)
			var m := CheckBox.new()
			m.text = "M"
			m.button_pressed = bool(st["mute"])
			m.toggled.connect(func(on: bool) -> void: ed.set_track_prop(tn, "mute", on))
			col.add_child(m)
			hb.add_child(col)
			_sliders[tn] = vs
		_box.add_child(hb)


## Metadata of the selected project item (or clip).
class MetaForm extends Form:
	var _text: Label

	func _shows_without_clip() -> bool:
		return true

	func _signature(_clips: Array) -> String:
		return "meta"

	func build(_clips: Array) -> void:
		_text = UI.label("", UI.TEXT, 12)
		_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(_text)

	func update_values(clips: Array) -> void:
		if _text == null:
			return
		var lines: PackedStringArray = []
		var ids: Array = ed.project_media_selection()
		var m: Dictionary = {}
		if not ids.is_empty():
			m = ed.doc.find_media(int(ids[0]))
		elif not clips.is_empty():
			m = ed.doc.find_media(int((clips[0] as Dictionary)["media"]))
		if m.is_empty():
			_text.text = "No media selected.\nSelect an item in the Project panel or a clip on the timeline."
			return
		for k in ["name", "path", "kind", "dur", "w", "h", "fps", "audio"]:
			if m.has(k):
				var v: Variant = m[k]
				lines.append("%s: %s" % [String(k).capitalize(), ("%.3f" % float(v)) if typeof(v) == TYPE_FLOAT else str(v)])
		var f := Doc.kind_for_path(String(m["path"]))
		lines.append("Format: .%s (%s)" % [String(m["path"]).get_extension(), f])
		_text.text = "\n".join(lines)
