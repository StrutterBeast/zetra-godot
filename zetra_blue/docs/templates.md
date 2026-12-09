# Game templates (Zetra Green > Templates)

Fourteen small, playable game starters and the tools around them. Open **Zetra Green > Templates**, pick one, set the options, press **Create template**, then **Play**.

The game is written into your project as ordinary Godot files (default `res://templates/<name>/`: `main.gd`, `main.tscn`). They do not need Zetra at runtime, so you can edit and ship them. Press **Create** again with **Overwrite** ticked to regenerate with new options (this replaces your edits). Options: **Set as main scene** makes it the project's startup scene.

| Template | Kind | What you get |
|---|---|---|
| **MMO** | 2D online | Host / Join / dedicated server over ENet. The server owns positions, monsters, hit points, levels and chat. Walk, attack (Space), chat (Enter). |
| **RPG** | 2D top-down | Tile map from a text block, villagers, chests, turn-based battles, XP, levels, potions. |
| **Blockgame** | 3D first person | Generated voxel world (hills, trees), break and place six block types, chunked meshes, F5 / F9 save and load. |
| **2D Pixel Art Game** | 2D platformer | Sprites drawn from text pictures, coins, stompable slimes, lives, goal flag, crisp pixel scaling. Optional pixel-art project settings. |

| **Top-down Shooter** | 2D arena | WASD + mouse aim, waves of enemies, score. |
| **Tower Defense** | 2D | Three towers beside a winding road, waves, gold, lives. |
| **Racing** | 2D top-down | Laps against computer drivers on an editable track. |
| **Card Battler** | UI | Deckbuilder: draw, energy, enemy intents, pick rewards. |
| **Farming Sim** | 2D | Till, water, plant, harvest, sleep; reach a gold goal. |
| **Roguelike Dungeon** | 2D grid | New dungeon every run, turn-based combat, potions, stairs. |
| **Point-and-Click Adventure** | 2D | Rooms, hotspots, inventory, locked doors. Data-driven. |
| **Rhythm Game** | 2D | Four lanes; plays a SoundCraft song or a generated beat. |
| **VN + RPG (your tools)** | 2D | RPG using your VN story, LogoCraft intro, SoundCraft music, PaintCraft hero. |

## Around the templates
- **Preview:** each template shows a small looping sketch of its game.
- **Test (headless):** runs the created scene in a second Godot (no window, about 4 seconds of frames) and lists script errors. The editor waits while it runs.
- **Export build:** Windows / Linux / Web. Needs export templates (Editor > Manage Export Templates). It writes `export_presets.cfg` entries named `Zetra <platform> <template id>`, sets the template as the main scene, and exports to `build/`.
- **Save as pack... / Template packs:** share a template as one `.zetratemplate` file. Packs are code: only use ones you trust. They can only write files inside their own folder and change `display/` and `rendering/` settings.
- **Map editor:** open a created RPG or platformer, Load, paint, Save.

## Editing the result
- RPG: change `MAP`, `NPC_LINES`, `ENEMY_TYPES` at the top of `main.gd`.
- Pixel art: change `LEVEL` and the `ART_*` pictures (each letter is a colour in `PAL`).
- Blockgame: add block types to `NAMES` and `COLORS`; world size and seed are options.
- MMO: add server rules in `_simulate` / `_attack`; add a request with a new `srv_*` function and an answer with a `cl_*` function. See the README.md written next to the game.

## How it is built
`templates/tpl_base.gd` is the shared screen. Each template is a short script (`tpl_mmo.gd`, ...) that returns its options and file list from `_def()`. The game source lives in `templates/files/<name>/*.tpl`; `{{KEY}}` markers are replaced with your options. To add a template: copy a `tpl_*.gd`, give it a new id, add a source file, then list it in `DROP_INS` (`studio/studio_main.gd`) and in the Templates menu (`studio/workspaces.gd`).

Run in Godot: the editor accepted this version.
