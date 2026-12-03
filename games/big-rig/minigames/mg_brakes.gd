extends "res://minigames/base.gd"

## Brake Check: rolling down a mountain grade. Hold to brake, keep the speed
## in the green zone. Holding too long overheats the brakes (brake fade);
## too fast and you end up on the runaway truck ramp.

const ZONE_LO := 40.0
const ZONE_HI := 55.0
const RUNAWAY := 70.0
const POINTS_PER_SEC := 40.0

var _speed := 38.0
var _temp := 0.0
var _fade := false
var _braking := false
var _hold := 0.0
var _grade := 6.0
var _phase_a := 0.0
var _phase_b := 0.0
var _t := 0.0
var _dist := 0.0
var _earned := 0.0
var _ramp := 0.0
var _wheel := 0.0


func _build() -> void:
	duration = 25.0
	_phase_a = rng.randf_range(0.0, TAU)
	_phase_b = rng.randf_range(0.0, TAU)
	_grade = _grade_at(0.0)


func _grade_at(t: float) -> float:
	return clampf(5.5 + 2.6 * sin(t * 0.42 + _phase_a) + 1.2 * sin(t * 1.25 + _phase_b), 2.0, 9.0)


func _input_game(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_braking = event.pressed


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SPACE:
		_braking = event.pressed and running


func _tick(delta: float) -> void:
	_t += delta
	_grade = _grade_at(_t)
	if _ramp > 0.0:
		_ramp -= delta
		_speed = lerpf(_speed, 30.0, delta * 3.0)
		_dist += _speed * delta * 6.0
		return
	var accel := _grade * 0.6
	if _braking:
		_hold += delta
		accel -= 10.0 * (0.3 if _fade else 1.0)
		_temp += (0.30 + _speed / 400.0) * delta
	else:
		_hold = 0.0
		_temp -= 0.2 * delta
	_temp = clampf(_temp, 0.0, 1.0)
	if _temp >= 1.0 and not _fade:
		_fade = true
		float_text("BRAKE FADE!", Vector2(size.x / 2, HUD_H + 380), Style.RED)
	if _fade and _temp < 0.55:
		_fade = false
	_speed = maxf(0.0, _speed + accel * delta)
	_dist += _speed * delta * 6.0
	_wheel += _speed * delta * 0.2
	if _speed >= ZONE_LO and _speed <= ZONE_HI:
		_earned += POINTS_PER_SEC * delta
		if _earned >= 40.0:
			_earned -= 40.0
			add_points(40, Vector2(size.x / 2, HUD_H + 380))
	if _speed >= RUNAWAY:
		add_points(-200, Vector2(size.x / 2, HUD_H + 380), "RUNAWAY")
		_ramp = 1.4
		_temp = 0.45
		_fade = false
		_braking = false


func _on_end() -> void:
	_braking = false


func _draw_game() -> void:
	var w := size.x
	var h := size.y
	# sky and mountains (parallax)
	for i in 10:
		var t := float(i) / 10.0
		draw_rect(Rect2(0, HUD_H + (h - HUD_H) * 0.55 * t, w, (h - HUD_H) * 0.06 + 1), Color("1b2640").lerp(Color("c06a4a"), t * 0.8))
	_mountains(Color("2a2f4a"), 0.15, 260.0, 0.0)
	_mountains(Color("22283a"), 0.35, 180.0, 1.7)
	# road on the slope
	var ang := deg_to_rad(_grade * 2.2)
	var d := Vector2(cos(ang), sin(ang))
	var p0 := Vector2(w * 0.5, h * 0.68)
	var a := p0 - d * 900.0
	var b := p0 + d * 900.0
	draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, 900), a + Vector2(0, 900)]), Color("3b3324"))
	draw_colored_polygon(PackedVector2Array([a, b, b + Vector2(0, 46), a + Vector2(0, 46)]), Style.ASPHALT)
	var off := fmod(_dist, 140.0)
	for k in range(-8, 9):
		var c := p0 + d * (k * 140.0 - off) + Vector2(0, 22)
		draw_line(c, c + d * 60.0, Style.LINE, 5)
	# guard-rail posts
	for k in range(-5, 6):
		var c := p0 + d * (k * 220.0 - fmod(_dist, 220.0)) - Vector2(0, 6)
		draw_line(c, c - Vector2(0, 34), Color("cfd4da"), 6)
	# runaway ramp sign
	if _ramp > 0.0:
		Draw.rrect_border(self, Rect2(w / 2 - 210, HUD_H + 380, 420, 110), Color("f2c14e"), Style.INK, 6, 10)
		Draw.text(self, Vector2(w / 2, HUD_H + 415), "RUNAWAY TRUCK", 34, Style.INK)
		Draw.text(self, Vector2(w / 2, HUD_H + 458), "RAMP", 34, Style.INK)
	Draw.truck_side(self, p0 + Vector2(0, 2), 0.62, truck_color, Color("e9e6de"), "", _wheel, ang)
	# hot brakes glow
	if _temp > 0.6:
		var glow := (_temp - 0.6) / 0.4
		for x in [-230.0, -190.0, 120.0, 164.0, 222.0]:
			var wp := p0 + (Vector2(x, -16) * 0.62).rotated(ang)
			draw_circle(wp, 12 + glow * 6, Color(1, 0.35, 0.1, 0.6 * glow))
	_speedometer(Vector2(w * 0.5, HUD_H + 185), 140.0)
	_thermo(Rect2(w - 150, HUD_H + 40, 70, 260))
	# grade sign
	Draw.rrect_border(self, Rect2(40, HUD_H + 40, 150, 120), Color("f2c14e"), Style.INK, 5, 10)
	Draw.text(self, Vector2(115, HUD_H + 78), "GRADE", 24, Style.INK)
	Draw.text(self, Vector2(115, HUD_H + 122), "%d%%" % roundi(_grade), 44, Style.INK)
	# brake pedal hint
	var pr := Rect2(w / 2 - 170, h - 170, 340, 120)
	Draw.rrect(self, pr, Color("b8262c") if _braking else Color(1, 1, 1, 0.1), 24)
	Draw.text(self, pr.get_center(), "HOLD TO BRAKE" if not _braking else "BRAKING", 38, Style.WHITE)
	if _hold > 1.6 and not _fade:
		Draw.text_outlined(self, Vector2(w / 2, h - 215), "Short presses - brakes are heating!", 30, Style.AMBER)


func _mountains(col: Color, parallax: float, height: float, seed_off: float) -> void:
	var w := size.x
	var base := size.y * 0.62
	var pts := PackedVector2Array([Vector2(0, size.y)])
	var shift := _dist * parallax
	for i in 25:
		var x := i * w / 24.0
		var u := (x + shift) / 140.0 + seed_off
		var y := base - height * (0.55 + 0.3 * sin(u) + 0.15 * sin(u * 2.7 + 1.0))
		pts.append(Vector2(x, y))
	pts.append(Vector2(w, size.y))
	draw_colored_polygon(pts, col)


func _speedometer(c: Vector2, r: float) -> void:
	draw_circle(c, r + 10, Color("0b0d11"))
	draw_circle(c, r, Color("1c2028"))
	var a0 := PI * 0.8
	var a1 := PI * 2.2
	var vmax := 80.0
	var ang := func(v: float) -> float: return lerpf(a0, a1, v / vmax)
	draw_arc(c, r - 18, ang.call(ZONE_LO), ang.call(ZONE_HI), 24, Style.GOOD, 16)
	draw_arc(c, r - 18, ang.call(ZONE_HI), ang.call(65.0), 12, Style.AMBER, 16)
	draw_arc(c, r - 18, ang.call(65.0), a1, 12, Style.RED, 16)
	for v in range(0, 81, 10):
		var a: float = ang.call(float(v))
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (r - 34), c + dir * (r - 4), Style.WHITE, 3)
		Draw.text(self, c + dir * (r - 56), str(v), 20, Style.MUTED)
	var na: float = ang.call(clampf(_speed, 0.0, vmax))
	draw_line(c, c + Vector2(cos(na), sin(na)) * (r - 20), Style.RED, 6)
	draw_circle(c, 12, Style.WHITE)
	Draw.text(self, c + Vector2(0, 52), "%d" % roundi(_speed), 46, Style.WHITE)
	Draw.text(self, c + Vector2(0, 88), "MPH", 20, Style.MUTED)


func _thermo(r: Rect2) -> void:
	Draw.rrect(self, r.grow(6), Color("0b0d11"), 20)
	Draw.rrect(self, r, Color("1c2028"), 16)
	var fill := r.size.y * _temp
	var col := Style.GOOD.lerp(Style.AMBER, clampf(_temp * 1.6, 0.0, 1.0)).lerp(Style.RED, clampf((_temp - 0.6) * 2.5, 0.0, 1.0))
	if _fade and int(Time.get_ticks_msec() / 150) % 2 == 0:
		col = Color.WHITE
	Draw.rrect(self, Rect2(r.position.x, r.end.y - fill, r.size.x, fill), col, 16)
	Draw.text(self, Vector2(r.get_center().x, r.end.y + 30), "BRAKES", 20, Style.MUTED)
	if _fade:
		Draw.text_outlined(self, Vector2(r.get_center().x - 20, r.position.y - 20), "FADE!", 30, Style.RED)
