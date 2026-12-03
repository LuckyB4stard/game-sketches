extends RefCounted

## Drawing helpers for _draw(): trucks, cars, signs, text. All shapes are
## drawn in code (the font has no symbols).

const Style = preload("res://ui/style.gd")


## Text centred on `center` (horizontally and vertically).
static func text(ci: CanvasItem, center: Vector2, s: String, size: int, color: Color, bold := true, width := -1.0) -> void:
	var font: Font = Style.BOLD if bold else Style.BODY
	var w := width if width > 0 else font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 4
	var asc := font.get_ascent(size)
	var desc := font.get_descent(size)
	var pos := Vector2(center.x - w / 2.0, center.y + (asc - desc) / 2.0)
	ci.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, color)


## Text left-aligned at x, vertically centred on y.
static func text_left(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color, bold := true) -> void:
	var font: Font = Style.BOLD if bold else Style.BODY
	ci.draw_string(font, Vector2(pos.x, pos.y + (font.get_ascent(size) - font.get_descent(size)) / 2.0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Text with a dark outline, for numbers over busy backgrounds.
static func text_outlined(ci: CanvasItem, center: Vector2, s: String, size: int, color: Color, outline := Color(0, 0, 0, 0.8)) -> void:
	var font: Font = Style.BOLD
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 4
	var pos := Vector2(center.x - w / 2.0, center.y + (font.get_ascent(size) - font.get_descent(size)) / 2.0)
	ci.draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, maxi(4, size / 6), outline)
	ci.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_CENTER, w, size, color)


## Word-wrapped paragraph, horizontally centred in `rect`, starting at its top.
static func paragraph(ci: CanvasItem, rect: Rect2, s: String, size: int, color: Color, bold := false) -> float:
	var font: Font = Style.BOLD if bold else Style.BODY
	var lines := _wrap(font, s, size, rect.size.x)
	var line_h := font.get_height(size) * 1.12
	var total := line_h * lines.size()
	var y := rect.position.y + (rect.size.y - total) / 2.0 + font.get_ascent(size)
	for line in lines:
		ci.draw_string(font, Vector2(rect.position.x, y), line, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, color)
		y += line_h
	return total


static func _wrap(font: Font, s: String, size: int, width: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" "):
		var test := word if line == "" else line + " " + word
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width and line != "":
			out.append(line)
			line = word
		else:
			line = test
	if line != "":
		out.append(line)
	return out


static func rrect(ci: CanvasItem, rect: Rect2, color: Color, radius := 12.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	ci.draw_style_box(sb, rect)


static func rrect_border(ci: CanvasItem, rect: Rect2, color: Color, border: Color, width := 4, radius := 12.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(width)
	sb.border_color = border
	ci.draw_style_box(sb, rect)


static func wheel(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, Color("16181c"))
	ci.draw_circle(c, r * 0.55, Color("8a929e"))
	ci.draw_circle(c, r * 0.22, Color("3a3f47"))


## A semi truck seen from the side, facing right. `pos` = ground point under
## the middle of the rig. About 520 x 190 units at scale 1.
static func truck_side(ci: CanvasItem, pos: Vector2, s: float, cab: Color, trailer := Color("e9e6de"), logo := "", wheel_turn := 0.0, rot := 0.0) -> void:
	ci.draw_set_transform(pos, rot, Vector2(s, s))
	var y0 := -24.0  # chassis line above ground
	# trailer
	var tr := Rect2(-260, -170, 340, 132)
	rrect(ci, tr, trailer, 6)
	ci.draw_rect(Rect2(-260, -48, 340, 10), trailer.darkened(0.25))
	for i in range(1, 6):
		ci.draw_line(Vector2(-260 + i * 56, -164), Vector2(-260 + i * 56, -54), trailer.darkened(0.08), 2)
	if logo != "":
		text(ci, Vector2(-90, -106), logo, 40, cab.darkened(0.2), true)
	# landing gear + chassis
	ci.draw_rect(Rect2(-40, -38, 8, 22), Color("444a52"))
	ci.draw_rect(Rect2(60, y0 - 16, 200, 14), Color("2a2e34"))
	# sleeper + cab
	var cab_pts := PackedVector2Array([Vector2(96, y0 - 16), Vector2(96, -150), Vector2(170, -150),
			Vector2(176, -118), Vector2(236, -112), Vector2(252, -60), Vector2(258, y0 - 16)])
	ci.draw_colored_polygon(cab_pts, cab)
	ci.draw_polyline(cab_pts + PackedVector2Array([cab_pts[0]]), cab.darkened(0.35), 3)
	# window, door line, grille, bumper, light, stack
	ci.draw_colored_polygon(PackedVector2Array([Vector2(182, -110), Vector2(230, -105), Vector2(242, -72), Vector2(182, -72)]), Color("9fd3ff"))
	ci.draw_line(Vector2(176, -110), Vector2(176, y0 - 18), cab.darkened(0.3), 2)
	ci.draw_rect(Rect2(246, -70, 12, 40), Color("c9ced6"))
	ci.draw_rect(Rect2(240, y0 - 18, 26, 12), Color("d8dde4"))
	ci.draw_circle(Vector2(254, -40), 5, Color("fff3b0"))
	ci.draw_rect(Rect2(160, -190, 9, 76), Color("c9ced6"))
	ci.draw_rect(Rect2(110, -60, 40, 22), Color("b9bfc8"))  # fuel tank
	# wheels
	for x in [-230.0, -190.0, 120.0, 164.0, 222.0]:
		wheel(ci, Vector2(x, -16), 24)
		var a := wheel_turn
		ci.draw_line(Vector2(x, -16) + Vector2(cos(a), sin(a)) * 6, Vector2(x, -16) + Vector2(cos(a), sin(a)) * 13, Color("16181c"), 3)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Semi truck from above, facing up. `pos` = centre. About 76 x 250 units.
static func truck_top(ci: CanvasItem, pos: Vector2, s: float, cab: Color, trailer := Color("e9e6de")) -> void:
	ci.draw_set_transform(pos, 0.0, Vector2(s, s))
	ci.draw_rect(Rect2(-38, -42, 76, 170), Color(0, 0, 0, 0.3))  # shadow
	rrect(ci, Rect2(-36, -46, 72, 168), trailer, 6)
	for i in range(1, 6):
		ci.draw_line(Vector2(-30, -46 + i * 28), Vector2(30, -46 + i * 28), trailer.darkened(0.1), 2)
	ci.draw_rect(Rect2(-8, -60, 16, 16), Color("2a2e34"))
	rrect(ci, Rect2(-32, -124, 64, 66), cab, 12)
	ci.draw_rect(Rect2(-24, -116, 48, 18), Color("9fd3ff"))
	ci.draw_rect(Rect2(-44, -108, 10, 6), Color("d8dde4"))
	ci.draw_rect(Rect2(34, -108, 10, 6), Color("d8dde4"))
	ci.draw_circle(Vector2(-22, -124), 4, Color("fff3b0"))
	ci.draw_circle(Vector2(22, -124), 4, Color("fff3b0"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Car from above, facing up. About 64 x 112.
static func car_top(ci: CanvasItem, pos: Vector2, color: Color, police := false) -> void:
	ci.draw_rect(Rect2(pos + Vector2(-30, -50), Vector2(64, 112)), Color(0, 0, 0, 0.25))
	rrect(ci, Rect2(pos + Vector2(-32, -56), Vector2(64, 112)), color, 16)
	rrect(ci, Rect2(pos + Vector2(-24, -30), Vector2(48, 22)), Color("1e2a38"), 6)
	rrect(ci, Rect2(pos + Vector2(-24, 24), Vector2(48, 18)), Color("1e2a38"), 6)
	rrect(ci, Rect2(pos + Vector2(-24, -6), Vector2(48, 28)), color.lightened(0.12), 6)
	if police:
		ci.draw_rect(Rect2(pos + Vector2(-20, 2), Vector2(20, 10)), Color("ff3b3b"))
		ci.draw_rect(Rect2(pos + Vector2(0, 2), Vector2(20, 10)), Color("3b7bff"))


## Red-white-blue Interstate shield with a number.
static func shield(ci: CanvasItem, center: Vector2, w: float, number: String) -> void:
	var h := w * 1.05
	var pts := PackedVector2Array()
	var top := center.y - h / 2.0
	var left := center.x - w / 2.0
	var right := left + w
	pts.append(Vector2(left, top + h * 0.08))
	pts.append(Vector2(center.x - w * 0.25, top))
	pts.append(Vector2(center.x, top + h * 0.08))
	pts.append(Vector2(center.x + w * 0.25, top))
	pts.append(Vector2(right, top + h * 0.08))
	pts.append(Vector2(right, top + h * 0.5))
	for i in range(1, 11):  # quadratic curve down to the point
		var a := float(i) / 10.0
		var p0 := Vector2(right, top + h * 0.5)
		var c := Vector2(right, top + h * 0.85)
		var p1 := Vector2(center.x, top + h)
		pts.append(p0.lerp(c, a).lerp(c.lerp(p1, a), a))
	for i in range(1, 11):
		var a := float(i) / 10.0
		var p0 := Vector2(center.x, top + h)
		var c := Vector2(left, top + h * 0.85)
		var p1 := Vector2(left, top + h * 0.5)
		pts.append(p0.lerp(c, a).lerp(c.lerp(p1, a), a))
	ci.draw_colored_polygon(pts, Color.WHITE)
	var inner := PackedVector2Array()
	for p in pts:
		inner.append(center + (p - center) * 0.88)
	ci.draw_colored_polygon(inner, Style.BLUE)
	# red band across the top of the inner shield
	var band := PackedVector2Array()
	var cut := top + h * 0.3
	for p in inner:
		band.append(Vector2(p.x, minf(p.y, cut)))
	ci.draw_colored_polygon(band, Color("c8243c"))
	text(ci, Vector2(center.x, cut - h * 0.11), "INTERSTATE", int(w * 0.1), Color.WHITE)
	text(ci, Vector2(center.x, center.y + h * 0.12), number, int(w * (0.42 if number.length() <= 2 else 0.32)), Color.WHITE)


## Green highway sign with white border and text lines.
static func green_sign(ci: CanvasItem, rect: Rect2, lines: Array, size := 34) -> void:
	rrect(ci, rect.grow(4), Color.WHITE, 16)
	rrect(ci, rect, Style.SIGN, 12)
	var lh := size * 1.25
	var y := rect.get_center().y - lh * (lines.size() - 1) / 2.0
	for line in lines:
		text(ci, Vector2(rect.get_center().x, y), str(line), size, Color.WHITE)
		y += lh


## Night-highway background: dark gradient with faint road lines.
static func background(ci: CanvasItem, size: Vector2) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, size), Style.BG)
	var bands := 12
	for i in bands:
		var t := float(i) / bands
		ci.draw_rect(Rect2(0, size.y * t, size.x, size.y / bands + 1), Style.BG.lerp(Style.BG2, t))
