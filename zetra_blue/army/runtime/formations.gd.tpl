extends Node
## Formations (written by FormationCraft, autoload "Formations").
##     Formations.composition("rifle_platoon")           # [{"unit": "rifle_squad", "count": 3}, ...]
##     Formations.roster("rifle_platoon")                # one unit id per unit, commander first
##     Formations.offsets("rifle_platoon", 9, 40.0)      # positions that arrange 9 units in the formation's shape
## Shapes: line, column, wedge, circle, box.

const DATA_PATH := "res://armycraft/formations/formations.json"

var formations: Dictionary = {}


func _ready() -> void:
	if FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			formations = (parsed as Dictionary).get("records", {})


func composition(id: String) -> Array:
	var out: Array = []
	for line in String((formations.get(id, {}) as Dictionary).get("composition", "")).split("\n"):
		var p := line.split("|")
		if p[0].strip_edges() != "":
			out.append({"unit": p[0].strip_edges(), "count": int(p[1].strip_edges()) if p.size() > 1 else 1})
	return out


func roster(id: String) -> Array:
	var out: Array = []
	var cmd := String((formations.get(id, {}) as Dictionary).get("commander", ""))
	if cmd != "":
		out.append(cmd)
	for c in composition(id):
		for i in int(c["count"]):
			out.append(String(c["unit"]))
	return out


func offsets(id: String, count: int, spacing: float = 40.0) -> Array:
	var shape := String((formations.get(id, {}) as Dictionary).get("shape", "line"))
	var out: Array = []
	for i in count:
		var p := Vector2.ZERO
		if shape == "column":
			p = Vector2(0, i * spacing)
		elif shape == "wedge":
			if i > 0:
				var row := (i + 1) / 2
				var side := 1 if i % 2 == 1 else -1
				p = Vector2(side * row * spacing, row * spacing)
		elif shape == "circle":
			p = Vector2.from_angle(TAU * float(i) / float(maxi(count, 1))) * spacing * maxf(1.0, float(count) / 6.0)
		elif shape == "box":
			var per_row := maxi(1, int(ceil(sqrt(float(count)))))
			p = Vector2((i % per_row) * spacing, (i / per_row) * spacing)
		else:
			p = Vector2((i - (count - 1) / 2.0) * spacing, 0)
		out.append(p)
	return out
