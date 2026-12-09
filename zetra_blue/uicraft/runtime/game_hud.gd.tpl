extends CanvasLayer
## In-game buttons (written by UICraft, installed as the autoload "GameHUD"). Shows the Inventory button (when you
## switched it on) and every custom button whose place is "In game", in the corner you chose. Only visible while a
## game is running (started from the main menu, or PauseMenu.enabled = true).

const CustomUI := preload("res://uicraft/custom_ui.gd")
const THEME_PATH := "res://uicraft/ui_theme.tres"

var cfg: Dictionary = {}
var _holders: Dictionary = {}
var _acc := 0.0


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	cfg = CustomUI.load_config()
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(THEME_PATH):
		root.theme = load(THEME_PATH) as Theme
	add_child(root)
	for corner in ["top_left", "top_right", "bottom_left", "bottom_right"]:
		var m := MarginContainer.new()
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right", "top", "bottom"]:
			m.add_theme_constant_override("margin_" + side, 12)
		match corner:
			"top_left":
				m.set_anchors_preset(Control.PRESET_TOP_LEFT)
			"top_right":
				m.set_anchors_preset(Control.PRESET_TOP_RIGHT)
				m.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			"bottom_left":
				m.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
				m.grow_vertical = Control.GROW_DIRECTION_BEGIN
			"bottom_right":
				m.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
				m.grow_horizontal = Control.GROW_DIRECTION_BEGIN
				m.grow_vertical = Control.GROW_DIRECTION_BEGIN
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		m.add_child(v)
		root.add_child(m)
		_holders[corner] = v
	if bool(cfg.get("inv_hud_button", true)):
		var b := Button.new()
		b.text = "Inventory"
		b.custom_minimum_size = Vector2(0, 42)
		b.pressed.connect(func() -> void:
			var inv := get_node_or_null("/root/Inventory")
			if inv != null:
				inv.call("open"))
		(_holders[String(cfg.get("inv_corner", "top_right"))] as VBoxContainer).add_child(b)
	for e in CustomUI.entries(cfg, "In game"):
		var corner_name := String((e as Dictionary).get("corner", "top_left"))
		if not _holders.has(corner_name):
			corner_name = "top_left"
		(_holders[corner_name] as VBoxContainer).add_child(CustomUI.make_button(self, cfg, e))
	visible = false


func _process(delta: float) -> void:
	_acc += delta
	if _acc < 0.25:
		return
	_acc = 0.0
	var save := get_node_or_null("/root/SaveSystem")
	var pause := get_node_or_null("/root/PauseMenu")
	visible = (save != null and bool(save.get("playing"))) or (pause != null and bool(pause.get("enabled")))
