# QuestCraft (Zetra Green > Assets)

Design quests, press **Build runtime**, use them from code.

```gdscript
QuestLog.start("find_key")
QuestLog.report("kill", "slime")        # advances every matching objective
QuestLog.report("collect", "herb", 3)
QuestLog.status("find_key")             # locked, available, active, ready, completed
QuestLog.complete("find_key")           # only needed when the quest is not auto-complete
QuestLog.quest_completed.connect(func(id, rewards): print(rewards))
```
Objective target `*` matches anything of that kind. Add the HUD list with `add_child(preload("res://questcraft/quest_tracker.gd").new())`.
Quest data is saved in `res://questcraft/quests.json`. QuestLog is in the group `persist`, so the UICraft SaveSystem stores it.
