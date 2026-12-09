@tool
extends VBoxContainer
## The "Chat" tab inside AntiCraft. Ask for AntiCraft code in plain words; the code it gives you lands in the
## Code pane on the right. That pane is a template: edit it by hand or ask for changes, and every message you
## send includes the code exactly as it is in the pane right now.
##
## It talks to the Claude API with YOUR key. The key is kept in your Godot editor settings (not in the project,
## so it never lands in version control). Nothing is sent until you press Send.
## Drop-in: delete this file and the Chat tab disappears; the Checks tab is unaffected.

const API_URL := "https://api.anthropic.com/v1/messages"
const API_VERSION := "2023-06-01"
const DEFAULT_MODEL := "claude-sonnet-5-5"
const KEY_SETTING := "zetra/anticraft/api_key"
const MODEL_SETTING := "zetra/anticraft/chat_model"
const DATA_DIR := "user://anticraft/"
const TEMPLATE_PATH := "user://anticraft/chat_template.txt"
const MAX_HISTORY := 24
const MAX_CODE_CHARS := 60000

## Offline starting points, so there is always a template to edit, with or without a key.
const STARTERS: Dictionary = {
	"Quit when not clean": "extends Node\n\n\nfunc _ready() -> void:\n\tAntiCraft.require_clean()\n",
	"Check and print the report": "extends Node\n\n\nfunc _ready() -> void:\n\tvar report := AntiCraft.run_checks()\n\tprint(AntiCraft.to_text(report))\n\tif report[\"verdict\"] != AntiCraft.CLEAN:\n\t\tpush_warning(\"Not a clean environment\")\n\t\tget_tree().quit(1)\n",
	"Adult content game, strict": "extends Node\n\n\nfunc _ready() -> void:\n\tAntiCraft.set_profile(AntiCraft.PROFILE_ADULT)\n\tAntiCraft.require_clean(true)\n",
	"Own cheat signature (JSON)": "{\n\t\"signatures\": [\n\t\t{\"kind\": \"memory_editor\", \"level\": \"fail\", \"exact\": [\"mytool\"], \"contains\": [\"mytool-x64\"]}\n\t]\n}\n",
}

const SYSTEM_PROMPT := """You are the code assistant inside AntiCraft, a Godot 4 editor plugin. AntiCraft is a defensive, read-only, Linux-only "clean environment" check that game developers add to their OWN games to detect cheat software. It is anchored in the TPM 2.0 chip.

What exists (GDScript 4, class_name AntiCraft, all functions are static, no autoload needed):
- AntiCraft.run_checks(strict := false, profile := "") -> Dictionary. Keys: "verdict" (AntiCraft.CLEAN or AntiCraft.NOT_CLEAN) and "checks" (Array of {label, status, detail}). Status values: AntiCraft.OK, WARN, FAIL, INFO.
- AntiCraft.is_clean(strict := false, profile := "") -> bool
- AntiCraft.require_clean(strict := false, profile := "") -> bool. Quits the game when the machine is not clean.
- AntiCraft.to_text(report) -> String
- AntiCraft.get_profile() / set_profile(p). Profiles: AntiCraft.PROFILE_STANDARD ("standard") and AntiCraft.PROFILE_ADULT ("adult"). Also Project Setting zetra/anticraft/content_mode. Adult-content games allow content mods but are stricter about cheat tools. Mods may change what the game contains, never the running game.
- AntiCraft.record_baseline() -> Dictionary, clear_baseline(), has_baseline(), read_pcrs() -> Dictionary
- AntiCraft.has_tpm2_tools(), create_attestation_key() -> Dictionary, make_quote(nonce_hex) -> Dictionary (keys ok, message, and on success the base64 message, signature and PCRs for the developer's server).
- Custom signatures: user://anticraft/signatures.json shaped {"signatures": [{"kind": "...", "level": "fail" or "warn", "exact": ["process name"], "contains": ["text in name or command line"]}]}.
Checks: TPM 2.0, Secure Boot, kernel lockdown, kernel taint, debugger, injected libraries, Yama, cheat tools running, game memory maps, kernel modules, virtual input devices, game program hash, boot measurements.

How to answer:
- Be short. One or two sentences about what you did, then the COMPLETE code in a single fenced block (```gdscript or ```json). Never send only a fragment, because the user's Code pane is replaced by your block.
- When the user's message contains <current_code>...</current_code>, that is the template. Edit THAT code, keep what they did not ask to change, and return the whole edited file. The user may have edited it by hand since your last reply, so trust <current_code> over your earlier answers.
- Write Godot 4 GDScript with tabs for indentation and static typing where it is easy.
- Be honest about limits: checks that run inside the game can be patched out by a determined cheater; the strong part is the TPM quote verified on the developer's own server. Say so when it matters.
- You only help build and use detection for the developer's own game. Do not write cheats, ways to hide cheat tools from AntiCraft, ways to spoof the TPM or its quote, or ways to disable or bypass the checks. If asked, say you can't help with that and offer a detection-side alternative."""

var _http: HTTPRequest
var _key: LineEdit
var _model: LineEdit
var _transcript: RichTextLabel
var _input: TextEdit
var _send: Button
var _status: Label
var _code: CodeEdit
var _starter: OptionButton
var _save_dialog: EditorFileDialog
var _history: Array = []
var _busy := false
var _pending_text := ""
var _fence := RegEx.new()


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_fence.compile("```[A-Za-z0-9_+-]*\\n([\\s\\S]*?)```")

	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(pad)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	pad.add_child(root)

	# connection row
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	root.add_child(top)
	top.add_child(_label("API key"))
	_key = LineEdit.new()
	_key.secret = true
	_key.placeholder_text = "your Claude API key (kept in your editor settings, not in the project)"
	_key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_key.text = _setting(KEY_SETTING, "")
	top.add_child(_key)
	top.add_child(_label("Model"))
	_model = LineEdit.new()
	_model.custom_minimum_size.x = 170
	_model.text = _setting(MODEL_SETTING, DEFAULT_MODEL)
	top.add_child(_model)
	var save_btn := Button.new()
	save_btn.text = "Save"
	save_btn.tooltip_text = "Remember the key and model in your Godot editor settings."
	save_btn.pressed.connect(_save_settings_pressed)
	top.add_child(save_btn)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)

	# left: the conversation
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size.x = 320
	left.add_theme_constant_override("separation", 6)
	split.add_child(left)
	_transcript = RichTextLabel.new()
	_transcript.bbcode_enabled = true
	_transcript.selection_enabled = true
	_transcript.scroll_following = true
	_transcript.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_transcript.custom_minimum_size = Vector2(0, 220)
	left.add_child(_transcript)
	_input = TextEdit.new()
	_input.placeholder_text = "Say what you want, e.g. \"quit the game if a debugger is attached\". Ctrl+Enter sends."
	_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_input.custom_minimum_size = Vector2(0, 80)
	_input.gui_input.connect(_on_input_key)
	left.add_child(_input)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	left.add_child(btns)
	_send = Button.new()
	_send.text = "Send"
	_send.pressed.connect(_on_send)
	btns.add_child(_send)
	var new_chat := Button.new()
	new_chat.text = "New chat"
	new_chat.tooltip_text = "Forget the conversation. The code in the Code pane stays."
	new_chat.pressed.connect(_on_new_chat)
	btns.add_child(new_chat)
	_status = Label.new()
	_status.modulate = Color(1, 1, 1, 0.75)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	btns.add_child(_status)

	# right: the code template
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.custom_minimum_size.x = 320
	right.add_theme_constant_override("separation", 6)
	split.add_child(right)
	var head := _label("Code (edit it freely: your next message sends what is here)")
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(head)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 6)
	right.add_child(srow)
	_starter = OptionButton.new()
	for k in STARTERS:
		_starter.add_item(String(k))
	_starter.tooltip_text = "Offline starting templates. Works without an API key."
	srow.add_child(_starter)
	var load_btn := Button.new()
	load_btn.text = "Load template"
	load_btn.pressed.connect(_on_load_starter)
	srow.add_child(load_btn)
	_code = CodeEdit.new()
	_code.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_code.gutters_draw_line_numbers = true
	_code.indent_use_spaces = false
	_code.draw_tabs = true
	_code.custom_minimum_size = Vector2(0, 220)
	if ClassDB.class_exists("GDScriptSyntaxHighlighter"):
		var hl: Variant = ClassDB.instantiate("GDScriptSyntaxHighlighter")
		if hl is SyntaxHighlighter:
			_code.syntax_highlighter = hl
	_code.focus_exited.connect(_save_template)
	right.add_child(_code)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 6)
	right.add_child(crow)
	_add_button(crow, "Copy", _on_copy, "Copy the code to the clipboard.")
	_add_button(crow, "Save to project...", _on_save_pressed, "Write the code to a file in your project.")
	_add_button(crow, "Clear", _on_clear_code, "Empty the Code pane.")

	_http = HTTPRequest.new()
	_http.timeout = 120.0
	_http.request_completed.connect(_on_done)
	add_child(_http)
	_save_dialog = EditorFileDialog.new()
	_save_dialog.access = EditorFileDialog.ACCESS_RESOURCES
	_save_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
	_save_dialog.add_filter("*.gd", "GDScript")
	_save_dialog.add_filter("*.json", "JSON")
	_save_dialog.file_selected.connect(_on_save_file)
	add_child(_save_dialog)

	_code.text = _load_template()
	_append_chat("AntiCraft", "Ask for code in plain words. I put it in the Code pane. Edit it there or ask me to change it, and I will work from your latest version.", "#8c8c8c")


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


func _add_button(parent: Control, text: String, handler: Callable, tip: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(handler)
	parent.add_child(b)


# --- settings and the saved template -----------------------------------------------------------

func _setting(setting_name: String, fallback: String) -> String:
	var es := EditorInterface.get_editor_settings()
	if es != null and es.has_setting(setting_name):
		return String(es.get_setting(setting_name))
	return fallback


func _save_settings() -> void:
	var es := EditorInterface.get_editor_settings()
	if es == null:
		return
	es.set_setting(KEY_SETTING, _key.text.strip_edges())
	es.set_setting(MODEL_SETTING, _model.text.strip_edges())


func _save_settings_pressed() -> void:
	_save_settings()
	_status.text = "Saved to your editor settings."


func _load_template() -> String:
	if FileAccess.file_exists(TEMPLATE_PATH):
		return FileAccess.get_file_as_string(TEMPLATE_PATH)
	return String(STARTERS["Quit when not clean"])


func _save_template() -> void:
	if _code == null:
		return
	DirAccess.make_dir_recursive_absolute(DATA_DIR)
	var f := FileAccess.open(TEMPLATE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(_code.text)
		f.close()


# --- chat -----------------------------------------------------------------------------------------

func _on_input_key(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER) and k.is_command_or_control_pressed():
			_on_send()
			_input.accept_event()


func _append_chat(who: String, text: String, color: String) -> void:
	_transcript.append_text("[color=%s][b]%s[/b][/color]\n%s\n\n" % [color, who, text.replace("[", "[lb]")])


func _set_busy(on: bool) -> void:
	_busy = on
	_send.disabled = on
	_status.text = "Thinking..." if on else ""


func _on_new_chat() -> void:
	if _busy:
		return
	_history.clear()
	_transcript.clear()
	_append_chat("AntiCraft", "New chat. The code in the Code pane is kept and will be used as the template.", "#8c8c8c")


func _on_send() -> void:
	if _busy:
		return
	var text := _input.text.strip_edges()
	if text == "":
		return
	var key := _key.text.strip_edges()
	if key == "":
		_status.text = "Paste your API key at the top first."
		return
	var model := _model.text.strip_edges()
	if model == "":
		model = DEFAULT_MODEL
	_save_settings()
	_save_template()
	var content := text
	var code := _code.text.strip_edges()
	if code != "":
		if code.length() > MAX_CODE_CHARS:
			code = code.substr(0, MAX_CODE_CHARS)
		content += "\n\n<current_code>\n" + code + "\n</current_code>"
	_pending_text = text
	_history.append({"role": "user", "content": content})
	while _history.size() > MAX_HISTORY:
		_history.pop_front()
	while not _history.is_empty() and String((_history[0] as Dictionary)["role"]) != "user":
		_history.pop_front()
	_append_chat("You", text, "#7cc4ff")
	_input.text = ""
	_set_busy(true)
	var body := {"model": model, "max_tokens": 4096, "system": SYSTEM_PROMPT, "messages": _history}
	var headers := PackedStringArray(["content-type: application/json", "x-api-key: " + key, "anthropic-version: " + API_VERSION])
	var err := _http.request(API_URL, headers, HTTPClient.METHOD_POST, JSON.stringify(body))
	if err != OK:
		_fail("Could not start the request (error %d)." % err)


func _fail(message: String) -> void:
	_set_busy(false)
	# take the unanswered message back out so the conversation stays valid, and give the text back
	if not _history.is_empty() and String((_history[_history.size() - 1] as Dictionary)["role"]) == "user":
		_history.pop_back()
	_input.text = _pending_text
	_append_chat("Error", message, "#ff5a5a")
	_status.text = message


func _on_done(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("Could not reach the API (network error %d). Check your connection." % result)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		_fail("Unexpected reply from the API (HTTP %d)." % response_code)
		return
	var data: Dictionary = parsed
	if response_code != 200:
		var msg := "The API said HTTP %d." % response_code
		if data.get("error") is Dictionary:
			msg = String((data["error"] as Dictionary).get("message", msg))
		_fail(msg)
		return
	var text := ""
	for block in (data.get("content", []) as Array):
		if block is Dictionary and String((block as Dictionary).get("type", "")) == "text":
			text += String((block as Dictionary).get("text", ""))
	if text.strip_edges() == "":
		_fail("The reply was empty. Try again.")
		return
	_set_busy(false)
	# keep the history small: the sent code is not repeated in later turns
	if not _history.is_empty():
		(_history[_history.size() - 1] as Dictionary)["content"] = _pending_text
	_history.append({"role": "assistant", "content": text})
	var matches := _fence.search_all(text)
	var shown := text
	if not matches.is_empty():
		var last := matches[matches.size() - 1] as RegExMatch
		_code.text = last.get_string(1).strip_edges(false, true) + "\n"
		_save_template()
		shown = _fence.sub(text, "[code is in the Code pane]", true)
	_append_chat("AntiCraft", shown.strip_edges(), "#43c463")


# --- code pane buttons ----------------------------------------------------------------------------

func _on_load_starter() -> void:
	var k := _starter.get_item_text(_starter.selected)
	if STARTERS.has(k):
		_code.text = String(STARTERS[k])
		_save_template()
		_status.text = "Loaded \"%s\"." % k


func _on_copy() -> void:
	DisplayServer.clipboard_set(_code.text)
	_status.text = "Code copied."


func _on_clear_code() -> void:
	_code.text = ""
	_save_template()


func _on_save_pressed() -> void:
	var is_json := _code.text.strip_edges().begins_with("{")
	_save_dialog.current_dir = "res://"
	_save_dialog.current_file = "anticraft_signatures.json" if is_json else "anticraft_setup.gd"
	_save_dialog.popup_centered_ratio(0.6)


func _on_save_file(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_status.text = "Could not save %s (error %d)." % [path, FileAccess.get_open_error()]
		return
	f.store_string(_code.text)
	f.close()
	_status.text = "Saved %s" % path
	EditorInterface.get_resource_filesystem().scan()
