@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## AntiCraft in the Zetra Red tab: shows whether this Linux machine is a clean environment (TPM 2.0, Secure
## Boot, kernel lockdown, no debugger, no injected libraries, boot measurements unchanged). Read-only: it never
## changes the operating system. The checks themselves live in anticraft.gd so a game can call them too.
## Drop-in: delete the anticraft folder and the button disappears.

const Core := preload("res://addons/zetra_blue/anticraft/anticraft.gd")
const CLOUD_PATH := "res://addons/zetra_blue/anticraft/anticraft_cloud.gd"

var _verdict: Label
var _list: RichTextLabel
var _nonce: LineEdit
var _log: Label
var _strict: CheckBox
var _mode: OptionButton
var _last: Dictionary = {}


func _get_id() -> String:
	return "anticraft"


func _get_title() -> String:
	return "AntiCraft"


func _get_icon_name() -> String:
	return "Lock"


func _register() -> void:
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Two tabs in the same AntiCraft tab: Checks (everything below) and Cloud (anticraft_cloud.gd, a drop-in).
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(tabs)
	pad.name = "Checks"
	tabs.add_child(pad)
	if ResourceLoader.exists(CLOUD_PATH):
		var cloud_script: GDScript = load(CLOUD_PATH)
		if cloud_script != null:
			var cloud: Control = cloud_script.new()
			cloud.name = "Cloud"
			tabs.add_child(cloud)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pad.add_child(box)

	_verdict = Label.new()
	_verdict.add_theme_font_size_override("font_size", 28)
	box.add_child(_verdict)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_add_button(row, "Run checks", _run, "Check this machine now. Nothing is changed.")
	_add_button(row, "Record baseline", _record, "Save the current boot measurements (PCRs) as known good. Do this once on a machine you trust.")
	_add_button(row, "Clear baseline", _clear, "Forget the saved boot measurements.")
	_add_button(row, "Copy report", _copy, "Copy the full report as JSON.")
	_mode = OptionButton.new()
	_mode.add_item("Standard game", 0)
	_mode.add_item("Adult content game", 1)
	_mode.tooltip_text = "Adult content games allow mods and stay a little stricter about cheat tools. Saved in Project Settings."
	_mode.selected = 1 if Core.get_profile() == Core.PROFILE_ADULT else 0
	_mode.item_selected.connect(_on_mode)
	row.add_child(_mode)
	_strict = CheckBox.new()
	_strict.text = "Strict (warnings count)"
	_strict.tooltip_text = "Treat warnings as not clean."
	_strict.toggled.connect(func(_on: bool): _run())
	row.add_child(_strict)

	_list = RichTextLabel.new()
	_list.bbcode_enabled = true
	_list.selection_enabled = true
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.custom_minimum_size = Vector2(0, 220)
	box.add_child(_list)

	box.add_child(HSeparator.new())
	var q := Label.new()
	q.text = "TPM quote for your server (needs tpm2-tools)"
	box.add_child(q)
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 6)
	box.add_child(qrow)
	_add_button(qrow, "Create attestation key", _make_key, "One time per machine. Creates ek.ctx / ak.ctx in user://anticraft/.")
	_nonce = LineEdit.new()
	_nonce.placeholder_text = "nonce from your server (hex, 16 to 128 characters)"
	_nonce.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qrow.add_child(_nonce)
	_add_button(qrow, "Create quote", _quote, "The TPM signs the boot PCRs together with the nonce. Send the result to your server.")

	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.modulate = Color(1, 1, 1, 0.75)
	box.add_child(_log)


func _add_button(parent: Control, text: String, handler: Callable, tip: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(handler)
	parent.add_child(b)


func _open(_extra = null) -> void:
	_run()


func _run() -> void:
	if _list == null:
		return
	_last = Core.run_checks(_strict.button_pressed, Core.PROFILE_ADULT if _mode.selected == 1 else Core.PROFILE_STANDARD)
	var clean := String(_last["verdict"]) == Core.CLEAN
	_verdict.text = "Clean environment" if clean else "Not a clean environment"
	_verdict.add_theme_color_override("font_color", Color("43c463") if clean else Color("ff5a5a"))
	var t := ""
	for c in (_last["checks"] as Array):
		var d: Dictionary = c
		var color := "#43c463"
		var mark := "OK"
		match String(d["status"]):
			Core.WARN:
				color = "#e8b030"
				mark = "WARN"
			Core.FAIL:
				color = "#ff5a5a"
				mark = "FAIL"
			Core.INFO:
				color = "#8c8c8c"
				mark = "INFO"
		t += "[color=%s][b]%s[/b][/color]  %s: %s\n" % [color, mark, d["label"], String(d["detail"]).replace("[", "[lb]")]
	_list.text = ""
	_list.append_text(t)


func _on_mode(index: int) -> void:
	Core.set_profile(Core.PROFILE_ADULT if index == 1 else Core.PROFILE_STANDARD)
	_log.text = "Game set to %s." % ("adult content (mods allowed, cheat tools stricter)" if index == 1 else "standard")
	_run()


func _record() -> void:
	var r := Core.record_baseline()
	_log.text = String(r["message"])
	_run()


func _clear() -> void:
	Core.clear_baseline()
	_log.text = "Baseline cleared."
	_run()


func _copy() -> void:
	if _last.is_empty():
		_run()
	DisplayServer.clipboard_set(JSON.stringify(_last, "\t"))
	_log.text = "Report copied."


func _make_key() -> void:
	_log.text = String(Core.create_attestation_key()["message"])


func _quote() -> void:
	var r := Core.make_quote(_nonce.text)
	if bool(r["ok"]):
		DisplayServer.clipboard_set(JSON.stringify(r, "\t"))
		_log.text = "Quote created and copied (message, signature and PCRs, base64)."
	else:
		_log.text = String(r["message"])
