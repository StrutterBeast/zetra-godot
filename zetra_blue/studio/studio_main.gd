@tool
extends VBoxContainer
## The content of one Zetra workspace tab (Blue, Red, Green, White, Gray or Black).
## A top bar with a coloured name chip and one toggle button per editor, and the active editor
## underneath. A workspace with no editors shows a "Coming soon" page instead.
## Same layout idea as Dialogic 2's tab.
##
## Editors are found across workspaces: studio.open_editor("vn_builder") switches to the tab that
## owns that editor (through the registry kept in Engine meta "zetra_workspaces").

const ZBLook := preload("res://addons/zetra_blue/studio/zb_look.gd")
const ZBEmbed := preload("res://addons/zetra_blue/studio/zb_embed.gd")
const ZBPicker := preload("res://addons/zetra_blue/studio/zb_picker.gd")
const ZBTerms := preload("res://addons/zetra_blue/studio/zb_terms.gd")
const EditorBase := preload("res://addons/zetra_blue/studio/studio_editor.gd")
const OverviewEditor := preload("res://addons/zetra_blue/studio/overview_editor.gd")
const PatchNotesEditor := preload("res://addons/zetra_blue/studio/patchnotes_editor.gd")
const EulaEditor := preload("res://addons/zetra_blue/studio/eula_editor.gd")
const PoliciesEditor := preload("res://addons/zetra_blue/studio/policies_editor.gd")
const TermsEditor := preload("res://addons/zetra_blue/studio/terms_editor.gd")
const VNBuilderEditor := preload("res://addons/zetra_blue/vn/vn_builder_editor.gd")
const PhotoCraftEditor := preload("res://addons/zetra_blue/photocraft/photocraft_editor.gd")
const VectorCraftEditor := preload("res://addons/zetra_blue/vectorcraft/vectorcraft_editor.gd")
const EffectCraftEditor := preload("res://addons/zetra_blue/effectcraft/effectcraft_editor.gd")
const ZiaEditor := preload("res://addons/zetra_blue/zia/zia_editor.gd")
const FexCraftEditor := preload("res://addons/zetra_blue/fexcraft/fexcraft_editor.gd")
const FilmCraftEditor := preload("res://addons/zetra_blue/filmcraft/filmcraft_editor.gd")

const REGISTRY_KEY := "zetra_workspaces"

## v2.2.0+ editors are loaded by path at run time, so a script error in one of them can never stop the
## older editors (or the tab) from loading: it is skipped with a warning instead.
const LAZY_EDITORS := {
	"animator": "res://addons/zetra_blue/animator/animator_editor.gd",
	"textures": "res://addons/zetra_blue/textures/texture_editor.gd",
	"terrain": "res://addons/zetra_blue/xr/terrain_editor.gd",
	"openxr": "res://addons/zetra_blue/xr/openxr_editor.gd",
	"godoban": "res://addons/zetra_blue/godoban/godoban_editor.gd",
	"lightcraft": "res://addons/zetra_blue/lightcraft/lightcraft_editor.gd",
	"soundcraft": "res://addons/zetra_blue/sound/soundcraft_editor.gd",
	"dotcraft": "res://addons/zetra_blue/dotcraft/dotcraft_editor.gd",
	"dazcraft": "res://addons/zetra_blue/daz/daz_editor.gd",
	"graphcraft": "res://addons/zetra_blue/sci/tools/graphcraft.gd",
	"rostercraft": "res://addons/zetra_blue/army/tools/rostercraft.gd",
	"factioncraft": "res://addons/zetra_blue/army/tools/factioncraft.gd",
	"formationcraft": "res://addons/zetra_blue/army/tools/formationcraft.gd",
	"battlemapcraft": "res://addons/zetra_blue/army/tools/battlemapcraft.gd",
	"missioncraft": "res://addons/zetra_blue/army/tools/missioncraft.gd",
	"doctrinecraft": "res://addons/zetra_blue/army/tools/doctrinecraft.gd",
	"supplycraft": "res://addons/zetra_blue/army/tools/supplycraft.gd",
	"combatcraft": "res://addons/zetra_blue/army/tools/combatcraft.gd",
	"matrixcraft": "res://addons/zetra_blue/sci/tools/matrixcraft.gd",
	"statcraft": "res://addons/zetra_blue/sci/tools/statcraft.gd",
	"fieldcraft": "res://addons/zetra_blue/sci/tools/fieldcraft.gd",
	"orbitcraft": "res://addons/zetra_blue/sci/tools/orbitcraft.gd",
	"chemcraft": "res://addons/zetra_blue/sci/tools/chemcraft.gd",
	"unitcraft": "res://addons/zetra_blue/sci/tools/unitcraft.gd",
	"seqcraft": "res://addons/zetra_blue/sci/tools/seqcraft.gd",
	"gencraft": "res://addons/zetra_blue/sci/tools/gencraft.gd",
	"cellcraft": "res://addons/zetra_blue/sci/tools/cellcraft.gd",
	"molcraft": "res://addons/zetra_blue/sci/tools/molcraft.gd",
	"structcraft": "res://addons/zetra_blue/sci/tools/structcraft.gd",
	"circuitcraft": "res://addons/zetra_blue/sci/tools/circuitcraft.gd",
	"controlcraft": "res://addons/zetra_blue/sci/tools/controlcraft.gd",
}

## Drop-in editors (v2.9.0): each one is a single optional file. If the file exists when the editor
## starts, its button is added to the named workspace; if it does not exist, nothing happens (no
## warning), so deleting the file removes the tool. A script error skips just that tool.
const DROP_INS := [
	{"workspace": "blue", "id": "blecraft", "path": "res://addons/zetra_blue/blecraft/blecraft_editor.gd"},
	{"workspace": "blue", "id": "paintcraft", "path": "res://addons/zetra_blue/paintcraft/paintcraft_editor.gd"},
	{"workspace": "green", "id": "logocraft", "path": "res://addons/zetra_blue/logocraft/logocraft_editor.gd"},
	{"workspace": "green", "id": "avatarc", "path": "res://addons/zetra_blue/avatarc/avatarc_editor.gd"},
	{"workspace": "green", "id": "tpl_mmo", "path": "res://addons/zetra_blue/templates/tpl_mmo.gd"},
	{"workspace": "green", "id": "tpl_rpg", "path": "res://addons/zetra_blue/templates/tpl_rpg.gd"},
	{"workspace": "green", "id": "tpl_blockgame", "path": "res://addons/zetra_blue/templates/tpl_blockgame.gd"},
	{"workspace": "green", "id": "tpl_pixel2d", "path": "res://addons/zetra_blue/templates/tpl_pixel2d.gd"},
	{"workspace": "green", "id": "tpl_shooter", "path": "res://addons/zetra_blue/templates/tpl_shooter.gd"},
	{"workspace": "green", "id": "tpl_tower", "path": "res://addons/zetra_blue/templates/tpl_tower.gd"},
	{"workspace": "green", "id": "tpl_racing", "path": "res://addons/zetra_blue/templates/tpl_racing.gd"},
	{"workspace": "green", "id": "tpl_cards", "path": "res://addons/zetra_blue/templates/tpl_cards.gd"},
	{"workspace": "green", "id": "tpl_farm", "path": "res://addons/zetra_blue/templates/tpl_farm.gd"},
	{"workspace": "green", "id": "tpl_roguelike", "path": "res://addons/zetra_blue/templates/tpl_roguelike.gd"},
	{"workspace": "green", "id": "tpl_adventure", "path": "res://addons/zetra_blue/templates/tpl_adventure.gd"},
	{"workspace": "green", "id": "tpl_rhythm", "path": "res://addons/zetra_blue/templates/tpl_rhythm.gd"},
	{"workspace": "green", "id": "tpl_vnrpg", "path": "res://addons/zetra_blue/templates/tpl_vnrpg.gd"},
	{"workspace": "green", "id": "tpl_packs", "path": "res://addons/zetra_blue/templates/tpl_packs.gd"},
	{"workspace": "green", "id": "tpl_mapedit", "path": "res://addons/zetra_blue/templates/tpl_mapedit.gd"},
	{"workspace": "green", "id": "uicraft", "path": "res://addons/zetra_blue/uicraft/uicraft_editor.gd"},
	{"workspace": "green", "id": "questcraft", "path": "res://addons/zetra_blue/questcraft/questcraft_editor.gd"},
	{"workspace": "green", "id": "dialogcraft", "path": "res://addons/zetra_blue/dialogcraft/dialogcraft_editor.gd"},
	{"workspace": "green", "id": "achievecraft", "path": "res://addons/zetra_blue/kit/tools/achievecraft.gd"},
	{"workspace": "green", "id": "itemcraft", "path": "res://addons/zetra_blue/kit/tools/itemcraft.gd"},
	{"workspace": "green", "id": "lootcraft", "path": "res://addons/zetra_blue/kit/tools/lootcraft.gd"},
	{"workspace": "green", "id": "configcraft", "path": "res://addons/zetra_blue/kit/tools/configcraft.gd"},
	{"workspace": "green", "id": "actorcraft", "path": "res://addons/zetra_blue/kit/tools/actorcraft.gd"},
	{"workspace": "green", "id": "weathercraft", "path": "res://addons/zetra_blue/kit/tools/weathercraft.gd"},
	{"workspace": "green", "id": "inputcraft", "path": "res://addons/zetra_blue/kit/tools/inputcraft.gd"},
	{"workspace": "green", "id": "audiocraft", "path": "res://addons/zetra_blue/kit/tools/audiocraft.gd"},
	{"workspace": "green", "id": "fontcraft", "path": "res://addons/zetra_blue/kit/tools/fontcraft.gd"},
	{"workspace": "green", "id": "cutscenecraft", "path": "res://addons/zetra_blue/kit/tools/cutscenecraft.gd"},
	{"workspace": "green", "id": "tilesetcraft", "path": "res://addons/zetra_blue/kit/tools/tilesetcraft.gd"},
	{"workspace": "green", "id": "spritecraft", "path": "res://addons/zetra_blue/kit/tools/spritecraft.gd"},
	{"workspace": "green", "id": "levelcraft", "path": "res://addons/zetra_blue/kit/tools/levelcraft.gd"},
	{"workspace": "green", "id": "navcraft", "path": "res://addons/zetra_blue/kit/tools/navcraft.gd"},
	{"workspace": "green", "id": "bakecraft", "path": "res://addons/zetra_blue/kit/tools/bakecraft.gd"},
	{"workspace": "green", "id": "profilecraft", "path": "res://addons/zetra_blue/kit/tools/profilecraft.gd"},
	{"workspace": "red", "id": "deckcraft", "path": "res://addons/zetra_blue/deckcraft/deckcraft_editor.gd"},
	{"workspace": "red", "id": "anticraft", "path": "res://addons/zetra_blue/anticraft/anticraft_editor.gd"},
	{"workspace": "red", "id": "obcraft", "path": "res://addons/zetra_blue/obcraft/obcraft_editor.gd"},
	{"workspace": "red", "id": "vtubercraft", "path": "res://addons/zetra_blue/vtubercraft/vtubercraft_editor.gd"},
	{"workspace": "red", "id": "dropcraft", "path": "res://addons/zetra_blue/dropcraft/dropcraft_editor.gd"},
]

## editor id -> script. A workspace lists the ids it holds (see workspaces.gd).
const EDITOR_SCRIPTS := {
	"overview": OverviewEditor,
	"patchnotes": PatchNotesEditor,
	"eula": EulaEditor,
	"policies": PoliciesEditor,
	"terms": TermsEditor,
	"vn_builder": VNBuilderEditor,
	"photocraft": PhotoCraftEditor,
	"vectorcraft": VectorCraftEditor,
	"effectcraft": EffectCraftEditor,
	"zia": ZiaEditor,
	"fexcraft": FexCraftEditor,
	"filmcraft": FilmCraftEditor,
}

var _cfg: Dictionary = {"id": "blue", "title": "Zetra Blue", "subtitle": "", "accent": Color("5aa9ff"), "editors": []}
var _bar: HBoxContainer
var _body: PanelContainer
var _editors: Dictionary = {}
var _buttons: Dictionary = {}
var _group := ButtonGroup.new()
var _current: EditorBase = null
var _active_id := ""
var _menus: Array = []  # menu-bar layout only: {title, ids, button, popup} per drop-down
var _default_id := ""
var _lock_panel: Control = null  # shown instead of the tools until the agreement is accepted (zb_terms.gd)


## Call before the node enters the tree. See workspaces.gd for the keys.
func setup(config: Dictionary) -> void:
	_cfg = config


func get_tab_name() -> String:
	return String(_cfg.get("title", "Zetra"))


func is_coming_soon() -> bool:
	return (_cfg.get("editors", []) as Array).is_empty()


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 4)
	add_child(_bar)

	# Name chip in the workspace colour (readable text on dark and light colours).
	var accent: Color = _cfg.get("accent", Color("5aa9ff"))
	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = accent
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	if accent.get_luminance() < 0.12:
		sb.border_color = Color(0.55, 0.55, 0.55)  # keep a black chip visible on a dark editor theme
		sb.set_border_width_all(1)
	chip.add_theme_stylebox_override("panel", sb)
	var title := Label.new()
	title.text = get_tab_name()
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color.BLACK if accent.get_luminance() > 0.35 else Color.WHITE)
	chip.add_child(title)
	_bar.add_child(chip)
	_bar.add_child(VSeparator.new())

	_body = PanelContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_body)

	var ids: Array = _cfg.get("editors", [])
	if ids.is_empty():
		_build_coming_soon()
		return
	for id in ids:
		var script = EDITOR_SCRIPTS.get(String(id))
		if script == null and LAZY_EDITORS.has(String(id)):
			var lazy := load(String(LAZY_EDITORS[String(id)])) as GDScript
			if lazy != null and lazy.can_instantiate():
				script = lazy
			else:
				push_warning("Zetra: could not load the '%s' editor (script error, see the Output panel). The other editors still work." % id)
				continue
		if script == null:
			push_warning("Zetra: unknown editor '%s' in workspace %s" % [id, get_tab_name()])
			continue
		register_editor(script.new())
	_load_drop_ins()
	if (_cfg.get("menus", []) as Array).is_empty():
		_arrange_bar()
	else:
		_arrange_menus()
	if _default_id == "":
		_default_id = String(ids[0])
	_terms_gate()


## First-run agreement: until the EULA, Policies and Terms of Service were accepted on this computer, the tools
## are replaced by a short notice and the agreement pop-up is shown (see zb_terms.gd).
func _terms_gate() -> void:
	if ZBTerms.is_accepted():
		return
	_set_locked(true)
	if not visibility_changed.is_connected(_on_gate_visibility):
		visibility_changed.connect(_on_gate_visibility)
	if is_visible_in_tree():
		_terms_prompt.call_deferred()


func _on_gate_visibility() -> void:
	if _lock_panel == null:
		return
	if ZBTerms.is_accepted():
		_set_locked(false)
	elif is_visible_in_tree():
		_terms_prompt.call_deferred()


func _terms_prompt() -> void:
	if _lock_panel != null and is_inside_tree():
		ZBTerms.show_dialog(self, _on_terms_accepted)


func _on_terms_accepted() -> void:
	_set_locked(false)


func _set_locked(on: bool) -> void:
	if on:
		if _lock_panel != null:
			return
		_bar.visible = false
		_body.visible = false
		var p := PanelContainer.new()
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 12)
		p.add_child(v)
		var l := Label.new()
		l.text = "Zetra Blue is locked until you read and agree to the EULA, Policies and Terms of Service."
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		var b := Button.new()
		b.text = "Review and agree"
		b.pressed.connect(_terms_prompt)
		row.add_child(b)
		_lock_panel = p
		add_child(p)
	else:
		if _lock_panel != null:
			_lock_panel.queue_free()
			_lock_panel = null
		_bar.visible = true
		_body.visible = true


## Adds every drop-in tool whose file exists and that belongs to this workspace.
func _load_drop_ins() -> void:
	for d in DROP_INS:
		var entry: Dictionary = d
		if String(entry["workspace"]) != String(_cfg.get("id", "")):
			continue
		var id := String(entry["id"])
		var path := String(entry["path"])
		if _editors.has(id) or not FileAccess.file_exists(path):
			continue
		var script := load(path) as GDScript
		if script == null or not script.can_instantiate():
			push_warning("Zetra: found %s but it has a script error (see the Output panel). The other editors still work." % path)
			continue
		register_editor(script.new())


## Puts the tool buttons into the captioned groups from workspaces.gd ("groups"), so a busy tab reads as
## Story | Effects | Characters ... instead of one long row. Does nothing for a workspace without groups.
func _arrange_bar() -> void:
	var groups: Array = _cfg.get("groups", [])
	if groups.is_empty():
		return
	var accent: Color = _cfg.get("accent", Color("5aa9ff"))
	var placed := {}
	var layout: Array = []
	for g in groups:
		var members: Array = []
		for id in (g[1] as Array):
			if _buttons.has(String(id)):
				members.append(String(id))
				placed[String(id)] = true
		if not members.is_empty():
			layout.append([String(g[0]), members])
	var rest: Array = []
	for id in _buttons.keys():
		if not placed.has(String(id)):
			rest.append(String(id))
	if not rest.is_empty():
		layout.append(["More", rest])
	for id in _buttons.keys():
		_bar.remove_child(_buttons[id])
	var first := true
	for entry in layout:
		if not first:
			_bar.add_child(VSeparator.new())
		first = false
		var caption := Label.new()
		caption.text = String(entry[0]).to_upper()
		caption.add_theme_font_size_override("font_size", 11)
		caption.add_theme_color_override("font_color", accent.darkened(0.1) if accent.get_luminance() > 0.15 else Color(0.6, 0.6, 0.6))
		caption.modulate = Color(1, 1, 1, 0.9)
		caption.tooltip_text = "%s tools" % String(entry[0])
		_bar.add_child(caption)
		for id in (entry[1] as Array):
			_bar.add_child(_buttons[id])


## Menu-bar layout, Photoshop style. Each entry of "menus" in workspaces.gd ([title, [editor ids]])
## becomes a drop-down button on the bar. Picking a tool from its list opens that tool in the area
## under the bar, and the button then shows which tool is open ("TeaCraft: PhotoCraft"). A tool
## that no menu lists (AntiCraft, say) keeps its own plain button after the menus, so nothing
## becomes unreachable.
func _arrange_menus() -> void:
	var placed := {}
	for id in _buttons.keys():
		var b := _btn(String(id))
		if b != null and b.get_parent() == _bar:
			_bar.remove_child(b)
	for m in (_cfg.get("menus", []) as Array):
		var members: Array = []
		for id in (m[1] as Array):
			if _editors.has(String(id)) and not placed.has(String(id)):
				members.append(String(id))
				placed[String(id)] = true
		if not members.is_empty():
			_add_menu(String(m[0]), members, (m as Array).size() > 2 and String(m[2]) == "picker")
	var rest: Array = []
	for id in _buttons.keys():
		if not placed.has(String(id)):
			rest.append(String(id))
	if not rest.is_empty():
		_bar.add_child(VSeparator.new())
		for id in rest:
			_bar.add_child(_buttons[id])


## Template picker categories (Green > Templates): [tab, [editor ids]]. Anything a menu lists that is
## not here lands on an "Other" tab, so a new template is never hidden.
const PICKER_TABS := [
	["Story", ["vn_builder", "tpl_adventure", "tpl_vnrpg"]],
	["Action", ["tpl_shooter", "tpl_racing", "tpl_pixel2d", "tpl_rhythm"]],
	["RPG & Online", ["tpl_rpg", "tpl_mmo", "tpl_roguelike"]],
	["Strategy & Sim", ["tpl_tower", "tpl_cards", "tpl_farm", "tpl_blockgame"]],
	["Tools", ["tpl_packs", "tpl_mapedit"]],
]


## A category button that opens the pop-up (New Document style: tabs, cards, Create / Close) before the
## chosen tool is opened.
func _add_picker_menu(title: String, ids: Array) -> void:
	var accent: Color = _cfg.get("accent", Color("5aa9ff"))
	var used := {}
	var cats: Array = []
	for t in PICKER_TABS:
		var items: Array = []
		for id in (t[1] as Array):
			if ids.has(id):
				items.append(_picker_item(String(id), accent))
				used[id] = true
		if not items.is_empty():
			cats.append([String(t[0]), items])
	var other: Array = []
	for id in ids:
		if not used.has(id):
			other.append(_picker_item(String(id), accent))
	if not other.is_empty():
		cats.append(["Other", other])
	var dlg := ZBPicker.new()
	dlg.setup("New " + title.trim_suffix("s").to_lower(), cats)
	dlg.picked.connect(func(id: String): open_editor(id))
	add_child(dlg)
	var mb := Button.new()
	mb.flat = true
	mb.tooltip_text = "%s: choose one to build" % title
	mb.pressed.connect(func(): dlg.open())
	_bar.add_child(mb)
	_menus.append({"title": title, "ids": ids, "button": mb, "popup": null})
	_refresh_menus(_active_id)


func _picker_item(id: String, accent: Color) -> Dictionary:
	var ed := _editors[id] as EditorBase
	var sub := ""
	if ed.has_method("_def"):
		sub = String((ed.call("_def") as Dictionary).get("blurb", ""))
		if sub.length() > 90:
			sub = sub.substr(0, sub.rfind(" ", 90)).rstrip(".,; ") + "…"
	var item := {"id": id, "name": ed._get_title(), "sub": sub, "color": accent}
	var icon: Texture2D = _btn(id).icon if _btn(id) != null else null
	if icon != null:
		item["icon"] = icon
	return item


func _add_menu(title: String, ids: Array, picker: bool = false) -> void:
	if picker:
		_add_picker_menu(title, ids)
		return
	var mb := MenuButton.new()
	mb.flat = true
	mb.switch_on_hover = true
	mb.tooltip_text = "%s: pick a tool" % title
	var pm := mb.get_popup()
	for i in ids.size():
		var id := String(ids[i])
		pm.add_radio_check_item((_editors[id] as EditorBase)._get_title(), i)
		var icon: Texture2D = _btn(id).icon if _btn(id) != null else null
		if icon != null:
			pm.set_item_icon(i, icon)
	pm.id_pressed.connect(func(index: int): open_editor(String(ids[index])))
	_bar.add_child(mb)
	_menus.append({"title": title, "ids": ids, "button": mb, "popup": pm})
	_refresh_menus(_active_id)


## Updates every menu button's label and the tick in its list for the tool that is open.
func _refresh_menus(active_id: String) -> void:
	var accent: Color = _cfg.get("accent", Color("5aa9ff"))
	for m in _menus:
		var ids: Array = m["ids"]
		var mb := m["button"] as Button
		var pm := m["popup"] as PopupMenu
		var on := ids.has(active_id)
		if pm != null:
			for i in ids.size():
				pm.set_item_checked(i, String(ids[i]) == active_id)
		var label := String(m["title"])
		if on:
			if ids.size() > 1:
				label += ": " + (_editors[active_id] as EditorBase)._get_title()
			mb.add_theme_color_override("font_color", accent)
			mb.add_theme_color_override("font_hover_color", accent)
		else:
			mb.remove_theme_color_override("font_color")
			mb.remove_theme_color_override("font_hover_color")
		mb.text = label + " ▾"


func _build_coming_soon() -> void:
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	center.add_child(box)
	var big := Label.new()
	big.text = "Coming soon"
	big.add_theme_font_size_override("font_size", 40)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(big)
	var sub := Label.new()
	sub.text = String(_cfg.get("subtitle", ""))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.65)
	box.add_child(sub)
	var note_text := String(_cfg.get("note", ""))
	if note_text != "":
		var note := Label.new()
		note.text = note_text
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_color_override("font_color", _cfg.get("accent", Color("5aa9ff")))
		box.add_child(note)


func register_editor(editor: EditorBase) -> void:
	var id := editor._get_id()
	editor.studio = self
	editor.visible = false
	editor.size_flags_vertical = Control.SIZE_EXPAND_FILL
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(editor)
	# The shared look goes only on pages that need it. Tools with a finished layout of their own (PhotoCraft,
	# VectorCraft, ...) keep their own spacing, because the shared button and panel padding made their tool
	# belts wider with a gap at the front. The Visual Novel Builder is the one finished tool that uses it.
	if not ZBLook.FINISHED.has(id) or id == "vn_builder":
		editor.theme = ZBLook.make_theme(_cfg.get("accent", Color("5aa9ff")))
	elif ZBLook.COMPACT.has(id):
		# Same layout, same sizes: only the colours, borders and highlights of the shared look.
		editor.theme = ZBLook.make_theme(_cfg.get("accent", Color("5aa9ff")), true)
	editor._register()
	if not ZBLook.FINISHED.has(id) and not (id.begins_with("tpl_") and id != "tpl_mapedit"):   # templates build their own docks
		ZBLook.organize(editor, editor._get_title())   # docks, toolbars and a title bar in the ObCraft style
	_editors[id] = editor
	_set_registry(id, self)
	if _default_id == "":
		_default_id = id

	var button := Button.new()
	button.text = editor._get_title()
	button.toggle_mode = true
	button.button_group = _group
	button.flat = true
	var theme := EditorInterface.get_editor_theme()
	var icon_name := editor._get_icon_name()
	if theme != null and theme.has_icon(icon_name, "EditorIcons"):
		button.icon = theme.get_icon(icon_name, "EditorIcons")
	button.pressed.connect(open_editor.bind(id))
	if editor.has_method("_on_tab_middle_click"):
		# Middle-click on the tab button runs the editor's quick action (Terrain / VR: toggle VR).
		button.gui_input.connect(func(ev: InputEvent):
			var mb := ev as InputEventMouseButton
			if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_MIDDLE:
				editor.call("_on_tab_middle_click"))
	_bar.add_child(button)
	_buttons[id] = button


## Opens an editor by id. If another workspace owns it, switches to that tab first.
func open_editor(id: String, extra = null) -> void:
	if not _editors.has(id):
		var other = _get_registry().get(id)
		if other != null and is_instance_valid(other) and other != self:
			EditorInterface.set_main_screen_editor(other.get_tab_name())
			other.open_editor(id, extra)
		else:
			push_warning("Zetra: no enabled workspace has the editor '%s'. Enable the Zetra addons in Project Settings > Plugins." % id)
		return
	if _current != null:
		_current._save_changes()
		_current._close()
		_current.hide()
	_current = _editors[id]
	_active_id = id
	_current.show()
	var _cur_btn := _btn(id)
	if _cur_btn != null:
		_cur_btn.set_pressed_no_signal(true)
	_refresh_menus(id)
	_current._open(extra)


func get_editor(id: String) -> EditorBase:
	if _editors.has(id):
		return _editors[id]
	var other = _get_registry().get(id)
	if other != null and is_instance_valid(other) and other != self:
		return other.get_editor(id)
	return null


## Called by the plugin when the tab becomes the visible main screen.
func on_shown() -> void:
	ZBEmbed.acquire(self)   # pop-ups stay inside the Godot window
	if _editors.is_empty():
		return  # "Coming soon" page
	if _current == null:
		open_editor(_default_id)
	else:
		_current._open()


## Called by the plugin when another main screen (2D, 3D, Script...) replaces the tab.
func on_hidden() -> void:
	ZBEmbed.release(self)
	if _current != null:
		_current._save_changes()


func save_all() -> void:
	for id in _editors:
		(_editors[id] as EditorBase)._save_changes()


func _exit_tree() -> void:
	ZBEmbed.release(self)
	# Do NOT free the tool buttons here: _exit_tree also runs when the tab is only re-parented or the
	# editor re-orders its main screens, and the buttons are used again afterwards (open_editor).
	# They are freed in NOTIFICATION_PREDELETE below instead.
	var reg := _get_registry()
	for id in _editors:
		if reg.get(id) == self:
			reg.erase(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# In the menu-bar layout the tool buttons are not in the tree; free them so they do not leak.
		for id in _buttons:
			var b = _buttons[id]
			if is_instance_valid(b) and (b as Node).get_parent() == null:
				(b as Node).free()
		_buttons.clear()


## The tool button for an editor id, or null if it is gone (never cast a freed object).
func _btn(id: String) -> Button:
	var b = _buttons.get(id)
	if b != null and is_instance_valid(b):
		return b as Button
	return null


static func _get_registry() -> Dictionary:
	if not Engine.has_meta(REGISTRY_KEY):
		Engine.set_meta(REGISTRY_KEY, {})
	return Engine.get_meta(REGISTRY_KEY)


static func _set_registry(id: String, studio: Control) -> void:
	_get_registry()[id] = studio
