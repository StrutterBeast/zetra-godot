@tool
extends Control
## A small looping preview of a video opening: the Effects > Intros boxes use it.

const Openings := preload("res://addons/zetra_blue/filmcraft/fc_openings.gd")

var def: Dictionary = {}
var text := "Your Title"
var sub := ""
var fs := 170
var _t := 0.0
var _acc := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(112, 63)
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
	if _acc < 0.05:
		return
	_acc = 0.0
	if _t > Openings.duration(def) + 0.8:
		_t = 0.0
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#14161b"))
	if def.is_empty():
		return
	var k := size.x / 1920.0
	var base := Transform2D(0.0, Vector2(k, k), 0.0, size * 0.5)
	Openings.paint(self, get_theme_default_font(), base, def, text, sub, fs, minf(_t, Openings.duration(def)), Vector2(1920, 1080), 1.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
