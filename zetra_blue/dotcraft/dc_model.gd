@tool
extends RefCounted
## DotCraft spreadsheet model: sheets, cells, styles, formulas, sorting, row / column editing, JSON and CSV.
## Original code. No Microsoft Excel code, files or assets are used; the formula set and the look follow
## what spreadsheet programs commonly do.
##
## A cell is { "v": raw text ("=A1+B1" for a formula), and optional style keys:
##   "b" bold, "i" italic, "u" underline (bool), "fill" / "fg" (#rrggbb), "al" ("left"|"center"|"right"),
##   "fmt" ("general"|"number"|"currency"|"percent") }.

const MAX_ROWS := 1000
const MAX_COLS := 52
const F := preload("res://addons/zetra_blue/dotcraft/dc_formula.gd")
const L := preload("res://addons/zetra_blue/dotcraft/dc_lib.gd")
const FORMATS: Array[String] = ["general", "number", "currency", "percent", "comma", "date", "datelong", "time", "scientific", "text"]
const FORMAT_LABELS := {"general": "General", "number": "Number", "currency": "Currency", "percent": "Percent", "comma": "Comma", "date": "Short Date", "datelong": "Long Date", "time": "Time", "scientific": "Scientific", "text": "Text"}
const FUNCTIONS: Dictionary = {
	"Financial": ["PMT", "IPMT", "PPMT", "FV", "PV", "NPV", "IRR", "RATE", "NPER", "SLN", "DDB", "EFFECT", "NOMINAL"],
	"Logical": ["IF", "IFS", "AND", "OR", "NOT", "XOR", "IFERROR", "IFNA", "SWITCH", "TRUE", "FALSE"],
	"Text": ["CONCAT", "CONCATENATE", "TEXTJOIN", "LEN", "UPPER", "LOWER", "PROPER", "TRIM", "CLEAN", "LEFT", "RIGHT", "MID", "FIND", "SEARCH", "SUBSTITUTE", "REPLACE", "REPT", "EXACT", "VALUE", "TEXT", "CHAR", "CODE", "TEXTBEFORE", "TEXTAFTER"],
	"Date & Time": ["TODAY", "NOW", "DATE", "TIME", "YEAR", "MONTH", "DAY", "HOUR", "MINUTE", "SECOND", "WEEKDAY", "WEEKNUM", "DATEVALUE", "DAYS", "EDATE", "EOMONTH", "DATEDIF", "NETWORKDAYS", "WORKDAY"],
	"Lookup & Reference": ["VLOOKUP", "HLOOKUP", "XLOOKUP", "LOOKUP", "INDEX", "MATCH", "CHOOSE", "ROW", "COLUMN", "ROWS", "COLUMNS", "OFFSET", "INDIRECT", "ADDRESS"],
	"Math & Trig": ["SUM", "SUMIF", "SUMIFS", "SUMPRODUCT", "SUMSQ", "PRODUCT", "ROUND", "ROUNDUP", "ROUNDDOWN", "TRUNC", "MROUND", "CEILING", "FLOOR", "ABS", "SQRT", "POWER", "MOD", "QUOTIENT", "INT", "SIGN", "EXP", "LN", "LOG", "LOG10", "FACT", "GCD", "LCM", "COMBIN", "PERMUT", "EVEN", "ODD", "PI", "RAND", "RANDBETWEEN", "SIN", "COS", "TAN", "ASIN", "ACOS", "ATAN", "ATAN2", "DEGREES", "RADIANS"],
	"Statistical": ["AVERAGE", "AVERAGEIF", "AVERAGEIFS", "COUNT", "COUNTA", "COUNTBLANK", "COUNTIF", "COUNTIFS", "MIN", "MAX", "MINIFS", "MAXIFS", "MEDIAN", "MODE", "STDEV", "STDEVP", "VAR", "VARP", "LARGE", "SMALL", "RANK", "PERCENTILE", "QUARTILE", "CORREL", "SLOPE", "INTERCEPT", "FORECAST", "RSQ", "GEOMEAN", "DEVSQ"],
	"Information": ["ISNUMBER", "ISTEXT", "ISBLANK", "ISERROR", "ISERR", "ISNA", "ISLOGICAL", "ISEVEN", "ISODD", "ISREF", "NA", "N", "T"],
}

var sheets: Array = []
var active := 0
var show_formulas := false
var manual_calc := false
var theme_name := "Office"
var macros: Dictionary = {}     ## macro name -> script text (saved with the workbook)
var protect_wb := false         ## workbook structure protected (no add / delete / rename of sheets)
var wb_password := ""          ## hash of the protection password, "" for none
var names: Dictionary = {}  ## defined name -> reference text such as "Sheet1!$A$1:$A$9"
var rev := 0                ## bumped on every change; views redraw / re-measure when it moves
var _cache: Dictionary = {}
var _busy: Dictionary = {}
var _frozen: Dictionary = {}  ## manual-calculation results kept until Calculate Now


func _init() -> void:
	sheets = [new_sheet("Sheet1")]


static func new_sheet(sheet_name: String) -> Dictionary:
	return {"name": sheet_name, "cells": {}, "widths": {}}


## Sheet data created on demand: heights, hidden, merges, freeze, cf, validation, filter, ink, outline, page, protect.
func extra(key: String, fallback: Variant) -> Variant:
	var sh: Dictionary = sheet()
	if not sh.has(key):
		sh[key] = fallback
	return sh[key]


func sheet() -> Dictionary:
	return sheets[active]


func cells() -> Dictionary:
	return sheets[active]["cells"]


# --- Addresses -------------------------------------------------------------------------------

static func col_name(c: int) -> String:
	var n := c + 1
	var s := ""
	while n > 0:
		var m := (n - 1) % 26
		s = String.chr(65 + m) + s
		n = (n - 1) / 26
	return s


static func key(c: int, r: int) -> String:
	return "%s%d" % [col_name(c), r + 1]


## "B7", "$B$7" -> Vector2i(col, row) (0-based); Vector2i(-1, -1) when it is not an address.
static func parse_ref(text: String) -> Vector2i:
	var t := text.replace("$", "").to_upper()
	var i := 0
	var c := 0
	while i < t.length() and t.unicode_at(i) >= 65 and t.unicode_at(i) <= 90:
		c = c * 26 + (t.unicode_at(i) - 64)
		i += 1
	if i == 0 or i == t.length() or i > 2:
		return Vector2i(-1, -1)
	var digits := t.substr(i)
	if not digits.is_valid_int():
		return Vector2i(-1, -1)
	var r := int(digits)
	if r < 1 or c < 1:
		return Vector2i(-1, -1)
	return Vector2i(c - 1, r - 1)


func col_width(c: int) -> int:
	return int(sheet()["widths"].get(str(c), 90))


func set_col_width(c: int, w: int) -> void:
	sheet()["widths"][str(c)] = clampi(w, 24, 600)
	rev += 1


# --- Cell access -----------------------------------------------------------------------------

func cell(c: int, r: int) -> Dictionary:
	return cells().get(key(c, r), {})


func raw(c: int, r: int) -> String:
	return String(cell(c, r).get("v", ""))


func set_raw(c: int, r: int, text: String) -> void:
	var k := key(c, r)
	var cur: Dictionary = cells().get(k, {})
	if text == "":
		cur.erase("v")
	else:
		cur["v"] = text
	_frozen.erase("%d:%d:%d" % [active, c, r])
	if cur.is_empty():
		cells().erase(k)
	else:
		cells()[k] = cur
	_bump()


func set_style(c: int, r: int, name: String, value) -> void:
	var k := key(c, r)
	var cur: Dictionary = cells().get(k, {})
	var empty: bool = value == null or (typeof(value) == TYPE_BOOL and not value) or (typeof(value) == TYPE_STRING and String(value) == "")
	if empty:
		cur.erase(name)
	else:
		cur[name] = value
	if cur.is_empty():
		cells().erase(k)
	else:
		cells()[k] = cur
	rev += 1


func clear_cell(c: int, r: int) -> void:
	cells().erase(key(c, r))
	_bump()


func clear_values(c: int, r: int) -> void:
	set_raw(c, r, "")


func invalidate() -> void:
	_bump()


func _bump() -> void:
	_cache.clear()
	rev += 1


## Used range: Vector2i(cols, rows) that hold anything.
func used_size() -> Vector2i:
	var mc := 0
	var mr := 0
	for k in cells().keys():
		var p := parse_ref(String(k))
		if p.x >= 0:
			mc = maxi(mc, p.x + 1)
			mr = maxi(mr, p.y + 1)
	return Vector2i(mc, mr)


# --- Values and display ----------------------------------------------------------------------

## The evaluated value: float, String, bool or an error (StringName such as &"#DIV/0!").
func value(c: int, r: int) -> Variant:
	return value_at(active, c, r)


func raw_at(si: int, c: int, r: int) -> String:
	if si < 0 or si >= sheets.size():
		return ""
	return String((sheets[si]["cells"] as Dictionary).get(key(c, r), {}).get("v", ""))


func value_at(si: int, c: int, r: int) -> Variant:
	if si < 0 or si >= sheets.size():
		return &"#REF!"
	var k := "%d:%d:%d" % [si, c, r]
	if _cache.has(k):
		return _cache[k]
	if manual_calc and _frozen.has(k):
		return _frozen[k]
	var text := raw_at(si, c, r)
	var out: Variant
	if text.begins_with("=") and text.length() > 1:
		if _busy.has(k):
			return &"#CIRC!"
		_busy[k] = true
		out = F.new(self, text.substr(1), si, c, r).run()
		_busy.erase(k)
	elif text.is_valid_float() and text.strip_edges() == text and not text.begins_with("0x") and not text.to_lower().contains("inf") and not text.to_lower().contains("nan"):
		out = text.to_float()
	elif text.to_upper() == "TRUE":
		out = true
	elif text.to_upper() == "FALSE":
		out = false
	else:
		out = text
	_cache[k] = out
	if manual_calc:
		_frozen[k] = out
	return out


## Recalculates everything (needed after edits while calculation is set to manual).
func calculate() -> void:
	_frozen.clear()
	_bump()


func find_sheet(sheet_name: String) -> int:
	for i in sheets.size():
		if String(sheets[i]["name"]).to_lower() == sheet_name.to_lower():
			return i
	return -1


func name_target(n: String) -> String:
	for k in names.keys():
		if String(k).to_upper() == n.to_upper():
			return String(names[k])
	return ""


func used_rows(si: int) -> int:
	var mr := 0
	for k in (sheets[si]["cells"] as Dictionary).keys():
		var p := parse_ref(String(k))
		if p.x >= 0:
			mr = maxi(mr, p.y + 1)
	return mr


func define_name(n: String, target: String) -> bool:
	var ok := n != "" and (n[0].to_upper() != n[0].to_lower() or n[0] == "_") and parse_ref(n).x < 0
	for ch in n:
		if not (ch.to_upper() != ch.to_lower() or ch == "_" or ch == "." or (ch >= "0" and ch <= "9")):
			ok = false
	if not ok:
		return false
	for k in names.keys():
		if String(k).to_upper() == n.to_upper():
			names.erase(k)
	names[n] = target
	_bump()
	return true


static func is_error(v: Variant) -> bool:
	return typeof(v) == TYPE_STRING_NAME


static func group_digits(n: int) -> String:
	return L.group(n)


## Formats a number for a cell. `dec` -1 means the default for the format.
static func format_number(v: float, fmt: String, dec: int = -1, custom: String = "") -> String:
	if custom != "":
		return L.format_text(v, custom)
	match fmt:
		"number":
			return L.fixed(v, 2 if dec < 0 else dec, true)
		"comma":
			return L.fixed(v, 2 if dec < 0 else dec, true)
		"currency":
			var body := L.fixed(absf(v), 2 if dec < 0 else dec, true)
			return ("-$" if v < 0.0 and body.replace("0", "").replace(".", "").replace(",", "") != "" else "$") + body
		"percent":
			return L.fixed(v * 100.0, 0 if dec < 0 else dec, false) + "%"
		"date":
			return L.fmt_date(v, "m/d/yyyy")
		"datelong":
			return L.fmt_date(v, "dddd, mmmm d, yyyy")
		"time":
			return L.fmt_date(v, "h:mm:ss AM/PM")
		"scientific":
			var d := 2 if dec < 0 else dec
			if v == 0.0:
				return L.fixed(0.0, d, false) + "E+00"
			var ex := int(floorf(log(absf(v)) / log(10.0)))
			var mant := v / pow(10.0, float(ex))
			if absf(float(L.fixed(mant, d, false))) >= 10.0:
				mant /= 10.0
				ex += 1
			return L.fixed(mant, d, false) + "E" + ("-" if ex < 0 else "+") + "%02d" % absi(ex)
		"text":
			return F.gen(v)
	if dec >= 0:
		return L.fixed(v, dec, false)
	return F.gen(v)


func display(c: int, r: int) -> String:
	var text := raw(c, r)
	if text == "":
		return ""
	if show_formulas:
		return text
	var cd: Dictionary = cell(c, r)
	if String(cd.get("fmt", "")) == "text" and not text.begins_with("="):
		return text
	var v: Variant = value(c, r)
	if is_error(v):
		return String(v)
	match typeof(v):
		TYPE_FLOAT:
			return format_number(float(v), String(cd.get("fmt", "general")), int(cd.get("dec", -1)), String(cd.get("fmtx", "")))
		TYPE_BOOL:
			return "TRUE" if v else "FALSE"
	return String(v)


func is_number_cell(c: int, r: int) -> bool:
	return typeof(value(c, r)) == TYPE_FLOAT and raw(c, r) != ""


# --- Formula editing helpers -----------------------------------------------------------------

const REF_RE := "(?<![A-Za-z0-9_\\.])((?:'[^']+'|[A-Za-z_][A-Za-z0-9_]*)!)?(\\$?)([A-Za-z]{1,2})(\\$?)(\\d+)(?![A-Za-z0-9_(])"

static func _in_string(f: String, pos: int) -> bool:
	return f.left(pos).count("\"") % 2 == 1


## Moves relative references (A1 stays A1 when it has $). Used for paste and fill.
static func shift_formula(formula: String, dc: int, dr: int) -> String:
	if not formula.begins_with("="):
		return formula
	var re := RegEx.new()
	re.compile(REF_RE)
	var out := ""
	var last := 0
	for m in re.search_all(formula):
		out += formula.substr(last, m.get_start() - last)
		last = m.get_end()
		if _in_string(formula, m.get_start()):
			out += m.get_string()
			continue
		var c_abs := m.get_string(2) == "$"
		var r_abs := m.get_string(4) == "$"
		var ref := parse_ref(m.get_string(3) + m.get_string(5))
		if ref.x < 0:
			out += m.get_string()
			continue
		var nc := ref.x + (0 if c_abs else dc)
		var nr := ref.y + (0 if r_abs else dr)
		if nc < 0 or nr < 0 or nc >= MAX_COLS or nr >= MAX_ROWS:
			out += "#REF!"
		else:
			out += "%s%s%s%s%d" % [m.get_string(1), "$" if c_abs else "", col_name(nc), "$" if r_abs else "", nr + 1]
	out += formula.substr(last)
	return out


static func _shift_idx(idx: int, at: int, n: int) -> int:
	if n > 0:
		return idx + n if idx >= at else idx
	if idx < at:
		return idx
	if idx < at - n:
		return -1
	return idx + n


## Shifts the [lo, hi] interval of a rectangle after inserting (n > 0) or deleting (n < 0) lines at `at`.
## Returns Vector2i(-1, -1) when the whole interval was deleted.
static func _shift_span(lo: int, hi: int, at: int, n: int) -> Vector2i:
	if n > 0:
		return Vector2i(lo + n if lo >= at else lo, hi + n if hi >= at else hi)
	var k := -n
	if lo >= at and hi < at + k:
		return Vector2i(-1, -1)
	var nlo := lo
	if lo >= at + k:
		nlo = lo - k
	elif lo >= at:
		nlo = at
	var nhi := hi
	if hi >= at + k:
		nhi = hi - k
	elif hi >= at:
		nhi = at - 1
	if nhi < nlo:
		return Vector2i(-1, -1)
	return Vector2i(nlo, nhi)


func _rewrite_text(f: String, host: int, target: int, axis: int, at: int, n: int) -> String:
	var re := RegEx.new()
	re.compile(REF_RE)
	var found: Array = re.search_all(f)
	var out := ""
	var last := 0
	var k := 0
	while k < found.size():
		var m: RegExMatch = found[k]
		out += f.substr(last, m.get_start() - last)
		last = m.get_end()
		k += 1
		if _in_string(f, m.get_start()):
			out += m.get_string()
			continue
		var prefix := m.get_string(1)
		var ref := parse_ref(m.get_string(3) + m.get_string(5))
		var si := host
		if prefix != "":
			var nm := prefix.trim_suffix("!")
			if nm.begins_with("'"):
				nm = nm.substr(1, nm.length() - 2).replace("''", "'")
			si = find_sheet(nm)
		if ref.x < 0 or si != target:
			out += m.get_string()
			continue
		# A range A1:B2 is shifted as one rectangle so deleting inside it shrinks it.
		var pair: RegExMatch = null
		if k < found.size() and last < f.length() and f[last] == ":" and (found[k] as RegExMatch).get_start() == last + 1:
			pair = found[k]
		if pair != null:
			var ref2 := parse_ref(pair.get_string(3) + pair.get_string(5))
			if ref2.x >= 0:
				var lo: int = mini(ref.y, ref2.y) if axis == 1 else mini(ref.x, ref2.x)
				var hi: int = maxi(ref.y, ref2.y) if axis == 1 else maxi(ref.x, ref2.x)
				var sp := _shift_span(lo, hi, at, n)
				if sp.x < 0:
					out += "#REF!"
				else:
					var a_first: bool = (ref.y <= ref2.y) if axis == 1 else (ref.x <= ref2.x)
					var i1 := sp.x if a_first else sp.y
					var i2 := sp.y if a_first else sp.x
					out += prefix + _fmt_ref(m, ref, axis, i1) + ":" + _fmt_ref(pair, ref2, axis, i2)
				last = pair.get_end()
				k += 1
				continue
		var idx := ref.y if axis == 1 else ref.x
		var ni := _shift_idx(idx, at, n)
		if ni < 0:
			out += "#REF!"
		else:
			out += prefix + _fmt_ref(m, ref, axis, ni)
	out += f.substr(last)
	return out


static func _fmt_ref(m: RegExMatch, ref: Vector2i, axis: int, new_idx: int) -> String:
	var nc := ref.x if axis == 1 else new_idx
	var nr := new_idx if axis == 1 else ref.y
	return "%s%s%s%d" % [m.get_string(2) + col_name(nc), "", m.get_string(4), nr + 1]


## Rewrites every formula and defined name after a row (axis 1) or column (axis 0) was inserted (n > 0)
## or deleted (n < 0) at index `at` of the sheet `target`.
func _rewrite_refs(axis: int, at: int, n: int, target: int = -1) -> void:
	if target < 0:
		target = active
	for si in sheets.size():
		var cs: Dictionary = sheets[si]["cells"]
		for k in cs.keys():
			var cellv: Dictionary = cs[k]
			var f := String(cellv.get("v", ""))
			if f.begins_with("="):
				cellv["v"] = _rewrite_text(f, si, target, axis, at, n)
	for nk in names.keys():
		names[nk] = _rewrite_text(String(names[nk]), -1, target, axis, at, n)
	_bump()


func _shift_index_dict(d: Dictionary, at: int, n: int) -> Dictionary:
	var out := {}
	for k in d.keys():
		var ni := _shift_idx(int(k), at, n)
		if ni >= 0:
			out[str(ni)] = d[k]
	return out


func _shift_rect_list(list: Array, axis: int, at: int, n: int) -> Array:
	var out: Array = []
	for item in list:
		var rect: Array = item["rng"] if item is Dictionary else item
		var lo: int = int(rect[1 if axis == 1 else 0])
		var hi: int = int(rect[3 if axis == 1 else 2])
		var sp := _shift_span(lo, hi, at, n)
		if sp.x < 0:
			continue
		var nr := rect.duplicate()
		nr[1 if axis == 1 else 0] = sp.x
		nr[3 if axis == 1 else 2] = sp.y
		if item is Dictionary:
			var nd: Dictionary = (item as Dictionary).duplicate(true)
			nd["rng"] = nr
			out.append(nd)
		else:
			out.append(nr)
	return out


## Keeps sheet-level extras (sizes, hidden lines, merges, rules, filter, outline) aligned after an insert / delete.
func _shift_extras(axis: int, at: int, n: int) -> void:
	var sh: Dictionary = sheet()
	var size_key := "heights" if axis == 1 else "widths"
	var hide_key := "hidden_rows" if axis == 1 else "hidden_cols"
	var out_key := "outline_rows" if axis == 1 else "outline_cols"
	for kk in [size_key, hide_key, out_key]:
		if sh.get(kk) is Dictionary:
			sh[kk] = _shift_index_dict(sh[kk], at, n)
	for lk in ["merges", "cf", "dv"]:
		if sh.get(lk) is Array:
			sh[lk] = _shift_rect_list(sh[lk], axis, at, n)
	if sh.get("filter") is Dictionary and (sh["filter"] as Dictionary).has("rng"):
		var fl := _shift_rect_list([(sh["filter"] as Dictionary)["rng"]], axis, at, n)
		if fl.is_empty():
			sh.erase("filter")
		else:
			(sh["filter"] as Dictionary)["rng"] = fl[0]
			if axis == 0:
				sh["filter"]["crit"] = _shift_index_dict(sh["filter"].get("crit", {}), at, n)
	if sh.get("freeze") is Array:
		pass


func insert_line(axis: int, at: int) -> void:
	var moved := {}
	for k in cells().keys():
		var p := parse_ref(String(k))
		if p.x < 0:
			continue
		var c := p.x
		var r := p.y
		if axis == 1 and r >= at:
			r += 1
		elif axis == 0 and c >= at:
			c += 1
		if c < MAX_COLS and r < MAX_ROWS:
			moved[key(c, r)] = cells()[k]
	sheet()["cells"] = moved
	_shift_extras(axis, at, 1)
	_rewrite_refs(axis, at, 1)


func delete_line(axis: int, at: int) -> void:
	var moved := {}
	for k in cells().keys():
		var p := parse_ref(String(k))
		if p.x < 0:
			continue
		var c := p.x
		var r := p.y
		if axis == 1:
			if r == at:
				continue
			if r > at:
				r -= 1
		else:
			if c == at:
				continue
			if c > at:
				c -= 1
		moved[key(c, r)] = cells()[k]
	sheet()["cells"] = moved
	_shift_extras(axis, at, -1)
	_rewrite_refs(axis, at, -1)


## Renames a sheet and rewrites every reference that used the old name. Returns false for a bad or taken name.
func rename_sheet(si: int, new_name: String) -> bool:
	var nn := new_name.strip_edges()
	if nn == "" or nn.length() > 31 or si < 0 or si >= sheets.size():
		return false
	for k in sheets.size():
		if k != si and String(sheets[k]["name"]).to_lower() == nn.to_lower():
			return false
	var old := String(sheets[si]["name"])
	var new_q := nn if nn.is_valid_identifier() else "'" + nn.replace("'", "''") + "'"
	for sh in sheets:
		for k in (sh["cells"] as Dictionary).keys():
			var cd: Dictionary = sh["cells"][k]
			var f := String(cd.get("v", ""))
			if f.begins_with("=") and f.contains("!"):
				cd["v"] = _swap_sheet_name(f, old, new_q)
	for nk in names.keys():
		names[nk] = _swap_sheet_name(String(names[nk]), old, new_q)
	sheets[si]["name"] = nn
	_bump()
	return true


static func _swap_sheet_name(f: String, old: String, new_q: String) -> String:
	var out := ""
	var i := 0
	var in_str := false
	while i < f.length():
		var ch := f[i]
		if ch == "\"":
			in_str = not in_str
		if not in_str:
			if ch == "'":
				var j := f.find("'!", i + 1)
				if j > 0:
					var nm := f.substr(i + 1, j - i - 1).replace("''", "'")
					if nm.to_lower() == old.to_lower():
						out += new_q + "!"
						i = j + 2
						continue
			elif (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z") or ch == "_":
				if i == 0 or not ((f[i - 1] >= "A" and f[i - 1] <= "Z") or (f[i - 1] >= "a" and f[i - 1] <= "z") or (f[i - 1] >= "0" and f[i - 1] <= "9") or f[i - 1] == "_" or f[i - 1] == "'"):
					var j2 := i
					while j2 < f.length() and ((f[j2] >= "A" and f[j2] <= "Z") or (f[j2] >= "a" and f[j2] <= "z") or (f[j2] >= "0" and f[j2] <= "9") or f[j2] == "_"):
						j2 += 1
					if j2 < f.length() and f[j2] == "!" and f.substr(i, j2 - i).to_lower() == old.to_lower():
						out += new_q + "!"
						i = j2 + 1
						continue
					out += f.substr(i, j2 - i)
					i = j2
					continue
		out += ch
		i += 1
	return out


# --- Range operations ------------------------------------------------------------------------

## Sorts the rows r0..r1 of columns c0..c1 by column `by` (absolute). Numbers sort before text; blanks last.
func sort_range(c0: int, r0: int, c1: int, r1: int, by: int, ascending: bool) -> void:
	var rows: Array = []
	for r in range(r0, r1 + 1):
		var line: Array = []
		for c in range(c0, c1 + 1):
			line.append((cells().get(key(c, r), {}) as Dictionary).duplicate(true))
		rows.append({"line": line, "val": value(by, r), "blank": raw(by, r) == "", "row": r})
	var cmp := func(a: Dictionary, b: Dictionary) -> bool:
		if a["blank"] != b["blank"]:
			return not a["blank"]
		if a["blank"]:
			return int(a["row"]) < int(b["row"])
		var x: Variant = a["val"]
		var y: Variant = b["val"]
		var xn := typeof(x) == TYPE_FLOAT
		var yn := typeof(y) == TYPE_FLOAT
		var less := false
		if xn and yn:
			less = float(x) < float(y)
		elif xn != yn:
			less = xn
		else:
			less = String(x).to_lower() < String(y).to_lower()
		var greater := false
		if xn and yn:
			greater = float(x) > float(y)
		elif xn != yn:
			greater = not xn
		else:
			greater = String(x).to_lower() > String(y).to_lower()
		return less if ascending else greater
	rows.sort_custom(cmp)
	for i in rows.size():
		var line2: Array = rows[i]["line"]
		var src_row: int = int(rows[i]["row"])
		for j in line2.size():
			var c2 := c0 + j
			var cd: Dictionary = line2[j]
			var f := String(cd.get("v", ""))
			if f.begins_with("="):
				cd["v"] = shift_formula(f, 0, (r0 + i) - src_row)
			if cd.is_empty():
				cells().erase(key(c2, r0 + i))
			else:
				cells()[key(c2, r0 + i)] = cd
	_bump()


## Removes rows in the range whose values in every selected column repeat an earlier row. Returns how many.
func remove_duplicates(c0: int, r0: int, c1: int, r1: int) -> int:
	var seen := {}
	var keep: Array = []
	var removed := 0
	for r in range(r0, r1 + 1):
		var sig := ""
		for c in range(c0, c1 + 1):
			sig += raw(c, r) + "\u0001"
		if seen.has(sig) and sig.replace("\u0001", "") != "":
			removed += 1
			continue
		seen[sig] = true
		var line: Array = []
		for c in range(c0, c1 + 1):
			line.append((cells().get(key(c, r), {}) as Dictionary).duplicate(true))
		keep.append(line)
	for r in range(r0, r1 + 1):
		for c in range(c0, c1 + 1):
			cells().erase(key(c, r))
	for i in keep.size():
		for j in (keep[i] as Array).size():
			var cd: Dictionary = keep[i][j]
			if not cd.is_empty():
				cells()[key(c0 + j, r0 + i)] = cd
	_bump()
	return removed


# --- Files -----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"format": "dotcraft", "version": 2, "active": active, "sheets": sheets, "names": names, "manual_calc": manual_calc, "theme": theme_name, "macros": macros, "protect_wb": protect_wb, "wb_password": wb_password}


func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")


func from_dict(d: Dictionary) -> bool:
	if String(d.get("format", "")) != "dotcraft" or not (d.get("sheets") is Array):
		return false
	var loaded: Array = []
	for sh in d["sheets"]:
		if not (sh is Dictionary):
			continue
		var s: Dictionary = (sh as Dictionary).duplicate(true)
		s["name"] = String(sh.get("name", "Sheet"))
		var good := {}
		if sh.get("cells") is Dictionary:
			for k in (sh["cells"] as Dictionary).keys():
				if parse_ref(String(k)).x >= 0 and sh["cells"][k] is Dictionary:
					good[String(k)] = sh["cells"][k]
		s["cells"] = good
		if not (s.get("widths") is Dictionary):
			s["widths"] = {}
		loaded.append(s)
	if loaded.is_empty():
		return false
	sheets = loaded
	names = (d["names"] as Dictionary).duplicate() if d.get("names") is Dictionary else {}
	manual_calc = bool(d.get("manual_calc", false))
	theme_name = String(d.get("theme", "Office"))
	macros = (d["macros"] as Dictionary).duplicate() if d.get("macros") is Dictionary else {}
	protect_wb = bool(d.get("protect_wb", false))
	wb_password = String(d.get("wb_password", ""))
	active = clampi(int(d.get("active", 0)), 0, sheets.size() - 1)
	_bump()
	return true


func from_json(text: String) -> bool:
	var data = JSON.parse_string(text)
	if not (data is Dictionary):
		return false
	return from_dict(data)


func to_csv() -> String:
	var size := used_size()
	var lines := PackedStringArray()
	for r in size.y:
		var parts := PackedStringArray()
		for c in size.x:
			var t := display(c, r)
			if t.contains(",") or t.contains("\"") or t.contains("\n"):
				t = "\"" + t.replace("\"", "\"\"") + "\""
			parts.append(t)
		lines.append(",".join(parts))
	return "\n".join(lines) + "\n"


## Replaces the active sheet with CSV text. Returns the number of rows read.
func from_csv(text: String) -> int:
	var s := new_sheet(String(sheet()["name"]))
	sheets[active] = s
	var row := 0
	var col := 0
	var field := ""
	var quoted := false
	var i := 0
	var any := false
	while i < text.length():
		var ch := text[i]
		if quoted:
			if ch == "\"":
				if i + 1 < text.length() and text[i + 1] == "\"":
					field += "\""
					i += 1
				else:
					quoted = false
			else:
				field += ch
		elif ch == "\"":
			quoted = true
		elif ch == ",":
			if col < MAX_COLS and row < MAX_ROWS:
				set_raw(col, row, field)
			col += 1
			field = ""
			any = true
		elif ch == "\n" or ch == "\r":
			if ch == "\r" and i + 1 < text.length() and text[i + 1] == "\n":
				i += 1
			if col < MAX_COLS and row < MAX_ROWS:
				set_raw(col, row, field)
			row += 1
			col = 0
			field = ""
			any = false
		else:
			field += ch
			any = true
		i += 1
	if any or field != "":
		if col < MAX_COLS and row < MAX_ROWS:
			set_raw(col, row, field)
		row += 1
	_bump()
	return row
