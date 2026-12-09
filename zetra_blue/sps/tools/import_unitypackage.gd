extends SceneTree
## Command-line import, useful for big packages:
##   godot --headless --path <project> -s res://addons/zetra_blue/sps/tools/import_unitypackage.gd -- <file.unitypackage> [res://dest_folder]

const UnityPackage := preload("res://addons/zetra_blue/sps/importer/unity_package.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Usage: -- <file.unitypackage> [res://dest_folder]")
		quit(2)
		return
	var dest := args[1] if args.size() > 1 else "res://unity_import"
	var report := UnityPackage.import_package(args[0], dest, true)
	print(UnityPackage.format_report(report))
	quit(0 if report["ok"] else 1)
