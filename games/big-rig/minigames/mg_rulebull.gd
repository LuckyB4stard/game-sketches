extends "res://minigames/base.gd"

## Rule or Bull: a statement card. True = RULE (right), made up = BULL (left).
## Tap the buttons or swipe the card.

var _deck: Array = []
var _q: Array = []
var _drag := 0.0
var _dragging := false
var _drag_from := 0.0
var _result := 0  # 0 none, 1 right, -1 wrong
var _fly := 0.0   # card flying off: direction * progress
var _wait := -1.0
var _show_note := false
var _bull_btn: Button
var _rule_btn: Button


func _build() -> void:
	duration = 30.0
	_deck = Data.RULES.duplicate()
	for i in range(_deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = _deck[i]
		_deck[i] = _deck[j]
		_deck[j] = tmp
	var box := bottom_box(150, false, 30, 50)
	_bull_btn = Style.button("BULL", _answer.bind(false), "RedButton", 150)
	_rule_btn = Style.button("RULE", _answer.bind(true), "GoodButton", 150)
	for b in [_bull_btn, _rule_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 52)
		box.add_child(b)


func _start() -> void:
	_next()


func _next() -> void:
	if _deck.is_empty():
		_deck = Data.RULES.duplicate()
	_q = _deck.pop_back()
	_result = 0
	_drag = 0.0
	_fly = 0.0
	_show_note = false


func _answer(says_true: bool) -> void:
	if not running or _wait >= 0.0 or _q.is_empty():
		return
	var right: bool = says_true == bool(_q[1])
	_fly = 0.001 if says_true else -0.001
	var pos := Vector2(size.x / 2, _card_rect().get_center().y)
	if right:
		_result = 1
		add_points(100, pos)
		_wait = 0.5
	else:
		_result = -1
		add_points(-75, pos)
		_show_note = true
		_wait = 1.7


func _tick(delta: float) -> void:
	if _fly != 0.0 and not _show_note:
		_fly = signf(_fly) * minf(1.0, absf(_fly) + delta * 3.0)
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_wait = -1.0
			_next()


func _input_game(event: InputEvent) -> void:
	if _wait >= 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _card_rect().has_point(event.position):
			_dragging = true
			_drag_from = event.position.x
		elif not event.pressed and _dragging:
			_dragging = false
			if absf(_drag) > 140:
				_answer(_drag > 0)
			else:
				_drag = 0.0
	elif event is InputEventMouseMotion and _dragging:
		_drag = event.position.x - _drag_from


func _card_rect() -> Rect2:
	var top := HUD_H + 110
	var bottom := size.y - 50 - 150 - 60
	return Rect2(50, top, size.x - 100, maxf(300, bottom - top))


func _draw_game() -> void:
	var r := _card_rect()
	Draw.text(self, Vector2(size.x / 2, HUD_H + 55), "TRUE TRUCKER RULE, OR BULL?", 28, Style.MUTED)
	# stack behind
	Draw.rrect(self, Rect2(r.position + Vector2(14, 18), r.size), Color(1, 1, 1, 0.08), 30)
	if _q.is_empty():
		return
	var off := _drag + _fly * size.x * 1.2
	var angle := off / size.x * 0.35
	var c := r.get_center() + Vector2(off, absf(off) * 0.08)
	draw_set_transform(c, angle, Vector2.ONE)
	var local := Rect2(-r.size / 2.0, r.size)
	var card_col := Style.WHITE
	if _result == 1:
		card_col = Color("d9f7e3")
	elif _result == -1:
		card_col = Color("fde0e0")
	Draw.rrect(self, local.grow(6), Color(0, 0, 0, 0.35), 34)
	Draw.rrect(self, local, card_col, 30)
	Draw.rrect(self, Rect2(local.position, Vector2(local.size.x, 70)), Color("232831"), 30)
	draw_rect(Rect2(local.position + Vector2(0, 40), Vector2(local.size.x, 30)), Color("232831"))
	Draw.text(self, Vector2(0, local.position.y + 38), "TRUCK STOP TRIVIA", 26, Style.AMBER)
	var text_rect := Rect2(local.position + Vector2(36, 90), Vector2(local.size.x - 72, local.size.y - 200))
	Draw.paragraph(self, text_rect, str(_q[0]), 46, Style.INK, true)
	# stamps while dragging / after answering
	var lean := clampf(_drag / 140.0, -1.0, 1.0)
	if _result != 0:
		lean = 1.0 if (_result == 1) == bool(_q[1]) else -1.0
	if absf(lean) > 0.15:
		var is_rule := lean > 0
		var col := Style.GOOD if is_rule else Style.RED
		var pos := Vector2(-local.size.x / 4 if is_rule else local.size.x / 4, local.end.y - 70)
		Draw.rrect_border(self, Rect2(pos - Vector2(110, 40), Vector2(220, 80)), Color(col, 0.12), Color(col, absf(lean)), 6, 14)
		Draw.text(self, pos, "RULE" if is_rule else "BULL", 52, Color(col, absf(lean)))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _show_note:
		var nr := Rect2(30, r.end.y - 150, size.x - 60, 150)
		Draw.rrect(self, nr, Color("1d2430"), 20)
		Draw.text(self, Vector2(size.x / 2, nr.position.y + 34), "IT'S %s" % ("A RULE" if bool(_q[1]) else "BULL"), 30, Style.AMBER)
		Draw.paragraph(self, Rect2(nr.position + Vector2(20, 56), Vector2(nr.size.x - 40, 84)), str(_q[2]), 32, Style.WHITE)
