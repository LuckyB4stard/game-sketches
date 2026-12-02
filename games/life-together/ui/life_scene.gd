class_name LifeScene
extends Control

## A little picture of the couple's life: sky (the sun sets as they age),
## hills, their home, the two of them, kids and a pet. Drawn with shapes.

var period := 1
var home := ""        # card id of the home, "" = renting
var kids := 0
var grown := 0
var pet := ""
var closeness := 5
var trip := false     # a trip this period: a suitcase next to them

const SKY_TOP := [Color("9fd6f2"), Color("8cc9ef"), Color("7fbfea"), Color("94c3e6"), Color("e9b98f"), Color("e79a7c"), Color("c57a8f"), Color("6d5f9e")]
const SKY_LOW := [Color("e6f5fb"), Color("dff1fa"), Color("d7eef8"), Color("f3e3c9"), Color("f8dcb0"), Color("f6c39a"), Color("f0a98a"), Color("d99a8c")]


func setup(v: Dictionary) -> void:
	period = clampi(int(v.get("stage", v.get("period", 1))), 1, 8)
	var h = v.get("home")
	home = str(h.get("id")) if h is Dictionary else ""
	kids = int(v.get("kids", 0))
	grown = int(v.get("grownKids", 0))
	var p = v.get("pet")
	pet = str(p.get("id")) if p is Dictionary else ""
	closeness = int(v.get("closeness", 5))
	trip = not (v.get("trips", []) as Array).is_empty()
	queue_redraw()


func _rect(r: Rect2, c: Color, radius := 0.0) -> void:
	if radius <= 0.0:
		draw_rect(r, c)
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(radius))
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var i := period - 1

	# Sky gradient (rounded corners come from the parent panel clipping).
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([SKY_TOP[i], SKY_TOP[i], SKY_LOW[i], SKY_LOW[i]]))

	# Sun travels across the sky over the 8 periods and sinks at the end.
	var t := float(i) / 7.0
	var sun := Vector2(w * (0.5 + 0.42 * t), h * (0.62 - 0.3 * sin(PI * (0.2 + 0.75 * t))))
	var sun_col := Color("ffe08a").lerp(Color("ff9a62"), t)
	draw_circle(sun, h * 0.16, Color(sun_col, 0.25), true, -1.0, true)
	draw_circle(sun, h * 0.11, sun_col, true, -1.0, true)

	# Clouds
	var cloud := Color(1, 1, 1, 0.55)
	for cpos in [Vector2(0.45, 0.16), Vector2(0.66, 0.36)]:
		var cp := Vector2(w * cpos.x, h * cpos.y)
		draw_circle(cp, h * 0.06, cloud, true, -1.0, true)
		draw_circle(cp + Vector2(h * 0.07, -h * 0.03), h * 0.075, cloud, true, -1.0, true)
		draw_circle(cp + Vector2(h * 0.15, 0), h * 0.055, cloud, true, -1.0, true)

	# Hills
	var far := Color("9fcf8f").lerp(Color("8b8f7a"), t * 0.6)
	var near := Color("6fb86a").lerp(Color("6f7d5a"), t * 0.6)
	_hill(Vector2(w * 0.25, h * 1.32), w * 0.75, h * 0.62, far)
	_hill(Vector2(w * 0.85, h * 1.36), w * 0.7, h * 0.6, far)
	var ground_y := h * 0.86
	draw_rect(Rect2(0, ground_y, w, h - ground_y), near)
	_hill(Vector2(w * 0.42, ground_y + h * 0.05), w * 0.7, h * 0.13, near)

	# Home on the right
	_draw_home(Vector2(w * 0.76, ground_y), h)

	# The couple, kids and pet on the left
	var x := w * 0.34
	var base := ground_y + h * 0.04
	_person(Vector2(x, base), h * 0.36, LT.ME)
	_person(Vector2(x + h * 0.2, base), h * 0.34, LT.PARTNER)
	var hx := x + h * 0.1
	var heart_n := 1 + int(closeness >= 5) + int(closeness >= 8)
	if closeness <= 2:
		heart_n = 0
	for k in heart_n:
		_heart(Vector2(hx + (k - (heart_n - 1) / 2.0) * h * 0.12, base - h * (0.47 + 0.05 * (k % 2))), h * 0.05)
	var kx := x + h * 0.42
	for k in kids:
		_person(Vector2(kx, base), h * 0.2, [Color("e64980"), Color("15aabf"), Color("fab005")][k % 3])
		kx += h * 0.14
	if pet != "":
		_pet(Vector2(kx + h * 0.04, base), h * 0.1, pet == "cat")
		kx += h * 0.18
	if trip:
		_rect(Rect2(kx, base - h * 0.14, h * 0.15, h * 0.13), Color("1c7ed6"), h * 0.02)
		_rect(Rect2(kx + h * 0.045, base - h * 0.17, h * 0.06, h * 0.04), Color("1c7ed6"), h * 0.01)


func _hill(center: Vector2, rx: float, ry: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for k in 33:
		var a := PI + PI * k / 32.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, c)


func _person(feet: Vector2, tall: float, c: Color) -> void:
	var head_r := tall * 0.17
	_rect(Rect2(feet.x - tall * 0.2, feet.y - tall * 0.62, tall * 0.4, tall * 0.62), c, tall * 0.18)
	draw_circle(feet + Vector2(0, -tall * 0.62 - head_r * 0.95), head_r, Color("f2c9a5"), true, -1.0, true)


func _heart(c: Vector2, r: float) -> void:
	var col := LT.CLOSE
	draw_circle(c + Vector2(-r * 0.5, 0), r * 0.55, col, true, -1.0, true)
	draw_circle(c + Vector2(r * 0.5, 0), r * 0.55, col, true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.02, r * 0.15), c + Vector2(r * 1.02, r * 0.15), c + Vector2(0, r * 1.25)]), col)


func _pet(feet: Vector2, s: float, cat: bool) -> void:
	var col := Color("6b4f3a") if not cat else Color("8a8a8a")
	_rect(Rect2(feet.x - s * 0.8, feet.y - s * 0.9, s * 1.6, s * 0.7), col, s * 0.3)
	draw_circle(feet + Vector2(s * 0.85, -s * 1.05), s * 0.42, col, true, -1.0, true)
	if cat:
		draw_colored_polygon(PackedVector2Array([feet + Vector2(s * 0.55, -s * 1.3), feet + Vector2(s * 0.7, -s * 1.7), feet + Vector2(s * 0.85, -s * 1.38)]), col)
		draw_colored_polygon(PackedVector2Array([feet + Vector2(s * 0.95, -s * 1.38), feet + Vector2(s * 1.1, -s * 1.7), feet + Vector2(s * 1.2, -s * 1.3)]), col)
	else:
		_rect(Rect2(feet.x + s * 0.95, feet.y - s * 1.25, s * 0.3, s * 0.55), col.darkened(0.2), s * 0.12)
	for lx in [-0.6, -0.2, 0.3, 0.6]:
		draw_rect(Rect2(feet.x + s * lx - s * 0.1, feet.y - s * 0.3, s * 0.2, s * 0.3), col)


func _draw_home(ground: Vector2, h: float) -> void:
	var wall := Color("f4e3c8")
	var roof := Color("d9622b")
	var win := Color("ffe8a3") if period >= 7 else Color("bfe0f2")
	match home:
		"":
			# Renting: a block of flats
			var r := Rect2(ground.x - h * 0.3, ground.y - h * 0.62, h * 0.6, h * 0.62)
			_rect(r, Color("c9c2d6"), h * 0.02)
			for row in 4:
				for col in 3:
					_rect(Rect2(r.position.x + h * (0.07 + col * 0.18), r.position.y + h * (0.06 + row * 0.14), h * 0.1, h * 0.08), win, h * 0.01)
		"flat", "apartment":
			var tall := 0.55 if home == "flat" else 0.7
			var r := Rect2(ground.x - h * 0.26, ground.y - h * tall, h * 0.52, h * tall)
			_rect(r, Color("f0c9a8") if home == "flat" else Color("b8c7e8"), h * 0.03)
			var rows := 3 if home == "flat" else 4
			for row in rows:
				for col in 2:
					_rect(Rect2(r.position.x + h * (0.08 + col * 0.22), r.position.y + h * (0.07 + row * 0.15), h * 0.14, h * 0.09), win, h * 0.015)
		"villa":
			_house(ground, h * 1.15, wall, roof, win, true)
		"cottage":
			_house(ground, h * 0.85, Color("e9d3a8"), Color("8a5a3c"), win, false)
		_:
			_house(ground, h, wall, roof, win, false)


func _house(ground: Vector2, h: float, wall: Color, roof: Color, win: Color, wide: bool) -> void:
	var hw := h * (0.36 if wide else 0.26)
	var body := Rect2(ground.x - hw, ground.y - h * 0.36, hw * 2, h * 0.36)
	_rect(Rect2(ground.x + hw * 0.45, ground.y - h * 0.62, h * 0.07, h * 0.18), roof.darkened(0.2))
	draw_colored_polygon(PackedVector2Array([
		Vector2(ground.x - hw - h * 0.05, body.position.y + 1),
		Vector2(ground.x, ground.y - h * 0.66),
		Vector2(ground.x + hw + h * 0.05, body.position.y + 1)]), roof)
	_rect(body, wall)
	_rect(Rect2(ground.x - h * 0.05, ground.y - h * 0.19, h * 0.1, h * 0.19), roof.darkened(0.1), h * 0.02)
	_rect(Rect2(ground.x - hw + h * 0.06, ground.y - h * 0.28, h * 0.1, h * 0.09), win, h * 0.01)
	_rect(Rect2(ground.x + hw - h * 0.16, ground.y - h * 0.28, h * 0.1, h * 0.09), win, h * 0.01)
	if wide:
		# a tree in the garden
		var tx := ground.x + hw + h * 0.16
		_rect(Rect2(tx - h * 0.02, ground.y - h * 0.2, h * 0.04, h * 0.2), Color("7a5236"))
		draw_circle(Vector2(tx, ground.y - h * 0.26), h * 0.11, Color("4f9e4a"), true, -1.0, true)
