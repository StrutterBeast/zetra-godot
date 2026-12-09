@tool
extends RefCounted
## Keeps every pop-up (drop-down menus, option lists, dialogs) inside the Godot window while a Zetra tab is
## open. Godot normally opens pop-ups as separate operating-system windows, which float over other programs
## (a browser, say) when the editor is behind them. With "embed sub-windows" on, they are drawn inside the
## editor window and can never cover anything else, also in full screen. The setting is put back when the
## Zetra tab is left. Original code.

const META_OWNER := "zb_embed_owner"
const META_PREV := "zb_embed_prev"


static func acquire(owner: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var root := tree.root
	if not root.has_meta(META_OWNER):
		root.set_meta(META_PREV, root.gui_embed_subwindows)
	root.set_meta(META_OWNER, owner.get_instance_id())
	root.gui_embed_subwindows = true


static func release(owner: Object) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var root := tree.root
	if root.has_meta(META_OWNER) and int(root.get_meta(META_OWNER)) == owner.get_instance_id():
		root.gui_embed_subwindows = bool(root.get_meta(META_PREV, false))
		root.remove_meta(META_OWNER)
		root.remove_meta(META_PREV)
