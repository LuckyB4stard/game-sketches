class_name LT
extends RefCounted

## Colours, fonts and small widget builders shared by the screens.

const BG := Color("f5efe6")
const BG2 := Color("ebe2d5")
const SURFACE := Color("fffdf9")
const INK := Color("2d2838")
const MUTED := Color("8b8395")
const LINE := Color("e6ddd0")
const ACCENT := Color("e2626b")  # main buttons
const GOOD := Color("2f9e6a")
const BAD := Color("d9480f")

const MONEY := Color("e8a917")
const ENERGY := Color("3fb36b")
const CLOSE := Color("e5484d")
const STABLE := Color("5b6ee1")
const TIME := Color("8b7cd6")
const ME := Color("5b6ee1")
const PARTNER := Color("e08a2b")

const DECKS := {
	"career": ["Career", "career", Color("4c6ef5")],
	"learning": ["Skills", "learning", Color("7950f2")],
	"hobby": ["Hobby", "hobby", Color("12a37e")],
	"travel": ["Travel", "travel", Color("f08c00")],
	"home": ["Home", "home", Color("d9622b")],
	"family": ["Family", "family", Color("d6336c")],
	"trip": ["Trips", "trip", Color("1c7ed6")],
	"together": ["Hobby for two", "together", Color("2b9348")],
}

const FX := {
	"salary": ["coin", MONEY],
	"energy": ["energy", ENERGY],
	"closeness": ["heart", CLOSE],
	"stability": ["shield", STABLE],
	"level": ["star", Color("f59f00")],
	"skill": ["learning", Color("7950f2")],
	"child": ["child", Color("d6336c")],
	"money": ["coin", MONEY],
	"time": ["clock", TIME],
}

static var bold: FontVariation


static func deck_color(deck: String) -> Color:
	return DECKS.get(deck, ["", "", MUTED])[2]


static func deck_name(deck: String) -> String:
	return DECKS.get(deck, [deck])[0]


static func box(bg: Color, radius := 28, pad := 24, shadow := false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0.25, 0.18, 0.1, 0.12)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 4)
	return sb


static func panel(bg := SURFACE, radius := 28, pad := 24, shadow := true) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, radius, pad, shadow))
	return p


static func label(text: String, size := 30, color := INK, is_bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if is_bold:
		l.add_theme_font_override("font", bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Label that shrinks with "..." instead of pushing the layout wider.
static func fit(l: Label) -> Label:
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func hbox(sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func vbox(sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


static func flow(sep := 10) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", sep)
	f.add_theme_constant_override("v_separation", sep)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return f


static func spacer(h := 0.0, expand := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


## A rounded pill: [icon] text.
static func chip(icon: String, icon_color: Color, text: String, bg := Color(0, 0, 0, 0.05), fg := INK, size := 26) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(bg, 40, 0)
	sb.content_margin_left = 14
	sb.content_margin_right = 18
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := hbox(8)
	p.add_child(h)
	if icon != "":
		var i := LtIcon.make(icon, icon_color, size * 1.05)
		i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(i)
	if text.length() > 36:
		text = text.left(35).strip_edges() + "..."  # chips don't wrap: keep them inside the phone
	if text != "":
		var l := label(text, size, fg)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
	return p


## Row of `total` pips, `filled` of them coloured.
static func pips(icon: String, color: Color, filled: int, total: int, px := 30.0, sep := 4) -> HBoxContainer:
	var h := hbox(sep)
	for i in total:
		var ic := LtIcon.make(icon, color, px)
		ic.hollow = i >= filled
		h.add_child(ic)
	return h


## Segmented bar (energy 0..10).
static func bar(value: int, total: int, color: Color, height := 18.0) -> HBoxContainer:
	var h := hbox(4)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in total:
		var seg := Panel.new()
		seg.custom_minimum_size = Vector2(0, height)
		seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := box(color if i < value else Color(color, 0.16), int(height / 2), 0)
		seg.add_theme_stylebox_override("panel", sb)
		h.add_child(seg)
	return h


static func button(text: String, bg := ACCENT, fg := Color.WHITE, height := 100.0, font := 34) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_font_override("font", bold)
	b.focus_mode = Control.FOCUS_NONE
	var states := {"normal": bg, "hover": bg.lightened(0.06), "pressed": bg.darkened(0.12),
			"disabled": Color(bg, 0.35), "focus": bg}
	for st in states:
		var sb := box(states[st], int(height / 2.6), 18)
		t_style(b, st, sb)
	for cname in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(cname, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.75))
	return b


static func ghost_button(text: String, fg := INK, height := 100.0, font := 32) -> Button:
	var b := button(text, Color(0, 0, 0, 0.06), fg, height, font)
	return b


static func t_style(b: Control, st: String, sb: StyleBox) -> void:
	b.add_theme_stylebox_override(st, sb)


## "+2" / "-1" text for effect numbers.
static func signed(v: int) -> String:
	return ("+%d" % v) if v > 0 else str(v)
