# Visual Novel Builder

Open the **Zetra Green** tab at the top of the editor (next to 2D / 3D / Script), then **VN Builder**.
Shortcut: Project > Tools > Zetra Blue: Visual Novel Builder.

## Layout

Under the top bar there is a row of category tabs. Each tab is its own page:

| Tab | What it does |
|---|---|
| Story | Scenes on the left, the Events of the selected scene in the middle, the Inspector on the right. The star marks the start scene. |
| Characters | Add / delete characters. Each has a display name, a name colour, expressions (sprites), relationships and an optional 3D model. |
| Backgrounds | Every picture the story uses, plus files you import here. Preview, which scenes use it, **Add to current scene**. |
| Music | Same, for music tracks, with a play button and the length. |
| Sound FX | Same, for short sounds. |
| Effects | Screen shake, white flash, fade to black, fade from black. Pick one, set the length, **Add to current scene**. |
| Variables | Every variable named by a Set Variable, If or choice condition, with how often it is used. Add a Set Variable event by name. |
| Customize Styles | Restyle the dialogue screens: text box, name tag, choice buttons, History screen and next arrow, with a live preview. Keep several style sets and pick the one the game uses. |
| Menus | The title, pause, save, load, relationships and settings screens: design, preview, or save each as a scene. |

Top bar: Story file, title, **Save**, **Reload**, **Undo**, **Redo**, **Check**, **Player Scene**, **Play**.
Backgrounds, Music and Sound FX lists are kept in the story file (`library`) so imported files stay listed even before a scene uses them. "Remove from list" only takes a file off the list; the file stays in your project.

## Event types

| Event | Fields |
|---|---|
| Dialogue / Narration | character (or narration), expression, text (BBCode like `[b]bold[/b]` works) |
| Background | image (empty = solid colour), colour, transition (none / fade) |
| Show Character | character, expression, position (left / center / right) |
| Hide Character | character |
| Choice | optional prompt, options. Each option has text and a scene to go to ("continue" = carry on after the choice) |
| Jump to Scene | scene |
| Music | audio file (empty = stop) |
| Sound Effect | audio file |
| Screen Effect | effect (shake / white flash / fade to black / fade from black), seconds |
| Wait | seconds |
| Set Variable | variable name, operation (`=`, `+=`, `-=`, `toggle`), value (number, `true` / `false`, or text) |
| If | condition, scene to go to when true, scene to go to when false (empty = carry on with the next event) |

A scene that runs out of events ends the story. Finish each scene with a **Jump** or a **Choice**; the last scene can simply end on a line of dialogue.
Renaming a scene or character in the inspector updates every jump, choice and event that used it.

## Variables and conditions

- **Set Variable** stores a value. `gold += 5`, `met_aoi = true`, `door_open toggle`. A variable that was never set counts as 0 / false / empty text.
- Show a value in dialogue, prompts and option text with `{name}`, for example `You have {gold} gold.`
- A **condition** is `name`, `!name`, or a comparison: `gold >= 5`, `route == 'left'`, `trust != 0`. Join them with `and` / `or` (`or` is looser; no brackets). Comparisons: `==  !=  >  <  >=  <=`.
- **If** jumps to its "true" scene or "false" scene. Leave one empty to carry on with the next event. An `If` that ends a scene needs both scenes filled in, otherwise **Check** warns that the story stops.
- Every **Choice** option has a "Show only if..." box; the option is hidden while its condition is false. If every option is hidden the choice is skipped.
- Variables reset each time `start()` runs. Use `start("scene_id", false)` to keep them, or call `vn.set_variable("gold", 10)` from your game. Read them with `vn.variables` / `vn.get_variable("gold")`, and react with the `variable_changed` signal.

## Undo / redo

**Undo** / **Redo** buttons in the top bar, or Ctrl+Z and Ctrl+Y (Ctrl+Shift+Z) when no text box has focus (text boxes keep their own undo). 100 steps; quick edits to the same box count as one step. History is cleared when you Reload or switch story file.

## Files

- Story: `res://vn/story.json` (change it in the "Story file" box; the choice is remembered in Project Settings under `zetra_blue/vn/story_path`).
- Player scene: `res://vn/vn_player.tscn`, created the first time you press **Player Scene** or **Play**. It is a single `VNPlayer` node; edit or replace it freely.
- Nothing is written until you save, press Play, or leave the tab after changing something. A story file that fails to parse is never overwritten.

## Playing it in your game

```gdscript
var vn := preload("res://vn/vn_player.tscn").instantiate()
add_child(vn)
vn.story_finished.connect(_on_story_finished)
vn.line_started.connect(func(who, text): print(who, ": ", text))
```

`VNPlayer` exports `story_path`, `autostart` (turn off to call `start("scene_id")` yourself), `characters_per_second` (0 = instant text), `sprite_height_ratio` and `textbox_height`.
Click or press Enter / Space to advance. Clicking while text is typing finishes the line first.
Characters without an image show a tinted card with their name, so a story is playable before any art exists.

## Check

**Check** reports `error:` lines (broken jumps, unknown characters, empty choices, missing start scene) and `warning:` lines (missing asset files, unreachable scenes, scenes that stop on a trailing hide / wait).

## Not there yet

- Back goes one line at a time (up to 200 lines); a choice you picked is replayed, not remembered.
- No drag-and-drop reordering, use the arrow buttons.
- Characters are placed in three slots (left / center / right).


## Relationships (v2.13.0)

Turn on **Track love, trust, friendship, rivalry, jealousy and marriage** in a character (new characters have it on). Each tracked character has five stats from 0 to 100 and a status: stranger, acquaintance, friend, close friend, crush, dating, engaged, married, separated, divorced, rival, enemy.

The **Relationship** event changes one stat (`+=`, `-=`, `=`) or sets the status. Everything is stored in the story's variables, so it works in conditions, text and save games:

| Variable | Example |
|---|---|
| `rel.<id>.love` / `trust` / `friendship` / `rivalry` / `jealousy` | `rel.aoi.love >= 30`, `{rel.aoi.love}` |
| `rel.<id>.status` | `rel.aoi.status == 'dating'` |
| `rel.<id>.dating` / `engaged` / `married` | `rel.aoi.married` |
| `player.partner` | id of the spouse (set by engaged / married, cleared by any other status) |

From code: `vn.get_relationship("aoi")`, `vn.change_relationship("aoi", "love", "+=", 5)`, signal `relationship_changed`. A small toast ("Aoi  Love +5") shows when an event runs; turn it off with `relationship_toasts`.

## 3D characters, FBX included

An expression path (or the character's **3D model** field) can be a `.glb`, `.gltf`, `.fbx`, `.tscn` or `.scn`. FBX goes through Godot's own FBX importer, so it keeps its skeleton, skin, materials, units (centimetre files are fitted automatically) and animations; a file that is not imported yet is read directly. The model is shown on the stage like a sprite and framed automatically.

- Expression = animation name (loops unless the name contains "once"), or blend shape name, or both with `Talk|Smile`.
- Per character: **Zoom**, **Turn**, and a per-expression "plays" field, with a live 3D preview and a list of the animations and blend shapes found.
- With one model per character, make expressions such as `idle`, `wave`, `happy` and leave their paths empty.

## Save games and menu screens

Esc opens the **pause menu** (Resume, Save, Load, Relationships, Settings, Main menu, Quit). Turn on `title_screen` on the VNPlayer to start with a title menu (New game, Continue, Load, Settings, Quit). Saves go to `user://vn_saves/`: 12 slots, Quick save and Autosave (start of every scene), each with a thumbnail, time and the last line.

Saves are safe: a new save is written to a temp file and read back before it replaces anything, the old one is kept as `.bak`, every file has a checksum, and a damaged save is never loaded (the backup is used, or you get a clear message). A save from an edited story whose scene no longer exists is refused instead of crashing.

In code: `vn.save_to_slot("1")`, `await vn.load_from_slot("1")`, `capture_state()`, `load_state(state)`, `open_menu("load")`, `new_game()`, `return_to_title()`.

**Menu screens** (VN Builder, nothing selected, "Menu screens"): title, pause, save, load, relationships and settings. Change headings, background image, colours, text size, button names, hide buttons, **Preview** it, or **Save as scene** to write `res://vn/menus/<screen>_menu.tscn`; the player then uses that scene for the screen. Settings (text speed, music and sound volume) are kept in `user://vn_settings.cfg`.

**Menu look (v2.51.1).** The menu screens follow Ren'Py's default layout: a translucent navigation panel on the left (Start, Load, Settings, Quit on the title screen; Save, Load, Relationships, Settings, Main menu, Quit and Return in the game menu), the page on the right, the game title bottom-right on the title screen, save and load as 3 x 2 slots with page tabs (A auto, Q quick, 1, 2), and a dimmed Yes / No pop-up. Settings also has Window / Fullscreen. Button names and the `hide` list use the same ids as before.

**Customize Styles.** The tab in front of Menus. On the left are your **style sets** (New, Copy, ★ Use, Del; the starred set is the one the game uses; type in the Name box to rename) and the **parts** of a set: Background, Characters, Text box, Name tag, Choices, History screen and Next arrow. Background sets how the picture fills the screen (fill, fit, stretch, tile), the texture filter and repeat, the colour shown with no picture and the fade time. Characters sets the size mode (share of the height, share of the width, or the original picture size), the three standing spots, a vertical offset and the fade-in time. On the right is a live preview and the settings for the part you picked, in groups with a Reset button each (colours with transparency, sizes, alignment, font files, and for Choices an optional "use my own button look"). The preview is drawn by the same code the player uses, so it matches the game. Only the values you change are saved (in the story file under `styles`), so a story you never customise looks exactly as it did before, and a new set looks like the default until you change it. The text box height uses the player's own Textbox Height until you set one here. Menu screens (title, pause, save and the rest) are still designed in the Menus tab.

**Build.** The one **Build** button on the top bar saves the story, makes every menu screen (main menu, pause, save, load, settings and the relationships screen) from the Menus settings, and makes the visual novel itself (`res://vn/vn_player.tscn`). The game, and Play, always start on the main menu. Screens made by Build are rewritten each time; a screen you pointed at your own scene (outside `res://vn/menus/`) is kept. New stories start with Aoi as the base character.

The visual novel builder is a separate, smaller tool. It does not use DialogCraft.


## The events timeline (v2.52.4)

Events are coloured blocks with their fields inline. Click a block to select it, edit right in the block or in the Inspector. Drag a block by its icon square (or its edge) to move it; a blue line shows where it will drop. Choice options are indented under their choice, each with its own "Jump to".

## Ending and the Return event (v2.52.3)

- When the last event of the story has run, a **Return** button shows at the bottom. It goes back to the main menu. Set `end_return` to false on the VNPlayer to skip it (it is also skipped when `menus_enabled` is off).
- The **Return to Main Menu** event (`{"type": "return"}`) does the same from anywhere: add it as the last event of an ending scene.
- **+ Add event** opens a pop-up with tabs (Story, Stage, Audio, Logic) and a card per event type. Select one and press **Create** (or double-click it).

## Quick menu (v2.52.2)

A Ren'Py-style row under the text box while the story runs: **Back, History, Skip, Auto, Save, Q.Save, Q.Load, Prefs**. It is hidden on the main menu, the pause menu and the other screens. Turn it off with `quick_menu` on the VNPlayer.

| Button | What it does | Key |
|---|---|---|
| Back | Goes back one line (or one choice) with the stage, variables, relationships and History as they were. Greyed out on the first line. | Page Up, mouse wheel up |
| History | Every line said so far, with the speaker's name in their colour. | H (also closes it) |
| Skip | Fast-forwards through lines you have already read. It stops at a line you have not read and at every choice. The text of every line you have seen is remembered between runs (`user://vn_seen.json`). | Tab |
| Auto | Moves on by itself after each line: Auto-forward time plus a little for long lines. | A |
| Save | The save screen. | |
| Q.Save | Saves to the quick slot and shows "Quick saved." at the top left. | F5 |
| Q.Load | Loads the quick slot. Greyed out until there is a quick save. | F9 |
| Prefs | The settings screen. | |

**Prefs** gained **Auto-forward time** (0.5 to 10 seconds) and **Skip unseen text** (lets Skip run over text you have not read). Both are kept in `user://vn_settings.cfg`.

Save games now carry the History, so it is still there after a load. Saves made from the Save button use a picture of the game taken as the menu opened, instead of the menu covering it.

The game starts on the main menu. Choose **Start** and the story begins with the quick menu showing.

