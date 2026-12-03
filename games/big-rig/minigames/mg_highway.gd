extends "res://minigames/base.gd"

## Hammer Lane: top-down three-lane highway. Tap the left or right half of
## the screen to change lanes. Coffee and fuel score, cars and cones cost.

const CAR_COLORS := [Color("d63a3a"), Color("2f6fd6"), Color("e8e8e8"), Color("e0a22a"), Color("3a9e5c"), Color("8a4fd6"), Color("6b7280")]

var _lane := 1
var _truck_x := 0.0
var _speed := 520.0
var _scroll := 0.0
var _next_row := 300.0
var _objects: Array = []  # {lane, y, kind, color}
var _hurt := 0.0
var _survive := 0.0
var _elapsed := 0.0


func _build() -> void:
	duration = 30.0


func _start() -> void:
	_truck_x = _lane_x(_lane)


func _road() -> Rect2:
	var rw := minf(size.x - 100, 540)
	return Rect2((size.x - rw) / 2.0, HUD_H, rw, size.y - HUD_H)


func _lane_x(l: int) -> float:
	var r := _road()
	return r.position.x + r.size.x / 6.0 * (1 + 2 * l)


func _truck_y() -> float:
	return size.y - 260


func _input_game(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_lane = clampi(_lane + (-1 if event.position.x < size.x / 2 else 1), 0, 2)


func _unhandled_key_input(event: InputEvent) -> void:
	if running and event.is_pressed() and not event.is_echo():
		if event.is_action("ui_left"):
			_lane = maxi(0, _lane - 1)
		elif event.is_action("ui_right"):
			_lane = mini(2, _lane + 1)


func _tick(delta: float) -> void:
	_elapsed += delta
	var target := lerpf(520.0, 980.0, clampf(_elapsed / 30.0, 0.0, 1.0))
	_speed = lerpf(_speed, target if _hurt <= 0.6 else target * 0.5, delta * 2.0)
	_hurt = maxf(0.0, _hurt - delta)
	_scroll += _speed * delta
	_truck_x = lerpf(_truck_x, _lane_x(_lane), minf(1.0, delta * 14.0))
	_survive += delta * 10.0
	if _survive >= 10.0:
		_survive -= 10.0
		score += 10  # +10 per second on the road
	# spawn rows by distance so every phone gets the same road
	while _scroll >= _next_row:
		_spawn_row()
		_next_row += lerpf(620.0, 480.0, clampf(_elapsed / 30.0, 0.0, 1.0)) + rng.randf_range(0.0, 160.0)
	var ty := _truck_y()
	var truck := Rect2(_truck_x - 32, ty - 112, 64, 220)
	for o in _objects:
		var rel := 0.7  # everything moves together, so rows never pile up
		o["y"] += _speed * rel * delta
		if o.get("hit", false):
			continue
		var orect := _obj_rect(o)
		if orect.intersects(truck):
			o["hit"] = true
			match o["kind"]:
				"coffee":
					add_points(40, Vector2(_truck_x, ty - 160))
				"fuel":
					add_points(80, Vector2(_truck_x, ty - 160), "FUEL")
				_:
					if _hurt <= 0.0:
						add_points(-100, Vector2(_truck_x, ty - 160), "CRASH")
						_hurt = 1.3
	_objects = _objects.filter(func(o: Dictionary) -> bool: return o["y"] < size.y + 200 and not (o.get("hit", false) and o["kind"] in ["coffee", "fuel"]))


func _spawn_row() -> void:
	var lanes := [0, 1, 2]
	for i in range(2, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = tmp
	var blocked := 1 if rng.randf() < 0.6 else 2
	var y := HUD_H - 160.0
	for i in blocked:
		var kind := "car" if rng.randf() < 0.75 else "cone"
		var police := kind == "car" and rng.randf() < 0.12
		_objects.append({"lane": lanes[i], "y": y - rng.randf_range(0, 60), "kind": kind,
				"color": CAR_COLORS[rng.randi_range(0, CAR_COLORS.size() - 1)], "police": police})
	if rng.randf() < 0.7:
		var kind := "fuel" if rng.randf() < 0.2 else "coffee"
		_objects.append({"lane": lanes[blocked], "y": y - 40, "kind": kind, "color": Color.WHITE})


func _obj_rect(o: Dictionary) -> Rect2:
	var x := _lane_x(o["lane"])
	match o["kind"]:
		"car":
			return Rect2(x - 28, o["y"] - 52, 56, 104)
		"cone":
			return Rect2(x - 24, o["y"] - 24, 48, 48)
		_:
			return Rect2(x - 30, o["y"] - 30, 60, 60)


func _draw_game() -> void:
	var r := _road()
	draw_rect(Rect2(0, HUD_H, size.x, size.y), Color("1f3324"))
	# roadside posts scrolling
	for i in 8:
		var y := fmod(_scroll * 1.0 + i * 220.0, size.y + 220) - 110
		draw_rect(Rect2(r.position.x - 34, y, 10, 40), Color("cfd4da"))
		draw_rect(Rect2(r.end.x + 24, y + 100, 10, 40), Color("cfd4da"))
	draw_rect(r, Style.ASPHALT)
	draw_rect(Rect2(r.position.x + 6, r.position.y, 6, r.size.y), Style.LINE)
	draw_rect(Rect2(r.end.x - 12, r.position.y, 6, r.size.y), Color.WHITE)
	for l in [1, 2]:
		var x := r.position.x + r.size.x / 3.0 * float(l)
		var off := fmod(_scroll, 110.0)
		var y := HUD_H - 110.0 + off
		while y < size.y:
			draw_rect(Rect2(x - 4, y, 8, 56), Color(1, 1, 1, 0.75))
			y += 110.0
	# lane labels at the top
	Draw.text(self, Vector2(_lane_x(0), HUD_H + 26), "HAMMER LANE", 18, Color(1, 1, 1, 0.3))
	Draw.text(self, Vector2(_lane_x(2), HUD_H + 26), "GRANNY LANE", 18, Color(1, 1, 1, 0.3))
	for o in _objects:
		if o.get("hit", false) and o["kind"] in ["coffee", "fuel"]:
			continue
		var p := Vector2(_lane_x(o["lane"]), o["y"])
		match o["kind"]:
			"car":
				Draw.car_top(self, p, o["color"], o["police"])
			"cone":
				draw_colored_polygon(PackedVector2Array([p + Vector2(-24, 22), p + Vector2(0, -26), p + Vector2(24, 22)]), Color("ff7a1a"))
				draw_rect(Rect2(p + Vector2(-14, -2), Vector2(28, 8)), Color.WHITE)
				draw_rect(Rect2(p + Vector2(-28, 20), Vector2(56, 8)), Color("ff7a1a"))
			"coffee":
				draw_circle(p, 32, Color(1, 1, 1, 0.12))
				draw_colored_polygon(PackedVector2Array([p + Vector2(-18, -18), p + Vector2(18, -18), p + Vector2(13, 22), p + Vector2(-13, 22)]), Color.WHITE)
				draw_rect(Rect2(p + Vector2(-20, -24), Vector2(40, 8)), Color("6b3e1f"))
				draw_rect(Rect2(p + Vector2(-15, -4), Vector2(30, 10)), Color("c0392b"))
				var wob := sin(Time.get_ticks_msec() / 150.0) * 4.0
				draw_line(p + Vector2(-6, -30), p + Vector2(-6 + wob, -44), Color(1, 1, 1, 0.6), 3)
				draw_line(p + Vector2(6, -30), p + Vector2(6 - wob, -46), Color(1, 1, 1, 0.6), 3)
			"fuel":
				draw_circle(p, 34, Color(1, 0.8, 0.2, 0.18))
				Draw.rrect(self, Rect2(p - Vector2(22, 26), Vector2(44, 54)), Color("d62828"), 8)
				draw_rect(Rect2(p + Vector2(6, -34), Vector2(12, 10)), Color("333333"))
				Draw.text(self, p + Vector2(0, 2), "D", 30, Color.WHITE)
	var blink := _hurt > 0.0 and int(_hurt * 12.0) % 2 == 0
	if not blink:
		Draw.truck_top(self, Vector2(_truck_x, _truck_y()), 0.92, truck_color)
	Draw.text(self, Vector2(size.x / 2, size.y - 40), "TAP LEFT  |  TAP RIGHT", 22, Color(1, 1, 1, 0.35))
	Draw.text_left(self, Vector2(16, size.y - 110), "%d MPH" % int(55.0 + (_speed - 520.0) / 460.0 * 25.0), 26, Color(1, 1, 1, 0.55))
