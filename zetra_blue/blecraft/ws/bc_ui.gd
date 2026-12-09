extends RefCounted
## Small helpers for building the Blecraft panels.


static func btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


static func lbl(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.75)
	parent.add_child(l)
	return l


static func spin(parent: Node, value: float, lo: float, hi: float, step: float = 1.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(84, 0)
	parent.add_child(s)
	return s


static func edit(parent: Node, text: String, placeholder: String = "") -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(120, 0)
	parent.add_child(e)
	return e


static func opt(parent: Node, items: Array, cb: Callable = Callable()) -> OptionButton:
	var o := OptionButton.new()
	for it in items:
		o.add_item(String(it))
	if cb.is_valid():
		o.item_selected.connect(cb)
	parent.add_child(o)
	return o


static func check(parent: Node, text: String, on: bool, cb: Callable = Callable()) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	if cb.is_valid():
		c.toggled.connect(cb)
	parent.add_child(c)
	return c


static func color(parent: Node, c: Color) -> ColorPickerButton:
	var p := ColorPickerButton.new()
	p.color = c
	p.custom_minimum_size = Vector2(46, 26)
	parent.add_child(p)
	return p


static func flow(parent: Node) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(f)
	return f
