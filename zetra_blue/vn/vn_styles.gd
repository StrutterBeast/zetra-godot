@tool
extends RefCounted
## Dialogue-screen styles for the VN Builder (Customize Styles tab, v2.53.5).
##
## A story keeps its styles in story.styles:
##   { "active": "Default", "sets": { "Default": { "textbox": { "bg_color": "#0a0d14e0", ... }, "namebox": {...}, ... } } }
## Only the values you changed are stored; everything else falls back to the defaults below, which are exactly
## what the player looked like before styles existed. This file holds the list of settings (used to draw the
## tab), the defaults, and the functions that apply a style set to real controls. The player and the tab's live
## preview call the same functions, so the preview is what the game shows.

const ALIGN := {
	"left": HORIZONTAL_ALIGNMENT_LEFT,
	"center": HORIZONTAL_ALIGNMENT_CENTER,
	"right": HORIZONTAL_ALIGNMENT_RIGHT,
	"fill": HORIZONTAL_ALIGNMENT_FILL,
}
const FONT_FILTERS := ["*.ttf, *.otf, *.woff, *.woff2 ; Fonts"]

static var _parts_cache: Array = []
static var _defaults_cache: Dictionary = {}


static func _p(key: String, label: String, type: String, default_value: Variant, extra: Dictionary = {}) -> Dictionary:
	var d := {"key": key, "label": label, "type": type, "default": default_value}
	d.merge(extra)
	return d


## The settings, grouped: [ { id, label, tip, sections: [ { title, props: [ {key, label, type, default, ...} ] } ] } ]
static func parts() -> Array:
	if not _parts_cache.is_empty():
		return _parts_cache
	var three := [["left", "Left"], ["center", "Centre"], ["right", "Right"]]
	var four := [["left", "Left"], ["center", "Centre"], ["right", "Right"], ["fill", "Justified"]]
	var filters := [["project", "Use the project setting"], ["nearest", "Pixel-sharp (nearest)"], ["linear", "Smooth (linear)"]]
	var repeats := [["project", "Use the project setting"], ["off", "Off"], ["on", "Repeat"], ["mirror", "Mirror repeat"]]
	_parts_cache = [
		{"id": "background", "label": "Background", "tip": "The picture or colour behind everything.", "sections": [
			{"title": "Picture", "props": [
				_p("fit", "How it fills the screen", "choice", "cover", {"options": [["cover", "Fill the screen (crops)"], ["contain", "Fit inside (bars)"], ["stretch", "Stretch"], ["tile", "Tile"]]}),
				_p("filter", "Texture filter", "choice", "project", {"options": filters}),
				_p("repeat", "Texture repeat", "choice", "project", {"options": repeats}),
			]},
			{"title": "Behind the picture", "props": [
				_p("base_color", "Colour with no picture", "color", "#10131cff"),
				_p("fade_seconds", "Fade time between pictures", "float", 0.5, {"min": 0.0, "max": 5.0, "step": 0.05}),
			]},
		]},
		{"id": "portraits", "label": "Characters", "tip": "How character pictures are sized and where they stand.", "sections": [
			{"title": "Size", "props": [
				_p("size_mode", "Size mode", "choice", "fit_height", {"options": [["fit_height", "Fit to a share of the screen height"], ["fit_width", "Fit to a share of the screen width"], ["original", "Original picture size"]]}),
				_p("height_percent", "Height (% of the screen)", "int", 85, {"min": 20, "max": 120}),
				_p("width_percent", "Width (% of the screen)", "int", 30, {"min": 5, "max": 100}),
				_p("scale_percent", "Scale of the original", "int", 100, {"min": 10, "max": 400}),
			]},
			{"title": "Position", "props": [
				_p("left_x", "Left spot (% across)", "int", 20, {"min": 0, "max": 100}),
				_p("center_x", "Centre spot (% across)", "int", 50, {"min": 0, "max": 100}),
				_p("right_x", "Right spot (% across)", "int", 80, {"min": 0, "max": 100}),
				_p("offset_y", "Move down (pixels)", "int", 0, {"min": -400, "max": 400}),
			]},
			{"title": "Appearing", "props": [
				_p("fade_seconds", "Fade-in time", "float", 0.25, {"min": 0.0, "max": 3.0, "step": 0.05}),
			]},
		]},
		{"id": "textbox", "label": "Text box", "tip": "The box at the bottom of the screen that shows what people say.", "sections": [
			{"title": "Panel", "props": [
				_p("bg_color", "Fill colour", "color", "#0a0d14e0"),
				_p("corner_radius", "Corner radius", "int", 10, {"min": 0, "max": 60}),
				_p("border_width", "Border width", "int", 0, {"min": 0, "max": 16}),
				_p("border_color", "Border colour", "color", "#8fd3ffff"),
				_p("padding", "Inner padding", "int", 18, {"min": 0, "max": 80}),
			]},
			{"title": "Size and place", "props": [
				_p("height", "Height", "int", 180, {"min": 80, "max": 700}),
				_p("side_margin", "Side gap (% of width)", "int", 4, {"min": 0, "max": 40}),
				_p("bottom_gap", "Gap from the bottom", "int", 24, {"min": 0, "max": 300}),
			]},
			{"title": "Text", "props": [
				_p("text_size", "Text size", "int", 22, {"min": 8, "max": 72}),
				_p("text_color", "Text colour", "color", "#ffffffff"),
				_p("text_align", "Alignment", "choice", "left", {"options": four}),
				_p("line_spacing", "Extra line spacing", "int", 0, {"min": -10, "max": 40}),
				_p("font", "Font file", "font", ""),
			]},
		]},
		{"id": "namebox", "label": "Name tag", "tip": "The speaker's name above the text.", "sections": [
			{"title": "Name", "props": [
				_p("enabled", "Show the name", "bool", true),
				_p("text_size", "Size", "int", 24, {"min": 8, "max": 72}),
				_p("align", "Alignment", "choice", "left", {"options": three}),
				_p("font", "Font file", "font", ""),
			]},
			{"title": "Colour", "props": [
				_p("use_character_color", "Use the character's colour", "bool", true),
				_p("custom_color", "Colour when not", "color", "#ffffffff"),
			]},
			{"title": "Outline", "props": [
				_p("outline_size", "Outline size", "int", 0, {"min": 0, "max": 16}),
				_p("outline_color", "Outline colour", "color", "#000000ff"),
			]},
		]},
		{"id": "choices", "label": "Choices", "tip": "The buttons shown when the player has to pick.", "sections": [
			{"title": "Layout", "props": [
				_p("width", "Width", "int", 520, {"min": 160, "max": 1600}),
				_p("button_height", "Button height", "int", 44, {"min": 24, "max": 180}),
				_p("spacing", "Gap between buttons", "int", 12, {"min": 0, "max": 80}),
				_p("align", "Text alignment", "choice", "center", {"options": three}),
			]},
			{"title": "Text", "props": [
				_p("text_size", "Text size", "int", 16, {"min": 8, "max": 64}),
				_p("font", "Font file", "font", ""),
			]},
			{"title": "Button look", "props": [
				_p("custom_look", "Use my own button look", "bool", false),
				_p("normal_color", "Fill", "color", "#3a3f4bff"),
				_p("hover_color", "Fill when hovered", "color", "#505768ff"),
				_p("pressed_color", "Fill when pressed", "color", "#2a2e38ff"),
				_p("text_color", "Text colour", "color", "#e6e6e6ff"),
				_p("hover_text_color", "Text colour when hovered", "color", "#ffffffff"),
				_p("border_width", "Border width", "int", 0, {"min": 0, "max": 12}),
				_p("border_color", "Border colour", "color", "#8fd3ffff"),
				_p("corner_radius", "Corner radius", "int", 6, {"min": 0, "max": 40}),
				_p("padding", "Inner padding", "int", 12, {"min": 0, "max": 40}),
			]},
		]},
		{"id": "history", "label": "History screen", "tip": "The log of past lines (the History button).", "sections": [
			{"title": "Screen", "props": [
				_p("dim_color", "Background", "color", "#080a12ed"),
				_p("side_margin", "Side margin", "int", 90, {"min": 0, "max": 400}),
				_p("row_gap", "Gap between lines", "int", 16, {"min": 0, "max": 80}),
			]},
			{"title": "Text", "props": [
				_p("title_text", "Title", "text", "History"),
				_p("title_size", "Title size", "int", 34, {"min": 10, "max": 90}),
				_p("name_size", "Name size", "int", 22, {"min": 8, "max": 60}),
				_p("text_size", "Text size", "int", 20, {"min": 8, "max": 60}),
				_p("name_width", "Name column width", "int", 180, {"min": 40, "max": 500}),
				_p("return_text", "Return button text", "text", "Return"),
			]},
		]},
		{"id": "arrow", "label": "Next arrow", "tip": "The small marker that shows the line is finished.", "sections": [
			{"title": "Arrow", "props": [
				_p("enabled", "Show the arrow", "bool", true),
				_p("symbol", "Symbol", "text", "▼"),
				_p("size", "Size", "int", 16, {"min": 8, "max": 64}),
				_p("color", "Colour", "color", "#ffffffff"),
				_p("align", "Position", "choice", "right", {"options": three}),
			]},
		]},
	]
	return _parts_cache


static func default_of(part: String, key: String) -> Variant:
	if _defaults_cache.is_empty():
		for p in parts():
			for s in p["sections"]:
				for pr in s["props"]:
					_defaults_cache[String(p["id"]) + "/" + String(pr["key"])] = pr["default"]
	return _defaults_cache.get(part + "/" + key)


# --- Reading a style set ---------------------------------------------------------------------

## The style set the game uses: story.styles["active"], or the first one, or {} when there are none.
static func active_set(story_styles: Dictionary) -> Dictionary:
	var sets: Variant = story_styles.get("sets")
	if not (sets is Dictionary) or (sets as Dictionary).is_empty():
		return {}
	var id := String(story_styles.get("active", ""))
	if not (sets as Dictionary).has(id):
		id = String((sets as Dictionary).keys()[0])
	var picked: Variant = (sets as Dictionary)[id]
	return picked if picked is Dictionary else {}


static func has_value(st: Dictionary, part: String, key: String) -> bool:
	var p: Variant = st.get(part)
	return p is Dictionary and (p as Dictionary).has(key)


static func get_value(st: Dictionary, part: String, key: String) -> Variant:
	var p: Variant = st.get(part)
	if p is Dictionary and (p as Dictionary).has(key):
		return (p as Dictionary)[key]
	return default_of(part, key)


static func color(st: Dictionary, part: String, key: String) -> Color:
	return Color.from_string(String(get_value(st, part, key)), Color.WHITE)


static func _align(st: Dictionary, part: String, key: String) -> HorizontalAlignment:
	return int(ALIGN.get(String(get_value(st, part, key)), HORIZONTAL_ALIGNMENT_LEFT)) as HorizontalAlignment


## The text box height: the style's value if you set one, otherwise the player's own Textbox Height.
static func textbox_height(st: Dictionary, player_default: float) -> float:
	if has_value(st, "textbox", "height"):
		return float(get_value(st, "textbox", "height"))
	return player_default


static func _font_override(c: Control, names: Array, path: String) -> void:
	var f: Font = null
	if path != "" and ResourceLoader.exists(path):
		f = load(path) as Font
	for n in names:
		if f != null:
			c.add_theme_font_override(String(n), f)
		else:
			c.remove_theme_font_override(String(n))


# --- Applying a style set --------------------------------------------------------------------

## Styles the dialogue box. `player_default_height` is the player's Textbox Height setting.
static func apply_textbox(st: Dictionary, box: PanelContainer, name_label: Label, text: RichTextLabel, hint: Label, player_default_height: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color(st, "textbox", "bg_color")
	sb.set_corner_radius_all(int(get_value(st, "textbox", "corner_radius")))
	sb.set_border_width_all(int(get_value(st, "textbox", "border_width")))
	sb.border_color = color(st, "textbox", "border_color")
	sb.set_content_margin_all(float(get_value(st, "textbox", "padding")))
	box.add_theme_stylebox_override("panel", sb)
	var side := float(get_value(st, "textbox", "side_margin")) / 100.0
	var h := textbox_height(st, player_default_height)
	var gap := float(get_value(st, "textbox", "bottom_gap"))
	box.anchor_left = side
	box.anchor_right = 1.0 - side
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 0.0
	box.offset_right = 0.0
	box.offset_top = -(h + gap)
	box.offset_bottom = -gap

	var text_px := int(get_value(st, "textbox", "text_size"))
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		text.add_theme_font_size_override(k, text_px)
	text.add_theme_color_override("default_color", color(st, "textbox", "text_color"))
	text.add_theme_constant_override("line_separation", int(get_value(st, "textbox", "line_spacing")))
	_font_override(text, ["normal_font", "bold_font", "italics_font", "bold_italics_font"], String(get_value(st, "textbox", "font")))

	name_label.add_theme_font_size_override("font_size", int(get_value(st, "namebox", "text_size")))
	name_label.add_theme_constant_override("outline_size", int(get_value(st, "namebox", "outline_size")))
	name_label.add_theme_color_override("font_outline_color", color(st, "namebox", "outline_color"))
	name_label.horizontal_alignment = _align(st, "namebox", "align")
	_font_override(name_label, ["font"], String(get_value(st, "namebox", "font")))

	hint.text = String(get_value(st, "arrow", "symbol"))
	hint.add_theme_font_size_override("font_size", int(get_value(st, "arrow", "size")))
	hint.add_theme_color_override("font_color", color(st, "arrow", "color"))
	hint.horizontal_alignment = _align(st, "arrow", "align")
	hint.modulate = Color(1, 1, 1, 1.0 if bool(get_value(st, "arrow", "enabled")) else 0.0)


## The text with the style's alignment applied (plain text stays untouched for the default, left).
static func wrap_align(st: Dictionary, text: String) -> String:
	match String(get_value(st, "textbox", "text_align")):
		"center":
			return "[center]%s[/center]" % text
		"right":
			return "[right]%s[/right]" % text
		"fill":
			return "[fill]%s[/fill]" % text
	return text


static func name_color(st: Dictionary, character_color: Color) -> Color:
	if bool(get_value(st, "namebox", "use_character_color")):
		return character_color
	return color(st, "namebox", "custom_color")


static func name_shown(st: Dictionary, shown_name: String) -> bool:
	return shown_name != "" and bool(get_value(st, "namebox", "enabled"))


## Width and spacing of the container that holds the choice buttons.
static func apply_choices(st: Dictionary, box: VBoxContainer) -> void:
	box.custom_minimum_size = Vector2(float(get_value(st, "choices", "width")), 0.0)
	box.add_theme_constant_override("separation", int(get_value(st, "choices", "spacing")))


static func _choice_box(st: Dictionary, key: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color(st, "choices", key)
	sb.set_corner_radius_all(int(get_value(st, "choices", "corner_radius")))
	sb.set_border_width_all(int(get_value(st, "choices", "border_width")))
	sb.border_color = color(st, "choices", "border_color")
	sb.set_content_margin_all(float(get_value(st, "choices", "padding")))
	return sb


## Styles one choice button.
static func style_choice(st: Dictionary, b: Button) -> void:
	b.custom_minimum_size = Vector2(0.0, float(get_value(st, "choices", "button_height")))
	b.add_theme_font_size_override("font_size", int(get_value(st, "choices", "text_size")))
	_font_override(b, ["font"], String(get_value(st, "choices", "font")))
	b.alignment = _align(st, "choices", "align")
	if not bool(get_value(st, "choices", "custom_look")):
		return
	b.add_theme_stylebox_override("normal", _choice_box(st, "normal_color"))
	b.add_theme_stylebox_override("disabled", _choice_box(st, "normal_color"))
	b.add_theme_stylebox_override("hover", _choice_box(st, "hover_color"))
	b.add_theme_stylebox_override("pressed", _choice_box(st, "pressed_color"))
	b.add_theme_color_override("font_color", color(st, "choices", "text_color"))
	b.add_theme_color_override("font_focus_color", color(st, "choices", "text_color"))
	b.add_theme_color_override("font_hover_color", color(st, "choices", "hover_text_color"))
	b.add_theme_color_override("font_pressed_color", color(st, "choices", "hover_text_color"))


# --- Background and characters ----------------------------------------------------------------

## Fit, filter and repeat for the background picture(s). `rects` is an Array of TextureRect.
static func apply_background(st: Dictionary, rects: Array) -> void:
	var stretch := TextureRect.STRETCH_KEEP_ASPECT_COVERED
	match String(get_value(st, "background", "fit")):
		"contain":
			stretch = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		"stretch":
			stretch = TextureRect.STRETCH_SCALE
		"tile":
			stretch = TextureRect.STRETCH_TILE
	var filter := CanvasItem.TEXTURE_FILTER_PARENT_NODE
	match String(get_value(st, "background", "filter")):
		"nearest":
			filter = CanvasItem.TEXTURE_FILTER_NEAREST
		"linear":
			filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var repeat := CanvasItem.TEXTURE_REPEAT_PARENT_NODE
	match String(get_value(st, "background", "repeat")):
		"off":
			repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		"on":
			repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		"mirror":
			repeat = CanvasItem.TEXTURE_REPEAT_MIRROR
	for r in rects:
		var rect := r as TextureRect
		if rect == null:
			continue
		rect.stretch_mode = stretch
		rect.texture_filter = filter
		rect.texture_repeat = repeat


static func base_color(st: Dictionary) -> Color:
	return color(st, "background", "base_color")


static func bg_fade(st: Dictionary) -> float:
	return float(get_value(st, "background", "fade_seconds"))


static func sprite_fade(st: Dictionary) -> float:
	return float(get_value(st, "portraits", "fade_seconds"))


## Where one character picture goes on a stage of size `stage`. `tex_size` is the picture's size, or
## Vector2.ZERO when it is not a plain picture (3D model, or none), which is treated as a tall slim box.
## `default_ratio` is the player's own Sprite Height Ratio, used until you set a height here.
static func sprite_rect(st: Dictionary, stage: Vector2, tex_size: Vector2, position_name: String, default_ratio: float) -> Rect2:
	var ratio := default_ratio
	if has_value(st, "portraits", "height_percent"):
		ratio = float(get_value(st, "portraits", "height_percent")) / 100.0
	var aspect := 0.45
	if tex_size.x > 0.0 and tex_size.y > 0.0:
		aspect = tex_size.x / tex_size.y
	var w := 0.0
	var h := 0.0
	match String(get_value(st, "portraits", "size_mode")):
		"fit_width":
			w = stage.x * float(get_value(st, "portraits", "width_percent")) / 100.0
			h = w / aspect
		"original":
			if tex_size.x > 0.0 and tex_size.y > 0.0:
				var k := float(get_value(st, "portraits", "scale_percent")) / 100.0
				w = tex_size.x * k
				h = tex_size.y * k
			else:
				h = stage.y * ratio
				w = h * aspect
		_:
			h = stage.y * ratio
			w = h * aspect
	var fx := float(get_value(st, "portraits", "center_x")) / 100.0
	match position_name:
		"left":
			fx = float(get_value(st, "portraits", "left_x")) / 100.0
		"right":
			fx = float(get_value(st, "portraits", "right_x")) / 100.0
	var down := float(get_value(st, "portraits", "offset_y"))
	return Rect2(Vector2(stage.x * fx - w * 0.5, stage.y - h + down), Vector2(w, h))


## Builds the History screen. entries: [{ name, color, text }]. Returns { "root": Control, "scroll": ScrollContainer }.
## The caller adds root to the tree and stretches it over the screen.
static func build_history(st: Dictionary, entries: Array, on_return: Callable) -> Dictionary:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = color(st, "history", "dim_color")
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	var side := int(get_value(st, "history", "side_margin"))
	for s in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + s, side)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 28)
	root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)
	var title := Label.new()
	title.text = String(get_value(st, "history", "title_text"))
	title.add_theme_font_size_override("font_size", int(get_value(st, "history", "title_size")))
	v.add_child(title)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", int(get_value(st, "history", "row_gap")))
	sc.add_child(list)
	if entries.is_empty():
		var none := Label.new()
		none.text = "Nothing has been said yet."
		none.modulate = Color(1, 1, 1, 0.6)
		list.add_child(none)
	for entry in entries:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		var nm := Label.new()
		nm.custom_minimum_size.x = float(get_value(st, "history", "name_width"))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		nm.text = String(entry.get("name", ""))
		nm.add_theme_font_size_override("font_size", int(get_value(st, "history", "name_size")))
		nm.add_theme_color_override("font_color", Color.from_string(String(entry.get("color", "#ffffff")), Color.WHITE))
		row.add_child(nm)
		var tx := RichTextLabel.new()
		tx.bbcode_enabled = true
		tx.fit_content = true
		tx.scroll_active = false
		tx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tsize := int(get_value(st, "history", "text_size"))
		tx.add_theme_font_size_override("normal_font_size", tsize)
		tx.add_theme_font_size_override("bold_font_size", tsize)
		tx.text = String(entry.get("text", ""))
		row.add_child(tx)
		list.add_child(row)
	var back := Button.new()
	back.text = String(get_value(st, "history", "return_text"))
	back.size_flags_horizontal = Control.SIZE_SHRINK_END
	if on_return.is_valid():
		back.pressed.connect(on_return)
	v.add_child(back)
	return {"root": root, "scroll": sc}
