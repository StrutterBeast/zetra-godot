@tool
extends RefCounted
## DotCraft formula engine: a recursive-descent parser and evaluator. Original code.
## Values are float, String, bool, an error (StringName such as &"#DIV/0!") or a range
## (Dictionary { "rng": true, "w", "h", "v": row-major Array, "sh": sheet, "c": first col, "r": first row }).
## The book it evaluates against is duck-typed: value_at(sheet, c, r), raw_at(sheet, c, r),
## find_sheet(name), name_target(name), used_rows(sheet). This file never preloads the model.

const L := preload("res://addons/zetra_blue/dotcraft/dc_lib.gd")
const MAX_COLS := 52
const MAX_ROWS := 1000
const NOFUNC := &"#NOFUNC"
const REF_FUNCS: Array[String] = ["ROW", "COLUMN", "ROWS", "COLUMNS", "OFFSET", "ISBLANK", "ISREF"]

var book
var s: String
var i := 0
var sheet := 0
var cur_c := 0
var cur_r := 0
var depth := 0
var _refmode := false


func _init(b, text: String, sh: int = 0, c: int = 0, r: int = 0, d: int = 0) -> void:
	book = b
	s = text
	sheet = sh
	cur_c = c
	cur_r = r
	depth = d


# --- Static helpers --------------------------------------------------------------------------

static func col_name(c: int) -> String:
	var n := c + 1
	var out := ""
	while n > 0:
		var m := (n - 1) % 26
		out = String.chr(65 + m) + out
		n = (n - 1) / 26
	return out


static func parse_ref(text: String) -> Vector2i:
	var t := text.replace("$", "").to_upper()
	var k := 0
	var c := 0
	while k < t.length() and t.unicode_at(k) >= 65 and t.unicode_at(k) <= 90:
		c = c * 26 + (t.unicode_at(k) - 64)
		k += 1
	if k == 0 or k == t.length() or k > 2:
		return Vector2i(-1, -1)
	var digits := t.substr(k)
	if not digits.is_valid_int():
		return Vector2i(-1, -1)
	var r := int(digits)
	if r < 1 or c < 1:
		return Vector2i(-1, -1)
	return Vector2i(c - 1, r - 1)


static func is_err(v: Variant) -> bool:
	return typeof(v) == TYPE_STRING_NAME


static func is_rng(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("rng")


static func make_range(vals: Array, w: int, h: int, sh: int = -1, c0: int = 0, r0: int = 0) -> Dictionary:
	return {"rng": true, "w": w, "h": h, "v": vals, "sh": sh, "c": c0, "r": r0}


static func gen(v: float) -> String:
	if absf(v - roundf(v)) < 1e-9 * maxf(1.0, absf(v)) and absf(v) < 1e15:
		return str(int(roundf(v)))
	var t := String.num(v, 10)
	if t.contains(".") and not t.contains("e"):
		t = t.rstrip("0").rstrip(".")
	return t


static func is_letters(t: String) -> bool:
	if t == "":
		return false
	for k in t.length():
		var u := t.unicode_at(k)
		if not ((u >= 65 and u <= 90) or (u >= 97 and u <= 122)):
			return false
	return true


# --- Entry -----------------------------------------------------------------------------------

## Evaluates the whole formula and reduces a range result to its first cell.
func run() -> Variant:
	var v: Variant = run_raw()
	return _scalar(v)


func run_raw() -> Variant:
	if depth > 24:
		return &"#CIRC!"
	var v: Variant = _compare()
	_ws()
	if i < s.length():
		return &"#ERROR!"
	return v


func _sub(text: String, refmode: bool) -> Variant:
	var p = get_script().new(book, text, sheet, cur_c, cur_r, depth + 1)
	p._refmode = refmode
	return p.run_raw()


func _ws() -> void:
	while i < s.length() and s[i] == " ":
		i += 1


func _peek() -> String:
	_ws()
	return s[i] if i < s.length() else ""


func _take(op: String) -> bool:
	_ws()
	if s.substr(i, op.length()) == op:
		i += op.length()
		return true
	return false


func _scalar(v: Variant) -> Variant:
	if is_rng(v):
		var a: Array = (v as Dictionary)["v"]
		return a[0] if a.size() > 0 else ""
	return v


func _num(v: Variant) -> Variant:
	v = _scalar(v)
	if typeof(v) == TYPE_STRING_NAME:
		return v
	match typeof(v):
		TYPE_FLOAT, TYPE_INT:
			return float(v)
		TYPE_BOOL:
			return 1.0 if v else 0.0
		TYPE_STRING:
			var t := String(v).strip_edges()
			if t == "":
				return 0.0
			if t.is_valid_float():
				return t.to_float()
			var d: Variant = L.parse_date(t)
			if d != null:
				return float(d)
	return &"#VALUE!"


func _text(v: Variant) -> String:
	v = _scalar(v)
	match typeof(v):
		TYPE_FLOAT:
			return gen(float(v))
		TYPE_BOOL:
			return "TRUE" if v else "FALSE"
	return String(v)


func _truthy(v: Variant) -> bool:
	v = _scalar(v)
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_FLOAT:
			return float(v) != 0.0
	return String(v) != "" and String(v).to_upper() != "FALSE"


func _flat(args: Array) -> Array:
	var out: Array = []
	for a in args:
		if is_rng(a):
			out.append_array((a as Dictionary)["v"])
		else:
			out.append(a)
	return out


## Numbers of the arguments: range cells that are not numbers are skipped, scalars must convert.
func _numbers(args: Array) -> Variant:
	var out: Array = []
	for a in args:
		if is_rng(a):
			for v in (a as Dictionary)["v"]:
				if typeof(v) == TYPE_STRING_NAME:
					return v
				if typeof(v) == TYPE_FLOAT:
					out.append(float(v))
		else:
			var n: Variant = _num(a)
			if typeof(n) == TYPE_STRING_NAME:
				return n
			out.append(float(n))
	return out


func _nn(args: Array, idx: int, def: float = NAN) -> Variant:
	if idx >= args.size():
		if is_nan(def):
			return &"#VALUE!"
		return def
	return _num(args[idx])


# --- Operators -------------------------------------------------------------------------------

func _bin(op: String, a: Variant, b: Variant) -> Variant:
	if is_rng(a) or is_rng(b):
		var ra: Dictionary = a if is_rng(a) else {}
		var rb: Dictionary = b if is_rng(b) else {}
		var w: int = int(ra["w"]) if not ra.is_empty() else int(rb["w"])
		var h: int = int(ra["h"]) if not ra.is_empty() else int(rb["h"])
		var out: Array = []
		for k in w * h:
			var x: Variant = a
			var y: Variant = b
			if not ra.is_empty():
				var av: Array = ra["v"]
				x = av[k] if k < av.size() else ""
			if not rb.is_empty():
				var bv: Array = rb["v"]
				y = bv[k] if k < bv.size() else ""
			out.append(_bin1(op, x, y))
		return make_range(out, w, h)
	return _bin1(op, a, b)


func _bin1(op: String, a: Variant, b: Variant) -> Variant:
	if typeof(a) == TYPE_STRING_NAME:
		return a
	if typeof(b) == TYPE_STRING_NAME:
		return b
	if op == "&":
		return _text(a) + _text(b)
	if op in ["=", "<>", "<", ">", "<=", ">="]:
		var an: bool = typeof(a) == TYPE_FLOAT or typeof(a) == TYPE_BOOL
		var bn: bool = typeof(b) == TYPE_FLOAT or typeof(b) == TYPE_BOOL
		var x: Variant
		var y: Variant
		if an and bn:
			x = float(_num(a))
			y = float(_num(b))
		else:
			x = _text(a).to_lower()
			y = _text(b).to_lower()
		match op:
			"=": return x == y
			"<>": return x != y
			"<": return x < y
			">": return x > y
			"<=": return x <= y
		return x >= y
	var nx: Variant = _num(a)
	var ny: Variant = _num(b)
	if typeof(nx) == TYPE_STRING_NAME:
		return nx
	if typeof(ny) == TYPE_STRING_NAME:
		return ny
	var fx: float = nx
	var fy: float = ny
	match op:
		"+": return fx + fy
		"-": return fx - fy
		"*": return fx * fy
		"/":
			if fy == 0.0:
				return &"#DIV/0!"
			return fx / fy
		"^":
			if fx == 0.0 and fy < 0.0:
				return &"#DIV/0!"
			return pow(fx, fy)
	return &"#ERROR!"


func _compare() -> Variant:
	var a: Variant = _concat()
	while true:
		var op := ""
		for cand in ["<>", "<=", ">=", "=", "<", ">"]:
			if _take(cand):
				op = cand
				break
		if op == "":
			return a
		var b: Variant = _concat()
		a = _bin(op, a, b)
	return a


func _concat() -> Variant:
	var a: Variant = _add()
	while _peek() == "&":
		i += 1
		var b: Variant = _add()
		a = _bin("&", a, b)
	return a


func _add() -> Variant:
	var a: Variant = _mul()
	while true:
		var p := _peek()
		if p != "+" and p != "-":
			return a
		i += 1
		var b: Variant = _mul()
		a = _bin(p, a, b)
	return a


func _mul() -> Variant:
	var a: Variant = _pow()
	while true:
		var p := _peek()
		if p != "*" and p != "/":
			return a
		i += 1
		var b: Variant = _pow()
		a = _bin(p, a, b)
	return a


func _pow() -> Variant:
	var a: Variant = _unary()
	while _peek() == "^":
		i += 1
		var b: Variant = _unary()
		a = _bin("^", a, b)
	return a


func _unary() -> Variant:
	var p := _peek()
	if p == "-":
		i += 1
		return _bin("*", _unary(), -1.0)
	if p == "+":
		i += 1
		return _unary()
	var a: Variant = _primary()
	while _peek() == "%":
		i += 1
		a = _bin("/", a, 100.0)
	return a


# --- Primary expressions and references ------------------------------------------------------

func _is_word_char(ch: String) -> bool:
	return (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "$" or ch == "_" or ch == "."


func _read_word() -> String:
	_ws()
	var start := i
	while i < s.length() and _is_word_char(s[i]):
		i += 1
	return s.substr(start, i - start)


func _primary() -> Variant:
	var p := _peek()
	if p == "":
		return &"#ERROR!"
	if p == "(":
		i += 1
		var v: Variant = _compare()
		if _peek() != ")":
			return &"#ERROR!"
		i += 1
		return v
	if p == "\"":
		i += 1
		var out := ""
		while i < s.length():
			if s[i] == "\"":
				if i + 1 < s.length() and s[i + 1] == "\"":
					out += "\""
					i += 2
					continue
				i += 1
				return out
			out += s[i]
			i += 1
		return &"#ERROR!"
	if p == "'":
		i += 1
		var nm := ""
		var closed := false
		while i < s.length():
			if s[i] == "'":
				if i + 1 < s.length() and s[i + 1] == "'":
					nm += "'"
					i += 2
					continue
				i += 1
				closed = true
				break
			nm += s[i]
			i += 1
		if not closed or i >= s.length() or s[i] != "!":
			return &"#REF!"
		i += 1
		return _sheet_ref(nm)
	if p == "#":
		var start_e := i
		i += 1
		while i < s.length() and (_is_word_char(s[i]) or s[i] == "/" or s[i] == "!" or s[i] == "?"):
			i += 1
		return StringName(s.substr(start_e, i - start_e).to_upper())
	if (p >= "0" and p <= "9") or p == ".":
		var start := i
		while i < s.length() and ((s[i] >= "0" and s[i] <= "9") or s[i] == "."):
			i += 1
		if i < s.length() and (s[i] == "e" or s[i] == "E") and i + 1 < s.length() and ((s[i + 1] >= "0" and s[i + 1] <= "9") or ((s[i + 1] == "-" or s[i + 1] == "+") and i + 2 < s.length() and s[i + 2] >= "0" and s[i + 2] <= "9")):
			i += 2
			while i < s.length() and s[i] >= "0" and s[i] <= "9":
				i += 1
		return s.substr(start, i - start).to_float()
	if (p >= "A" and p <= "Z") or (p >= "a" and p <= "z") or p == "$" or p == "_":
		var word := _read_word()
		if i < s.length() and s[i] == "!":
			i += 1
			return _sheet_ref(word)
		if _peek() == "(":
			i += 1
			return _call(word.to_upper())
		var up := word.to_upper()
		if up == "TRUE":
			return true
		if up == "FALSE":
			return false
		return _ref(sheet, word, true)
	return &"#ERROR!"


func _sheet_ref(sheet_name: String) -> Variant:
	var si: int = book.find_sheet(sheet_name)
	var word := _read_word()
	if word == "":
		return &"#REF!"
	if si < 0:
		if _peek() == ":":
			i += 1
			_read_word()
		return &"#REF!"
	return _ref(si, word, false)


func _cell_value(si: int, c: int, r: int) -> Variant:
	return book.value_at(si, c, r)


func _ref(si: int, word: String, allow_name: bool) -> Variant:
	var a: Vector2i = parse_ref(word)
	if a.x < 0:
		# Whole columns such as A:A, then defined names.
		if _peek() == ":" and is_letters(word.replace("$", "")):
			i += 1
			var w2 := _read_word()
			if is_letters(w2.replace("$", "")):
				var c0: int = parse_ref(word.replace("$", "") + "1").x
				var c1: int = parse_ref(w2.replace("$", "") + "1").x
				if c0 < 0 or c1 < 0 or c0 >= MAX_COLS or c1 >= MAX_COLS:
					return &"#REF!"
				var rows: int = maxi(1, int(book.used_rows(si)))
				return _range(si, mini(c0, c1), 0, maxi(c0, c1), rows - 1)
			return &"#REF!"
		if allow_name:
			var target: String = book.name_target(word)
			if target != "":
				return _sub(target, _refmode)
		return &"#NAME?"
	if a.x >= MAX_COLS or a.y >= MAX_ROWS:
		return &"#REF!"
	if _peek() == ":":
		i += 1
		var b: Vector2i = parse_ref(_read_word())
		if b.x < 0 or b.x >= MAX_COLS or b.y >= MAX_ROWS:
			return &"#REF!"
		return _range(si, mini(a.x, b.x), mini(a.y, b.y), maxi(a.x, b.x), maxi(a.y, b.y))
	if _refmode:
		return _range(si, a.x, a.y, a.x, a.y)
	return _cell_value(si, a.x, a.y)


func _range(si: int, c0: int, r0: int, c1: int, r1: int) -> Variant:
	var vals: Array = []
	for rr in range(r0, r1 + 1):
		for cc in range(c0, c1 + 1):
			vals.append(_cell_value(si, cc, rr))
	return make_range(vals, c1 - c0 + 1, r1 - r0 + 1, si, c0, r0)


func _call(fname: String) -> Variant:
	var args: Array = []
	var outer := _refmode
	if _peek() == ")":
		i += 1
	else:
		var idx := 0
		while true:
			_refmode = fname in REF_FUNCS and idx == 0
			args.append(_compare())
			_refmode = outer
			idx += 1
			var p := _peek()
			if p == "," or p == ";":
				i += 1
				continue
			if p == ")":
				i += 1
				break
			return &"#ERROR!"
	_refmode = outer
	var res: Variant = _apply(fname, args)
	if typeof(res) == TYPE_STRING_NAME and res == NOFUNC:
		return &"#NAME?"
	return res


# --- Functions -------------------------------------------------------------------------------

func _apply(fname: String, args: Array) -> Variant:
	var r: Variant = _core(fname, args)
	if typeof(r) == TYPE_STRING_NAME and r == NOFUNC:
		r = _text_fn(fname, args)
	if typeof(r) == TYPE_STRING_NAME and r == NOFUNC:
		r = L.apply(self, fname, args)
	return r


func _core(fname: String, args: Array) -> Variant:
	match fname:
		"SUM", "AVERAGE", "MIN", "MAX", "PRODUCT", "SUMSQ":
			var nums: Variant = _numbers(args)
			if is_err(nums):
				return nums
			var list: Array = nums
			if fname == "SUM":
				var t := 0.0
				for x in list:
					t += float(x)
				return t
			if fname == "PRODUCT":
				if list.is_empty():
					return 0.0
				var pr := 1.0
				for x in list:
					pr *= float(x)
				return pr
			if fname == "SUMSQ":
				var sq := 0.0
				for x in list:
					sq += float(x) * float(x)
				return sq
			if list.is_empty():
				return &"#DIV/0!" if fname == "AVERAGE" else 0.0
			if fname == "AVERAGE":
				var t2 := 0.0
				for x in list:
					t2 += float(x)
				return t2 / float(list.size())
			var best: float = float(list[0])
			for x in list:
				best = minf(best, float(x)) if fname == "MIN" else maxf(best, float(x))
			return best
		"COUNT":
			var n := 0
			for a in args:
				if is_rng(a):
					for v in (a as Dictionary)["v"]:
						if typeof(v) == TYPE_FLOAT:
							n += 1
				elif typeof(_num(a)) == TYPE_FLOAT:
					n += 1
			return float(n)
		"COUNTA":
			var n2 := 0
			for v in _flat(args):
				if not (typeof(v) == TYPE_STRING and String(v) == ""):
					n2 += 1
			return float(n2)
		"COUNTBLANK":
			var n3 := 0
			for v in _flat(args):
				if typeof(v) == TYPE_STRING and String(v) == "":
					n3 += 1
			return float(n3)
		"ROUND", "ROUNDUP", "ROUNDDOWN", "TRUNC", "MROUND", "CEILING", "FLOOR":
			var x: Variant = _nn(args, 0)
			if is_err(x):
				return x
			var fx: float = x
			if fname == "MROUND" or fname == "CEILING" or fname == "FLOOR":
				var sg: Variant = _nn(args, 1, 1.0)
				if is_err(sg):
					return sg
				var step: float = sg
				if step == 0.0:
					return 0.0
				match fname:
					"MROUND": return roundf(fx / step) * step
					"CEILING": return ceilf(fx / step) * step
				return floorf(fx / step) * step
			var d: Variant = _nn(args, 1, 0.0)
			if is_err(d):
				return d
			var m: float = pow(10.0, float(d))
			var scaled: float = fx * m
			match fname:
				"ROUND": return (signf(scaled) * floorf(absf(scaled) + 0.5)) / m
				"ROUNDUP": return signf(scaled) * ceilf(absf(scaled) - 1e-9) / m
			return signf(scaled) * floorf(absf(scaled) + 1e-9) / m
		"ABS", "SQRT", "INT", "SIGN", "EXP", "LN", "LOG10", "SIN", "COS", "TAN", "ASIN", "ACOS", "ATAN", "DEGREES", "RADIANS", "FACT", "EVEN", "ODD":
			var v1: Variant = _nn(args, 0)
			if is_err(v1):
				return v1
			var f: float = v1
			match fname:
				"ABS": return absf(f)
				"INT": return floorf(f)
				"SIGN": return signf(f)
				"EXP": return exp(f)
				"SIN": return sin(f)
				"COS": return cos(f)
				"TAN": return tan(f)
				"ATAN": return atan(f)
				"DEGREES": return rad_to_deg(f)
				"RADIANS": return deg_to_rad(f)
				"SQRT": return sqrt(f) if f >= 0.0 else &"#NUM!"
				"LN": return log(f) if f > 0.0 else &"#NUM!"
				"LOG10": return log(f) / log(10.0) if f > 0.0 else &"#NUM!"
				"ASIN": return asin(f) if absf(f) <= 1.0 else &"#NUM!"
				"ACOS": return acos(f) if absf(f) <= 1.0 else &"#NUM!"
				"FACT":
					if f < 0.0 or f > 170.0:
						return &"#NUM!"
					var fv := 1.0
					for k in range(2, int(f) + 1):
						fv *= float(k)
					return fv
				"EVEN", "ODD":
					var base: float = ceilf(absf(f))
					var want_even := fname == "EVEN"
					if (int(base) % 2 == 0) != want_even:
						base += 1.0
					return signf(f) * base if f != 0.0 else (0.0 if want_even else 1.0)
			return &"#VALUE!"
		"LOG":
			var lx: Variant = _nn(args, 0)
			var lb: Variant = _nn(args, 1, 10.0)
			if is_err(lx):
				return lx
			if is_err(lb):
				return lb
			if float(lx) <= 0.0 or float(lb) <= 0.0 or float(lb) == 1.0:
				return &"#NUM!"
			return log(float(lx)) / log(float(lb))
		"POWER", "MOD", "ATAN2", "QUOTIENT", "COMBIN", "PERMUT", "GCD", "LCM":
			var p1: Variant = _nn(args, 0)
			var p2: Variant = _nn(args, 1)
			if is_err(p1):
				return p1
			if is_err(p2):
				return p2
			var a1: float = p1
			var a2: float = p2
			match fname:
				"POWER": return pow(a1, a2)
				"ATAN2": return atan2(a2, a1)
				"MOD":
					if a2 == 0.0:
						return &"#DIV/0!"
					return fposmod(a1, a2)
				"QUOTIENT":
					if a2 == 0.0:
						return &"#DIV/0!"
					return signf(a1 / a2) * floorf(absf(a1 / a2))
				"COMBIN", "PERMUT":
					if a2 < 0.0 or a2 > a1:
						return &"#NUM!"
					var res := 1.0
					for k in int(a2):
						res *= (a1 - float(k))
						if fname == "COMBIN":
							res /= float(k + 1)
					return roundf(res)
				"GCD", "LCM":
					var vals: Variant = _numbers(args)
					if is_err(vals):
						return vals
					var g := int(absf(float((vals as Array)[0])))
					for x2 in vals:
						var b2 := int(absf(float(x2)))
						if fname == "GCD":
							var aa := g
							var bb := b2
							while bb != 0:
								var tmp := aa % bb
								aa = bb
								bb = tmp
							g = aa
						else:
							var aa2 := g
							var bb2 := b2
							while bb2 != 0:
								var tmp2 := aa2 % bb2
								aa2 = bb2
								bb2 = tmp2
							g = (g * b2 / aa2) if aa2 != 0 else 0
					return float(g)
			return &"#VALUE!"
		"PI":
			return PI
		"RAND":
			return randf()
		"RANDBETWEEN":
			var lo: Variant = _nn(args, 0)
			var hi: Variant = _nn(args, 1)
			if is_err(lo):
				return lo
			if is_err(hi):
				return hi
			return float(randi_range(int(lo), int(hi)))
		"SUMPRODUCT":
			if args.is_empty():
				return &"#VALUE!"
			var total := 0.0
			var first: Array = _flat([args[0]])
			for k in first.size():
				var term := 1.0
				for a in args:
					var av: Array = _flat([a])
					if av.size() != first.size():
						return &"#VALUE!"
					var q: Variant = av[k]
					if typeof(q) == TYPE_STRING_NAME:
						return q
					term *= float(q) if typeof(q) == TYPE_FLOAT else (1.0 if typeof(q) == TYPE_BOOL and q else 0.0)
				total += term
			return total
		"IF":
			if args.is_empty():
				return &"#VALUE!"
			var cond: Variant = _scalar(args[0])
			if is_err(cond):
				return cond
			if _truthy(cond):
				return args[1] if args.size() > 1 else true
			return args[2] if args.size() > 2 else false
		"IFERROR", "IFNA":
			if args.size() < 2:
				return &"#VALUE!"
			var first2: Variant = _scalar(args[0])
			if is_err(first2) and (fname == "IFERROR" or first2 == &"#N/A"):
				return args[1]
			return first2
		"IFS":
			var k2 := 0
			while k2 + 1 < args.size():
				var c2: Variant = _scalar(args[k2])
				if is_err(c2):
					return c2
				if _truthy(c2):
					return args[k2 + 1]
				k2 += 2
			return &"#N/A"
		"SWITCH":
			if args.size() < 3:
				return &"#VALUE!"
			var key_v: Variant = _scalar(args[0])
			var k3 := 1
			while k3 + 1 < args.size():
				if _bin1("=", key_v, _scalar(args[k3])) == true:
					return args[k3 + 1]
				k3 += 2
			if k3 < args.size():
				return args[k3]
			return &"#N/A"
		"AND", "OR", "XOR":
			var res2 := fname == "AND"
			var parity := false
			for v in _flat(args):
				if is_err(v):
					return v
				var bv := _truthy(v)
				if fname == "AND":
					res2 = res2 and bv
				elif fname == "OR":
					res2 = res2 or bv
				else:
					parity = parity != bv
			return parity if fname == "XOR" else res2
		"NOT":
			if args.is_empty():
				return &"#VALUE!"
			var nv: Variant = _scalar(args[0])
			if is_err(nv):
				return nv
			return not _truthy(nv)
		"TRUE":
			return true
		"FALSE":
			return false
		"NA":
			return &"#N/A"
		"ISNUMBER":
			return typeof(_scalar(args[0])) == TYPE_FLOAT if not args.is_empty() else false
		"ISTEXT":
			return typeof(_scalar(args[0])) == TYPE_STRING and String(_scalar(args[0])) != "" if not args.is_empty() else false
		"ISLOGICAL":
			return typeof(_scalar(args[0])) == TYPE_BOOL if not args.is_empty() else false
		"ISERROR":
			return is_err(_scalar(args[0])) if not args.is_empty() else false
		"ISERR":
			return is_err(_scalar(args[0])) and _scalar(args[0]) != &"#N/A" if not args.is_empty() else false
		"ISNA":
			return is_err(_scalar(args[0])) and _scalar(args[0]) == &"#N/A" if not args.is_empty() else false
		"ISBLANK":
			if args.is_empty():
				return false
			if is_rng(args[0]):
				var rd: Dictionary = args[0]
				return book.raw_at(int(rd["sh"]), int(rd["c"]), int(rd["r"])) == ""
			return String(args[0]) == "" if typeof(args[0]) == TYPE_STRING else false
		"ISREF":
			return is_rng(args[0]) if not args.is_empty() else false
		"ISEVEN", "ISODD":
			var en: Variant = _nn(args, 0)
			if is_err(en):
				return en
			return (int(floorf(float(en))) % 2 == 0) == (fname == "ISEVEN")
		"N":
			var nn2: Variant = _scalar(args[0]) if not args.is_empty() else 0.0
			return float(nn2) if typeof(nn2) == TYPE_FLOAT else (1.0 if nn2 == true else 0.0)
		"T":
			var tt: Variant = _scalar(args[0]) if not args.is_empty() else ""
			return String(tt) if typeof(tt) == TYPE_STRING else ""
	return NOFUNC


func _text_fn(fname: String, args: Array) -> Variant:
	match fname:
		"CONCAT", "CONCATENATE":
			var joined := ""
			for v in _flat(args):
				if is_err(v):
					return v
				joined += _text(v)
			return joined
		"TEXTJOIN":
			if args.size() < 3:
				return &"#VALUE!"
			var delim := _text(args[0])
			var skip := _truthy(args[1])
			var parts := PackedStringArray()
			for v in _flat(args.slice(2)):
				if is_err(v):
					return v
				var t := _text(v)
				if skip and t == "":
					continue
				parts.append(t)
			return delim.join(parts)
		"LEN":
			return float(_text(args[0]).length()) if not args.is_empty() else &"#VALUE!"
		"UPPER":
			return _text(args[0]).to_upper() if not args.is_empty() else &"#VALUE!"
		"LOWER":
			return _text(args[0]).to_lower() if not args.is_empty() else &"#VALUE!"
		"PROPER":
			if args.is_empty():
				return &"#VALUE!"
			var src := _text(args[0]).to_lower()
			var out := ""
			var up_next := true
			for k in src.length():
				var ch := src[k]
				var is_l := (ch >= "a" and ch <= "z")
				out += ch.to_upper() if (is_l and up_next) else ch
				up_next = not is_l
			return out
		"TRIM":
			if args.is_empty():
				return &"#VALUE!"
			var tx := _text(args[0]).strip_edges()
			while tx.contains("  "):
				tx = tx.replace("  ", " ")
			return tx
		"CLEAN":
			return _text(args[0]).replace("\n", "").replace("\t", "") if not args.is_empty() else &"#VALUE!"
		"LEFT", "RIGHT":
			if args.is_empty():
				return &"#VALUE!"
			var txt := _text(args[0])
			var cnt: Variant = _nn(args, 1, 1.0)
			if is_err(cnt):
				return cnt
			var k2 := clampi(int(cnt), 0, txt.length())
			return txt.left(k2) if fname == "LEFT" else txt.right(k2)
		"MID":
			if args.size() < 3:
				return &"#VALUE!"
			var st: Variant = _nn(args, 1)
			var ln: Variant = _nn(args, 2)
			if is_err(st):
				return st
			if is_err(ln):
				return ln
			return _text(args[0]).substr(maxi(0, int(st) - 1), maxi(0, int(ln)))
		"FIND", "SEARCH":
			if args.size() < 2:
				return &"#VALUE!"
			var needle := _text(args[0])
			var hay := _text(args[1])
			var from: Variant = _nn(args, 2, 1.0)
			if is_err(from):
				return from
			var pos := 0
			if fname == "FIND":
				pos = hay.find(needle, maxi(0, int(from) - 1))
			else:
				pos = hay.findn(needle, maxi(0, int(from) - 1))
			return float(pos + 1) if pos >= 0 else &"#VALUE!"
		"SUBSTITUTE":
			if args.size() < 3:
				return &"#VALUE!"
			var base := _text(args[0])
			var old := _text(args[1])
			var rep := _text(args[2])
			if old == "":
				return base
			if args.size() > 3:
				var which: Variant = _nn(args, 3)
				if is_err(which):
					return which
				var seen := 0
				var at := 0
				while true:
					var f := base.find(old, at)
					if f < 0:
						return base
					seen += 1
					if seen == int(which):
						return base.substr(0, f) + rep + base.substr(f + old.length())
					at = f + old.length()
			return base.replace(old, rep)
		"REPLACE":
			if args.size() < 4:
				return &"#VALUE!"
			var o := _text(args[0])
			var sp: Variant = _nn(args, 1)
			var nl: Variant = _nn(args, 2)
			if is_err(sp):
				return sp
			if is_err(nl):
				return nl
			var s0 := maxi(0, int(sp) - 1)
			return o.substr(0, s0) + _text(args[3]) + o.substr(s0 + maxi(0, int(nl)))
		"REPT":
			if args.size() < 2:
				return &"#VALUE!"
			var times: Variant = _nn(args, 1)
			if is_err(times):
				return times
			if float(times) < 0.0 or float(times) > 1000.0:
				return &"#VALUE!"
			return _text(args[0]).repeat(int(times))
		"EXACT":
			return _text(args[0]) == _text(args[1]) if args.size() > 1 else &"#VALUE!"
		"VALUE":
			if args.is_empty():
				return &"#VALUE!"
			var vs := _text(args[0]).strip_edges().replace(",", "").replace("$", "")
			if vs.ends_with("%") and vs.trim_suffix("%").is_valid_float():
				return vs.trim_suffix("%").to_float() / 100.0
			if vs.is_valid_float():
				return vs.to_float()
			var dv: Variant = L.parse_date(vs)
			return float(dv) if dv != null else &"#VALUE!"
		"TEXT":
			if args.size() < 2:
				return &"#VALUE!"
			var tv: Variant = _scalar(args[0])
			if is_err(tv):
				return tv
			return L.format_text(tv, _text(args[1]))
		"CHAR":
			var code: Variant = _nn(args, 0)
			if is_err(code):
				return code
			return String.chr(int(code))
		"CODE", "UNICODE":
			var cs := _text(args[0]) if not args.is_empty() else ""
			return float(cs.unicode_at(0)) if cs != "" else &"#VALUE!"
		"TEXTBEFORE", "TEXTAFTER":
			if args.size() < 2:
				return &"#VALUE!"
			var full := _text(args[0])
			var dl := _text(args[1])
			var at2 := full.find(dl)
			if at2 < 0 or dl == "":
				return &"#N/A"
			return full.substr(0, at2) if fname == "TEXTBEFORE" else full.substr(at2 + dl.length())
	return NOFUNC
