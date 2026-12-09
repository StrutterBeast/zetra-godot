# The Zetra tabs (workspaces)

Zetra has eight main-screen tabs next to 2D / 3D / Script / AssetLib, one per colour. Each is a workspace. Left to right:

| Tab | Holds | Notes |
|---|---|---|
| **Zetra Blue** | PhotoCraft, LightCraft, VectorCraft, EffectCraft, Zia | the creative tools |
| **Zetra Red** | DotCraft, AntiCraft | |
| **Zetra Green** | FexCraft, Animator, Textures, VN Builder, Terrain, OpenXR | shaders, visual novels, terrain, VR |
| **Zetra White** | Overview, Godoban | miscellaneous: docs, self-check, task boards |
| **Zetra Gray** | (empty) | shows "Coming soon" |
| **Zetra Black** | Experimental | shows "Coming soon" |
| **Zetra Purple** | Enterprise | "Coming soon", note: this plugin has been disabled |
| **Zetra Army** | Military simulation game tools | Forces, Battlefield, Command, Balance |

**Menu-bar layout (v2.31.0).** Blue, Green and Red show a bar of category drop-downs instead of one button per tool: click a category, pick a tool, and it opens under the bar. Blue has one flat **TeaCraft** list; Green has Templates (VN Builder, fourteen game templates, Template packs, Map editor), Bolt (UICraft), Effects, Characters, Assets and Worlds; Red has **BitCraft** (AntiCraft keeps its own button). Edit the `"menus"` entry of a workspace in `studio/workspaces.gd` (`[title, [editor ids]]`) to move a tool or rename a category. A workspace without `"menus"` keeps the old button row.

The Green tab used to show its tools in captioned groups (Story, Effects, Characters, Assets, World); the list lives under `groups` in `studio/workspaces.gd`.

A workspace with nothing in it shows **Coming soon** when you switch to it. Workspaces that hold editors (Blue, Green, White) do not.

## Install and enable

Copy all six folders plus `addons/terrain_3d` (`addons/zetra_blue`, `zetra_red`, `zetra_green`, `zetra_white`, `zetra_gray`, `zetra_black`) into your project's `addons/`. Enable **Zetra Blue** once: it turns on the other five in tab order (Red, Green, White, Gray, Black), and turning Zetra Blue off turns them off. You can still switch any one of them on or off in Project Settings > Plugins. The five colour addons are tiny; the code is shared from `zetra_blue`, so it must stay installed.

Godot allows only one main-screen tab per EditorPlugin, which is why each colour is its own addon. Tab order follows the order the plugins are enabled. If the tabs appear in another order, turn the colour plugins off and on again in the order above.

## Moving between tabs

`studio.open_editor("vn_builder")` works from any tab: the workspace that owns the editor is looked up and switched to. The Overview home button, "Open Visual Novel Builder" and Project > Tools > Zetra: Visual Novel Builder all use this.

## How it is wired

1. Each colour addon's `plugin.gd` extends `zetra_blue/studio/workspace_plugin.gd` and names its workspace id. Blue's `plugin.gd` goes through `studio/module.gd`.
2. `studio/workspaces.gd` is the one place that says which editors each workspace holds, its name, colour and icon. To move an editor to another tab, change its id list there.
3. `studio_main.gd` builds the tab: a coloured name chip, one button per editor, the active editor underneath (or the Coming soon page).
4. Each editor extends `studio/studio_editor.gd` and fills in the hooks.

## Adding your own editor


```gdscript
@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"

func _get_id() -> String: return "my_editor"
func _get_title() -> String: return "My Editor"
func _get_icon_name() -> String: return "Node"   # any built-in editor icon
func _register() -> void:                        # once: build your UI here
	var l := Label.new()
	l.text = "Hello"
	add_child(l)
func _open(_extra = null) -> void: pass          # every time it is shown
func _close() -> void: pass                      # when another editor replaces it
func _save_changes() -> void: pass               # before close, and on project save
```

Then add it to the `EDITOR_SCRIPTS` table in `studio/studio_main.gd` and put its id in a workspace's `editors` list in `studio/workspaces.gd`. To fill a Coming soon tab, just give it an editor id there.
Open it from anywhere with `studio.open_editor("my_editor")`.

## Notes

- Editor scripts in the tab use `preload("res://...")` paths instead of `class_name` types on purpose: a plugin that depends on global classes breaks on a fresh install until Godot has rescanned the project.
- Zetra targets Godot 4.7.2 only. The Blue tab was last tested headless in Godot 4.4.1, before that retarget. The five colour tabs and the cross-tab switching are new in v2.1.0. Run in Godot: the editor accepted them.
