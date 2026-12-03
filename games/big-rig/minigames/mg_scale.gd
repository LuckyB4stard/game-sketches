extends "res://minigames/base.gd"

## Weigh Station: trucks roll onto the scale. 80,000 lbs or less = PASS,
## over = PULL IN. Waiting too long costs points too.

const LIMIT := 80000
const LOGOS := ["BIG SKY", "LONE STAR", "RED ROCK", "BLUE RIDGE", "PRAIRIE", "GULF COAST", "IRON HORSE", "OZARK", "DESERT RUN", "NORTHWOODS"]
const CABS := [Color("d63a3a"), Color("2f6fd6"), Color("f2f2f2"), Color("1d1f24"), Color("e0a22a"), Color("3a9e5c"), Color("8a4fd6"), Color("e86f2a")]

var _trucks: Array = []  # {x, y, state, t, weight, cab, logo, decided, alpha}
var _current: Dictionary = {}
var _count := 0
var _light := ""  # "", "go", "stop"
var _light_t := 0.0


func _build() -> void:
	duration = 30.0
	var box := bottom_box(150, false, 30, 50)
	var pull := Style.button("PULL IN", _decide.bind(false), "RedButton", 150)
	var pass_btn := Style.button("PASS", _decide.bind(true), "GoodButton", 150)
	for b in [pull, pass_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 48)
		box.add_child(b)


func _start() -> void:
	_spawn()


func _spawn() -> void:
	_count += 1
	var over := rng.randf() < 0.45
	var close := rng.randf() < clampf(0.15 + _count * 0.05, 0.0, 0.7)
	var w := 0
	if over:
		w = rng.randi_range(80001, 82500) if close else rng.randi_range(83000, 96000)
	else:
		w = rng.randi_range(77500, 80000) if close else rng.randi_range(56000, 76000)
		if close and rng.randf() < 0.2:
			w = 80000
	w -= w % 10
	if over and w <= LIMIT:
		w = LIMIT + 10
	var t := {
		"x": -420.0, "y": 0.0, "state": "in", "t": 0.0, "weight": w,
		"cab": CABS[rng.randi_range(0, CABS.size() - 1)],
		"logo": LOGOS[rng.randi_range(0, LOGOS.size() - 1)],
		"alpha": 1.0, "patience": maxf(1.5, 3.4 - _count * 0.13), "turn": 0.0,
	}
	_trucks.append(t)
	_current = t


func _decide(pass_it: bool) -> void:
	if not running or _current.is_empty() or _current["state"] != "wait":
		return
	var t := _current
	var over: bool = int(t["weight"]) > LIMIT
	var pos := Vector2(size.x / 2, _road_y() - 260)
	if pass_it and not over:
		add_points(50, pos)
	elif not pass_it and over:
		add_points(70, pos, "CAUGHT!")
	elif pass_it and over:
		add_points(-80, pos, "OVERWEIGHT!")
	else:
		add_points(-60, pos, "LEGAL LOAD!")
	_leave(t, pass_it)


func _leave(t: Dictionary, pass_it: bool) -> void:
	t["state"] = "pass" if pass_it else "pull"
	t["t"] = 0.0
	_light = "go" if pass_it else "stop"
	_light_t = 0.6
	_current = {}
	_spawn()


func _tick(delta: float) -> void:
	var cx := size.x / 2
	_light_t -= delta
	if _light_t <= 0.0:
		_light = ""
	for t in _trucks:
		t["t"] += delta
		var old_x: float = t["x"]
		match t["state"]:
			"in":
				var k := minf(1.0, t["t"] / 0.6)
				t["x"] = lerpf(-420.0, cx, 1.0 - pow(1.0 - k, 2.0))
				if k >= 1.0:
					t["state"] = "wait"
					t["t"] = 0.0
			"wait":
				if t["t"] > t["patience"]:
					add_points(-50, Vector2(cx, _road_y() - 260), "TOO SLOW")
					_leave(t, true)
			"pass":
				t["x"] = cx + pow(t["t"], 2.0) * 1800.0
			"pull":
				t["x"] = cx + pow(t["t"], 2.0) * 900.0
				t["y"] = minf(170.0, t["t"] * 400.0)
				t["alpha"] = maxf(0.0, 1.0 - t["t"] * 1.4)
		t["turn"] = float(t["turn"]) + (float(t["x"]) - old_x) / 24.0
	_trucks = _trucks.filter(func(t: Dictionary) -> bool: return t["x"] < size.x + 500 and float(t["alpha"]) > 0.0)


func _on_end() -> void:
	_current = {}


func _road_y() -> float:
	return size.y - 50 - 150 - 120


func _draw_game() -> void:
	var w := size.x
	var ry := _road_y()
	# sky + station building
	draw_rect(Rect2(0, HUD_H, w, ry - HUD_H - 140), Color("1a2232"))
	draw_rect(Rect2(w - 230, ry - 330, 200, 130), Color("394150"))
	draw_rect(Rect2(w - 250, ry - 345, 240, 22), Color("4c5566"))
	draw_rect(Rect2(w - 200, ry - 300, 60, 40), Color("ffd98a"))
	draw_rect(Rect2(w - 120, ry - 300, 60, 40), Color("ffd98a"))
	# sign: station open + limit
	Draw.green_sign(self, Rect2(30, HUD_H + 30, 300, 120), ["WEIGH STATION", "OPEN"], 30)
	Draw.rrect_border(self, Rect2(30, HUD_H + 175, 300, 80), Style.WHITE, Style.INK, 4, 8)
	Draw.text(self, Vector2(180, HUD_H + 215), "MAX 80,000 LBS", 30, Style.INK)
	# readout
	var rd := Rect2(w - 360, HUD_H + 30, 330, 160)
	Draw.rrect(self, rd.grow(6), Color("0b0d11"), 18)
	Draw.rrect(self, rd, Color("140d05"), 14)
	Draw.text(self, rd.position + Vector2(rd.size.x / 2, 30), "GROSS WEIGHT", 22, Color(1, 0.7, 0.3, 0.6))
	var reading := "- - - - -"
	var col := Color("ffb627")
	if not _current.is_empty() and _current["state"] == "wait":
		var wt := int(_current["weight"])
		if float(_current["t"]) < 0.35:
			wt = int(wt * (0.6 + 0.4 * _current["t"] / 0.35)) + randi_range(-900, 900)
		reading = _commas(wt)
		var left: float = float(_current["patience"]) - float(_current["t"])
		var frac := clampf(left / float(_current["patience"]), 0.0, 1.0)
		draw_rect(Rect2(rd.position + Vector2(20, rd.size.y - 16), Vector2((rd.size.x - 40) * frac, 8)), Style.AMBER if frac > 0.3 else Style.RED)
	Draw.text(self, rd.position + Vector2(rd.size.x / 2, 82), reading, 58, col)
	Draw.text(self, rd.position + Vector2(rd.size.x / 2, 120), "LBS", 22, Color(1, 0.7, 0.3, 0.6))
	# signal light
	var lc := Vector2(w - 60, ry - 400)
	Draw.rrect(self, Rect2(lc - Vector2(26, 56), Vector2(52, 112)), Color("15171b"), 12)
	draw_circle(lc - Vector2(0, 26), 18, Style.RED if _light == "stop" else Color("3a1212"))
	draw_circle(lc + Vector2(0, 26), 18, Style.GOOD if _light == "go" else Color("123a1e"))
	# ground, road, scale platform, inspection lane
	draw_rect(Rect2(0, ry - 140, w, 140), Color("2a3a2a"))
	draw_rect(Rect2(0, ry - 20, w, 230), Style.ASPHALT)
	for i in 12:
		draw_rect(Rect2(fmod(i * 120.0, w + 120) - 60, ry + 70, 60, 8), Color(1, 1, 1, 0.35))
	draw_rect(Rect2(w / 2 - 280, ry - 8, 560, 16), Color("8a929e"))
	draw_rect(Rect2(w / 2 - 280, ry - 8, 560, 4), Color("c9ced6"))
	Draw.text(self, Vector2(w / 2, ry + 30), "SCALE", 22, Color(1, 1, 1, 0.35))
	for t in _trucks:
		var a: float = t["alpha"]
		var s := 0.86
		modulate_draw_truck(Vector2(t["x"], ry + float(t["y"])), s, t, a)


func modulate_draw_truck(pos: Vector2, s: float, t: Dictionary, a: float) -> void:
	var cab: Color = t["cab"]
	cab.a = a
	var tr := Color("e9e6de")
	tr.a = a
	Draw.truck_side(self, pos, s, cab, tr, t["logo"], float(t["turn"]))


func _commas(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out
