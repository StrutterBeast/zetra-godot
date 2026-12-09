# Zetra Army

Tools for building a military simulation game. Everything is abstract game numbers you choose; nothing models real equipment.

| Menu | Tool | What it writes | Autoload |
|---|---|---|---|
| Forces | RosterCraft | res://armycraft/roster/units.json | Roster |
| Forces | FactionCraft | res://armycraft/factions/factions.json | Factions |
| Forces | FormationCraft | res://armycraft/formations/formations.json | Formations |
| Battlefield | BattleMapCraft | res://armycraft/maps/*.json | BattleMap |
| Battlefield | MissionCraft | res://armycraft/missions/missions.json | Mission |
| Command | DoctrineCraft | res://armycraft/doctrine/doctrine.json | Doctrine |
| Command | SupplyCraft | res://armycraft/supply/supply.json | Supply |
| Balance | CombatCraft | res://armycraft/combat/combat.json | Combat |

Workflow: define factions and units, press **Build** in each tool (it saves the data, copies the runtime and registers the autoload), paint a map, write a mission, then test the balance in CombatCraft. Mission never spawns anything itself: connect to `Mission.spawn_requested` and place your own units at the `BattleMap.markers("spawn_A")` cells.
