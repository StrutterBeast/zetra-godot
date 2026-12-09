# Zetra Green tools (v2.38.0)

All are drop-down entries in the Zetra Green tab. Table-style tools share one screen: a list on the left, a form on the right, and Check / Build / Save at the bottom. Build writes data into your project and copies small runtime scripts (no addon needed at run time).

| Tool | Menu | Build gives you |
|---|---|---|
| InputCraft | Bolt | Actions written to the Input Map. Capture next input, presets WASD / Arrows / Gamepad. |
| AchieveCraft | Bolt | `Achievements.add_stat()`, `.unlock()`, popup, `achievement_list.gd` screen. |
| CutsceneCraft | Bolt | `Cutscene.play("id")`; events wait, dialog, camera, move, anim, sound, fade, signal, call, end. |
| ConfigCraft | Bolt | `Config.table()`, `.row()`, `.value()` from CSV text; Load / Save CSV. |
| LootCraft | Bolt | `Loot.roll("table")`; Preview rates. |
| ItemCraft | Assets | `Items.item_name()`, `.stat()`, `.can_craft()`, `.craft()`. |
| ActorCraft | Assets | `actor.gd` and Create scene (CharacterBody2D with stats and behaviour). |
| TilesetCraft | Assets | A TileSet .tres with optional solid tiles. |
| SpriteCraft | Assets | A SpriteFrames .tres, live preview with onion skin. |
| AudioCraft | Assets | `Audio.play()`, `Audio.play_music()`; scan project; normalize 16-bit WAV. |
| FontCraft | Assets | Bitmap font `.fnt` or a font set .tres. |
| LevelCraft | Worlds | A 2D level .tscn from a palette of scenes (plus a layout .json to reopen). |
| NavCraft | Worlds | Scan and bake navigation regions, report empty ones. |
| WeatherCraft | Worlds | `SkyWeather.set_weather()` and a day/night cycle (groups `world_env` and `sun`). |
| BakeCraft | Worlds | Lightmap checklist; static meshes, LightmapGI, quality presets. |
| ProfileCraft | Ship | Report of the heaviest files; save as `profilecraft_report.md`. |

Data lives in `res://<toolname>/`. Back up scenes before using NavCraft or BakeCraft: they can rewrite the scene you point them at.
