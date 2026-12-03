extends "res://minigames/base.gd"

## Clock Out: the logbook clock runs; tap PARK IT as close to the legal limit
## as you can. Four hours-of-service rules, four tries. Over the limit = ticket.

const RULES := [
	{"title": "11-HOUR DRIVING LIMIT", "text": "After 10 hours off duty, you may drive 11 hours.", "limit": 11.0, "max": 14.0},
	{"title": "30-MINUTE BREAK", "text": "Take a 30-minute break after 8 hours of driving.", "limit": 8.0, "max": 11.0},
	{"title": "14-HOUR WINDOW", "text": "No driving after the 14th hour on duty.", "limit": 14.0, "max": 17.0},
	{"title": "70 HOURS IN 8 DAYS", "text": "No driving after 70 hours on duty in 8 days.", "limit": 70.0, "max": 84.0},
]

var _i := -1
var _state := "ready"  # ready / run / result
var _st := 0.0
var _value := 0.0
var _rate := 1.0
var _wobble := 1.0
var _wphase := 0.0
var _result_text := ""
var _result_col := Style.WHITE
var _results: Array = []  # points per try
var _btn: Button


func _build() -> void:
	duration = 0.0
	var box := bottom_box(150, false, 30, 50)
	_btn = Style.button("PARK IT!", _stop, "RedButton", 150)
	_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn.add_theme_font_size_override("font_size", 52)
	box.add_child(_btn)


func _start() -> void:
	_next()


func _next() -> void:
	_i += 1
	if _i >= RULES.size():
		end("OFF DUTY!")
		return
	_state = "ready"
	_st = 0.0
	_value = 0.0
	var r: Dictionary = RULES[_i]
	_rate = float(r["max"]) / rng.randf_range(5.5, 7.5)
	_wobble = rng.randf_range(1.5, 3.2)
	_wphase = rng.randf_range(0.0, TAU)


func _stop() -> void:
	if not running or _state != "run":
		return
	var r: Dictionary = RULES[_i]
	var limit: float = r["limit"]
	var gap := limit - _value
	var pts := 0
	if gap < 0.0:
		pts = -150
		_result_text = "VIOLATION! TICKET"
		_result_col = Style.RED
	else:
		var f := gap / limit
		pts = int(round(300.0 * clampf(1.0 - f * 5.0, 0.0, 1.0) / 5.0)) * 5
		if f < 0.015:
			pts = 300
			_result_text = "PERFECT!"
			_result_col = Style.GOOD
		elif pts >= 200:
			_result_text = "NICE PARKING"
			_result_col = Style.GOOD
		elif pts > 0:
			_result_text = "%s LEFT ON THE CLOCK" % _hm(gap)
			_result_col = Style.AMBER
		else:
			_result_text = "WAY TOO EARLY"
			_result_col = Style.MUTED
	_results.append(pts)
	add_points(pts, Vector2(size.x / 2, _bar_rect().position.y - 60), "" if pts != 0 else "0")
	_state = "result"
	_st = 0.0


func _tick(delta: float) -> void:
	_st += delta
	match _state:
		"ready":
			if _st > 1.6:
				_state = "run"
				_st = 0.0
		"run":
			var r: Dictionary = RULES[_i]
			_value += _rate * delta * (1.0 + 0.3 * sin(_st * _wobble + _wphase))
			if _value >= float(r["max"]):
				_value = r["max"]
				_results.append(-150)
				add_points(-150, Vector2(size.x / 2, _bar_rect().position.y - 60))
				_result_text = "VIOLATION! TICKET"
				_result_col = Style.RED
				_state = "result"
				_st = 0.0
		"result":
			if _st > 1.6:
				_next()
	_btn.disabled = _state != "run"


func _input_game(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_stop()


func _bar_rect() -> Rect2:
	return Rect2(50, size.y * 0.58, size.x - 100, 150)


func _hm(hours: float) -> String:
	var m := int(round(hours * 60.0))
	return "%d:%02d" % [m / 60, m % 60]


func _draw_game() -> void:
	var w := size.x
	if _i < 0 or _i >= RULES.size():
		return
	var r: Dictionary = RULES[_i]
	# try dots
	for k in RULES.size():
		var c := Vector2(w / 2 + (k - 1.5) * 60, HUD_H + 40)
		var col := Color(1, 1, 1, 0.15)
		if k < _results.size():
			col = Style.GOOD if _results[k] > 0 else (Style.RED if _results[k] < 0 else Style.MUTED)
		elif k == _i:
			col = Style.AMBER
		draw_circle(c, 14, col)
	# rule card
	var card := Rect2(40, HUD_H + 80, w - 80, 190)
	Draw.rrect(self, card, Color("fbf6e6"), 20)
	Draw.text(self, Vector2(w / 2, card.position.y + 44), str(r["title"]), 36, Color("8a1f1f"))
	Draw.paragraph(self, Rect2(card.position + Vector2(30, 70), Vector2(card.size.x - 60, 110)), str(r["text"]), 34, Style.INK)
	# ELD display
	var eld := Rect2(60, HUD_H + 300, w - 120, 180)
	Draw.rrect(self, eld.grow(8), Color("0b0d11"), 24)
	Draw.rrect(self, eld, Color("0e1d14"), 18)
	Draw.text(self, eld.position + Vector2(eld.size.x / 2, 34), "ELD  -  HOURS", 24, Color(0.5, 1, 0.6, 0.5))
	var shown := _hm(_value)
	Draw.text(self, eld.get_center() + Vector2(0, 20), shown, 96, Color("7dff9a") if _value <= float(r["limit"]) else Style.RED)
	# logbook bar
	var b := _bar_rect()
	var maxv: float = r["max"]
	Draw.rrect(self, b, Color(1, 1, 1, 0.06), 12)
	var step := 1.0 if maxv <= 20.0 else 10.0
	var v := 0.0
	while v <= maxv + 0.01:
		var x := b.position.x + b.size.x * v / maxv
		draw_line(Vector2(x, b.position.y + 10), Vector2(x, b.end.y - 10), Color(1, 1, 1, 0.12), 2)
		if int(v) % int(step * (2 if maxv <= 20.0 else 1)) == 0:
			Draw.text(self, Vector2(x, b.end.y + 26), str(int(v)), 22, Style.MUTED)
		v += step
	var lx := b.position.x + b.size.x * float(r["limit"]) / maxv
	draw_rect(Rect2(lx, b.position.y, b.end.x - lx, b.size.y), Color(1, 0.2, 0.2, 0.15))
	draw_line(Vector2(lx, b.position.y - 20), Vector2(lx, b.end.y + 4), Style.RED, 5)
	Draw.text(self, Vector2(lx, b.position.y - 40), "LIMIT %dh" % int(r["limit"]), 26, Style.RED)
	var px := b.position.x + b.size.x * clampf(_value / maxv, 0.0, 1.0)
	draw_rect(Rect2(b.position.x, b.get_center().y - 8, px - b.position.x, 16), Style.GOOD if _value <= float(r["limit"]) else Style.RED)
	Draw.truck_side(self, Vector2(px - 30, b.get_center().y - 8), 0.2, truck_color)
	# state text
	var msg := ""
	var mcol := Style.WHITE
	match _state:
		"ready":
			msg = "Try %d of 4 - get ready..." % (_i + 1)
		"run":
			msg = "Tap to park before the limit!"
			mcol = Style.MUTED
		"result":
			msg = _result_text
			mcol = _result_col
	Draw.text(self, Vector2(w / 2, b.end.y + 90), msg, 38, mcol)
