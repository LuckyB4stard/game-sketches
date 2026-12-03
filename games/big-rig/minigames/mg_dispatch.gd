extends "res://minigames/base.gd"

## Dispatch: a city comes up on the dispatch ticket, tap its state on the
## tile map of the lower 48.

var _deck: Array = []
var _q: Array = []
var _q_t := 0.0
var _wait := -1.0
var _picked := ""
var _load_no := 0
var _trail: Array = []  # states delivered to, for the little route line
var _pop := 0.0


func _build() -> void:
	duration = 30.0
	_new_deck()


func _new_deck() -> void:
	_deck = Data.CITIES.duplicate()
	for i in range(_deck.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = _deck[i]
		_deck[i] = _deck[j]
		_deck[j] = tmp


func _start() -> void:
	_next()


func _next() -> void:
	if _deck.is_empty():
		_new_deck()
	_q = _deck.pop_back()
	_q_t = 0.0
	_picked = ""
	_load_no = rng.randi_range(1000, 9999)
	_pop = 0.0


func _tick(delta: float) -> void:
	_q_t += delta
	_pop = minf(1.0, _pop + delta * 4.0)
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			_next()


func _input_game(event: InputEvent) -> void:
	if _wait >= 0.0 or _q.is_empty():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var st := _state_at(event.position)
		if st == "":
			return
		_picked = st
		var pos := _tile_rect(st).get_center() - Vector2(0, 50)
		if st == _q[1]:
			add_points(100 + int(50.0 * clampf(1.0 - _q_t / 6.0, 0.0, 1.0)), pos)
			_trail.append(st)
			_wait = 0.5
		else:
			add_points(-50, pos)
			_wait = 1.2


# --- Map geometry ---------------------------------------------------------------

func _map_rect() -> Rect2:
	var top := HUD_H + 300
	var avail := Rect2(14, top, size.x - 28, size.y - top - 40)
	var tile := minf(avail.size.x / 11.0, avail.size.y / 8.0)
	var map_size := Vector2(tile * 11, tile * 8)
	return Rect2(avail.position + (avail.size - map_size) / 2.0, map_size)


func _tile_rect(st: String) -> Rect2:
	var m := _map_rect()
	var t := m.size.x / 11.0
	var cr: Array = Data.TILES[st]
	return Rect2(m.position + Vector2(cr[0] * t, cr[1] * t), Vector2(t, t)).grow(-3)


func _state_at(p: Vector2) -> String:
	for st in Data.TILES:
		if _tile_rect(st).grow(3).has_point(p):
			return st
	return ""


func _draw_game() -> void:
	var w := size.x
	# dispatch ticket
	var s := 0.85 + 0.15 * minf(1.0, _pop * 1.2)
	var tk := Rect2(40, HUD_H + 20, w - 80, 250)
	var c := tk.get_center()
	tk = Rect2(c - tk.size * s / 2.0, tk.size * s)
	Draw.rrect(self, tk, Color("fbf6e6"), 18)
	for i in 14:  # perforation
		draw_circle(Vector2(tk.position.x + 30 + i * (tk.size.x - 60) / 13.0, tk.position.y), 7, Style.BG)
	if not _q.is_empty():
		Draw.text_left(self, tk.position + Vector2(28, 42), "LOAD #%d" % _load_no, 26, Color("7a6a40"))
		Draw.text_left(self, tk.position + Vector2(tk.size.x - 210, 42), "DELIVER TO:", 26, Color("7a6a40"))
		Draw.text(self, Vector2(c.x, tk.position.y + 125 * s), str(_q[0]).to_upper(), int(66 * s), Style.INK)
		var hint := "Tap the state" if _wait < 0.0 else ("%s - nice haul!" % _q[1] if _picked == _q[1] else "That's %s" % _q[1])
		var hint_col := Color("7a6a40") if _wait < 0.0 else (Color("1f8a4a") if _picked == _q[1] else Color("c0272d"))
		Draw.text(self, Vector2(c.x, tk.position.y + 200 * s), hint, int(32 * s), hint_col)
	# map
	var m := _map_rect()
	Draw.rrect(self, m.grow(10), Color(1, 1, 1, 0.04), 20)
	var blink := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 90.0)
	for st in Data.TILES:
		var r := _tile_rect(st)
		var col := Color("2f5d46")
		if _trail.has(st):
			col = Color("3d7a5a")
		if _wait >= 0.0 and not _q.is_empty():
			if st == _q[1]:
				col = Style.GOOD.lerp(Color.WHITE, 0.3 * blink)
			elif st == _picked:
				col = Style.RED
		Draw.rrect(self, r, col, 8)
		Draw.text(self, r.get_center(), st, int(r.size.x * 0.36), Color(1, 1, 1, 0.92))
	# route line through the last deliveries
	var n := _trail.size()
	for i in range(maxi(1, n - 4), n):
		var a := _tile_rect(_trail[i - 1]).get_center()
		var b := _tile_rect(_trail[i]).get_center()
		draw_dashed_line(a, b, Style.AMBER, 4, 10)
	if n > 0:
		var last := _tile_rect(_trail[n - 1]).get_center()
		draw_circle(last, 10, Style.AMBER)
