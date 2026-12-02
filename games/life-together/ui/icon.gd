class_name LtIcon
extends Control

## A small icon drawn with shapes (the default font has no symbols).
## kind: coin, energy, heart, shield, clock, star, career, learning, hobby,
## travel, home, family, trip, together, child, check, person, book, pet.

var kind := "coin":
	set(v):
		kind = v
		queue_redraw()
var color := Color.WHITE:
	set(v):
		color = v
		queue_redraw()
var hollow := false:  ## draw as an empty slot (pips)
	set(v):
		hollow = v
		queue_redraw()

var _s := 1.0
var _o := Vector2.ZERO


static func make(k: String, c: Color, px := 36.0) -> LtIcon:
	var i := LtIcon.new()
	i.kind = k
	i.color = c
	i.custom_minimum_size = Vector2(px, px)
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


func _p(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


func _poly(pts: Array, c: Color) -> void:
	var arr := PackedVector2Array()
	for q in pts:
		arr.append(_p(q[0], q[1]))
	draw_colored_polygon(arr, c)


func _box(x0: float, y0: float, x1: float, y1: float, c: Color, radius := 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(radius * _s))
	sb.anti_aliasing = true
	draw_style_box(sb, Rect2(_p(x0, y0), Vector2(x1 - x0, y1 - y0) * _s))


func _circle(x: float, y: float, r: float, c: Color) -> void:
	draw_circle(_p(x, y), r * _s, c, true, -1.0, true)


func _ring(x: float, y: float, r: float, w: float, c: Color) -> void:
	draw_arc(_p(x, y), r * _s, 0, TAU, 40, c, w * _s, true)


func _line(x0: float, y0: float, x1: float, y1: float, w: float, c: Color) -> void:
	draw_line(_p(x0, y0), _p(x1, y1), c, w * _s, true)


func _draw() -> void:
	_s = minf(size.x, size.y)
	_o = (size - Vector2(_s, _s)) / 2.0
	var c := color
	if hollow:
		c = Color(color, 0.22)
	var light := c.lightened(0.45)
	var dark := c.darkened(0.25)
	match kind:
		"coin":
			_circle(0.5, 0.5, 0.46, c)
			_ring(0.5, 0.5, 0.33, 0.07, dark if not hollow else c)
			_box(0.44, 0.3, 0.56, 0.7, dark if not hollow else c, 0.04)
		"energy":
			_poly([[0.62, 0.02], [0.14, 0.58], [0.46, 0.58], [0.36, 0.98], [0.86, 0.40], [0.54, 0.40]], c)
		"heart":
			_circle(0.3, 0.36, 0.23, c)
			_circle(0.7, 0.36, 0.23, c)
			_poly([[0.08, 0.43], [0.92, 0.43], [0.5, 0.92]], c)
		"shield":
			_poly([[0.5, 0.03], [0.92, 0.17], [0.86, 0.56], [0.5, 0.97], [0.14, 0.56], [0.08, 0.17]], c)
			if not hollow:
				_poly([[0.5, 0.16], [0.78, 0.26], [0.74, 0.54], [0.5, 0.82]], light)
		"clock":
			if hollow:
				_circle(0.5, 0.5, 0.46, c)
			else:
				_ring(0.5, 0.5, 0.39, 0.14, c)
				_line(0.5, 0.52, 0.5, 0.26, 0.1, c)
				_line(0.5, 0.52, 0.68, 0.6, 0.1, c)
		"star":
			var pts := []
			for i in 10:
				var a := -PI / 2 + i * PI / 5
				var r := 0.48 if i % 2 == 0 else 0.2
				pts.append([0.5 + cos(a) * r, 0.54 + sin(a) * r])
			_poly(pts, c)
		"career":
			_box(0.32, 0.12, 0.68, 0.34, c, 0.08)
			_box(0.4, 0.2, 0.6, 0.34, Color.TRANSPARENT if hollow else Color.WHITE, 0.02)
			_box(0.06, 0.28, 0.94, 0.88, c, 0.1)
			_box(0.06, 0.5, 0.94, 0.55, dark)
			_box(0.44, 0.44, 0.56, 0.6, light, 0.02)
		"learning":
			_poly([[0.5, 0.12], [0.98, 0.36], [0.5, 0.6], [0.02, 0.36]], c)
			_poly([[0.22, 0.46], [0.5, 0.6], [0.78, 0.46], [0.78, 0.74], [0.5, 0.86], [0.22, 0.74]], dark)
			_line(0.86, 0.4, 0.86, 0.74, 0.05, c)
			_circle(0.86, 0.78, 0.06, c)
		"hobby":
			_circle(0.3, 0.76, 0.18, c)
			_box(0.4, 0.12, 0.49, 0.76, c)
			_poly([[0.4, 0.12], [0.86, 0.24], [0.86, 0.46], [0.49, 0.34]], c)
			_circle(0.74, 0.66, 0.14, c)
			_box(0.79, 0.3, 0.86, 0.66, c)
		"travel":
			_circle(0.74, 0.24, 0.13, light)
			_poly([[0.02, 0.9], [0.38, 0.26], [0.74, 0.9]], c)
			_poly([[0.38, 0.9], [0.66, 0.46], [0.98, 0.9]], dark)
			_poly([[0.3, 0.4], [0.38, 0.26], [0.46, 0.4], [0.38, 0.46]], Color.WHITE if not hollow else c)
		"home":
			_poly([[0.02, 0.5], [0.5, 0.06], [0.98, 0.5]], c)
			_box(0.16, 0.44, 0.84, 0.94, c)
			_box(0.42, 0.62, 0.6, 0.94, light, 0.04)
			_box(0.66, 0.14, 0.78, 0.34, c)
		"family":
			_circle(0.32, 0.26, 0.15, c)
			_box(0.1, 0.46, 0.54, 0.96, c, 0.18)
			_circle(0.7, 0.4, 0.12, dark)
			_box(0.52, 0.58, 0.88, 0.96, dark, 0.15)
		"trip":
			_box(0.34, 0.08, 0.66, 0.26, c, 0.08)
			_box(0.42, 0.15, 0.58, 0.26, Color.TRANSPARENT if hollow else Color.WHITE)
			_box(0.08, 0.22, 0.92, 0.9, c, 0.12)
			_box(0.26, 0.22, 0.34, 0.9, light)
			_box(0.66, 0.22, 0.74, 0.9, light)
		"together":
			_ring(0.36, 0.5, 0.27, 0.11, c)
			_ring(0.64, 0.5, 0.27, 0.11, dark)
		"child":
			_circle(0.5, 0.3, 0.2, c)
			_box(0.24, 0.52, 0.76, 0.96, c, 0.2)
		"person":
			_circle(0.5, 0.28, 0.22, c)
			_box(0.12, 0.56, 0.88, 1.0, c, 0.3)
		"pet":
			_circle(0.5, 0.66, 0.24, c)
			_circle(0.2, 0.4, 0.11, c)
			_circle(0.4, 0.22, 0.11, c)
			_circle(0.6, 0.22, 0.11, c)
			_circle(0.8, 0.4, 0.11, c)
		"check":
			draw_polyline(PackedVector2Array([_p(0.14, 0.52), _p(0.4, 0.78), _p(0.88, 0.24)]), c, 0.14 * _s, true)
		"book":
			_poly([[0.04, 0.2], [0.48, 0.28], [0.48, 0.92], [0.04, 0.84]], c)
			_poly([[0.52, 0.28], [0.96, 0.2], [0.96, 0.84], [0.52, 0.92]], dark)
		"cross":
			_line(0.2, 0.2, 0.8, 0.8, 0.14, c)
			_line(0.8, 0.2, 0.2, 0.8, 0.14, c)
		_:
			_circle(0.5, 0.5, 0.4, c)
