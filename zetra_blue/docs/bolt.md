# Bolt (Zetra Green > Bolt) and UICraft

**Bolt** is a menu in the Green tab for the parts of a game that are not the game: menus, settings and saving. It holds one tool for now, **UICraft**.

## UICraft
Five tabs, then **Build**.
- **Main menu:** title, subtitle, game scene (what New game starts), background colour or picture, music, which buttons to show, credits text.
- **Settings:** audio buses (one slider each), which Input Map actions the player can rebind, and the language list (`en:English, fr:Francais`; empty = every language your translations provide).
- **Save system:** number of slots, autosave on or off.
- **Theme:** colours, font size, corner roundness, live preview. Saved as `res://uicraft/ui_theme.tres`.
- **Build:** writes everything into `res://uicraft/`, installs the autoloads and (optionally) makes the main menu the project's main scene. **Preview main menu** runs it.

### What gets written
| File | What it is |
|---|---|
| `ui_config.json` | your settings from the form (the scripts read it at run time) |
| `game_settings.gd` | autoload **GameSettings**: volumes, fullscreen, vsync, language, key bindings |
| `save_system.gd` | autoload **SaveSystem**: slots, autosave, save and load |
| `pause_menu.gd` | autoload **PauseMenu**: Esc menu |
| `main_menu.gd` / `.tscn` | the title screen |
| `settings_menu.gd` | the settings screen (open it anywhere) |
| `ui_theme.tres` | the Theme |

None of it needs the addon, so it exports with your game. Build again to regenerate the scripts after changing the form (hand edits to the scripts are replaced; `user://` settings and saves are not touched).

### Using it from your game
```gdscript
GameSettings.set_volume("Music", 0.5)
GameSettings.set_fullscreen(true)
add_child(preload("res://uicraft/settings_menu.gd").new())   # open the settings screen

# Saving: any node in the group "persist" with these two methods is saved and restored
func save_data() -> Dictionary:
	return {"hp": hp, "pos": SaveSystem.encode(position)}     # Godot types go through encode / decode
func load_data(d: Dictionary) -> void:
	hp = d["hp"]
	position = SaveSystem.decode(d["pos"])
SaveSystem.save_slot(1)     # slot 0 is the autosave
SaveSystem.load_slot(1)     # changes to the saved scene, then restores every persist node
SaveSystem.data["coins"] = 12   # values with no node of their own
```
Set `PauseMenu.enabled = true` in a scene you run directly (the main menu turns it on for you when a game starts).

### Translations
Button words use `tr()` with keys such as MENU_NEW_GAME, MENU_CONTINUE, MENU_LOAD, MENU_SETTINGS, MENU_CREDITS, MENU_QUIT, MENU_BACK, MENU_RESUME, MENU_SAVE, MENU_MAIN_MENU, SET_AUDIO, SET_DISPLAY, SET_FULLSCREEN, SET_VSYNC, SET_LANGUAGE, SET_CONTROLS. With no translation for a key the English words are used.

### Notes
- Autoloads are written into project.godot. If they do not appear in Project Settings straight away, restart Godot once.
- Key rebinding stores one binding each for keyboard, mouse and gamepad per action.
- Run in Godot: the editor accepted this version.
