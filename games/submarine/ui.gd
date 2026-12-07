extends RefCounted

## Small drawing helpers shared by the menu, the garage and the HUD.

const Subs = preload("res://subs.gd")
const KIND_LABELS := ["Body", "Thruster", "Guns", "Sensor"]


## Stat levels of `now` as 5 pips each; differences to `preview` show as
## green (gained) or red (lost) pips. Returns the y below the last row.
static func draw_stats(ci: CanvasItem, font: Font, now: Dictionary, preview: Dictionary,
		x: float, y: float, w: float, step := 30.0) -> float:
	var a := Subs.stats(now)
	var b := Subs.stats(preview)
	for i in a.size():
		ci.draw_string(font, Vector2(x, y + 20), a[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
			Color(0.75, 0.8, 0.85))
		draw_pips(ci, Rect2(x + 170, y + 3, minf(w - 170, 260), 20), a[i][1], now.color, b[i][1])
		y += step
	return y


## Five level pips in `r`: `level` filled in `col`. With `preview` set,
## pips it adds are green and pips it loses are red.
static func draw_pips(ci: CanvasItem, r: Rect2, level: int, col: Color, preview := -1) -> void:
	if preview < 0:
		preview = level
	var gap := 5.0
	var pw := (r.size.x - gap * 4.0) / 5.0
	for i in 5:
		var pr := Rect2(r.position.x + i * (pw + gap), r.position.y, pw, r.size.y)
		var c := Color(1, 1, 1, 0.1)
		if i < mini(level, preview):
			c = col
		elif i < preview:
			c = Color(0.4, 1.0, 0.5)
		elif i < level:
			c = Color(1.0, 0.35, 0.3, 0.8)
		ci.draw_rect(pr, c)


## A health bar: green, yellow when low, red when nearly gone, grey outline
## when broken.
static func draw_hp_bar(ci: CanvasItem, r: Rect2, hp: float, max_hp: float) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	ci.draw_rect(r, Color(0, 0, 0, 0.45))
	var c := Color(0.35, 0.9, 0.4)
	if f < 0.25:
		c = Color(1.0, 0.3, 0.25)
	elif f < 0.5:
		c = Color(1.0, 0.8, 0.25)
	if f > 0.0:
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x * f, r.size.y)), c)
	ci.draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)


## Rows of "Body  name  [hp bar]" for a sub's four parts. With `levels`,
## the bar is replaced by the part's HP level (5 pips) and its health in %.
static func draw_part_hp(ci: CanvasItem, font: Font, parts: Array, hp: Array,
		x: float, y: float, w: float, step := 28.0, font_size := 22, levels := false) -> float:
	for k in 4:
		var part := Subs.part(k, int(parts[k]))
		var broken := float(hp[k]) <= 0.0
		ci.draw_string(font, Vector2(x, y + font_size * 0.85), KIND_LABELS[k], HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, Color(0.75, 0.8, 0.85))
		ci.draw_string(font, Vector2(x + w * 0.27, y + font_size * 0.85),
			"BROKEN" if broken else String(part.name), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(1.0, 0.4, 0.35) if broken else part.color)
		if levels:
			ci.draw_string(font, Vector2(x + w * 0.48, y + font_size * 0.85), "HP", HORIZONTAL_ALIGNMENT_LEFT,
				-1, font_size - 4, Color(0.6, 0.65, 0.7))
			draw_pips(ci, Rect2(x + w * 0.55, y + 3, w * 0.27, font_size * 0.75), int(part.lv.hp), part.color)
			draw_percent(ci, font, Vector2(x + w * 0.84, y + font_size * 0.85), hp[k], part.hp, font_size)
		else:
			draw_hp_bar(ci, Rect2(x + w * 0.62, y + 3, w * 0.38, font_size * 0.7), hp[k], part.hp)
		y += step
	return y


## "75%" coloured like the health bar (green, yellow when low, red nearly gone).
static func draw_percent(ci: CanvasItem, font: Font, at: Vector2, hp: float, max_hp: float,
		font_size: int) -> void:
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	ci.draw_string(font, at, "%d%%" % ceili(f * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
		hp_color(f))


static func hp_color(f: float) -> Color:
	if f < 0.25:
		return Color(1.0, 0.3, 0.25)
	if f < 0.5:
		return Color(1.0, 0.8, 0.25)
	return Color(0.35, 0.9, 0.4)


static func draw_portrait_screen(ci: CanvasItem, font: Font, s: Vector2) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.05, 0.09))
	ci.draw_string(font, Vector2(0, s.y * 0.45), "Turn your phone sideways",
		HORIZONTAL_ALIGNMENT_CENTER, s.x, 52)
	ci.draw_string(font, Vector2(0, s.y * 0.45 + 70), "(and turn off rotation lock)",
		HORIZONTAL_ALIGNMENT_CENTER, s.x, 32, Color(0.7, 0.7, 0.7))


## A button anchored to a screen corner. `corner` is (0|1, 0|1) for
## left/right, top/bottom; `rect` is the offsets from that corner.
static func corner_button(parent: Node, text: String, font_size: int, corner: Vector2,
		rect: Rect2) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	parent.add_child(b)
	b.anchor_left = corner.x
	b.anchor_right = corner.x
	b.anchor_top = corner.y
	b.anchor_bottom = corner.y
	b.offset_left = rect.position.x
	b.offset_top = rect.position.y
	b.offset_right = rect.end.x
	b.offset_bottom = rect.end.y
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return b
