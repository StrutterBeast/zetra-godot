@tool
extends RefCounted
## The Zetra workspaces: one main-screen tab per colour. Godot gives an EditorPlugin only one
## main-screen tab, so every colour is its own small addon (addons/zetra_<colour>/) that reads
## its settings from here and shares the code in addons/zetra_blue/.
##
## v2.52.3: a menu entry with a third element "picker" opens a New Document style pop-up (studio_main.gd) instead of a drop-down.
## v2.36.0: new "Bolt" menu with UICraft (main menu, settings, pause menu, save system, UI theme).
## v2.35.0: Templates grew to 14 entries (more genres, VN + RPG, Template packs, Map editor).
## v2.34.0: Green > Templates also lists the MMO, RPG, Blockgame and 2D Pixel Art Game templates (drop-ins in templates/).
## v2.31.0: Blue, Green and Red use "menus" (drop-down categories); see studio_main.gd.
## v2.5.0: Terrain and OpenXR moved from Gray to Green; Godoban joined White.
## Tab order (left to right): Blue, Red, Green, White, Gray, Black, Purple (professional tools), Army (military simulation game tools).
##   blue   Zetra Blue   PhotoCraft, LightCraft, VectorCraft, EffectCraft, FilmCraft, Zia, SoundCraft
##   red    Zetra Red     DotCraft, AntiCraft
##   green  Zetra Green   FexCraft, Animator, Textures, Visual Novel Builder, Terrain, OpenXR
##   white  Zetra White   Miscellaneous: Overview, Patch notes, EULA, Policies, Terms of Service, Godoban
##   gray   Zetra Gray    early access / alpha          (Coming soon)
##   black  Zetra Black   Experimental                     (Coming soon)
##
## A workspace with an empty "editors" list shows a "Coming soon" page.

const ORDER := ["blue", "red", "green", "white", "gray", "black", "purple", "army"]

const WORKSPACES := {
	"blue": {
		"title": "Zetra Blue", "subtitle": "Creative tools",
		"accent": Color("5aa9ff"), "icon": "res://addons/zetra_blue/studio/icon.svg",
		"editors": ["photocraft", "lightcraft", "vectorcraft", "effectcraft", "filmcraft", "zia", "soundcraft"],
		# v2.49.0: menu-bar layout. TeaCraft keeps the picture tools; FilmCraft, SoundCraft and Zia each have their
		# own category, and EffectCraft sits with LightCraft under Effects.
		# "blecraft" and "paintcraft" are drop-ins (see DROP_INS in studio_main.gd).
		"menus": [
			["TeaCraft", ["photocraft", "paintcraft", "vectorcraft", "blecraft"]],
			["FilmCraft", ["filmcraft"]],
			["SoundCraft", ["soundcraft"]],
			["Effects", ["effectcraft", "lightcraft"]],
			["Zia", ["zia"]],
		],
	},
	"red": {
		# No "groups" here on purpose: the Red tab shows just its tool buttons, with no captions in front of them.
		# (AntiCraft is a drop-in, added by studio_main.gd when anticraft/anticraft_editor.gd exists.)
		"title": "Zetra Red", "subtitle": "DotCraft, DazCraft, DeckCraft, AntiCraft, ObCraft, VTuberCraft, DropCraft",
		"accent": Color("ff5a5a"), "icon": "res://addons/zetra_red/icon.svg",
		"editors": ["dotcraft", "dazcraft"],
		# v2.31.0: BitCraft is the category for the Microsoft-style tools. AntiCraft is in no menu, so it
		# keeps its own button (its own system).
		"menus": [
			["BitCraft", ["dotcraft", "dazcraft", "deckcraft"]],
			["StreamingCraft", ["obcraft"]],
			["vrTuber", ["vtubercraft", "dropcraft"]],
		],
	},
	"green": {
		"title": "Zetra Green", "subtitle": "FexCraft, Animator, Textures, Visual Novel Builder, Terrain, OpenXR",
		"accent": Color("43c463"), "icon": "res://addons/zetra_green/icon.svg",
		"editors": ["fexcraft", "animator", "textures", "vn_builder", "terrain", "openxr"],
		# Buttons are shown in these groups, in this order (a caption, then the tools). Any editor that is
		# not listed (a drop-in, say) goes into a final "More" group. Workspaces without "groups" stay flat.
		"groups": [
			["Story", ["vn_builder"]],
			["Effects", ["fexcraft", "logocraft"]],
			["Characters", ["avatarc", "animator"]],
			["Assets", ["textures"]],
			["World", ["terrain", "openxr"]],
		],
		# v2.31.0: menu-bar layout (used instead of "groups" above, which is kept as a fallback if "menus"
		# is removed). Each category is a drop-down. "logocraft" and "avatarc" are drop-ins.
		"menus": [
			["Templates", ["vn_builder", "tpl_mmo", "tpl_rpg", "tpl_blockgame", "tpl_pixel2d", "tpl_shooter", "tpl_tower", "tpl_racing", "tpl_cards", "tpl_farm", "tpl_roguelike", "tpl_adventure", "tpl_rhythm", "tpl_vnrpg", "tpl_packs", "tpl_mapedit"], "picker"],
			["Effects", ["fexcraft"]],
			["Characters", ["animator", "avatarc"]],
			["Assets", ["textures", "questcraft", "dialogcraft", "itemcraft", "actorcraft", "tilesetcraft", "spritecraft", "audiocraft", "fontcraft"]],
			["Worlds", ["terrain", "openxr", "levelcraft", "navcraft", "weathercraft", "bakecraft"]],
			["Bolt", ["logocraft", "uicraft", "inputcraft", "achievecraft", "cutscenecraft", "configcraft", "lootcraft"]],
			["Ship", ["profilecraft"]],
		],
	},
	"white": {
		"title": "Zetra White", "subtitle": "Miscellaneous: Overview, Patch notes, EULA, Policies, Terms of Service, Godoban",
		"accent": Color("f2f2f2"), "icon": "res://addons/zetra_white/icon.svg",
		"editors": ["overview", "patchnotes", "eula", "policies", "terms", "godoban"],
	},
	"gray": {
		"title": "Zetra Gray", "subtitle": "Early access / alpha",
		"accent": Color("8c8c8c"), "icon": "res://addons/zetra_gray/icon.svg",
		"editors": [],
	},
	"black": {
		"title": "Zetra Black", "subtitle": "Experimental",
		"accent": Color("141414"), "icon": "res://addons/zetra_black/icon.svg",
		"editors": [],
	},
	"purple": {
		"title": "Zetra Purple", "subtitle": "Enterprise: Math, Science, Biology, Engineering",
		"accent": Color("9b5cff"), "icon": "res://addons/zetra_purple/icon.svg",
		"editors": ["graphcraft", "matrixcraft", "statcraft", "fieldcraft", "orbitcraft", "chemcraft", "unitcraft", "seqcraft", "gencraft", "cellcraft", "molcraft", "structcraft", "circuitcraft", "controlcraft"],
		"menus": [
			["Math", ["graphcraft", "matrixcraft", "statcraft"]],
			["Science", ["fieldcraft", "orbitcraft", "chemcraft", "unitcraft"]],
			["Biology", ["seqcraft", "gencraft", "cellcraft", "molcraft"]],
			["Engineering", ["structcraft", "circuitcraft", "controlcraft"]],
		],
	},
	"army": {
		"title": "Zetra Army", "subtitle": "Military simulation game tools",
		"accent": Color("6b7a3a"), "icon": "res://addons/zetra_army/icon.svg",
		"editors": ["rostercraft", "factioncraft", "formationcraft", "battlemapcraft", "missioncraft", "doctrinecraft", "supplycraft", "combatcraft"],
		"menus": [
			["Forces", ["rostercraft", "factioncraft", "formationcraft"]],
			["Battlefield", ["battlemapcraft", "missioncraft"]],
			["Command", ["doctrinecraft", "supplycraft"]],
			["Balance", ["combatcraft"]],
		],
	},


}

## Addon folders of the extra workspaces, in the order they are enabled (= tab order).
const EXTRA_ADDONS := ["zetra_red", "zetra_green", "zetra_white", "zetra_gray", "zetra_black", "zetra_purple", "zetra_army"]


static func get_config(id: String) -> Dictionary:
	var c: Dictionary = (WORKSPACES.get(id, {}) as Dictionary).duplicate()
	c["id"] = id
	return c
