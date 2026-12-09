@tool
extends VBoxContainer
## The "Cloud" tab inside AntiCraft: send this machine's TPM quote and check results to YOUR OWN verification
## server and see its answer. The server address is the only thing saved (in your Godot editor settings, not in
## the project). Nothing is sent until you press Send to cloud.
## Drop-in: delete this file and the Cloud tab disappears; the Checks tab is unaffected.

const Core := preload("res://addons/zetra_blue/anticraft/anticraft.gd")
const Client := preload("res://addons/zetra_blue/anticraft/anticraft_cloud_client.gd")
const URL_SETTING := "zetra/anticraft/cloud_url"

var _url: LineEdit
var _checks: CheckBox
var _send: Button
var _out: RichTextLabel
var _client: Node


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_client = Client.new()
	add_child(_client)

	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(pad)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	pad.add_child(root)

	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.text = "Cloud check for your anti-cheat. Enter the address of YOUR verification server. It gives a nonce, the TPM signs it with the boot measurements, and the quote goes back to your server to be verified. Linux only; needs tpm2-tools. We do not run a server and never receive this data."
	root.add_child(intro)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	root.add_child(row)
	_url = LineEdit.new()
	_url.placeholder_text = "https://anticheat.example.com"
	_url.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_url.text = _setting(URL_SETTING, "")
	row.add_child(_url)
	var save := Button.new()
	save.text = "Save address"
	save.pressed.connect(_save_url)
	row.add_child(save)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	root.add_child(row2)
	var key := Button.new()
	key.text = "Create attestation key"
	key.tooltip_text = "One time per machine. Enrol the ak.pub file on your server."
	key.pressed.connect(func(): _show(Core.create_attestation_key()))
	row2.add_child(key)
	_checks = CheckBox.new()
	_checks.text = "Include check results"
	_checks.tooltip_text = "Also send the verdict and the name and status of each check (no process names or file paths)."
	_checks.button_pressed = true
	row2.add_child(_checks)
	_send = Button.new()
	_send.text = "Send to cloud"
	_send.tooltip_text = "Fetch a nonce, create the quote and send it to your server."
	_send.pressed.connect(_on_send)
	row2.add_child(_send)

	_out = RichTextLabel.new()
	_out.selection_enabled = true
	_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_out.custom_minimum_size = Vector2(0, 200)
	root.add_child(_out)


func _on_send() -> void:
	_save_url()
	_send.disabled = true
	_out.text = "Contacting your server..."
	var r: Dictionary = await _client.verify(_url.text, _checks.button_pressed)
	_send.disabled = false
	_show(r)
	if r.has("reply") and String(r["reply"]) != "":
		_out.text += "\n\nServer reply:\n" + String(r["reply"]).left(2000)


func _show(r: Dictionary) -> void:
	_out.text = ("OK. " if r.get("ok", false) else "Not OK. ") + String(r.get("message", ""))


func _setting(key: String, default_value: String) -> String:
	var es := EditorInterface.get_editor_settings()
	return String(es.get_setting(key)) if es.has_setting(key) else default_value


func _save_url() -> void:
	EditorInterface.get_editor_settings().set_setting(URL_SETTING, _url.text.strip_edges())
