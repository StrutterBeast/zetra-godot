@tool
extends RefCounted
## DotCraft sheet operations that work on the model: merged cells, hidden / sized lines, filters, outline groups,
## conditional formatting, data validation, fill series, pagination and dependency lookups. Static; `m` is the model.
## Rectangles are [c0, r0, c1, r1] (0-based, inclusive). Original code.

const F := preload("res://addons/zetra_blue/dotcraft/dc_formula.gd")
const L := preload("res://addons/zetra_blue/dotcraft/dc_lib.gd")

const DEFAULT_ROW_H := 22
const DEFAULT_COL_W := 90
const PAPER: Dictionary = {"A3": [842.0, 1191.0], "A4": [595.0, 842.0], "A5": [420.0, 595.0], "Letter": [612.0, 792.0], "Legal": [612.0, 1008.0], "Tabloid": [792.0, 1224.0]}
const MARGINS: Dictionary = {"Normal": 54.0, "Narrow": 25.0, "Wide": 72.0}
const THEMES: Dictionary = {
	"Office": {"accent": "#4472c4", "colors": ["#4472c4", "#ed7d31", "#a5a5a5", "#ffc000", "#5b9bd5", "#70ad47"]},
	"Ocean": {"accent": "#1f77b4", "colors": ["#1f77b4", "#17becf", "#2ca02c", "#8c564b", "#9467bd", "#7f7f7f"]},
	"Sunset": {"accent": "#e4572e", "colors": ["#e4572e", "#f3a712", "#a8c686", "#669bbc", "#29335c", "#8d6a9f"]},
	"Forest": {"accent": "#2e7d32", "colors": ["#2e7d32", "#9ccc65", "#795548", "#ffb300", "#26a69a", "#607d8b"]},
	"Slate": {"accent": "#546e7a", "colors": ["#546e7a", "#90a4ae", "#ff7043", "#26c6da", "#ab47bc", "#ffca28"]},
}


static func norm(c0: int, r0: int, c1: int, r1: int) -> Array:
	return [mini(c0, c1), mini(r0, r1), maxi(c0, c1), maxi(r0, r1)]


static func contains(rect: Array, c: int, r: int) -> bool:
	return c >= int(rect[0]) and c <= int(rect[2]) and r >= int(rect[1]) and r <= int(rect[3])


static func intersects(a: Array, b: Array) -> bool:
	return not (int(a[2]) < int(b[0]) or int(b[2]) < int(a[0]) or int(a[3]) < int(b[1]) or int(b[3]) < int(a[1]))


static func ref_text(rect: Array) -> String:
	var a := "%s%d" % [F.col_name(int(rect[0])), int(rect[1]) + 1]
	if int(rect[0]) == int(rect[2]) and int(rect[1]) == int(rect[3]):
		return a
	return a + ":%s%d" % [F.col_name(int(rect[2])), int(rect[3]) + 1]


## "A1:B3" or "A1" -> rect, or [] when not a reference.
static func parse_rect(text: String) -> Array:
	var t := text.strip_edges().replace("$", "")
	if t == "":
		return []
	var parts := t.split(":")
	var a: Vector2i = F.parse_ref(parts[0])
	if a.x < 0:
		return []
	var b := a
	if parts.size() > 1:
		b = F.parse_ref(parts[1])
		if b.x < 0:
			return []
	return norm(a.x, a.y, b.x, b.y)


# --- Merged cells ----------------------------------------------------------------------------

static func merge_at(m, c: int, r: int) -> Array:
	var list: Array = m.sheet().get("merges", [])
	for rect in list:
		if contains(rect, c, r):
			return rect
	return []


static func merge_cells(m, rect: Array) -> void:
	if int(rect[0]) == int(rect[2]) and int(rect[1]) == int(rect[3]):
		return
	var list: Array = m.extra("merges", [])
	for k in range(list.size() - 1, -1, -1):
		if intersects(list[k], rect):
			list.remove_at(k)
	for r in range(int(rect[1]), int(rect[3]) + 1):
		for c in range(int(rect[0]), int(rect[2]) + 1):
			if c != int(rect[0]) or r != int(rect[1]):
				m.clear_cell(c, r)
	list.append(rect.duplicate())
	m.invalidate()


static func unmerge(m, rect: Array) -> int:
	var list: Array = m.sheet().get("merges", [])
	var n := 0
	for k in range(list.size() - 1, -1, -1):
		if intersects(list[k], rect):
			list.remove_at(k)
			n += 1
	if n > 0:
		m.invalidate()
	return n


# --- Sizes and hidden lines ------------------------------------------------------------------

static func row_hidden(m, r: int) -> bool:
	var sh: Dictionary = m.sheet()
	return (sh.get("hidden_rows", {}) as Dictionary).has(str(r)) or (sh.get("frows", {}) as Dictionary).has(str(r))


static func col_hidden(m, c: int) -> bool:
	return (m.sheet().get("hidden_cols", {}) as Dictionary).has(str(c))


static func row_height(m, r: int) -> int:
	return int((m.sheet().get("heights", {}) as Dictionary).get(str(r), DEFAULT_ROW_H))


static func set_row_height(m, r: int, h: int) -> void:
	var d: Dictionary = m.extra("heights", {})
	if h <= 0 or h == DEFAULT_ROW_H:
		d.erase(str(r))
	else:
		d[str(r)] = clampi(h, 8, 400)
	m.invalidate()


static func set_hidden(m, axis: int, lo: int, hi: int, hide: bool) -> void:
	var d: Dictionary = m.extra("hidden_rows" if axis == 1 else "hidden_cols", {})
	for k in range(lo, hi + 1):
		if hide:
			d[str(k)] = true
		else:
			d.erase(str(k))
	m.invalidate()


## Row height that fits the tallest text in the row (used for double-click autofit and wrapped text).
static func autofit_row(m, r: int, fit: Callable) -> int:
	var best := DEFAULT_ROW_H
	var used: Vector2i = m.used_size()
	for c in used.x:
		var cd: Dictionary = m.cell(c, r)
		if cd.is_empty():
			continue
		best = maxi(best, int(fit.call(c, r)))
	return best


# --- Outline (group / ungroup) ---------------------------------------------------------------

static func outline_level(m, axis: int, i: int) -> int:
	return int((m.sheet().get("outline_rows" if axis == 1 else "outline_cols", {}) as Dictionary).get(str(i), 0))


static func group(m, axis: int, lo: int, hi: int, delta: int) -> void:
	var d: Dictionary = m.extra("outline_rows" if axis == 1 else "outline_cols", {})
	for k in range(lo, hi + 1):
		var lv := clampi(int(d.get(str(k), 0)) + delta, 0, 4)
		if lv == 0:
			d.erase(str(k))
		else:
			d[str(k)] = lv
	m.invalidate()


## Hides (collapse) or shows (expand) the grouped lines inside lo..hi.
static func set_detail(m, axis: int, lo: int, hi: int, show: bool) -> void:
	for k in range(lo, hi + 1):
		if outline_level(m, axis, k) > 0:
			set_hidden(m, axis, k, k, not show)


# --- Filters ---------------------------------------------------------------------------------

static func start_filter(m, rect: Array) -> void:
	var sh: Dictionary = m.sheet()
	if sh.has("filter"):
		clear_filter(m)
		return
	sh["filter"] = {"rng": rect.duplicate(), "crit": {}}
	apply_filter(m)


static func clear_filter(m) -> void:
	var sh: Dictionary = m.sheet()
	sh.erase("filter")
	sh.erase("frows")
	m.invalidate()


static func filter_columns(m) -> Array:
	var fl: Dictionary = m.sheet().get("filter", {})
	if fl.is_empty():
		return []
	var rect: Array = fl["rng"]
	var out: Array = []
	for c in range(int(rect[0]), int(rect[2]) + 1):
		out.append(c)
	return out


static func filter_values(m, col: int) -> Array:
	var fl: Dictionary = m.sheet().get("filter", {})
	if fl.is_empty():
		return []
	var rect: Array = fl["rng"]
	var seen := {}
	for r in range(int(rect[1]) + 1, int(rect[3]) + 1):
		seen[m.display(col, r)] = true
	var vals: Array = seen.keys()
	vals.sort_custom(func(a, b): return String(a).naturalnocasecmp_to(String(b)) < 0)
	return vals


static func set_filter_allowed(m, col: int, allowed: Variant) -> void:
	var fl: Dictionary = m.sheet().get("filter", {})
	if fl.is_empty():
		return
	var crit: Dictionary = fl.get("crit", {})
	if allowed == null:
		crit.erase(str(col))
	else:
		crit[str(col)] = allowed
	fl["crit"] = crit
	apply_filter(m)


## Recomputes which rows the filter hides (stored in sheet["frows"], not saved as user-hidden rows).
static func apply_filter(m) -> void:
	var sh: Dictionary = m.sheet()
	var fl: Dictionary = sh.get("filter", {})
	var hidden := {}
	if not fl.is_empty():
		var rect: Array = fl["rng"]
		var crit: Dictionary = fl.get("crit", {})
		for r in range(int(rect[1]) + 1, int(rect[3]) + 1):
			for k in crit.keys():
				var allowed: Array = crit[k]
				if not allowed.has(m.display(int(k), r)):
					hidden[str(r)] = true
					break
	sh["frows"] = hidden
	m.invalidate()


static func filter_active_cols(m) -> Dictionary:
	var fl: Dictionary = m.sheet().get("filter", {})
	return fl.get("crit", {}) if not fl.is_empty() else {}


# --- Conditional formatting ------------------------------------------------------------------

static func _num_of(v: Variant) -> Variant:
	if typeof(v) == TYPE_FLOAT:
		return float(v)
	if typeof(v) == TYPE_BOOL:
		return 1.0 if v else 0.0
	return null


static func _rule_stats(m, idx: int, rule: Dictionary) -> Dictionary:
	var cache: Dictionary = m.get_meta("cf_stats", {})
	if int(m.get_meta("cf_rev", -1)) != m.rev:
		cache = {}
		m.set_meta("cf_rev", m.rev)
		m.set_meta("cf_stats", cache)
	var key := "%d:%d" % [m.active, idx]
	if cache.has(key):
		return cache[key]
	var rect: Array = rule["rng"]
	var nums: Array = []
	var counts := {}
	for r in range(int(rect[1]), int(rect[3]) + 1):
		for c in range(int(rect[0]), int(rect[2]) + 1):
			if m.raw(c, r) == "":
				continue
			var v: Variant = m.value(c, r)
			var n: Variant = _num_of(v)
			if n != null and typeof(v) == TYPE_FLOAT:
				nums.append(float(n))
			var sig: String = m.display(c, r).to_lower()
			counts[sig] = int(counts.get(sig, 0)) + 1
	nums.sort()
	var st := {"nums": nums, "counts": counts, "min": 0.0, "max": 0.0, "mean": 0.0, "mid": 0.0}
	if not nums.is_empty():
		st["min"] = nums[0]
		st["max"] = nums[nums.size() - 1]
		st["mean"] = L.mean_of(nums)
		st["mid"] = L.percentile(nums, 0.5)
	cache[key] = st
	return st


static func _lerp_color(a: Color, b: Color, t: float) -> Color:
	return a.lerp(b, clampf(t, 0.0, 1.0))


## Formatting contributed by conditional rules for a cell: {fill, fg, b, i, bar (0..1), bar_color, icon (0..2)}.
static func cf_style(m, c: int, r: int) -> Dictionary:
	var rules: Array = m.sheet().get("cf", [])
	if rules.is_empty():
		return {}
	var out := {}
	for idx in rules.size():
		var rule: Dictionary = rules[idx]
		var rect: Array = rule.get("rng", [])
		if rect.size() < 4 or not contains(rect, c, r):
			continue
		var v: Variant = m.value(c, r)
		var blank: bool = m.raw(c, r) == ""
		var hit := false
		var typ := String(rule.get("type", "cell"))
		match typ:
			"cell":
				if blank:
					continue
				hit = _cell_rule(m, rule, v)
			"text":
				var s: String = m.display(c, r).to_lower()
				var a := String(rule.get("a", "")).to_lower()
				match String(rule.get("op", "contains")):
					"contains": hit = s.contains(a) and not blank
					"notcontains": hit = not s.contains(a)
					"begins": hit = s.begins_with(a)
					"ends": hit = s.ends_with(a)
			"dup", "unique":
				if blank:
					continue
				var st: Dictionary = _rule_stats(m, idx, rule)
				var cnt := int((st["counts"] as Dictionary).get(m.display(c, r).to_lower(), 0))
				hit = (cnt > 1) if typ == "dup" else (cnt == 1)
			"top", "bottom":
				var st2: Dictionary = _rule_stats(m, idx, rule)
				var nums: Array = st2["nums"]
				if typeof(v) != TYPE_FLOAT or nums.is_empty():
					continue
				var n := int(rule.get("n", 10))
				if bool(rule.get("pct", false)):
					n = maxi(1, int(ceil(float(nums.size()) * float(n) / 100.0)))
				n = clampi(n, 1, nums.size())
				if typ == "top":
					hit = float(v) >= float(nums[nums.size() - n])
				else:
					hit = float(v) <= float(nums[n - 1])
			"avg":
				var st3: Dictionary = _rule_stats(m, idx, rule)
				if typeof(v) != TYPE_FLOAT:
					continue
				hit = float(v) > float(st3["mean"]) if String(rule.get("op", "above")) == "above" else float(v) < float(st3["mean"])
			"formula":
				var tl := String(rule.get("expr", ""))
				if tl.begins_with("="):
					var sh_txt: String = m.shift_formula(tl, c - int(rect[0]), r - int(rect[1]))
					var res: Variant = F.new(m, sh_txt.substr(1), m.active, c, r).run()
					hit = typeof(res) == TYPE_BOOL and res or (typeof(res) == TYPE_FLOAT and float(res) != 0.0)
			"scale":
				var st4: Dictionary = _rule_stats(m, idx, rule)
				if typeof(v) != TYPE_FLOAT:
					continue
				var lo: float = st4["min"]
				var hi: float = st4["max"]
				var t := 0.5 if hi == lo else (float(v) - lo) / (hi - lo)
				var c1 := Color.html(String(rule.get("c1", "#f8696b")))
				var c2 := Color.html(String(rule.get("c2", "#63be7b")))
				var col: Color
				if String(rule.get("c3", "")) != "":
					var mid := Color.html(String(rule.get("c3")))
					col = _lerp_color(c1, mid, t * 2.0) if t < 0.5 else _lerp_color(mid, c2, (t - 0.5) * 2.0)
				else:
					col = _lerp_color(c1, c2, t)
				out["fill"] = "#" + col.to_html(false)
				continue
			"bar":
				var st5: Dictionary = _rule_stats(m, idx, rule)
				if typeof(v) != TYPE_FLOAT:
					continue
				var lo2: float = minf(0.0, st5["min"])
				var hi2: float = st5["max"]
				out["bar"] = 0.0 if hi2 == lo2 else clampf((float(v) - lo2) / (hi2 - lo2), 0.0, 1.0)
				out["bar_color"] = String(rule.get("color", "#638ec6"))
				continue
			"icons":
				var st6: Dictionary = _rule_stats(m, idx, rule)
				if typeof(v) != TYPE_FLOAT:
					continue
				var span: float = float(st6["max"]) - float(st6["min"])
				var tt := 0.5 if span == 0.0 else (float(v) - float(st6["min"])) / span
				out["icon"] = 2 if tt >= 2.0 / 3.0 else (1 if tt >= 1.0 / 3.0 else 0)
				continue
		if hit:
			for k in ["fill", "fg", "b", "i"]:
				if rule.has(k):
					out[k] = rule[k]
	return out


static func _cell_rule(m, rule: Dictionary, v: Variant) -> bool:
	var a: Variant = rule.get("a", 0)
	var b: Variant = rule.get("b", 0)
	var op := String(rule.get("op", "gt"))
	var x: Variant = _num_of(v)
	var an: Variant = float(str(a)) if str(a).is_valid_float() else null
	var bn: Variant = float(str(b)) if str(b).is_valid_float() else null
	if x != null and an != null:
		var f := float(x)
		var fa := float(an)
		match op:
			"gt": return f > fa
			"lt": return f < fa
			"ge": return f >= fa
			"le": return f <= fa
			"eq": return is_equal_approx(f, fa)
			"ne": return not is_equal_approx(f, fa)
			"between": return bn != null and f >= minf(fa, float(bn)) and f <= maxf(fa, float(bn))
			"nbetween": return bn != null and (f < minf(fa, float(bn)) or f > maxf(fa, float(bn)))
		return false
	var s := str(v).to_lower()
	var sa := str(a).to_lower()
	match op:
		"eq": return s == sa
		"ne": return s != sa
		"gt": return s > sa
		"lt": return s < sa
	return false


# --- Data validation -------------------------------------------------------------------------

static func dv_for(m, c: int, r: int) -> Dictionary:
	for rule in m.sheet().get("dv", []):
		if contains(rule["rng"], c, r):
			return rule
	return {}


static func dv_items(m, rule: Dictionary) -> Array:
	var src := String(rule.get("list", ""))
	var out: Array = []
	if src.begins_with("="):
		var v: Variant = F.new(m, src.substr(1), m.active).run_raw()
		if F.is_rng(v):
			for x in (v as Dictionary)["v"]:
				if String(x) != "":
					out.append(F.gen(float(x)) if typeof(x) == TYPE_FLOAT else String(x))
		return out
	for part in src.split(","):
		var t := part.strip_edges()
		if t != "":
			out.append(t)
	return out


## Returns an error message when `text` is not allowed in (c, r); "" when fine.
static func dv_check(m, c: int, r: int, text: String) -> String:
	var rule := dv_for(m, c, r)
	if rule.is_empty() or text == "":
		return "" if rule.is_empty() or bool(rule.get("blank", true)) else "A value is required."
	var msg := String(rule.get("msg", "This value doesn't match the data validation restrictions for this cell."))
	var typ := String(rule.get("type", "any"))
	var t := text.strip_edges()
	match typ:
		"list":
			for it in dv_items(m, rule):
				if String(it).to_lower() == t.to_lower():
					return ""
			return msg
		"whole", "decimal", "date", "length":
			var n: float
			if typ == "date":
				var dv: Variant = L.parse_date(t)
				if dv == null and t.is_valid_float():
					dv = t.to_float()
				if dv == null:
					return msg
				n = float(dv)
			elif typ == "length":
				n = float(t.length())
			else:
				if not t.is_valid_float():
					return msg
				n = t.to_float()
				if typ == "whole" and not is_equal_approx(n, roundf(n)):
					return msg
			var a := _dv_bound(rule.get("a", 0), typ)
			var b := _dv_bound(rule.get("b", 0), typ)
			var ok := false
			match String(rule.get("op", "between")):
				"between": ok = n >= minf(a, b) and n <= maxf(a, b)
				"nbetween": ok = n < minf(a, b) or n > maxf(a, b)
				"eq": ok = is_equal_approx(n, a)
				"ne": ok = not is_equal_approx(n, a)
				"gt": ok = n > a
				"lt": ok = n < a
				"ge": ok = n >= a
				"le": ok = n <= a
			return "" if ok else msg
		"custom":
			var ex := String(rule.get("expr", ""))
			if ex.begins_with("="):
				# Evaluate with the typed text standing in for the cell itself.
				var held: String = m.raw(c, r)
				m.set_raw(c, r, t)
				var res: Variant = F.new(m, ex.substr(1), m.active, c, r).run()
				m.set_raw(c, r, held)
				var good: bool = (typeof(res) == TYPE_BOOL and res) or (typeof(res) == TYPE_FLOAT and float(res) != 0.0)
				return "" if good else msg
	return ""


static func _dv_bound(v: Variant, typ: String) -> float:
	var s := str(v)
	if typ == "date":
		var d: Variant = L.parse_date(s)
		if d != null:
			return float(d)
	return s.to_float() if s.is_valid_float() else 0.0


## Cells that currently break their validation rule.
static func dv_invalid(m) -> Array:
	var out: Array = []
	var used: Vector2i = m.used_size()
	for rule in m.sheet().get("dv", []):
		var rect: Array = rule["rng"]
		for r in range(int(rect[1]), mini(int(rect[3]), used.y - 1) + 1):
			for c in range(int(rect[0]), mini(int(rect[2]), used.x - 1) + 1):
				var raw: String = m.raw(c, r)
				if raw != "" and not raw.begins_with("=") and dv_check(m, c, r, raw) != "":
					out.append(Vector2i(c, r))
	return out


# --- Fill series -----------------------------------------------------------------------------

static func _trailing_number(s: String) -> Array:
	var k := s.length()
	while k > 0 and s[k - 1] >= "0" and s[k - 1] <= "9":
		k -= 1
	if k == s.length():
		return []
	return [s.substr(0, k), int(s.substr(k)), s.length() - k]


static func _name_index(s: String) -> Array:
	var lower := s.to_lower()
	for lst in [L.MONTHS, L.DAYS]:
		for k in lst.size():
			var full: String = lst[k]
			if lower == full.to_lower():
				return [lst, k, false]
			if lower == full.left(3).to_lower():
				return [lst, k, true]
	return []


## The value for step `n` (1-based, beyond the source) of one line of source cells.
static func _series_value(src: Array, n: int) -> Variant:
	var cnt := src.size()
	var all_num := true
	for cd in src:
		var raw := String((cd as Dictionary).get("v", ""))
		if raw == "" or raw.begins_with("=") or not raw.is_valid_float():
			all_num = false
	if all_num and cnt >= 2:
		var first := String(src[0].get("v", "")).to_float()
		var last := String(src[cnt - 1].get("v", "")).to_float()
		var step := (last - first) / float(cnt - 1)
		return F.gen(last + step * float(n))
	var tail: Dictionary = src[(n - 1) % cnt]
	var raw2 := String(tail.get("v", ""))
	if cnt == 1:
		var info := _name_index(raw2)
		if not info.is_empty():
			var lst: Array = info[0]
			var nm := String(lst[(int(info[1]) + n) % lst.size()])
			return nm.left(3) if bool(info[2]) else nm
		var tn := _trailing_number(raw2)
		if not tn.is_empty() and not raw2.begins_with("="):
			return "%s%0*d" % [String(tn[0]), int(tn[2]), int(tn[1]) + n]
	return null


## Fills `dst` from the cells of `src`; dst extends src below / right / above / left of it.
static func fill(m, src: Array, dst: Array) -> void:
	var down: bool = int(dst[3]) > int(src[3])
	var up: bool = int(dst[1]) < int(src[1])
	var right: bool = int(dst[2]) > int(src[2])
	var left: bool = int(dst[0]) < int(src[0])
	if not (down or up or right or left):
		return
	var vertical := down or up
	var forward := down or right
	var lines := (int(src[2]) - int(src[0]) + 1) if vertical else (int(src[3]) - int(src[1]) + 1)
	var span := (int(src[3]) - int(src[1]) + 1) if vertical else (int(src[2]) - int(src[0]) + 1)
	for li in lines:
		var cells_src: Array = []
		for k in span:
			var cc := int(src[0]) + (li if vertical else k)
			var rr := int(src[1]) + (k if vertical else li)
			cells_src.append((m.cell(cc, rr) as Dictionary).duplicate(true))
		var steps := 0
		if vertical:
			steps = (int(dst[3]) - int(src[3])) if forward else (int(src[1]) - int(dst[1]))
		else:
			steps = (int(dst[2]) - int(src[2])) if forward else (int(src[0]) - int(dst[0]))
		# For fills going up / left the source order is reversed so the series runs backwards.
		var seq: Array = cells_src if forward else _reversed_series(cells_src)
		for n in range(1, steps + 1):
			var tc: int
			var tr: int
			if vertical:
				tc = int(src[0]) + li
				tr = (int(src[3]) + n) if forward else (int(src[1]) - n)
			else:
				tr = int(src[1]) + li
				tc = (int(src[2]) + n) if forward else (int(src[0]) - n)
			if tc < 0 or tr < 0 or tc >= m.MAX_COLS or tr >= m.MAX_ROWS:
				continue
			var proto: Dictionary = (seq[(n - 1) % seq.size()] as Dictionary).duplicate(true)
			var sv: Variant = _series_value(seq, n)
			if sv != null:
				proto["v"] = String(sv)
			elif String(proto.get("v", "")).begins_with("="):
				var si := (n - 1) % seq.size()
				var sc := (int(src[0]) + li) if vertical else (int(src[0]) + si if forward else int(src[2]) - si)
				var sr := (int(src[1]) + si if forward else int(src[3]) - si) if vertical else (int(src[1]) + li)
				proto["v"] = m.shift_formula(String(proto["v"]), tc - sc, tr - sr)
			if proto.is_empty():
				m.clear_cell(tc, tr)
			else:
				m.cells()[m.key(tc, tr)] = proto
	m.invalidate()


static func _reversed_series(list: Array) -> Array:
	var out: Array = list.duplicate()
	out.reverse()
	return out


# --- Dependencies (trace precedents / dependents) --------------------------------------------

static func precedents(m, c: int, r: int) -> Array:
	var f: String = m.raw(c, r)
	var out: Array = []
	if not f.begins_with("="):
		return out
	var re := RegEx.new()
	re.compile(m.REF_RE)
	var found: Array = re.search_all(f)
	var k := 0
	while k < found.size():
		var mt: RegExMatch = found[k]
		k += 1
		if mt.get_string(1) != "" or f.left(mt.get_start()).count("\"") % 2 == 1:
			continue
		var a: Vector2i = F.parse_ref(mt.get_string(3) + mt.get_string(5))
		if a.x < 0:
			continue
		var b := a
		if k < found.size() and mt.get_end() < f.length() and f[mt.get_end()] == ":" and (found[k] as RegExMatch).get_start() == mt.get_end() + 1:
			var nxt: RegExMatch = found[k]
			var b2: Vector2i = F.parse_ref(nxt.get_string(3) + nxt.get_string(5))
			if b2.x >= 0:
				b = b2
				k += 1
		var rect := norm(a.x, a.y, b.x, b.y)
		var cap := 0
		for rr in range(int(rect[1]), int(rect[3]) + 1):
			for cc in range(int(rect[0]), int(rect[2]) + 1):
				out.append(Vector2i(cc, rr))
				cap += 1
				if cap > 400:
					break
	return out


static func dependents(m, c: int, r: int) -> Array:
	var out: Array = []
	for k in m.cells().keys():
		var p: Vector2i = F.parse_ref(String(k))
		if p.x < 0:
			continue
		for pre in precedents(m, p.x, p.y):
			if pre == Vector2i(c, r):
				out.append(p)
				break
	return out


# --- Pagination for print / PDF --------------------------------------------------------------

static func page_setup(m) -> Dictionary:
	var d: Dictionary = {"orient": "portrait", "size": "A4", "margin": "Normal", "scale": 100, "grid": false, "heads": false, "center_h": false, "area": [], "breaks_r": [], "breaks_c": [], "title_rows": [], "title_cols": []}
	var cur: Dictionary = m.sheet().get("page", {})
	for k in cur.keys():
		d[k] = cur[k]
	return d


static func page_size_pt(setup: Dictionary) -> Vector2:
	var sz: Array = PAPER.get(String(setup["size"]), PAPER["A4"])
	var w := float(sz[0])
	var h := float(sz[1])
	if String(setup["orient"]) == "landscape":
		return Vector2(h, w)
	return Vector2(w, h)


static func print_area(m) -> Array:
	var setup := page_setup(m)
	var area: Array = setup["area"]
	if area.size() == 4:
		return area
	var used: Vector2i = m.used_size()
	return [0, 0, maxi(0, used.x - 1), maxi(0, used.y - 1)]


## Splits the print area into pages: {"cols": [[c0, c1], ...], "rows": [[r0, r1], ...]} sized in 96-dpi pixels.
static func paginate(m) -> Dictionary:
	var setup := page_setup(m)
	var area := print_area(m)
	var page := page_size_pt(setup)
	var mar: float = float(MARGINS.get(String(setup["margin"]), 54.0))
	var scale := maxf(0.1, float(setup["scale"]) / 100.0)
	var avail_w := (page.x - mar * 2.0) / 0.75 / scale
	var avail_h := (page.y - mar * 2.0) / 0.75 / scale
	var head_w := 30.0 if bool(setup["heads"]) else 0.0
	var head_h := 20.0 if bool(setup["heads"]) else 0.0
	var title_h := 0.0
	var tr: Array = setup["title_rows"]
	if tr.size() == 2:
		for r in range(int(tr[0]), int(tr[1]) + 1):
			title_h += row_height(m, r)
	var cols: Array = []
	var x := head_w
	var start := int(area[0])
	var breaks_c: Array = setup["breaks_c"]
	for c in range(int(area[0]), int(area[2]) + 1):
		if col_hidden(m, c):
			continue
		var w := float(m.col_width(c))
		if (x + w > avail_w and c > start) or (breaks_c.has(c) and c > start):
			cols.append([start, c - 1])
			start = c
			x = head_w
		x += w
	cols.append([start, int(area[2])])
	var rows: Array = []
	var y := head_h
	var rstart := int(area[1])
	var breaks_r: Array = setup["breaks_r"]
	for r in range(int(area[1]), int(area[3]) + 1):
		if row_hidden(m, r):
			continue
		var hh := float(row_height(m, r))
		var limit := avail_h - (title_h if rows.size() > 0 or rstart != int(area[1]) else 0.0)
		if (y + hh > limit and r > rstart) or (breaks_r.has(r) and r > rstart):
			rows.append([rstart, r - 1])
			rstart = r
			y = head_h
		y += hh
	rows.append([rstart, int(area[3])])
	return {"cols": cols, "rows": rows}
