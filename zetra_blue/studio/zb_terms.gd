@tool
extends RefCounted
## First-run agreement. The first time a Zetra tab is opened, a pop-up asks the person to tick one box saying
## they are 18 or older and agree to the EULA, Policies and Terms of Service, then press I Agree. The click is
## stored (date, time, version and a fingerprint of the three texts) in a small file in the computer's own
## config folder, so it is asked once per computer, not once per project. If the texts change (or TERMS_VERSION
## is raised) the pop-up appears once more. The texts are read from the same docs/*.md files as the EULA,
## Policies and Terms of Service pages in the White tab, so there is only one copy to keep.
## Note: this file lives on the person's own computer, so it records the click on that computer only.

const TERMS_VERSION := "1.0"
const DOC_DIR := "res://addons/zetra_blue/docs/"
## [name, file in docs/]
const DOCS := [["EULA", "EULA.md"], ["Policies", "POLICIES.md"], ["Terms of Service", "TERMS_OF_SERVICE.md"]]
const SESSION_META := "zetra_terms_ok"

static var prompting := false


## Fingerprint of the version and the three texts. Any edit to them changes it, so the pop-up comes back.
static func docs_hash() -> String:
	var all := TERMS_VERSION
	for d in DOCS:
		all += "\n" + FileAccess.get_file_as_string(DOC_DIR + String(d[1]))
	return all.sha256_text()


static func store_path() -> String:
	var dir := OS.get_config_dir().path_join("zetra_blue")
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	if not DirAccess.dir_exists_absolute(dir):
		return "user://zetra_terms_acceptance.cfg"
	return dir.path_join("terms_acceptance.cfg")


static func is_accepted() -> bool:
	var h := docs_hash()
	if Engine.has_meta(SESSION_META) and String(Engine.get_meta(SESSION_META)) == h:
		return true
	var cf := ConfigFile.new()
	if cf.load(store_path()) != OK:
		return false
	return String(cf.get_value("terms", "version", "")) == TERMS_VERSION and String(cf.get_value("terms", "hash", "")) == h


## Writes the acceptance (and keeps every earlier one in "history").
static func record() -> void:
	var h := docs_hash()
	Engine.set_meta(SESSION_META, h)
	var path := store_path()
	var cf := ConfigFile.new()
	cf.load(path)
	var history: Array = cf.get_value("terms", "history", [])
	var entry := {
		"version": TERMS_VERSION,
		"hash": h,
		"accepted_at_utc": Time.get_datetime_string_from_system(true),
		"accepted_at_local": Time.get_datetime_string_from_system(false),
		"unix_time": Time.get_unix_time_from_system(),
		"ticked": "18 or older; read and agree to the EULA, Policies and Terms of Service",
	}
	history.append(entry)
	cf.set_value("terms", "version", TERMS_VERSION)
	cf.set_value("terms", "hash", h)
	cf.set_value("terms", "accepted_at_utc", entry["accepted_at_utc"])
	cf.set_value("terms", "history", history)
	if cf.save(path) != OK:
		push_warning("Zetra: could not save the agreement to %s. It is remembered until Godot closes." % path)


## Shows the pop-up under `host`. on_accept runs after the box was ticked and I Agree pressed (and the click
## is stored). Declining or closing the pop-up leaves things locked.
static func show_dialog(host: Node, on_accept: Callable) -> void:
	if prompting:
		return
	prompting = true
	var dlg := ConfirmationDialog.new()
	dlg.title = "Zetra: please read and agree"
	dlg.ok_button_text = "I Agree"
	dlg.cancel_button_text = "Decline"
	dlg.min_size = Vector2i(540, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	dlg.add_child(box)

	var intro := Label.new()
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size.x = 500
	intro.text = "Zetra Blue comes from a private company. Before you use it, read the three pages below. You need to agree to all of them."
	box.add_child(intro)
	for d in DOCS:
		var b := Button.new()
		b.text = "Read the %s" % String(d[0])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_read.bind(dlg, String(d[0]), String(d[1])))
		box.add_child(b)

	var chk := CheckBox.new()
	chk.text = "I am 18 or older, and I have read and agree to the EULA, Policies and Terms of Service."
	chk.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chk.custom_minimum_size.x = 500
	box.add_child(chk)

	var ok := dlg.get_ok_button()
	ok.disabled = true
	chk.toggled.connect(func(on: bool) -> void: ok.disabled = not on)
	dlg.confirmed.connect(_accepted.bind(dlg, on_accept))
	dlg.canceled.connect(_closed.bind(dlg))
	host.add_child(dlg)
	dlg.popup_centered()


static func _accepted(dlg: Window, on_accept: Callable) -> void:
	record()
	prompting = false
	dlg.queue_free()
	if on_accept.is_valid():
		on_accept.call()


static func _closed(dlg: Window) -> void:
	prompting = false
	dlg.queue_free()


## A reading window for one of the three texts, opened on top of the agreement pop-up.
static func _read(host: Node, title: String, file: String) -> void:
	var r := AcceptDialog.new()
	r.title = title
	r.ok_button_text = "Close"
	r.min_size = Vector2i(720, 520)
	var t := RichTextLabel.new()
	t.custom_minimum_size = Vector2(680, 430)
	t.selection_enabled = true
	var text := FileAccess.get_file_as_string(DOC_DIR + file)
	t.text = text if text != "" else "docs/%s is missing. Reinstall Zetra Blue." % file
	r.add_child(t)
	r.confirmed.connect(r.queue_free)
	r.canceled.connect(r.queue_free)
	host.add_child(r)
	r.popup_centered()
