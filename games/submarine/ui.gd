extends RefCounted

## Small drawing helpers shared by the menu, the garage and the HUD.

const Subs = preload("res://subs.gd")
const KIND_LABELS := ["Body", "Thruster", "Guns", "Sensor"]


## Stat bars for `now`; differences to `preview` show in green (better)
## or red (worse). Returns the y below the last bar.
static func draw_stats(ci: CanvasItem, font: Font, now: Dictionary, preview: Dictionary,
		x: float, y: float, w: float, step := 25.0) -> float:
	var a := Subs.stats(now)
	var b := Subs.stats(preview)
	var bar_x := x + 160.0
	var bar_w := w - 160.0
	var col: Color = now.color
	for i in a.size():
		var v0: float = a[i][1]
		var v1: float = b[i][1]
		ci.draw_string(font, Vector2(x, y + 18), a[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
			Color(0.75, 0.8, 0.85))
		ci.draw_rect(Rect2(bar_x, y + 3, bar_w, 18), Color(1, 1, 1, 0.1))
		ci.draw_rect(Rect2(bar_x, y + 3, bar_w * minf(v0, v1), 18), col)
		if v1 > v0:
			ci.draw_rect(Rect2(bar_x + bar_w * v0, y + 3, bar_w * (v1 - v0), 18), Color(0.4, 1.0, 0.5))
		elif v1 < v0:
			ci.draw_rect(Rect2(bar_x + bar_w * v1, y + 3, bar_w * (v0 - v1), 18), Color(1.0, 0.35, 0.3, 0.8))
		y += step
	return y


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


## Rows of "Body  name  [hp bar]" for a sub's four parts.
static func draw_part_hp(ci: CanvasItem, font: Font, parts: Array, hp: Array,
		x: float, y: float, w: float, step := 28.0, font_size := 22) -> float:
	for k in 4:
		var part := Subs.part(k, int(parts[k]))
		var broken := float(hp[k]) <= 0.0
		ci.draw_string(font, Vector2(x, y + font_size * 0.85), KIND_LABELS[k], HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, Color(0.75, 0.8, 0.85))
		ci.draw_string(font, Vector2(x + w * 0.3, y + font_size * 0.85),
			"BROKEN" if broken else String(part.name), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(1.0, 0.4, 0.35) if broken else part.color)
		draw_hp_bar(ci, Rect2(x + w * 0.62, y + 3, w * 0.38, font_size * 0.7), hp[k], part.hp)
		y += step
	return y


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
