@tool
extends RefCounted
## DotCraft data tools that work on the model: find / replace, flash fill, text to columns, goal seek, subtotals,
## forecasting, descriptive statistics, regression, formula evaluation steps, workbook statistics, accessibility and
## error checks. Static; `m` is the model. Original code.

const F := preload("res://addons/zetra_blue/dotcraft/dc_formula.gd")
const L := preload("res://addons/zetra_blue/dotcraft/dc_lib.gd")
const Ops := preload("res://addons/zetra_blue/dotcraft/dc_ops.gd")


# --- Find / replace --------------------------------------------------------------------------

## Cells that match: [[sheet, col, row], ...] in reading order.
static func find_all(m, text: String, match_case: bool, whole: bool, in_formulas: bool, all_sheets: bool) -> Array:
	var out: Array = []
	if text == "":
		return out
	var needle := text if match_case else text.to_lower()
	var sheet_ids: Array = range(m.sheets.size()) if all_sheets else [m.active]
	for si in sheet_ids:
		var keys: Array = (m.sheets[si]["cells"] as Dictionary).keys()
		var pts: Array = []
		for k in keys:
			var p: Vector2i = F.parse_ref(String(k))
			if p.x >= 0:
				pts.append(p)
		pts.sort_custom(func(a: Vector2i, b: Vector2i): return a.y < b.y or (a.y == b.y and a.x < b.x))
		for p in pts:
			var raw: String = m.raw_at(si, p.x, p.y)
			var hay := raw
			if not in_formulas or not raw.begins_with("="):
				var v: Variant = m.value_at(si, p.x, p.y)
				hay = (F.gen(float(v)) if typeof(v) == TYPE_FLOAT else String(v)) if not (raw.begins_with("=") and in_formulas) else raw
			if raw.begins_with("=") and in_formulas:
				hay = raw
			var h := hay if match_case else hay.to_lower()
			if (h == needle) if whole else h.contains(needle):
				out.append([si, p.x, p.y])
	return out


## Replaces in constants and formula text of the matched cells. Returns how many cells changed.
static func replace_all(m, text: String, with: String, match_case: bool, whole: bool, all_sheets: bool) -> int:
	var n := 0
	for hit in find_all(m, text, match_case, whole, true, all_sheets):
		var si: int = hit[0]
		var raw: String = m.raw_at(si, hit[1], hit[2])
		var nr := raw
		if whole:
			nr = with
		else:
			nr = raw.replace(text, with) if match_case else _replace_nocase(raw, text, with)
		if nr != raw:
			var keep: int = m.active
			m.active = si
			m.set_raw(hit[1], hit[2], nr)
			m.active = keep
			n += 1
	return n


static func _replace_nocase(s: String, needle: String, with: String) -> String:
	var out := ""
	var low := s.to_lower()
	var nl := needle.to_lower()
	var i := 0
	while i < s.length():
		if nl != "" and low.substr(i, nl.length()) == nl:
			out += with
			i += nl.length()
		else:
			out += s[i]
			i += 1
	return out


## Go To Special: "formulas", "constants", "blanks", "notes", "comments", "validation", "formats", "errors".
static func go_to_special(m, kind: String, rect: Array) -> Array:
	var out: Array = []
	var used: Vector2i = m.used_size()
	var single: bool = int(rect[0]) == int(rect[2]) and int(rect[1]) == int(rect[3])
	var r0 := 0 if single else int(rect[1])
	var c0 := 0 if single else int(rect[0])
	var r1 := (used.y - 1) if single else mini(int(rect[3]), maxi(used.y - 1, 0))
	var c1 := (used.x - 1) if single else mini(int(rect[2]), maxi(used.x - 1, 0))
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			var cd: Dictionary = m.cell(c, r)
			var raw: String = m.raw(c, r)
			var ok := false
			match kind:
				"formulas": ok = raw.begins_with("=")
				"constants": ok = raw != "" and not raw.begins_with("=")
				"blanks": ok = raw == ""
				"notes": ok = String(cd.get("note", "")) != ""
				"comments": ok = (cd.get("cmt", []) as Array).size() > 0
				"validation": ok = not Ops.dv_for(m, c, r).is_empty()
				"formats": ok = not Ops.cf_style(m, c, r).is_empty()
				"errors": ok = raw != "" and F.is_err(m.value(c, r))
			if ok:
				out.append(Vector2i(c, r))
	return out


# --- Flash fill ------------------------------------------------------------------------------

static func _tokens(s: String) -> PackedStringArray:
	var parts := s.replace(",", " ").replace(";", " ").split(" ", false)
	return parts


static func _proper(s: String) -> String:
	var out := ""
	var up := true
	for ch in s.to_lower():
		var letter: bool = ch.to_upper() != ch.to_lower()
		out += ch.to_upper() if (letter and up) else ch
		up = not letter
	return out


static func _only(s: String, digits: bool) -> String:
	var out := ""
	for ch in s:
		var is_d: bool = ch >= "0" and ch <= "9"
		if digits == is_d and (digits or ch.to_upper() != ch.to_lower()):
			out += ch
	return out


## Candidate transforms of the source text. Each entry is [label, Callable].
static func _base_transforms(examples: Array) -> Array:
	var out: Array = []
	out.append(["same", func(s: String) -> String: return s])
	out.append(["upper", func(s: String) -> String: return s.to_upper()])
	out.append(["lower", func(s: String) -> String: return s.to_lower()])
	out.append(["proper", func(s: String) -> String: return _proper(s)])
	out.append(["trim", func(s: String) -> String: return s.strip_edges()])
	out.append(["nospace", func(s: String) -> String: return s.replace(" ", "")])
	out.append(["digits", func(s: String) -> String: return _only(s, true)])
	out.append(["letters", func(s: String) -> String: return _only(s, false)])
	out.append(["initials", func(s: String) -> String:
		var o := ""
		for t in _tokens(s):
			o += t.left(1).to_upper()
		return o])
	out.append(["last token", func(s: String) -> String:
		var t := _tokens(s)
		return t[t.size() - 1] if t.size() > 0 else ""])
	for n in range(1, 6):
		out.append(["token%d" % n, func(s: String) -> String:
			var t := _tokens(s)
			return t[n - 1] if n - 1 < t.size() else ""])
	out.append(["all but last", func(s: String) -> String:
		var t := _tokens(s)
		return " ".join(t.slice(0, maxi(0, t.size() - 1)))])
	out.append(["swap", func(s: String) -> String:
		var t := _tokens(s)
		return (t[t.size() - 1] + " " + " ".join(t.slice(0, t.size() - 1))) if t.size() > 1 else s])
	for d in [" ", ",", "-", "@", ".", "/", "_", ":", "(", "|"]:
		out.append(["before " + d, func(s: String) -> String:
			var i := s.find(d)
			return s.left(i).strip_edges() if i >= 0 else ""])
		out.append(["after " + d, func(s: String) -> String:
			var i := s.rfind(d) if d == "." else s.find(d)
			return s.substr(i + d.length()).strip_edges() if i >= 0 else ""])
	var lens := {}
	for ex in examples:
		var o: String = ex[1]
		lens[o.length()] = true
	for k in range(1, 13):
		out.append(["left%d" % k, func(s: String) -> String: return s.left(k)])
		out.append(["right%d" % k, func(s: String) -> String: return s.right(k)])
	return out


## Learns a text rule from the filled cells of column `col` (rows r0..r1) and fills the empty ones.
## The source is the nearest column on the left that has text for the example rows. Returns the number filled.
static func flash_fill(m, col: int, r0: int, r1: int) -> int:
	var src_col := col - 1
	while src_col >= 0:
		var any := false
		for r in range(r0, r1 + 1):
			if m.raw(src_col, r) != "":
				any = true
		if any:
			break
		src_col -= 1
	if src_col < 0:
		return 0
	var examples: Array = []
	for r in range(r0, r1 + 1):
		if m.raw(col, r) != "" and m.raw(src_col, r) != "":
			examples.append([m.display(src_col, r), m.display(col, r)])
	if examples.is_empty():
		return 0
	var chosen: Callable = Callable()
	var prefix := ""
	var suffix := ""
	for cand in _base_transforms(examples):
		var f: Callable = cand[1]
		var first_out: String = f.call(examples[0][0])
		var idx := String(examples[0][1]).find(first_out) if first_out != "" else -1
		if first_out == "" and String(examples[0][1]) != "":
			continue
		if idx < 0:
			continue
		var pre := String(examples[0][1]).left(idx)
		var suf := String(examples[0][1]).substr(idx + first_out.length())
		var ok := true
		for ex in examples:
			if pre + String(f.call(ex[0])) + suf != String(ex[1]):
				ok = false
				break
		if ok:
			chosen = f
			prefix = pre
			suffix = suf
			break
	if not chosen.is_valid():
		return 0
	var n := 0
	for r in range(r0, r1 + 1):
		if m.raw(col, r) == "" and m.raw(src_col, r) != "":
			m.set_raw(col, r, prefix + String(chosen.call(m.display(src_col, r))) + suffix)
			n += 1
	return n


# --- Text to columns -------------------------------------------------------------------------

static func split_line(line: String, delim: String, merge: bool) -> PackedStringArray:
	var parts := PackedStringArray()
	var cur := ""
	var quoted := false
	var i := 0
	while i < line.length():
		var ch := line[i]
		if ch == "\"":
			quoted = not quoted
		elif not quoted and delim != "" and line.substr(i, delim.length()) == delim:
			parts.append(cur)
			cur = ""
			i += delim.length()
			if merge:
				while line.substr(i, delim.length()) == delim and i < line.length():
					i += delim.length()
			continue
		else:
			cur += ch
		i += 1
	parts.append(cur)
	return parts


## Splits the text of column `col` (rows r0..r1) into that column and the ones to its right. Returns columns used.
static func text_to_columns(m, col: int, r0: int, r1: int, delim: String, merge: bool, fixed: Array = []) -> int:
	var widest := 1
	var rows: Array = []
	for r in range(r0, r1 + 1):
		var txt: String = m.raw(col, r)
		var parts := PackedStringArray()
		if not fixed.is_empty():
			var at := 0
			for w in fixed:
				parts.append(txt.substr(at, int(w) - at).strip_edges())
				at = int(w)
			parts.append(txt.substr(at).strip_edges())
		else:
			parts = split_line(txt, delim, merge)
		rows.append(parts)
		widest = maxi(widest, parts.size())
	for i in rows.size():
		var parts2: PackedStringArray = rows[i]
		for j in parts2.size():
			if col + j < m.MAX_COLS:
				m.set_raw(col + j, r0 + i, parts2[j])
	return widest


# --- What-if / forecast / statistics ---------------------------------------------------------

## Finds a value for the changing cell that makes the target formula cell equal `goal`.
static func goal_seek(m, tc: int, tr: int, goal: float, cc: int, cr: int) -> Dictionary:
	var original: String = m.raw(cc, cr)
	var f := func(x: float) -> float:
		m.set_raw(cc, cr, F.gen(x) if absf(x) < 1e15 else str(x))
		var v: Variant = m.value(tc, tr)
		return (float(v) - goal) if typeof(v) == TYPE_FLOAT else NAN
	var start := 0.0
	if original.is_valid_float():
		start = original.to_float()
	var x0 := start
	var x1 := start + (1.0 if absf(start) < 1.0 else absf(start) * 0.1)
	var f0: float = f.call(x0)
	var f1: float = f.call(x1)
	var found := false
	if not is_nan(f0) and not is_nan(f1):
		for _i in 80:
			if absf(f1) < 1e-9:
				found = true
				break
			if f1 == f0:
				break
			var x2 := x1 - f1 * (x1 - x0) / (f1 - f0)
			x0 = x1
			f0 = f1
			x1 = x2
			f1 = f.call(x1)
			if is_nan(f1):
				break
	if not found and not is_nan(f1) and absf(f1) < 1e-6:
		found = true
	if not found:
		# Bracket and bisect as a fallback.
		var lo := -1e6
		var hi := 1e6
		var flo: float = f.call(lo)
		var fhi: float = f.call(hi)
		if not is_nan(flo) and not is_nan(fhi) and flo * fhi <= 0.0:
			for _i in 200:
				var mid := (lo + hi) * 0.5
				var fm: float = f.call(mid)
				if absf(fm) < 1e-9:
					x1 = mid
					found = true
					break
				if flo * fm <= 0.0:
					hi = mid
				else:
					lo = mid
					flo = fm
			if not found:
				x1 = (lo + hi) * 0.5
	if found:
		var v := snappedf(x1, 1e-9)
		m.set_raw(cc, cr, F.gen(v))
		return {"ok": true, "value": v, "result": m.value(tc, tr)}
	m.set_raw(cc, cr, original)
	return {"ok": false}


## Linear forecast. xs / ys are Arrays of floats; returns {"slope", "intercept", "r2", "se", "points": [[x, y, lo, hi]]}.
static func forecast(xs: Array, ys: Array, future_x: Array) -> Dictionary:
	var n := xs.size()
	if n < 2:
		return {}
	var mx := L.mean_of(xs)
	var my := L.mean_of(ys)
	var sxy := 0.0
	var sxx := 0.0
	var syy := 0.0
	for i in n:
		sxy += (float(xs[i]) - mx) * (float(ys[i]) - my)
		sxx += (float(xs[i]) - mx) * (float(xs[i]) - mx)
		syy += (float(ys[i]) - my) * (float(ys[i]) - my)
	if sxx == 0.0:
		return {}
	var slope := sxy / sxx
	var icpt := my - slope * mx
	var sse := 0.0
	for i in n:
		var e := float(ys[i]) - (icpt + slope * float(xs[i]))
		sse += e * e
	var se := sqrt(sse / maxf(1.0, float(n - 2)))
	var pts: Array = []
	for x in future_x:
		var y := icpt + slope * float(x)
		var band := 1.96 * se * sqrt(1.0 + 1.0 / float(n) + (float(x) - mx) * (float(x) - mx) / sxx)
		pts.append([float(x), y, y - band, y + band])
	return {"slope": slope, "intercept": icpt, "r2": (sxy * sxy) / (sxx * syy) if syy > 0.0 else 1.0, "se": se, "points": pts}


## Numeric values of a column inside a rect (skips text and blanks).
static func column_numbers(m, c: int, r0: int, r1: int) -> Array:
	var out: Array = []
	for r in range(r0, r1 + 1):
		var v: Variant = m.value(c, r)
		if typeof(v) == TYPE_FLOAT and m.raw(c, r) != "":
			out.append(float(v))
	return out


static func descriptive(m, rect: Array) -> Array:
	var rows: Array = [["Statistic"]]
	var labels := ["Mean", "Standard error", "Median", "Mode", "Standard deviation", "Sample variance", "Range", "Minimum", "Maximum", "Sum", "Count"]
	for lab in labels:
		rows.append([lab])
	for c in range(int(rect[0]), int(rect[2]) + 1):
		var nums := column_numbers(m, c, int(rect[1]), int(rect[3]))
		rows[0].append("Column " + F.col_name(c))
		if nums.size() < 2:
			for i in labels.size():
				rows[i + 1].append("")
			continue
		var sorted_n := nums.duplicate()
		sorted_n.sort()
		var mean := L.mean_of(nums)
		var ss := 0.0
		for x in nums:
			ss += (float(x) - mean) * (float(x) - mean)
		var variance := ss / float(nums.size() - 1)
		var sd := sqrt(variance)
		var mode_v := ""
		var best := 1
		for x in nums:
			var cnt := 0
			for y in nums:
				if is_equal_approx(float(x), float(y)):
					cnt += 1
			if cnt > best:
				best = cnt
				mode_v = F.gen(float(x))
		var sum := 0.0
		for x in nums:
			sum += float(x)
		var vals := [mean, sd / sqrt(float(nums.size())), L.percentile(sorted_n, 0.5), mode_v if mode_v != "" else "#N/A", sd, variance, float(sorted_n[sorted_n.size() - 1]) - float(sorted_n[0]), sorted_n[0], sorted_n[sorted_n.size() - 1], sum, float(nums.size())]
		for i in vals.size():
			rows[i + 1].append(F.gen(float(vals[i])) if typeof(vals[i]) != TYPE_STRING else vals[i])
	return rows


static func correlation_matrix(m, rect: Array) -> Array:
	var cols: Array = []
	for c in range(int(rect[0]), int(rect[2]) + 1):
		cols.append(c)
	var rows: Array = [[""]]
	for c in cols:
		rows[0].append("Column " + F.col_name(c))
	for a in cols:
		var line: Array = ["Column " + F.col_name(a)]
		for b in cols:
			var xs := column_numbers(m, a, int(rect[1]), int(rect[3]))
			var ys := column_numbers(m, b, int(rect[1]), int(rect[3]))
			var n := mini(xs.size(), ys.size())
			if n < 2:
				line.append("")
				continue
			var mx := L.mean_of(xs.slice(0, n))
			var my := L.mean_of(ys.slice(0, n))
			var sxy := 0.0
			var sxx := 0.0
			var syy := 0.0
			for i in n:
				sxy += (float(xs[i]) - mx) * (float(ys[i]) - my)
				sxx += (float(xs[i]) - mx) * (float(xs[i]) - mx)
				syy += (float(ys[i]) - my) * (float(ys[i]) - my)
			line.append(F.gen(snappedf(sxy / sqrt(sxx * syy), 1e-6)) if sxx > 0.0 and syy > 0.0 else "")
		rows.append(line)
	return rows


## Subtotals: the rect must be sorted by `group_col` and start with a header row. Inserts a subtotal row after each
## group and a grand total at the end. fn: SUM, COUNT, AVERAGE, MAX, MIN. Returns the number of rows inserted.
static func subtotal(m, rect: Array, group_col: int, fn: String, value_cols: Array) -> int:
	var first := int(rect[1]) + 1
	var last := int(rect[3])
	var groups: Array = []
	var start := first
	for r in range(first, last + 2):
		var changed: bool = r > last or m.display(group_col, r) != m.display(group_col, start)
		if changed:
			if r - 1 >= start:
				groups.append([start, r - 1])
			start = r
	var inserted := 0
	for gi in range(groups.size() - 1, -1, -1):
		var g: Array = groups[gi]
		m.insert_line(1, int(g[1]) + 1)
		inserted += 1
		var row := int(g[1]) + 1
		m.set_raw(group_col, row, "%s %s" % [m.display(group_col, int(g[0])), fn.capitalize()] if fn != "SUM" else "%s Total" % m.display(group_col, int(g[0])))
		for vc in value_cols:
			m.set_raw(int(vc), row, "=%s(%s%d:%s%d)" % [fn, F.col_name(int(vc)), int(g[0]) + 1, F.col_name(int(vc)), int(g[1]) + 1])
		m.set_style(group_col, row, "b", true)
	var grand := last + inserted + 1
	m.insert_line(1, grand)
	inserted += 1
	m.set_raw(group_col, grand, "Grand Total")
	m.set_style(group_col, grand, "b", true)
	for vc in value_cols:
		var parts: Array = []
		var shift := 0
		for g in groups:
			var sub_row := int(g[1]) + shift + 1
			parts.append("%s%d" % [F.col_name(int(vc)), sub_row + 1])
			shift += 1
		if fn == "SUM" or fn == "COUNT":
			m.set_raw(int(vc), grand, "=SUM(%s)" % ",".join(PackedStringArray(parts)))
		else:
			m.set_raw(int(vc), grand, "=%s(%s%d:%s%d)" % [fn, F.col_name(int(vc)), first + 1, F.col_name(int(vc)), grand])
		m.set_style(int(vc), grand, "b", true)
	return inserted


# --- Formula evaluation steps ----------------------------------------------------------------

## Successive forms of a formula, each with one more part evaluated, ending with the result.
static func evaluate_steps(m, c: int, r: int) -> Array:
	var f: String = m.raw(c, r)
	var steps: Array = [f]
	if not f.begins_with("="):
		return steps
	var cur := f.substr(1)
	var guard := 0
	# 1. replace each cell / range reference by its value
	var re := RegEx.create_from_string(m.REF_RE)
	var parts: Array = re.search_all(cur)
	if not parts.is_empty():
		var out := ""
		var last := 0
		for mt in parts:
			out += cur.substr(last, mt.get_start() - last)
			last = mt.get_end()
			var inside: bool = cur.left(mt.get_start()).count("\"") % 2 == 1
			if inside or mt.get_string(1) != "" or (mt.get_end() < cur.length() and cur[mt.get_end()] == ":") or (mt.get_start() > 0 and cur[mt.get_start() - 1] == ":"):
				out += mt.get_string()
				continue
			var p: Vector2i = F.parse_ref(mt.get_string(3) + mt.get_string(5))
			out += _literal(m.value(p.x, p.y))
		out += cur.substr(last)
		if out != cur:
			cur = out
			steps.append("=" + cur)
	# 2. evaluate innermost function calls one at a time
	var call_re := RegEx.create_from_string("[A-Za-z][A-Za-z0-9_.]*\\([^()]*\\)")
	while guard < 30:
		guard += 1
		var found: RegExMatch = null
		for mt in call_re.search_all(cur):
			if cur.left(mt.get_start()).count("\"") % 2 == 0:
				found = mt
				break
		if found == null:
			break
		var v: Variant = F.new(m, found.get_string(), m.active, c, r).run()
		cur = cur.substr(0, found.get_start()) + _literal(v) + cur.substr(found.get_end())
		steps.append("=" + cur)
	var final_v: Variant = F.new(m, cur, m.active, c, r).run()
	var shown := _literal(final_v)
	if "=" + cur != steps[steps.size() - 1] or steps.size() == 1 or shown != cur:
		steps.append(shown)
	return steps


static func _literal(v: Variant) -> String:
	if F.is_err(v):
		return String(v)
	if typeof(v) == TYPE_FLOAT:
		return F.gen(float(v))
	if typeof(v) == TYPE_BOOL:
		return "TRUE" if v else "FALSE"
	return "\"" + String(v).replace("\"", "\"\"") + "\""


# --- Reports ---------------------------------------------------------------------------------

static func workbook_stats(m) -> Dictionary:
	var s := {"sheets": m.sheets.size(), "cells": 0, "formulas": 0, "numbers": 0, "text": 0, "errors": 0, "notes": 0, "comments": 0, "merged": 0, "rules": 0, "validations": 0, "names": (m.names as Dictionary).size(), "ink": 0, "charts": 0}
	for si in m.sheets.size():
		var sh: Dictionary = m.sheets[si]
		for k in (sh["cells"] as Dictionary).keys():
			var cd: Dictionary = sh["cells"][k]
			var p: Vector2i = F.parse_ref(String(k))
			if p.x < 0:
				continue
			var raw := String(cd.get("v", ""))
			if raw != "":
				s["cells"] += 1
				if raw.begins_with("="):
					s["formulas"] += 1
				var v: Variant = m.value_at(si, p.x, p.y)
				if F.is_err(v):
					s["errors"] += 1
				elif typeof(v) == TYPE_FLOAT:
					s["numbers"] += 1
				else:
					s["text"] += 1
			if String(cd.get("note", "")) != "":
				s["notes"] += 1
			s["comments"] += (cd.get("cmt", []) as Array).size()
		s["merged"] += (sh.get("merges", []) as Array).size()
		s["rules"] += (sh.get("cf", []) as Array).size()
		s["validations"] += (sh.get("dv", []) as Array).size()
		s["ink"] += (sh.get("ink", []) as Array).size()
		s["charts"] += (sh.get("charts", []) as Array).size()
	return s


static func _luminance(col: Color) -> float:
	var f := func(x: float) -> float: return x / 12.92 if x <= 0.03928 else pow((x + 0.055) / 1.055, 2.4)
	return 0.2126 * float(f.call(col.r)) + 0.7152 * float(f.call(col.g)) + 0.0722 * float(f.call(col.b))


static func contrast_ratio(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


## Accessibility findings as [{"msg", "sheet", "c", "r"}].
static func accessibility(m) -> Array:
	var out: Array = []
	for si in m.sheets.size():
		var sh: Dictionary = m.sheets[si]
		var nm := String(sh["name"])
		var rx := RegEx.create_from_string("^Sheet\\d+$")
		if rx.search(nm) != null:
			out.append({"msg": "Sheet '%s' has a default name; give it a descriptive one." % nm, "sheet": si, "c": 0, "r": 0})
		for mg in sh.get("merges", []):
			out.append({"msg": "Merged cells %s on '%s' can confuse screen readers." % [Ops.ref_text(mg), nm], "sheet": si, "c": int(mg[0]), "r": int(mg[1])})
		var keep: int = m.active
		m.active = si
		var used: Vector2i = m.used_size()
		for r in used.y:
			var blank := true
			for c in used.x:
				if m.raw(c, r) != "":
					blank = false
					break
			if blank and r > 0 and r < used.y - 1:
				out.append({"msg": "Blank row %d on '%s' splits the data table." % [r + 1, nm], "sheet": si, "c": 0, "r": r})
				break
		for k in (sh["cells"] as Dictionary).keys():
			var cd: Dictionary = sh["cells"][k]
			var p: Vector2i = F.parse_ref(String(k))
			if p.x < 0 or String(cd.get("v", "")) == "":
				continue
			var fg := Color.html(String(cd["fg"])) if cd.has("fg") else Color(0.1, 0.1, 0.12)
			var bgc := Color.html(String(cd["fill"])) if cd.has("fill") else Color.WHITE
			if contrast_ratio(fg, bgc) < 3.0:
				out.append({"msg": "Low contrast text in %s on '%s' (ratio %.1f, aim for 4.5)." % [k, nm, contrast_ratio(fg, bgc)], "sheet": si, "c": p.x, "r": p.y})
				if out.size() > 60:
					break
		if (sh.get("ink", []) as Array).size() > 0 or (sh.get("charts", []) as Array).size() > 0:
			out.append({"msg": "'%s' has drawings or charts; add a note describing them for screen readers." % nm, "sheet": si, "c": 0, "r": 0})
		m.active = keep
	return out


static func error_cells(m) -> Array:
	var out: Array = []
	for si in m.sheets.size():
		for k in (m.sheets[si]["cells"] as Dictionary).keys():
			var p: Vector2i = F.parse_ref(String(k))
			if p.x < 0:
				continue
			var raw: String = m.raw_at(si, p.x, p.y)
			if raw == "":
				continue
			var v: Variant = m.value_at(si, p.x, p.y)
			if F.is_err(v):
				out.append({"sheet": si, "c": p.x, "r": p.y, "err": String(v), "formula": raw})
	return out


# --- Tables ----------------------------------------------------------------------------------

const TABLE_STYLES: Dictionary = {
	"Blue": {"head": "#4472c4", "band": "#d9e1f2"},
	"Orange": {"head": "#ed7d31", "band": "#fbe5d6"},
	"Green": {"head": "#548235", "band": "#e2efda"},
	"Gray": {"head": "#595959", "band": "#ededed"},
	"Red": {"head": "#c0392b", "band": "#f9dcd8"},
}


static func format_as_table(m, rect: Array, style: String) -> void:
	var st: Dictionary = TABLE_STYLES.get(style, TABLE_STYLES["Blue"])
	for r in range(int(rect[1]), int(rect[3]) + 1):
		for c in range(int(rect[0]), int(rect[2]) + 1):
			if r == int(rect[1]):
				m.set_style(c, r, "fill", st["head"])
				m.set_style(c, r, "fg", "#ffffff")
				m.set_style(c, r, "b", true)
			else:
				m.set_style(c, r, "fill", st["band"] if (r - int(rect[1])) % 2 == 0 else "")
				m.set_style(c, r, "bb", "#bfbfbf" if r == int(rect[3]) else "")
