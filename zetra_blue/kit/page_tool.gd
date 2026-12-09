@tool
extends "res://addons/zetra_blue/studio/studio_editor.gd"
## Small base for the custom-screen Zetra Green tools: a status line and a few UI helpers.

var _status: Label


func _make_status() -> void:
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)


func _say(t: String) -> void:
	if _status != null:
		_status.text = t


func _open(_extra = null) -> void:
	pass


func _btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _label(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	return l


func _edit(parent: Node, text: String, placeholder := "") -> LineEdit:
	var le := LineEdit.new()
	le.text = text
	le.placeholder_text = placeholder
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(le)
	return le


func _spin(parent: Node, value: float, lo: float, hi: float, step := 1.0) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	parent.add_child(s)
	return s


func _hflow() -> HFlowContainer:
	var h := HFlowContainer.new()
	add_child(h)
	return h
