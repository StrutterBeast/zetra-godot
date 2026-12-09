class_name GogoMenuItem
extends Resource
## One control in a GogoMenu. Same idea as a VRChat expression-menu control.
##
##   TOGGLE   writes `value` to the parameter when on, 0 when off
##   BUTTON   writes `value`, then 0 again after `hold_time` seconds
##   RADIAL   a slider that writes min_value..max_value
##   SUBMENU  opens another GogoMenu

enum Type { TOGGLE, BUTTON, RADIAL, SUBMENU }

@export var label := "Item"
@export var type: Type = Type.TOGGLE
@export var parameter: StringName = &""
## Value written when a toggle is on or a button is pressed.
@export var value := 1.0
@export var min_value := 0.0
@export var max_value := 1.0
@export var step := 0.01
@export var hold_time := 0.25
@export var submenu: GogoMenu


static func make_toggle(label_text: String, param: StringName, on_value: float = 1.0) -> GogoMenuItem:
	var item := GogoMenuItem.new()
	item.label = label_text
	item.type = Type.TOGGLE
	item.parameter = param
	item.value = on_value
	return item


static func make_button(label_text: String, param: StringName, press_value: float = 1.0) -> GogoMenuItem:
	var item := GogoMenuItem.new()
	item.label = label_text
	item.type = Type.BUTTON
	item.parameter = param
	item.value = press_value
	return item


static func make_radial(label_text: String, param: StringName, low: float, high: float, increment: float = 0.05) -> GogoMenuItem:
	var item := GogoMenuItem.new()
	item.label = label_text
	item.type = Type.RADIAL
	item.parameter = param
	item.min_value = low
	item.max_value = high
	item.step = increment
	return item


static func make_submenu(label_text: String, target: GogoMenu) -> GogoMenuItem:
	var item := GogoMenuItem.new()
	item.label = label_text
	item.type = Type.SUBMENU
	item.submenu = target
	return item
