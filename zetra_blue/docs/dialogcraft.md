# DialogCraft (Zetra Green > Assets)

A Dialogic-style dialogue timeline editor. Tabs: Timelines, Characters, Variables, Build.

Events: **say**, **choice** (lines `text | label | condition`), **label**, **jump**, **set** (`=`, `+=`, `-=` with an expression), **if** (condition, jump to label), **signal**, **wait**, **quest** (start, complete, report), **end**.

```gdscript
add_child(preload("res://dialogcraft/dialog_box.gd").new())
DialogCraft.start("intro")
await DialogCraft.finished
DialogCraft.signal_emitted.connect(func(name, arg): print(name, arg))
```
Conditions are small expressions over your variables, like `gold >= 10 and met_elder`. Text can contain `{gold}`.
Characters: one per line, `id | Name | #color | res://portrait.png`. Variables: `name = value`.
"Preview selected timeline" plays it in a window. Variables are saved through the SaveSystem (group `persist`).

## Rebuilt on the Dialogic 2 model (v2.51.0)

DialogCraft now works like Dialogic 2. Tabs: **Timelines** (written as text), **Characters**, **Quests**, **Glossary**, **Variables**, **UI Style** and **Problems**. The top bar has **Save**, **Check** and the one **Build** button. Existing `dialogs.json` files are converted to text timelines when opened, and the autoload name, file names and signals are unchanged.

Timeline text, one event per line: `hero: Hello {player_name}!`, `- Yes | accept | gold >= 5` (choice options), `label x`, `jump x`, `set gold += 5`, `if gold > 3 -> rich`, `signal door_open`, `wait 1.5`, `quest start find_key`, `style night`, `end`.

New: a **history log** (key H), a **glossary** (matching words in dialogue show a pop-up on hover), **quests** with a tracker and a quest log (key J; `DialogCraft.quest_start / quest_report / quest_complete`), and a **UI Style** tab for colours, font size, box size and position. The dialogue box is added by the autoload, so `DialogCraft.start("intro")` is enough. If a game still adds the box by hand it keeps working.

QuestCraft and UICraft are unchanged. A quest id that DialogCraft does not know is handed to a QuestCraft `QuestLog` if the project has one.
