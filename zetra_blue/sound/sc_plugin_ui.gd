@tool
extends RefCounted
## SoundCraft's plugin windows.
##   SettingsWindow  File > Settings...: the list of plugins, with Add / Remove / New synth / Rescan / Open folder.
##   PluginWindow    a small floating window with the knobs of one channel's plugin (it pops up when you add one,
##                   and from the channel's right-click menu).

const Plug := preload("res://addons/zetra_blue/sound/sc_plugins.gd")


class SettingsWindow extends Window:
	## Emitted after the plugin files changed (the editor rebuilds its menus and the Browser).
	signal plugins_changed(message: String)

	var _list: ItemList
	var _details: Label
	var _status: Label
	var _dialog: EditorFileDialog
	var _confirm: ConfirmationDialog
	var _remove_confirm: ConfirmationDialog
	var _pending: PackedStringArray = []
	var _rows: Array = []                 # parallel to the list: {"id", "file"}

	func _init() -> void:
		title = "SoundCraft Settings - Plugins"
		min_size = Vector2i(560, 420)
		transient = true
		exclusive = false
		visible = false
		close_requested.connect(hide)
		var mc := MarginContainer.new()
		mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			mc.add_theme_constant_override("margin_" + side, 10)
		add_child(mc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		mc.add_child(v)
		var head := Label.new()
		head.text = "Plugins and support"
		head.add_theme_font_size_override("font_size", 18)
		v.add_child(head)
		var help := Label.new()
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		help.text = "Add instruments and effects here. They appear in Browser > Plugin database, the ADD menu and each channel's Type menu, and a plugin window with its knobs pops up when you add one.\n.sndplug = synth / sample / effect plugin   .wav = one-sample instrument   .sfz = keyboard-mapped samples (export one from FL Studio or other programs)   .gd = script plugin"
		help.add_theme_color_override("font_color", Color(0.6, 0.64, 0.7))
		v.add_child(help)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		v.add_child(row)
		for b in [["Add plugin...", _on_add], ["New synth plugin", _on_new], ["Remove", _on_remove], ["Rescan", _on_rescan], ["Open plugins folder", _on_open_folder]]:
			var btn := Button.new()
			btn.text = String(b[0])
			btn.pressed.connect(b[1])
			row.add_child(btn)
		_list = ItemList.new()
		_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_list.custom_minimum_size = Vector2(0, 160)
		_list.item_selected.connect(func(_i: int) -> void: _show_details())
		v.add_child(_list)
		_details = Label.new()
		_details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details.custom_minimum_size = Vector2(0, 70)
		v.add_child(_details)
		_status = Label.new()
		_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_status.add_theme_color_override("font_color", Color(0.49, 1.0, 0.29))
		v.add_child(_status)

		_dialog = EditorFileDialog.new()
		_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILES
		_dialog.title = "Add plugin"
		_dialog.add_filter("*.sndplug, *.wav, *.sfz, *.gd, *.vst3, *.clap, *.dll, *.so, *.dylib", "All plugin and instrument files")
		_dialog.add_filter("*.sndplug", "SoundCraft plugin")
		_dialog.add_filter("*.wav", "WAV sample (one-sample instrument)")
		_dialog.add_filter("*.sfz", "SFZ instrument (samples mapped over the keyboard)")
		_dialog.add_filter("*.gd", "GDScript plugin")
		_dialog.add_filter("*.vst3, *.clap, *.dll, *.so, *.dylib", "Native plugin (listed only, cannot be played)")
		_dialog.files_selected.connect(_on_files)
		add_child(_dialog)
		_confirm = ConfirmationDialog.new()
		_confirm.title = "Script plugin"
		_confirm.dialog_text = "A script plugin is GDScript code that runs inside the Godot editor with the same access as any editor plugin.\nOnly add scripts you wrote or trust. Add it?"
		_confirm.confirmed.connect(func() -> void: _import(_pending))
		add_child(_confirm)
		_remove_confirm = ConfirmationDialog.new()
		_remove_confirm.title = "Remove plugin"
		_remove_confirm.confirmed.connect(_do_remove)
		add_child(_remove_confirm)

	func open() -> void:
		refresh()
		popup_centered(Vector2i(680, 540))

	func refresh() -> void:
		_list.clear()
		_rows.clear()
		for p in Plug.all():
			var pd: Dictionary = p
			var kind := String(pd["kind"])
			var tag := {"synth": "Synth", "sample": "Sample", "effect": "Effect", "script": "Script", "native": "Native - cannot be played"}.get(kind, kind)
			var i := _list.add_item("[%s]  %s    (%s)" % [tag, String(pd["name"]), String(pd["path"]).get_file()])
			if kind == "native":
				_list.set_item_custom_fg_color(i, Color(0.55, 0.55, 0.55))
			_rows.append({"id": String(pd["id"]), "file": String(pd["path"])})
		for e in Plug.errors():
			var ed: Dictionary = e
			var j := _list.add_item("[Problem]  %s: %s" % [String(ed["file"]).get_file(), String(ed["msg"])])
			_list.set_item_custom_fg_color(j, Color(1.0, 0.45, 0.4))
			_rows.append({"id": "", "file": String(ed["file"])})
		if _rows.is_empty():
			_details.text = "No plugins yet. Press Add plugin... (or New synth plugin to start from a template)."
		else:
			_details.text = "Select a plugin to see details."

	func _selected() -> Dictionary:
		var s := _list.get_selected_items()
		return _rows[s[0]] if not s.is_empty() else {}

	func _show_details() -> void:
		var r := _selected()
		if r.is_empty():
			return
		var p: Dictionary = Plug.find(String(r["id"])) if String(r["id"]) != "" else {}
		if p.is_empty():
			_details.text = "File: %s" % String(r["file"])
			return
		var lines: PackedStringArray = ["File: " + String(p["path"]), "Type: " + String(p["kind"]) + ("  (type id " + Plug.type_of(String(p["id"])) + ")")]
		if String(p["kind"]) == "sample":
			lines.append("Regions: %d" % (p["regions"] as Array).size())
		if String(p["kind"]) == "effect":
			lines.append("Effect: " + JSON.stringify(p["fx"]))
		if String(p.get("text", "")) != "":
			lines.append(String(p["text"]))
		_details.text = "\n".join(lines)

	func _say(t: String) -> void:
		_status.text = t

	func _on_add() -> void:
		_dialog.popup_centered_ratio(0.6)

	func _on_files(paths: PackedStringArray) -> void:
		var has_script := false
		for p in paths:
			if p.get_extension().to_lower() == "gd":
				has_script = true
		if has_script:
			_pending = paths
			_confirm.popup_centered()
		else:
			_import(paths)

	func _import(paths: PackedStringArray) -> void:
		var msgs: PackedStringArray = []
		for p in paths:
			msgs.append(String(Plug.import_file(p)["msg"]))
		_finish(" ".join(msgs))

	func _on_new() -> void:
		var path := Plug.create_synth_template()
		_finish("Created %s. Add it as a channel, move its knobs, then press \"Save knobs into plugin\" in its window." % path.get_file())

	func _on_remove() -> void:
		var r := _selected()
		if r.is_empty():
			_say("Select a plugin in the list first.")
			return
		_remove_confirm.dialog_text = "Delete %s from the plugins folder?\nChannels that use it will be silent until you add it again." % String(r["file"]).get_file()
		_remove_confirm.popup_centered()

	func _do_remove() -> void:
		var r := _selected()
		if r.is_empty():
			return
		if String(r["id"]) != "":
			Plug.remove(String(r["id"]))
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(String(r["file"])))
			Plug.scan()
		_finish("Removed %s." % String(r["file"]).get_file())

	func _on_rescan() -> void:
		_finish("Plugins reloaded.")

	func _on_open_folder() -> void:
		DirAccess.make_dir_recursive_absolute(Plug.DIR)
		OS.shell_open(ProjectSettings.globalize_path(Plug.DIR))

	func _finish(msg: String) -> void:
		Plug.scan()
		if Engine.is_editor_hint():
			EditorInterface.get_resource_filesystem().scan()
		refresh()
		_say(msg)
		plugins_changed.emit(msg)


class PluginWindow extends Window:
	var ci := -1
	var plugin_id := ""
	var _get_values: Callable          # () -> Dictionary  (plugin defaults with the channel's changes)
	var _set_value: Callable           # (id: String, value: Variant) -> void
	var _preview: Callable             # () -> void
	var _save: Callable                # () -> void

	func setup(channel_index: int, p: Dictionary, chan_name: String, get_values: Callable, set_value: Callable, preview: Callable, save_defaults: Callable) -> void:
		ci = channel_index
		plugin_id = String(p["id"])
		_get_values = get_values
		_set_value = set_value
		_preview = preview
		_save = save_defaults
		title = "%s - %s" % [chan_name, String(p["name"])]
		transient = true
		exclusive = false
		visible = false
		close_requested.connect(hide)
		var mc := MarginContainer.new()
		mc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for side in ["left", "right", "top", "bottom"]:
			mc.add_theme_constant_override("margin_" + side, 10)
		add_child(mc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		mc.add_child(v)
		var vals: Dictionary = _get_values.call()
		var defs: Array = p.get("params", [])
		if defs.is_empty():
			var l := Label.new()
			l.text = "This plugin has no settings."
			v.add_child(l)
		for d in defs:
			v.add_child(_row(d as Dictionary, vals))
		var bar := HBoxContainer.new()
		bar.add_theme_constant_override("separation", 6)
		v.add_child(bar)
		var play := Button.new()
		play.text = "Play C4"
		play.pressed.connect(func() -> void: _preview.call())
		bar.add_child(play)
		if String(p["kind"]) in ["synth", "sample"]:
			var sv := Button.new()
			sv.text = "Save knobs into plugin"
			sv.tooltip_text = "Writes these values into the plugin file, so every new channel of it starts like this."
			sv.pressed.connect(func() -> void: _save.call())
			bar.add_child(sv)
		size = Vector2i(380, 90 + 34 * maxi(1, defs.size()) + 20)
		min_size = Vector2i(340, 120)

	func _row(d: Dictionary, vals: Dictionary) -> Control:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var name_l := Label.new()
		name_l.text = String(d.get("label", d["id"]))
		name_l.custom_minimum_size = Vector2(150, 0)
		h.add_child(name_l)
		var id := String(d["id"])
		var cur: Variant = vals.get(id, d["value"])
		if String(d.get("type", "number")) == "choice":
			var ob := OptionButton.new()
			ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var opts: Array = d.get("options", [])
			for o in opts:
				ob.add_item(String(o))
			ob.select(maxi(0, opts.find(cur)))
			ob.item_selected.connect(func(i: int) -> void: _set_value.call(id, opts[i]))
			h.add_child(ob)
		else:
			var sl := HSlider.new()
			sl.min_value = float(d.get("min", 0.0))
			sl.max_value = float(d.get("max", 1.0))
			sl.step = float(d.get("step", 0.01))
			sl.value = float(cur)
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var val_l := Label.new()
			val_l.custom_minimum_size = Vector2(56, 0)
			val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			val_l.text = str(snappedf(sl.value, 0.001))
			sl.value_changed.connect(func(x: float) -> void:
				val_l.text = str(snappedf(x, 0.001))
				_set_value.call(id, x))
			h.add_child(sl)
			h.add_child(val_l)
		return h
