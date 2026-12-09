@tool
extends RefCounted
## DeckCraft themes, layouts and new-slide helpers.

const THEMES := {
	"deckcraft": {"name": "DeckCraft", "bg": "#ffffff", "text": "#1b1f23", "accents": ["#2b6fd6", "#e07a2a", "#2e9d6b", "#8a4fd0", "#d6336c", "#e6a817"]},
	"harbor": {"name": "Harbor", "bg": "#ffffff", "text": "#1b2a30", "accents": ["#1d7fa3", "#3bb3a9", "#f0b44c", "#e8714a", "#5c6b73", "#9aa5a8"]},
	"ember": {"name": "Ember", "bg": "#fff9f3", "text": "#2b1d16", "accents": ["#d9531e", "#f2a33a", "#a3173a", "#6b8e23", "#2a6fb8", "#8e2c9c"]},
	"meadow": {"name": "Meadow", "bg": "#ffffff", "text": "#1f2b1a", "accents": ["#5a9a28", "#9bc53d", "#3d6b46", "#e0b04a", "#a83222", "#3aa6a0"]},
	"nocturne": {"name": "Nocturne", "bg": "#141826", "text": "#f2f4f8", "accents": ["#7c5cff", "#14b8a6", "#f43f8e", "#f5b82e", "#38a3f5", "#a3e635"]},
}
const THEME_ORDER := ["deckcraft", "harbor", "ember", "meadow", "nocturne"]
const LAYOUTS := ["title", "content", "blank"]
const LAYOUT_NAMES := ["Title Slide", "Title and Content", "Blank"]
const SIZES := {"16:9": [1280, 720], "4:3": [960, 720]}
const TRANSITIONS := ["none", "fade", "push", "cover", "zoom"]
const ANIMATIONS := ["none", "appear", "fade", "fly_in", "zoom"]
const STARTS := ["click", "with", "after"]
const SHAPES := ["rect", "rounded", "ellipse", "triangle"]


static func get_theme(id: String) -> Dictionary:
	return THEMES.get(id, THEMES["deckcraft"])


static func accent(theme_id: String, i: int = 0) -> String:
	var a: Array = get_theme(theme_id)["accents"]
	return String(a[i % a.size()])


static func new_item(type: String, x: float, y: float, w: float, h: float) -> Dictionary:
	return {"uid": randi(), "type": type, "x": x, "y": y, "w": w, "h": h, "text": "", "size": 28, "bold": false, "italic": false,
			"underline": false, "color": "", "align": 0, "shape": "rect", "fill": "", "line": "", "image": "", "alt": "", "placeholder": "",
			"anim": {"type": "none", "start": "click", "duration": 0.5, "delay": 0.0}}


static func new_slide(layout: String, size: Array) -> Dictionary:
	var w := float(size[0])
	var h := float(size[1])
	var items: Array = []
	match layout:
		"title":
			var t := new_item("text", w * 0.1, h * 0.26, w * 0.8, h * 0.26)
			t["size"] = 60
			t["align"] = 1
			t["placeholder"] = "title"
			var s := new_item("text", w * 0.1, h * 0.56, w * 0.8, h * 0.2)
			s["size"] = 30
			s["align"] = 1
			s["placeholder"] = "subtitle"
			items = [t, s]
		"content":
			var t2 := new_item("text", w * 0.07, h * 0.06, w * 0.86, h * 0.17)
			t2["size"] = 44
			t2["placeholder"] = "title"
			var b := new_item("text", w * 0.07, h * 0.27, w * 0.86, h * 0.64)
			b["size"] = 28
			b["placeholder"] = "body"
			items = [t2, b]
	return {"layout": layout, "items": items, "notes": "", "bg": "", "transition": {"type": "none", "duration": 0.6}}


static func new_deck(theme_id: String, size_key: String = "16:9") -> Dictionary:
	var size: Array = SIZES[size_key]
	return {"version": 1, "theme": theme_id, "size": size.duplicate(), "slides": [new_slide("title", size)]}


## Puts the layout's placeholders back where they belong (Reset): other items are kept.
static func reset_slide(slide: Dictionary, size: Array) -> void:
	var fresh: Dictionary = new_slide(String(slide.get("layout", "title")), size)
	var keep: Array = []
	for it in (slide["items"] as Array):
		if String(it.get("placeholder", "")) == "":
			keep.append(it)
	for f in (fresh["items"] as Array):
		var found := false
		for it in (slide["items"] as Array):
			if String(it.get("placeholder", "")) == String(f["placeholder"]):
				it["x"] = f["x"]
				it["y"] = f["y"]
				it["w"] = f["w"]
				it["h"] = f["h"]
				it["size"] = f["size"]
				it["align"] = f["align"]
				keep.insert(0, it)
				found = true
				break
		if not found:
			keep.insert(0, f)
	slide["items"] = keep
