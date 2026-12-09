@tool
extends RefCounted
## SPS (plug and socket) inside Zetra Blue. SpsPlug and SpsSocket register through class_name, so they
## appear in Add Node without this module. This module adds Project > Tools > "SPS: Import Unity
## Package (.unitypackage)...", the SPS importer that converts textures, models, audio and .mat files.
## (VRC Bridge has its own Python-based .unitypackage import; the two do not interfere.)

const UnityPackage := preload("res://addons/zetra_blue/sps/importer/unity_package.gd")
const MENU_NAME := "SPS: Import Unity Package (.unitypackage)..."

var _p: EditorPlugin
var _file_dialog: EditorFileDialog
var _options_dialog: ConfirmationDialog
var _dest_edit: LineEdit
var _materials_check: CheckBox
var _report_dialog: AcceptDialog
var _report_text: TextEdit
var _package_path := ""


func enter(plugin: EditorPlugin) -> void:
	_p = plugin
	_p.add_tool_menu_item(MENU_NAME, _open_file_dialog)
	var base := EditorInterface.get_base_control()

	_file_dialog = EditorFileDialog.new()
	_file_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "Choose a Unity package"
	_file_dialog.add_filter("*.unitypackage", "Unity package")
	_file_dialog.file_selected.connect(_on_package_chosen)
	base.add_child(_file_dialog)

	_options_dialog = ConfirmationDialog.new()
	_options_dialog.title = "SPS: Import Unity Package"
	_options_dialog.ok_button_text = "Import"
	var box := VBoxContainer.new()
	var label := Label.new()
	label.text = "Destination folder (a sub-folder named after the package is created inside):"
	box.add_child(label)
	_dest_edit = LineEdit.new()
	_dest_edit.text = "res://unity_import"
	_dest_edit.custom_minimum_size.x = 420
	box.add_child(_dest_edit)
	_materials_check = CheckBox.new()
	_materials_check.text = "Convert Unity materials to Godot materials"
	_materials_check.button_pressed = true
	box.add_child(_materials_check)
	_options_dialog.add_child(box)
	_options_dialog.confirmed.connect(_run_import)
	base.add_child(_options_dialog)

	_report_dialog = AcceptDialog.new()
	_report_dialog.title = "Unity import report"
	_report_dialog.min_size = Vector2i(640, 420)
	_report_text = TextEdit.new()
	_report_text.editable = false
	_report_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_report_dialog.add_child(_report_text)
	base.add_child(_report_dialog)


func exit() -> void:
	if _p != null:
		_p.remove_tool_menu_item(MENU_NAME)
	for dialog in [_file_dialog, _options_dialog, _report_dialog]:
		if is_instance_valid(dialog):
			dialog.queue_free()


func _open_file_dialog() -> void:
	_file_dialog.popup_file_dialog()


func _on_package_chosen(path: String) -> void:
	_package_path = path
	_options_dialog.popup_centered()


func _run_import() -> void:
	var dest := _dest_edit.text.strip_edges()
	if not dest.begins_with("res://"):
		dest = "res://unity_import"
	# Large packages block the editor while they unpack; let the dialog close first.
	await EditorInterface.get_base_control().get_tree().process_frame
	var report := UnityPackage.import_package(_package_path, dest, _materials_check.button_pressed)
	_report_text.text = UnityPackage.format_report(report)
	EditorInterface.get_resource_filesystem().scan()
	_report_dialog.popup_centered()
