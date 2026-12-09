@tool
extends Control
## A small looping preview of an intro: the Effects tab boxes use it.

const Intros := preload("res://addons/zetra_blue/filmcraft/fc_intros.gd")

var def: Dictionary = {}
var text := "Your Title"
var sub := ""
var fs := 210
var bg := Color("#14161b")
var _t := 0.0
var _acc := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(104, 58)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func restart() -> void:
	_t = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_acc += delta
	if _acc < 0.04:
		return
	_acc = 0.0
	var loop := Intros.anim_len(def, text) + (1.8 if sub == "" else 2.2)
	if _t > loop:
		_t = 0.0
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	if def.is_empty():
		return
	var k := size.x / 1920.0
	var base := Transform2D(0.0, Vector2(k, k), 0.0, size * 0.5)
	Intros.paint(self, get_theme_default_font(), base, def, text, sub, fs, _t, Vector2(1920, 1080), 1.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
