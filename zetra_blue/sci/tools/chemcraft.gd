@tool
extends "res://addons/zetra_blue/kit/page_tool.gd"
## ChemCraft (Zetra Purple > Science): periodic table, molar mass calculator and equation balancer.
## Formulas: H2O, Ca(OH)2, Fe2(SO4)3. Equations: "Fe + O2 -> Fe2O3" (use -> or =).

const SYMBOLS := ["H","He","Li","Be","B","C","N","O","F","Ne","Na","Mg","Al","Si","P","S","Cl","Ar","K","Ca","Sc","Ti","V","Cr","Mn","Fe","Co","Ni","Cu","Zn","Ga","Ge","As","Se","Br","Kr","Rb","Sr","Y","Zr","Nb","Mo","Tc","Ru","Rh","Pd","Ag","Cd","In","Sn","Sb","Te","I","Xe","Cs","Ba","La","Ce","Pr","Nd","Pm","Sm","Eu","Gd","Tb","Dy","Ho","Er","Tm","Yb","Lu","Hf","Ta","W","Re","Os","Ir","Pt","Au","Hg","Tl","Pb","Bi","Po","At","Rn","Fr","Ra","Ac","Th","Pa","U","Np","Pu","Am","Cm","Bk","Cf","Es","Fm","Md","No","Lr","Rf","Db","Sg","Bh","Hs","Mt","Ds","Rg","Cn","Nh","Fl","Mc","Lv","Ts","Og"]
const NAMES := ["Hydrogen","Helium","Lithium","Beryllium","Boron","Carbon","Nitrogen","Oxygen","Fluorine","Neon","Sodium","Magnesium","Aluminium","Silicon","Phosphorus","Sulfur","Chlorine","Argon","Potassium","Calcium","Scandium","Titanium","Vanadium","Chromium","Manganese","Iron","Cobalt","Nickel","Copper","Zinc","Gallium","Germanium","Arsenic","Selenium","Bromine","Krypton","Rubidium","Strontium","Yttrium","Zirconium","Niobium","Molybdenum","Technetium","Ruthenium","Rhodium","Palladium","Silver","Cadmium","Indium","Tin","Antimony","Tellurium","Iodine","Xenon","Caesium","Barium","Lanthanum","Cerium","Praseodymium","Neodymium","Promethium","Samarium","Europium","Gadolinium","Terbium","Dysprosium","Holmium","Erbium","Thulium","Ytterbium","Lutetium","Hafnium","Tantalum","Tungsten","Rhenium","Osmium","Iridium","Platinum","Gold","Mercury","Thallium","Lead","Bismuth","Polonium","Astatine","Radon","Francium","Radium","Actinium","Thorium","Protactinium","Uranium","Neptunium","Plutonium","Americium","Curium","Berkelium","Californium","Einsteinium","Fermium","Mendelevium","Nobelium","Lawrencium","Rutherfordium","Dubnium","Seaborgium","Bohrium","Hassium","Meitnerium","Darmstadtium","Roentgenium","Copernicium","Nihonium","Flerovium","Moscovium","Livermorium","Tennessine","Oganesson"]
const MASSES := [1.008,4.0026,6.94,9.0122,10.81,12.011,14.007,15.999,18.998,20.180,22.990,24.305,26.982,28.085,30.974,32.06,35.45,39.948,39.098,40.078,44.956,47.867,50.942,51.996,54.938,55.845,58.933,58.693,63.546,65.38,69.723,72.630,74.922,78.971,79.904,83.798,85.468,87.62,88.906,91.224,92.906,95.95,98.0,101.07,102.91,106.42,107.87,112.41,114.82,118.71,121.76,127.60,126.90,131.29,132.91,137.33,138.91,140.12,140.91,144.24,145.0,150.36,151.96,157.25,158.93,162.50,164.93,167.26,168.93,173.05,174.97,178.49,180.95,183.84,186.21,190.23,192.22,195.08,196.97,200.59,204.38,207.2,208.98,209.0,210.0,222.0,223.0,226.0,227.0,232.04,231.04,238.03,237.0,244.0,243.0,247.0,247.0,251.0,252.0,257.0,258.0,259.0,266.0,267.0,268.0,269.0,270.0,277.0,278.0,281.0,282.0,285.0,286.0,289.0,290.0,293.0,294.0,294.0]

var _grid: GridContainer
var _info: Label
var _formula: LineEdit
var _mass_out: Label
var _eq: LineEdit
var _eq_out: Label


func _get_id() -> String:
	return "chemcraft"


func _get_title() -> String:
	return "ChemCraft"


func _get_icon_name() -> String:
	return "Object"


## Row and column of an element in the standard table (lanthanides and actinides go in rows 8 and 9).
func _pos(z: int) -> Vector2i:
	if z == 1:
		return Vector2i(0, 0)
	if z == 2:
		return Vector2i(17, 0)
	if z <= 4:
		return Vector2i(z - 3, 1)
	if z <= 10:
		return Vector2i(z + 7, 1)
	if z <= 12:
		return Vector2i(z - 11, 2)
	if z <= 18:
		return Vector2i(z - 1, 2)
	if z <= 36:
		return Vector2i(z - 19, 3)
	if z <= 54:
		return Vector2i(z - 37, 4)
	if z <= 56:
		return Vector2i(z - 55, 5)
	if z <= 71:
		return Vector2i(z - 57 + 2, 8)
	if z <= 86:
		return Vector2i(z - 72 + 3, 5)
	if z <= 88:
		return Vector2i(z - 87, 6)
	if z <= 103:
		return Vector2i(z - 89 + 2, 9)
	return Vector2i(z - 104 + 3, 6)


func _register() -> void:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 300)
	add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 18
	_grid.add_theme_constant_override("h_separation", 2)
	_grid.add_theme_constant_override("v_separation", 2)
	scroll.add_child(_grid)
	var cells := {}
	for z in range(1, 119):
		cells[_pos(z)] = z
	for row in 10:
		for col in 18:
			var z2 := int(cells.get(Vector2i(col, row), 0))
			if z2 == 0:
				var gap := Control.new()
				gap.custom_minimum_size = Vector2(34, 30 if row != 7 else 12)
				_grid.add_child(gap)
				continue
			var b := Button.new()
			b.text = SYMBOLS[z2 - 1]
			b.custom_minimum_size = Vector2(34, 30)
			b.tooltip_text = "%s (%d)" % [NAMES[z2 - 1], z2]
			b.pressed.connect(_pick.bind(z2))
			_grid.add_child(b)
	_info = Label.new()
	add_child(_info)
	var r1 := _hflow()
	_label(r1, "Molar mass of")
	_formula = _edit(r1, "Ca(OH)2")
	_formula.text_changed.connect(_on_formula)
	_mass_out = Label.new()
	r1.add_child(_mass_out)
	var r2 := _hflow()
	_label(r2, "Balance")
	_eq = _edit(r2, "Fe + O2 -> Fe2O3")
	_btn(r2, "Balance", _balance)
	_eq_out = Label.new()
	_eq_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_eq_out)
	_make_status()
	_say("Atomic masses are rounded standard values; for radioactive elements the mass number of the longest-lived isotope is shown.")
	_on_formula("")


func _pick(z: int) -> void:
	_info.text = "%s (%s), atomic number %d, atomic mass %s" % [NAMES[z - 1], SYMBOLS[z - 1], z, String.num(MASSES[z - 1], 5)]


func _on_formula(_t: String) -> void:
	var counts := _parse_formula(_formula.text)
	if counts.is_empty():
		_mass_out.text = "= ?"
		return
	var m := 0.0
	for k in counts:
		m += MASSES[SYMBOLS.find(k)] * int(counts[k])
	_mass_out.text = "= %s g/mol" % String.num(m, 5)


## Returns {symbol: count}, or {} if the formula cannot be read.
func _parse_formula(f: String) -> Dictionary:
	var stack: Array = [{}]
	var i := 0
	var s := f.strip_edges()
	while i < s.length():
		var ch := s[i]
		if ch == "(":
			stack.append({})
			i += 1
		elif ch == ")":
			if stack.size() < 2:
				return {}
			i += 1
			var num := ""
			while i < s.length() and s[i] >= "0" and s[i] <= "9":
				num += s[i]
				i += 1
			var mult := int(num) if num != "" else 1
			var top: Dictionary = stack.pop_back()
			var below: Dictionary = stack[stack.size() - 1]
			for k in top:
				below[k] = int(below.get(k, 0)) + int(top[k]) * mult
		elif ch >= "A" and ch <= "Z":
			var sym := ch
			i += 1
			while i < s.length() and s[i] >= "a" and s[i] <= "z":
				sym += s[i]
				i += 1
			if not SYMBOLS.has(sym):
				return {}
			var num2 := ""
			while i < s.length() and s[i] >= "0" and s[i] <= "9":
				num2 += s[i]
				i += 1
			var cur: Dictionary = stack[stack.size() - 1]
			cur[sym] = int(cur.get(sym, 0)) + (int(num2) if num2 != "" else 1)
		else:
			return {}
	if stack.size() != 1:
		return {}
	return stack[0]


func _balance() -> void:
	var text := _eq.text.replace("=", "->").replace("→", "->")
	var sides := text.split("->")
	if sides.size() != 2:
		_eq_out.text = "Write the equation like  H2 + O2 -> H2O"
		return
	var species: Array = []
	var side_of: Array = []
	for si in 2:
		for part in sides[si].split("+"):
			var f := part.strip_edges()
			if f == "":
				continue
			species.append(f)
			side_of.append(si)
	var elements: Array = []
	var comps: Array = []
	for f in species:
		var c := _parse_formula(String(f))
		if c.is_empty():
			_eq_out.text = "Cannot read '%s'." % f
			return
		comps.append(c)
		for k in c:
			if not elements.has(k):
				elements.append(k)
	var n := species.size()
	var rows := elements.size()
	# Matrix: rows = elements, columns = species (products negative). Find the null space.
	var m: Array = []
	for e in elements:
		var row: Array = []
		for j in n:
			row.append(float((comps[j] as Dictionary).get(e, 0)) * (1.0 if side_of[j] == 0 else -1.0))
		m.append(row)
	var pivots: Array = []
	var r := 0
	for c in n:
		var piv := -1
		var best := 1e-9
		for i in range(r, rows):
			if absf(float((m[i] as Array)[c])) > best:
				best = absf(float((m[i] as Array)[c]))
				piv = i
		if piv < 0:
			continue
		var tmp = m[piv]
		m[piv] = m[r]
		m[r] = tmp
		var prow: Array = m[r]
		var pv := float(prow[c])
		for j in n:
			prow[j] = float(prow[j]) / pv
		for i in rows:
			if i != r:
				var irow: Array = m[i]
				var f := float(irow[c])
				for j in n:
					irow[j] = float(irow[j]) - f * float(prow[j])
		pivots.append(c)
		r += 1
		if r == rows:
			break
	var free_cols: Array = []
	for c in n:
		if not pivots.has(c):
			free_cols.append(c)
	if free_cols.size() != 1:
		_eq_out.text = "This equation has %s balanced solution(s); check the formulas." % ("no" if free_cols.is_empty() else "many")
		return
	var coef: Array = []
	coef.resize(n)
	coef.fill(0.0)
	coef[free_cols[0]] = 1.0
	for i in pivots.size():
		coef[pivots[i]] = -float((m[i] as Array)[free_cols[0]])
	var common := 0
	for mult in range(1, 61):
		var ok := true
		for v in coef:
			var x := float(v) * mult
			if absf(x - round(x)) > 1e-6:
				ok = false
				break
		if ok:
			common = mult
			break
	if common == 0:
		_eq_out.text = "Could not find whole-number coefficients."
		return
	var left := PackedStringArray()
	var right := PackedStringArray()
	for j in n:
		var k := int(round(float(coef[j]) * common))
		if k <= 0:
			_eq_out.text = "No positive solution: check that the equation can really balance."
			return
		var part2 := ("%d " % k if k > 1 else "") + String(species[j])
		if side_of[j] == 0:
			left.append(part2)
		else:
			right.append(part2)
	_eq_out.text = " + ".join(left) + "  ->  " + " + ".join(right)
