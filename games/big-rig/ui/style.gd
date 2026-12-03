extends RefCounted

## Colours, fonts and the theme. Look: night highway - asphalt, green
## interstate-sign buttons with a white border, amber accents.

const BOLD := preload("res://fonts/Inter-Black.otf")
const BODY := preload("res://fonts/Inter-SemiBold.otf")

const BG := Color("12161d")
const BG2 := Color("1c222c")
const ASPHALT := Color("2b3038")
const LINE := Color("f2d16b")
const SIGN := Color("0f7041")
const SIGN_HI := Color("13834d")
const SIGN_DARK := Color("0a5230")
const AMBER := Color("ffb627")
const AMBER_DARK := Color("d98f00")
const WHITE := Color("f6f3ea")
const INK := Color("1a1a1a")
const RED := Color("e5484d")
const GOOD := Color("46d17a")
const BLUE := Color("1d4ea6")
const MUTED := Color(1, 1, 1, 0.6)
const PANEL := Color(1, 1, 1, 0.07)

## One colour per driver (trucks, score bars).
const DRIVER_COLORS := [Color("ffb627"), Color("4fb3ff"), Color("ff6b6b"), Color("6ee07a"),
		Color("c084fc"), Color("ff9f43"), Color("2dd4bf"), Color("f472b6")]


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = BODY
	t.default_font_size = 34
	_button_styles(t, "Button", SIGN, SIGN_HI, SIGN_DARK, WHITE, WHITE)
	t.set_type_variation("AmberButton", "Button")
	_button_styles(t, "AmberButton", AMBER, Color("ffc552"), AMBER_DARK, INK, Color(0, 0, 0, 0.25))
	t.set_type_variation("RedButton", "Button")
	_button_styles(t, "RedButton", Color("b8262c"), Color("cc3239"), Color("8e1a1f"), WHITE, WHITE)
	t.set_type_variation("GoodButton", "Button")
	_button_styles(t, "GoodButton", Color("2fa85a"), Color("36b864"), Color("23884a"), WHITE, WHITE)
	t.set_type_variation("FlatButton", "Button")
	_button_styles(t, "FlatButton", Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.04), WHITE, Color(1, 1, 1, 0.0))
	t.set_color("font_color", "Label", WHITE)
	return t


static func _button_styles(t: Theme, type: String, base: Color, hover: Color, pressed: Color, text: Color, border: Color) -> void:
	var states := {"normal": base, "hover": hover, "pressed": pressed, "disabled": Color(0.35, 0.37, 0.4, 0.5), "focus": Color(0, 0, 0, 0)}
	for state in states:
		var sb := StyleBoxFlat.new()
		sb.bg_color = states[state]
		sb.set_corner_radius_all(18)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		if state == "focus":
			sb.draw_center = false
		else:
			sb.set_border_width_all(4)
			sb.border_color = border if state != "disabled" else Color(1, 1, 1, 0.2)
			if state != "pressed":
				sb.shadow_color = Color(0, 0, 0, 0.35)
				sb.shadow_size = 6
				sb.shadow_offset = Vector2(0, 4)
		t.set_stylebox(state, type, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, type, text)
	t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.55))
	t.set_font("font", type, BOLD)


static func label(text: String, size := 34, color := WHITE, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", BOLD)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, callback: Callable, variation := "", height := 110) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(callback)
	return b


static func panel_box(color := PANEL, radius := 22, pad := 22) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb


static func panel(color := PANEL, radius := 22, pad := 22) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_box(color, radius, pad))
	return p


static func driver_color(index: int) -> Color:
	return DRIVER_COLORS[posmod(index, DRIVER_COLORS.size())]


static func signed(points: int) -> String:
	return ("+%d" % points) if points > 0 else str(points)
