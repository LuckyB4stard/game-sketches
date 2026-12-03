extends "res://minigames/base.gd"

## CB Talk: a CB radio says a slang phrase, tap its meaning.

var _deck: Array = []
var _q: Array = []
var _answer := -1
var _buttons: Array[Button] = []
var _q_t := 0.0
var _wait := -1.0
var _pop := 0.0
var _streak := 0


func _build() -> void:
	duration = 30.0
	_deck = Data.CB.duplicate()
	_shuffle(_deck)
	var box := bottom_box(3 * 124 + 2 * 18, true, 30, 50)
	for i in 3:
		var b := Style.button("...", _on_answer.bind(i), "", 124)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 34)
		box.add_child(b)
		_buttons.append(b)
		b.disabled = true


func _start() -> void:
	_next()


func _next() -> void:
	if _deck.is_empty():
		_deck = Data.CB.duplicate()
		_shuffle(_deck)
	_q = _deck.pop_back()
	var choices := [_q[1]]
	var others := Data.CB.duplicate()
	_shuffle(others)
	for o in others:
		if choices.size() >= 3:
			break
		if not choices.has(o[1]):
			choices.append(o[1])
	_shuffle(choices)
	_answer = choices.find(_q[1])
	for i in 3:
		_buttons[i].text = choices[i]
		_buttons[i].theme_type_variation = ""
		_buttons[i].disabled = false
	_q_t = 0.0
	_pop = 0.0


func _on_answer(i: int) -> void:
	if not running or _wait >= 0.0:
		return
	var pos := _buttons[i].get_global_rect().get_center() - get_global_rect().position
	if i == _answer:
		_streak += 1
		var pts := 100 + int(50.0 * clampf(1.0 - _q_t / 5.0, 0.0, 1.0))
		if _streak >= 3:
			pts += 25
		add_points(pts, pos, "STREAK" if _streak >= 3 else "")
		_buttons[i].theme_type_variation = "GoodButton"
		_wait = 0.55
	else:
		_streak = 0
		add_points(-50, pos)
		_buttons[i].theme_type_variation = "RedButton"
		_buttons[_answer].theme_type_variation = "GoodButton"
		_wait = 1.2
	for b in _buttons:
		b.disabled = b.theme_type_variation == ""


func _tick(delta: float) -> void:
	_q_t += delta
	_pop = minf(1.0, _pop + delta * 5.0)
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_next()


func _on_end() -> void:
	for b in _buttons:
		b.disabled = true


func _draw_game() -> void:
	var w := size.x
	var top := HUD_H + 20
	# CB radio
	var radio := Rect2(w / 2 - 250, top, 500, 170)
	Draw.rrect(self, radio.grow(6), Color("0b0d11"), 22)
	Draw.rrect(self, radio, Color("3a3f48"), 18)
	Draw.rrect(self, Rect2(radio.position + Vector2(24, 24), Vector2(150, 86)), Color("1a0505"), 10)
	var blink := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 120.0) if _q_t < 1.2 and running else 1.0
	Draw.text(self, radio.position + Vector2(99, 70), "19", 64, Color(1, 0.25, 0.2, blink))
	Draw.text(self, radio.position + Vector2(99, 136), "CHANNEL", 18, Style.MUTED)
	for k in 3:
		var c := radio.position + Vector2(240 + k * 82, 68)
		draw_circle(c, 32, Color("1d2026"))
		draw_circle(c, 24, Color("5a616c"))
		var a := -2.2 + k * 1.1 + (sin(Time.get_ticks_msec() / 400.0 + k) * 0.2 if running else 0.0)
		draw_line(c, c + Vector2(cos(a), sin(a)) * 20, Style.WHITE, 4)
	for g in 9:
		draw_line(radio.position + Vector2(220 + g * 28, 120), radio.position + Vector2(220 + g * 28, 154), Color("23262c"), 6)
	# speech bubble
	if _q.is_empty():
		return
	var s := 0.7 + 0.3 * _ease_out(_pop)
	var bub := Rect2(40, top + 220, w - 80, 250)
	var c := bub.get_center()
	bub = Rect2(c - bub.size * s / 2.0, bub.size * s)
	Draw.rrect(self, bub, Style.WHITE, 30)
	draw_colored_polygon(PackedVector2Array([Vector2(w / 2 + 120, bub.position.y + 2), Vector2(w / 2 + 200, bub.position.y - 50), Vector2(w / 2 + 190, bub.position.y + 2)]), Style.WHITE)
	Draw.text(self, Vector2(c.x, bub.position.y + 40 * s), "ON CHANNEL 19:", int(24 * s), Color("8a5a00"))
	Draw.paragraph(self, Rect2(bub.position.x + 30, bub.position.y + 60 * s, bub.size.x - 60, bub.size.y - 80 * s), "\"%s\"" % _q[0], int(50 * s), Style.INK, true)


func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0) + sin(t * PI) * 0.12


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
