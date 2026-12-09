@tool
extends RefCounted
## DotCraft function library part 2: statistics, conditional sums, date and time, lookup, financial,
## plus date / number text formatting. Static; `p` is the evaluating formula object (duck-typed).
## Dates are serial numbers: days since 1899-12-30 (so 1970-01-01 is 25569). Original code.

const EPOCH := 25569
const MONTHS: Array[String] = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const DAYS: Array[String] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const NOFUNC := &"#NOFUNC"


# --- Dates -----------------------------------------------------------------------------------

static func days_from_civil(y: int, m: int, d: int) -> int:
	var yy := y - (1 if m <= 2 else 0)
	var era: int = floori(float(yy) / 400.0)
	var yoe := yy - era * 400
	var mp := (m + 9) % 12
	var doy := (153 * mp + 2) / 5 + d - 1
	var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy
	return era * 146097 + doe - 719468


static func civil_from_days(z0: int) -> Vector3i:
	var z := z0 + 719468
	var era: int = floori(float(z) / 146097.0)
	var doe := z - era * 146097
	var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
	var y := yoe + era * 400
	var doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
	var mp := (5 * doy + 2) / 153
	var d := doy - (153 * mp + 2) / 5 + 1
	var m := mp + 3 if mp < 10 else mp - 9
	return Vector3i(y + (1 if m <= 2 else 0), m, d)


static func make_serial(y: int, m: int, d: int) -> int:
	var m0 := y * 12 + (m - 1)
	var yy: int = floori(float(m0) / 12.0)
	var mm := m0 - yy * 12 + 1
	return days_from_civil(yy, mm, 1) + d - 1 + EPOCH


static func ymd(serial: float) -> Vector3i:
	return civil_from_days(int(floorf(serial)) - EPOCH)


static func days_in_month(y: int, m: int) -> int:
	return make_serial(y, m + 1, 1) - make_serial(y, m, 1)


## "2024-03-15" or "3/15/2024" -> serial (int); null when it is not a date.
static func parse_date(t: String) -> Variant:
	var s := t.strip_edges()
	var parts := s.split("-")
	if parts.size() == 3 and parts[0].length() == 4 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int():
		var m := int(parts[1])
		var d := int(parts[2])
		if m >= 1 and m <= 12 and d >= 1 and d <= 31:
			return make_serial(int(parts[0]), m, d)
	parts = s.split("/")
	if parts.size() == 3 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int():
		var m2 := int(parts[0])
		var d2 := int(parts[1])
		var y2 := int(parts[2])
		if y2 < 100:
			y2 += 2000 if y2 < 50 else 1900
		if m2 >= 1 and m2 <= 12 and d2 >= 1 and d2 <= 31:
			return make_serial(y2, m2, d2)
	return null


static func weekday_index(serial: float) -> int:
	return posmod(int(floorf(serial)) - EPOCH + 4, 7)  # 0 = Sunday


static func today_serial() -> float:
	var t := Time.get_datetime_dict_from_system()
	return float(make_serial(int(t["year"]), int(t["month"]), int(t["day"])))


static func now_serial() -> float:
	var t := Time.get_datetime_dict_from_system()
	return today_serial() + (float(t["hour"]) * 3600.0 + float(t["minute"]) * 60.0 + float(t["second"])) / 86400.0


# --- Text formatting (TEXT function, cell formats) -------------------------------------------

static func group(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


static func fixed(x: float, decimals: int, thousands: bool) -> String:
	var neg := x < 0.0
	var a := absf(x)
	var scale := pow(10.0, float(maxi(0, decimals)))
	if a * scale < 1e15:
		a = floorf(a * scale + 0.5 + 1e-9) / scale
	var body: String = ("%." + str(maxi(0, decimals)) + "f") % a
	var dot := body.find(".")
	var ip := body if dot < 0 else body.left(dot)
	var fp := "" if dot < 0 else body.substr(dot)
	if thousands:
		ip = group(int(ip)) if ip.length() < 16 else ip
	var out := ip + fp
	if neg and out.replace("0", "").replace(".", "").replace(",", "") != "":
		out = "-" + out
	return out


static func fmt_date(serial: float, fmt: String) -> String:
	var f := fmt.to_lower()
	var d := ymd(serial)
	var frac := serial - floorf(serial)
	var secs := int(roundf(frac * 86400.0))
	var hh := secs / 3600
	var mi := (secs % 3600) / 60
	var ss := secs % 60
	var wd := weekday_index(serial)
	var ampm := f.contains("am/pm")
	f = f.replace("am/pm", "\u0001")
	var out := ""
	var k := 0
	var last_h := false
	while k < f.length():
		var rest := f.substr(k)
		if rest.begins_with("yyyy"):
			out += "%04d" % d.x
			k += 4
			last_h = false
		elif rest.begins_with("yy"):
			out += "%02d" % (d.x % 100)
			k += 2
			last_h = false
		elif rest.begins_with("mmmm"):
			out += MONTHS[d.y - 1]
			k += 4
		elif rest.begins_with("mmm"):
			out += (MONTHS[d.y - 1] as String).left(3)
			k += 3
		elif rest.begins_with("mm") or rest.begins_with("m"):
			var n := 2 if rest.begins_with("mm") else 1
			var is_min := last_h or f.substr(k + n).begins_with(":s") or f.substr(k + n).begins_with("ss")
			if is_min:
				out += ("%02d" % mi) if n == 2 else str(mi)
			else:
				out += ("%02d" % d.y) if n == 2 else str(d.y)
			k += n
			last_h = false
		elif rest.begins_with("dddd"):
			out += DAYS[wd]
			k += 4
		elif rest.begins_with("ddd"):
			out += (DAYS[wd] as String).left(3)
			k += 3
		elif rest.begins_with("dd"):
			out += "%02d" % d.z
			k += 2
		elif rest.begins_with("d"):
			out += str(d.z)
			k += 1
		elif rest.begins_with("hh") or rest.begins_with("h"):
			var n2 := 2 if rest.begins_with("hh") else 1
			var hv := hh
			if ampm:
				hv = hh % 12
				if hv == 0:
					hv = 12
			out += ("%02d" % hv) if n2 == 2 else str(hv)
			k += n2
			last_h = true
		elif rest.begins_with("ss"):
			out += "%02d" % ss
			k += 2
			last_h = false
		elif rest.begins_with("\u0001"):
			out += "AM" if hh < 12 else "PM"
			k += 1
		else:
			out += f[k]
			if f[k] != ":":
				last_h = false
			k += 1
	return out


static func is_date_fmt(fmt: String) -> bool:
	var f := fmt.to_lower()
	return f.contains("yy") or f.contains("dd") or f.contains("mmm") or f.contains("hh") or f.contains(":") or f == "d" or f == "m/d"


static func format_pattern(x: float, fmt: String) -> String:
	var pct := fmt.contains("%")
	var v := x * 100.0 if pct else x
	var decimals := 0
	var dot := fmt.find(".")
	if dot >= 0:
		for k in range(dot + 1, fmt.length()):
			if fmt[k] == "0" or fmt[k] == "#":
				decimals += 1
			else:
				break
	var body := fixed(v, decimals, fmt.contains(","))
	var prefix := ""
	if fmt.contains("$"):
		prefix = "$"
	if body.begins_with("-"):
		return "-" + prefix + body.substr(1) + ("%" if pct else "")
	return prefix + body + ("%" if pct else "")


static func format_text(v: Variant, fmt: String) -> String:
	if typeof(v) == TYPE_FLOAT:
		if is_date_fmt(fmt):
			return fmt_date(float(v), fmt)
		if fmt.to_lower() == "general" or fmt == "":
			return String.num(float(v), 10).rstrip("0").rstrip(".") if str(v).contains(".") else str(int(v))
		return format_pattern(float(v), fmt)
	if typeof(v) == TYPE_BOOL:
		return "TRUE" if v else "FALSE"
	return String(v)


# --- Small shared helpers --------------------------------------------------------------------

static func err(v: Variant) -> bool:
	return typeof(v) == TYPE_STRING_NAME


static func rng(v: Variant) -> bool:
	return typeof(v) == TYPE_DICTIONARY and (v as Dictionary).has("rng")


static func eq_val(p, a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT:
		return is_equal_approx(float(a), float(b))
	return p._text(a).to_lower() == p._text(b).to_lower()


static func less_val(p, a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT:
		return float(a) < float(b)
	return p._text(a).to_lower() < p._text(b).to_lower()


## Does value `v` satisfy a COUNTIF-style criterion such as ">5", "<>x", "a*" or 3?
static func crit_match(p, v: Variant, crit: Variant) -> bool:
	var op := "="
	var operand: Variant = crit
	if typeof(crit) == TYPE_STRING:
		var cs := String(crit)
		for o in ["<>", "<=", ">=", "=", "<", ">"]:
			if cs.begins_with(o):
				op = o
				cs = cs.substr(o.length())
				break
		operand = cs
		if cs.is_valid_float():
			operand = cs.to_float()
	if typeof(operand) == TYPE_BOOL:
		operand = 1.0 if operand else 0.0
	if typeof(operand) == TYPE_FLOAT:
		if typeof(v) != TYPE_FLOAT:
			return op == "<>"
		var x := float(v)
		var y := float(operand)
		match op:
			"=": return is_equal_approx(x, y)
			"<>": return not is_equal_approx(x, y)
			"<": return x < y
			">": return x > y
			"<=": return x <= y
		return x >= y
	var vs: String = p._text(v).to_lower()
	var os := String(operand).to_lower()
	if op == "=" or op == "<>":
		var hit: bool
		if os.contains("*") or os.contains("?"):
			hit = vs.match(os)
		else:
			hit = vs == os
		return hit if op == "=" else not hit
	match op:
		"<": return vs < os
		">": return vs > os
		"<=": return vs <= os
	return vs >= os


## Indices where every [values, criterion] pair matches.
static func cond_indices(p, pairs: Array) -> Array:
	var out: Array = []
	if pairs.is_empty():
		return out
	var n: int = (pairs[0][0] as Array).size()
	for k in n:
		var ok := true
		for pr in pairs:
			var vals: Array = pr[0]
			if k >= vals.size() or not crit_match(p, vals[k], pr[1]):
				ok = false
				break
		if ok:
			out.append(k)
	return out


static func percentile(sorted_vals: Array, k: float) -> float:
	var n := sorted_vals.size()
	if n == 1:
		return float(sorted_vals[0])
	var pos := k * float(n - 1)
	var lo := int(floorf(pos))
	var hi := mini(lo + 1, n - 1)
	return float(sorted_vals[lo]) + (pos - float(lo)) * (float(sorted_vals[hi]) - float(sorted_vals[lo]))


static func pairs_xy(p, ys: Variant, xs: Variant) -> Variant:
	var ya: Array = p._flat([ys])
	var xa: Array = p._flat([xs])
	if ya.size() != xa.size():
		return &"#N/A"
	var px: Array = []
	var py: Array = []
	for k in ya.size():
		if typeof(ya[k]) == TYPE_FLOAT and typeof(xa[k]) == TYPE_FLOAT:
			px.append(float(xa[k]))
			py.append(float(ya[k]))
	if px.size() < 2:
		return &"#DIV/0!"
	return [px, py]


static func mean_of(a: Array) -> float:
	var t := 0.0
	for x in a:
		t += float(x)
	return t / float(a.size())


# --- Financial helpers -----------------------------------------------------------------------

static func fv_calc(rate: float, n: float, pmt: float, pv: float, typ: float) -> float:
	if rate == 0.0:
		return -(pv + pmt * n)
	var g := pow(1.0 + rate, n)
	return -(pv * g + pmt * (1.0 + rate * typ) * (g - 1.0) / rate)


static func pmt_calc(rate: float, n: float, pv: float, fv: float, typ: float) -> float:
	if rate == 0.0:
		return -(pv + fv) / n
	var g := pow(1.0 + rate, n)
	return -(rate * (pv * g + fv)) / ((1.0 + rate * typ) * (g - 1.0))


static func npv_calc(rate: float, vals: Array, first_t: int) -> float:
	var t := 0.0
	for k in vals.size():
		t += float(vals[k]) / pow(1.0 + rate, float(k + first_t))
	return t


# --- Dispatcher ------------------------------------------------------------------------------

static func apply(p, f: String, args: Array) -> Variant:
	var r: Variant = _stats(p, f, args)
	if err(r) and r == NOFUNC:
		r = _dates(p, f, args)
	if err(r) and r == NOFUNC:
		r = _lookup(p, f, args)
	if err(r) and r == NOFUNC:
		r = _fin(p, f, args)
	return r


static func _stats(p, f: String, args: Array) -> Variant:
	match f:
		"MEDIAN", "MODE", "MODE.SNGL", "STDEV", "STDEV.S", "STDEVP", "STDEV.P", "VAR", "VAR.S", "VARP", "VAR.P", "LARGE", "SMALL", "PERCENTILE", "QUARTILE", "RANK", "AVERAGEA", "GEOMEAN", "DEVSQ":
			var src: Array = args
			var extra: Variant = null
			if f in ["LARGE", "SMALL", "PERCENTILE", "QUARTILE", "RANK"]:
				if args.size() < 2:
					return &"#VALUE!"
				if f == "RANK":
					src = [args[1]]
					extra = args[0]
				else:
					src = [args[0]]
					extra = args[1]
			var nums: Variant = p._numbers(src)
			if err(nums):
				return nums
			var a: Array = nums
			if a.is_empty():
				return &"#NUM!" if f != "AVERAGEA" else &"#DIV/0!"
			var sorted_a := a.duplicate()
			sorted_a.sort()
			match f:
				"MEDIAN": return percentile(sorted_a, 0.5)
				"AVERAGEA": return mean_of(a)
				"GEOMEAN":
					var lg := 0.0
					for x in a:
						if float(x) <= 0.0:
							return &"#NUM!"
						lg += log(float(x))
					return exp(lg / float(a.size()))
				"MODE", "MODE.SNGL":
					var best_v: Variant = null
					var best_n := 1
					for x in a:
						var cnt := 0
						for y in a:
							if is_equal_approx(float(x), float(y)):
								cnt += 1
						if cnt > best_n:
							best_n = cnt
							best_v = x
					return float(best_v) if best_v != null else &"#N/A"
				"LARGE", "SMALL":
					var kk: Variant = p._num(extra)
					if err(kk):
						return kk
					var ki := int(kk)
					if ki < 1 or ki > a.size():
						return &"#NUM!"
					return float(sorted_a[a.size() - ki]) if f == "LARGE" else float(sorted_a[ki - 1])
				"PERCENTILE", "QUARTILE":
					var q: Variant = p._num(extra)
					if err(q):
						return q
					var frac := float(q) if f == "PERCENTILE" else float(q) / 4.0
					if frac < 0.0 or frac > 1.0:
						return &"#NUM!"
					return percentile(sorted_a, frac)
				"RANK":
					var xv: Variant = p._num(extra)
					if err(xv):
						return xv
					var order: Variant = p._nn(args, 2, 0.0)
					var pos := 1
					var found := false
					for y in a:
						if is_equal_approx(float(y), float(xv)):
							found = true
						elif (float(y) > float(xv)) == (float(order) == 0.0):
							pos += 1
					return float(pos) if found else &"#N/A"
			var m := mean_of(a)
			var ss := 0.0
			for x in a:
				ss += (float(x) - m) * (float(x) - m)
			if f == "DEVSQ":
				return ss
			var pop := f in ["STDEVP", "STDEV.P", "VARP", "VAR.P"]
			var denom := float(a.size()) if pop else float(a.size() - 1)
			if denom <= 0.0:
				return &"#DIV/0!"
			var variance := ss / denom
			return sqrt(variance) if f.begins_with("STDEV") else variance
		"CORREL", "SLOPE", "INTERCEPT", "FORECAST", "RSQ":
			var yv: Variant
			var xv2: Variant
			var tx: Variant = null
			if f == "FORECAST":
				if args.size() < 3:
					return &"#VALUE!"
				tx = p._num(args[0])
				if err(tx):
					return tx
				yv = args[1]
				xv2 = args[2]
			else:
				if args.size() < 2:
					return &"#VALUE!"
				yv = args[0]
				xv2 = args[1]
			var pr: Variant = pairs_xy(p, yv, xv2)
			if err(pr):
				return pr
			var xs: Array = pr[0]
			var ys: Array = pr[1]
			var mx := mean_of(xs)
			var my := mean_of(ys)
			var sxy := 0.0
			var sxx := 0.0
			var syy := 0.0
			for k in xs.size():
				sxy += (float(xs[k]) - mx) * (float(ys[k]) - my)
				sxx += (float(xs[k]) - mx) * (float(xs[k]) - mx)
				syy += (float(ys[k]) - my) * (float(ys[k]) - my)
			if sxx == 0.0 or (f in ["CORREL", "RSQ"] and syy == 0.0):
				return &"#DIV/0!"
			match f:
				"CORREL": return sxy / sqrt(sxx * syy)
				"RSQ": return (sxy * sxy) / (sxx * syy)
				"SLOPE": return sxy / sxx
				"INTERCEPT": return my - (sxy / sxx) * mx
			return my + (sxy / sxx) * (float(tx) - mx)
		"SUMIF", "COUNTIF", "AVERAGEIF":
			if args.size() < 2 or (f == "SUMIF" and false):
				return &"#VALUE!"
			var rv: Array = p._flat([args[0]])
			var idx: Array = cond_indices(p, [[rv, p._scalar(args[1])]])
			if f == "COUNTIF":
				return float(idx.size())
			var target: Array = rv
			if args.size() > 2:
				target = p._flat([args[2]])
			var tot := 0.0
			var cn := 0
			for k in idx:
				if k < target.size() and typeof(target[k]) == TYPE_FLOAT:
					tot += float(target[k])
					cn += 1
			if f == "AVERAGEIF":
				return tot / float(cn) if cn > 0 else &"#DIV/0!"
			return tot
		"SUMIFS", "AVERAGEIFS", "MAXIFS", "MINIFS", "COUNTIFS":
			var pairs: Array = []
			var base := 0 if f == "COUNTIFS" else 1
			if args.size() < base + 2 or (args.size() - base) % 2 != 0:
				return &"#VALUE!"
			for k in range(base, args.size(), 2):
				pairs.append([p._flat([args[k]]), p._scalar(args[k + 1])])
			var ids: Array = cond_indices(p, pairs)
			if f == "COUNTIFS":
				return float(ids.size())
			var tv: Array = p._flat([args[0]])
			var picked: Array = []
			for k in ids:
				if k < tv.size() and typeof(tv[k]) == TYPE_FLOAT:
					picked.append(float(tv[k]))
			if picked.is_empty():
				return &"#DIV/0!" if f == "AVERAGEIFS" else 0.0
			var res := 0.0
			match f:
				"SUMIFS", "AVERAGEIFS":
					for x in picked:
						res += float(x)
					return res / float(picked.size()) if f == "AVERAGEIFS" else res
			res = float(picked[0])
			for x in picked:
				res = maxf(res, float(x)) if f == "MAXIFS" else minf(res, float(x))
			return res
	return NOFUNC


static func _dates(p, f: String, args: Array) -> Variant:
	match f:
		"TODAY":
			return today_serial()
		"NOW":
			return now_serial()
		"DATE":
			var y: Variant = p._nn(args, 0)
			var m: Variant = p._nn(args, 1)
			var d: Variant = p._nn(args, 2)
			for v in [y, m, d]:
				if err(v):
					return v
			return float(make_serial(int(y), int(m), int(d)))
		"TIME":
			var h: Variant = p._nn(args, 0)
			var mi: Variant = p._nn(args, 1)
			var s: Variant = p._nn(args, 2)
			for v in [h, mi, s]:
				if err(v):
					return v
			return fposmod((float(h) * 3600.0 + float(mi) * 60.0 + float(s)) / 86400.0, 1.0)
		"YEAR", "MONTH", "DAY", "WEEKDAY", "HOUR", "MINUTE", "SECOND", "WEEKNUM", "DAYOFYEAR":
			var sv: Variant = p._nn(args, 0)
			if err(sv):
				return sv
			var x := float(sv)
			var c := ymd(x)
			var secs := int(roundf((x - floorf(x)) * 86400.0))
			match f:
				"YEAR": return float(c.x)
				"MONTH": return float(c.y)
				"DAY": return float(c.z)
				"HOUR": return float(secs / 3600)
				"MINUTE": return float((secs % 3600) / 60)
				"SECOND": return float(secs % 60)
				"WEEKDAY":
					var typ: Variant = p._nn(args, 1, 1.0)
					var wd := weekday_index(x)
					match int(typ):
						2: return float(((wd + 6) % 7) + 1)
						3: return float((wd + 6) % 7)
					return float(wd + 1)
				"DAYOFYEAR", "WEEKNUM":
					var doy := int(floorf(x)) - make_serial(c.x, 1, 1) + 1
					if f == "DAYOFYEAR":
						return float(doy)
					var jan1 := weekday_index(float(make_serial(c.x, 1, 1)))
					return float((doy + jan1 - 1) / 7 + 1)
			return &"#VALUE!"
		"DATEVALUE":
			var dv: Variant = parse_date(p._text(args[0])) if not args.is_empty() else null
			return float(dv) if dv != null else &"#VALUE!"
		"DAYS":
			var e: Variant = p._nn(args, 0)
			var st: Variant = p._nn(args, 1)
			if err(e):
				return e
			if err(st):
				return st
			return floorf(float(e)) - floorf(float(st))
		"EDATE", "EOMONTH":
			var s0: Variant = p._nn(args, 0)
			var mo: Variant = p._nn(args, 1)
			if err(s0):
				return s0
			if err(mo):
				return mo
			var c0 := ymd(float(s0))
			var total := c0.x * 12 + (c0.y - 1) + int(mo)
			var ny: int = floori(float(total) / 12.0)
			var nm := total - ny * 12 + 1
			if f == "EOMONTH":
				return float(make_serial(ny, nm, days_in_month(ny, nm)))
			return float(make_serial(ny, nm, mini(c0.z, days_in_month(ny, nm))))
		"DATEDIF":
			if args.size() < 3:
				return &"#VALUE!"
			var a0: Variant = p._num(args[0])
			var a1: Variant = p._num(args[1])
			if err(a0):
				return a0
			if err(a1):
				return a1
			if float(a1) < float(a0):
				return &"#NUM!"
			var ca := ymd(float(a0))
			var cb := ymd(float(a1))
			var months := (cb.x - ca.x) * 12 + (cb.y - ca.y) - (1 if cb.z < ca.z else 0)
			match p._text(args[2]).to_upper():
				"Y": return float(months / 12)
				"M": return float(months)
				"D": return floorf(float(a1)) - floorf(float(a0))
				"YM": return float(months % 12)
				"MD":
					var dd := cb.z - ca.z
					if dd < 0:
						var pm := cb.y - 1
						var py := cb.x
						if pm < 1:
							pm = 12
							py -= 1
						dd += days_in_month(py, pm)
					return float(dd)
				"YD":
					var anniv := make_serial(cb.x, ca.y, ca.z)
					if anniv > int(floorf(float(a1))):
						anniv = make_serial(cb.x - 1, ca.y, ca.z)
					return floorf(float(a1)) - float(anniv)
			return &"#NUM!"
		"NETWORKDAYS", "WORKDAY":
			var b0: Variant = p._nn(args, 0)
			var b1: Variant = p._nn(args, 1)
			if err(b0):
				return b0
			if err(b1):
				return b1
			var hol: Array = []
			if args.size() > 2:
				for v in p._flat([args[2]]):
					if typeof(v) == TYPE_FLOAT:
						hol.append(int(floorf(float(v))))
			if f == "NETWORKDAYS":
				var lo := int(floorf(minf(float(b0), float(b1))))
				var hi := int(floorf(maxf(float(b0), float(b1))))
				var n := 0
				for dday in range(lo, hi + 1):
					var w := weekday_index(float(dday))
					if w != 0 and w != 6 and not hol.has(dday):
						n += 1
				return float(n if float(b1) >= float(b0) else -n)
			var cur := int(floorf(float(b0)))
			var left := int(b1)
			var step := 1 if left >= 0 else -1
			while left != 0:
				cur += step
				var w2 := weekday_index(float(cur))
				if w2 != 0 and w2 != 6 and not hol.has(cur):
					left -= step
			return float(cur)
	return NOFUNC


static func _lookup(p, f: String, args: Array) -> Variant:
	match f:
		"ROW", "COLUMN":
			if args.is_empty():
				return float((p.cur_r if f == "ROW" else p.cur_c) + 1)
			if not rng(args[0]):
				return &"#VALUE!"
			var rd: Dictionary = args[0]
			return float((int(rd["r"]) if f == "ROW" else int(rd["c"])) + 1)
		"ROWS", "COLUMNS":
			if args.is_empty() or not rng(args[0]):
				return &"#VALUE!"
			return float(int((args[0] as Dictionary)["h" if f == "ROWS" else "w"]))
		"CHOOSE":
			if args.size() < 2:
				return &"#VALUE!"
			var ix: Variant = p._num(args[0])
			if err(ix):
				return ix
			var n := int(ix)
			if n < 1 or n >= args.size():
				return &"#VALUE!"
			return args[n]
		"INDEX":
			if args.size() < 2 or not rng(args[0]):
				return &"#VALUE!"
			var t: Dictionary = args[0]
			var w := int(t["w"])
			var h := int(t["h"])
			var ri: Variant = p._num(args[1])
			var ci: Variant = p._nn(args, 2, 0.0)
			if err(ri):
				return ri
			if err(ci):
				return ci
			var rr := int(ri)
			var cc := int(ci)
			if args.size() < 3 and h == 1:
				cc = rr
				rr = 1
			elif args.size() < 3 and w == 1:
				cc = 1
			if cc == 0 and w == 1:
				cc = 1
			if rr == 0 and h == 1:
				rr = 1
			if rr < 1 or rr > h or cc < 1 or cc > w:
				return &"#REF!"
			return (t["v"] as Array)[(rr - 1) * w + (cc - 1)]
		"MATCH", "XMATCH":
			if args.size() < 2 or not rng(args[1]):
				return &"#VALUE!"
			var key: Variant = p._scalar(args[0])
			var vals: Array = (args[1] as Dictionary)["v"]
			var mt: Variant = p._nn(args, 2, 1.0)
			if err(mt):
				return mt
			return _match_pos(p, key, vals, int(mt))
		"VLOOKUP", "HLOOKUP":
			if args.size() < 3 or not rng(args[1]):
				return &"#VALUE!"
			var key2: Variant = p._scalar(args[0])
			var tb: Dictionary = args[1]
			var tw := int(tb["w"])
			var th := int(tb["h"])
			var ix2: Variant = p._num(args[2])
			if err(ix2):
				return ix2
			var vert := f == "VLOOKUP"
			var span := tw if vert else th
			if int(ix2) < 1 or int(ix2) > span:
				return &"#REF!"
			var approx := true
			if args.size() > 3:
				approx = p._truthy(args[3])
			var line: Array = []
			var tv: Array = tb["v"]
			for k in (th if vert else tw):
				line.append(tv[k * tw] if vert else tv[k])
			var pos: Variant = _match_pos(p, key2, line, 1 if approx else 0)
			if err(pos):
				return pos
			var q := int(pos) - 1
			var cidx := int(ix2) - 1
			return tv[q * tw + cidx] if vert else tv[cidx * tw + q]
		"LOOKUP":
			if args.size() < 2 or not rng(args[1]):
				return &"#VALUE!"
			var pos2: Variant = _match_pos(p, p._scalar(args[0]), (args[1] as Dictionary)["v"], 1)
			if err(pos2):
				return pos2
			var res: Array = (args[2] as Dictionary)["v"] if args.size() > 2 and rng(args[2]) else (args[1] as Dictionary)["v"]
			return res[int(pos2) - 1] if int(pos2) - 1 < res.size() else &"#N/A"
		"XLOOKUP":
			if args.size() < 3 or not rng(args[1]) or not rng(args[2]):
				return &"#VALUE!"
			var lv: Array = (args[1] as Dictionary)["v"]
			var rv: Array = (args[2] as Dictionary)["v"]
			var mode: Variant = p._nn(args, 4, 0.0)
			var pos3: Variant = _match_pos(p, p._scalar(args[0]), lv, 0 if int(mode) == 0 else int(mode))
			if err(pos3):
				return args[3] if args.size() > 3 else pos3
			return rv[int(pos3) - 1] if int(pos3) - 1 < rv.size() else &"#N/A"
		"ADDRESS":
			var ar: Variant = p._nn(args, 0)
			var ac: Variant = p._nn(args, 1)
			if err(ar):
				return ar
			if err(ac):
				return ac
			var absn: Variant = p._nn(args, 2, 1.0)
			var col: String = p.col_name(int(ac) - 1)
			var rown := str(int(ar))
			match int(absn):
				1: return "$" + col + "$" + rown
				2: return col + "$" + rown
				3: return "$" + col + rown
			return col + rown
		"INDIRECT":
			if args.is_empty():
				return &"#REF!"
			var sub: Variant = p._sub(p._text(args[0]), false)
			return &"#REF!" if err(sub) and sub == &"#NAME?" else sub
		"OFFSET":
			if args.size() < 3 or not rng(args[0]):
				return &"#VALUE!"
			var base: Dictionary = args[0]
			var dr: Variant = p._num(args[1])
			var dc: Variant = p._num(args[2])
			if err(dr):
				return dr
			if err(dc):
				return dc
			var nh: Variant = p._nn(args, 3, float(int(base["h"])))
			var nw: Variant = p._nn(args, 4, float(int(base["w"])))
			var c0 := int(base["c"]) + int(dc)
			var r0 := int(base["r"]) + int(dr)
			if c0 < 0 or r0 < 0 or int(nh) < 1 or int(nw) < 1:
				return &"#REF!"
			var vals2: Array = []
			for ry in range(r0, r0 + int(nh)):
				for cx in range(c0, c0 + int(nw)):
					vals2.append(p.book.value_at(int(base["sh"]), cx, ry))
			return p.make_range(vals2, int(nw), int(nh), int(base["sh"]), c0, r0)
	return NOFUNC


## 1-based position of `key` in `vals`. type 0 exact, 1 largest <= key (sorted ascending), -1 smallest >= key.
static func _match_pos(p, key: Variant, vals: Array, type: int) -> Variant:
	if type == 0:
		for k in vals.size():
			var v: Variant = vals[k]
			if typeof(key) == TYPE_STRING and (String(key).contains("*") or String(key).contains("?")):
				if p._text(v).to_lower().match(String(key).to_lower()):
					return float(k + 1)
			elif eq_val(p, v, key):
				return float(k + 1)
		return &"#N/A"
	var best := -1
	for k in vals.size():
		var v2: Variant = vals[k]
		if typeof(v2) == TYPE_STRING and String(v2) == "":
			continue
		if typeof(v2) != typeof(key) and not (typeof(v2) == TYPE_FLOAT and typeof(key) == TYPE_FLOAT):
			continue
		if type > 0:
			if less_val(p, key, v2):
				break
			best = k
		else:
			if eq_val(p, v2, key) or less_val(p, key, v2):
				best = k
			else:
				break
	return float(best + 1) if best >= 0 else &"#N/A"


static func _fin(p, f: String, args: Array) -> Variant:
	match f:
		"PMT", "FV", "PV", "NPER", "IPMT", "PPMT", "RATE":
			var a: Array = []
			for k in args.size():
				var v: Variant = p._num(args[k])
				if err(v):
					return v
				a.append(float(v))
			var need := 4 if f in ["IPMT", "PPMT"] else 3
			if a.size() < need:
				return &"#VALUE!"
			match f:
				"PMT":
					return pmt_calc(a[0], a[1], a[2], a[3] if a.size() > 3 else 0.0, a[4] if a.size() > 4 else 0.0)
				"FV":
					return fv_calc(a[0], a[1], a[2], a[3] if a.size() > 3 else 0.0, a[4] if a.size() > 4 else 0.0)
				"PV":
					var r := float(a[0])
					var n := float(a[1])
					var pm := float(a[2])
					var fvv := float(a[3]) if a.size() > 3 else 0.0
					var typ := float(a[4]) if a.size() > 4 else 0.0
					if r == 0.0:
						return -(fvv + pm * n)
					var g := pow(1.0 + r, n)
					return -(fvv + pm * (1.0 + r * typ) * (g - 1.0) / r) / g
				"NPER":
					var r2 := float(a[0])
					var pm2 := float(a[1])
					var pv2 := float(a[2])
					var fv2 := float(a[3]) if a.size() > 3 else 0.0
					var ty2 := float(a[4]) if a.size() > 4 else 0.0
					if r2 == 0.0:
						return -(pv2 + fv2) / pm2 if pm2 != 0.0 else &"#NUM!"
					var num := pm2 * (1.0 + r2 * ty2) - fv2 * r2
					var den := pm2 * (1.0 + r2 * ty2) + pv2 * r2
					if den == 0.0 or num / den <= 0.0:
						return &"#NUM!"
					return log(num / den) / log(1.0 + r2)
				"IPMT", "PPMT":
					var r3 := float(a[0])
					var per := float(a[1])
					var n3 := float(a[2])
					var pv3 := float(a[3])
					var fv3 := float(a[4]) if a.size() > 4 else 0.0
					var ty3 := float(a[5]) if a.size() > 5 else 0.0
					if per < 1.0 or per > n3:
						return &"#NUM!"
					var pay := pmt_calc(r3, n3, pv3, fv3, ty3)
					var interest := fv_calc(r3, per - 1.0, pay, pv3, 0.0) * r3
					if ty3 != 0.0:
						interest = 0.0 if per == 1.0 else fv_calc(r3, per - 2.0, pay, pv3, 1.0) * r3 / (1.0 + r3)
					return interest if f == "IPMT" else pay - interest
				"RATE":
					var n4 := float(a[0])
					var pm4 := float(a[1])
					var pv4 := float(a[2])
					var fv4 := float(a[3]) if a.size() > 3 else 0.0
					var ty4 := float(a[4]) if a.size() > 4 else 0.0
					var guess := float(a[5]) if a.size() > 5 else 0.1
					for _it in 100:
						var fx := -fv_calc(guess, n4, pm4, pv4, ty4) - fv4 + fv4
						fx = fv_calc(guess, n4, pm4, pv4, ty4) + fv4
						var h := 1e-6
						var fx2 := fv_calc(guess + h, n4, pm4, pv4, ty4) + fv4
						var dfx := (fx2 - fx) / h
						if dfx == 0.0:
							break
						var nxt := guess - fx / dfx
						if absf(nxt - guess) < 1e-10:
							return nxt
						guess = nxt
					return &"#NUM!"
			return &"#VALUE!"
		"NPV":
			var r5: Variant = p._nn(args, 0)
			if err(r5):
				return r5
			var nums: Variant = p._numbers(args.slice(1))
			if err(nums):
				return nums
			return npv_calc(float(r5), nums, 1)
		"IRR":
			if args.is_empty():
				return &"#VALUE!"
			var cf: Variant = p._numbers([args[0]])
			if err(cf):
				return cf
			var guess2: Variant = p._nn(args, 1, 0.1)
			var rt := float(guess2)
			for _it2 in 200:
				var fx3 := npv_calc(rt, cf, 0)
				var h2 := 1e-7
				var dfx2 := (npv_calc(rt + h2, cf, 0) - fx3) / h2
				if dfx2 == 0.0:
					break
				var nxt2 := rt - fx3 / dfx2
				if nxt2 <= -1.0:
					nxt2 = (rt - 1.0) / 2.0
				if absf(nxt2 - rt) < 1e-10:
					return nxt2
				rt = nxt2
			return &"#NUM!"
		"SLN":
			var c: Variant = p._nn(args, 0)
			var sv: Variant = p._nn(args, 1)
			var life: Variant = p._nn(args, 2)
			for v2 in [c, sv, life]:
				if err(v2):
					return v2
			return (float(c) - float(sv)) / float(life) if float(life) != 0.0 else &"#DIV/0!"
		"DDB":
			var cost: Variant = p._nn(args, 0)
			var salv: Variant = p._nn(args, 1)
			var lf: Variant = p._nn(args, 2)
			var per2: Variant = p._nn(args, 3)
			var fac: Variant = p._nn(args, 4, 2.0)
			for v3 in [cost, salv, lf, per2, fac]:
				if err(v3):
					return v3
			var book_v := float(cost)
			var dep := 0.0
			for _k in int(per2):
				dep = minf(book_v * float(fac) / float(lf), maxf(0.0, book_v - float(salv)))
				book_v -= dep
			return dep
		"EFFECT", "NOMINAL":
			var nm: Variant = p._nn(args, 0)
			var np: Variant = p._nn(args, 1)
			if err(nm):
				return nm
			if err(np):
				return np
			if float(np) < 1.0:
				return &"#NUM!"
			if f == "EFFECT":
				return pow(1.0 + float(nm) / float(np), float(np)) - 1.0
			return float(np) * (pow(1.0 + float(nm), 1.0 / float(np)) - 1.0)
	return NOFUNC
