extends Control

## Base for every mini-game: countdown, timer, score, floating "+100" texts,
## the top bar, and the end. A mini-game overrides _build() (make nodes),
## _start(), _tick(delta), _draw_game() and _input_game(event), and calls
## add_points(). Same seed on every phone = same questions for everyone.

signal finished(points: int)

const Style = preload("res://ui/style.gd")
const Draw = preload("res://ui/draw.gd")
const Data = preload("res://data.gd")

const HUD_H := 150.0

var rng := RandomNumberGenerator.new()
var game_id := ""
var duration := 30.0  ## 0 = no time limit; the game calls end() itself.
var time_left := 0.0
var score := 0
var running := false
var accent := Color.WHITE
var truck_color := Style.AMBER

var _phase := "count"  # count / play / end
var _phase_t := 0.0
var _floaters: Array = []  # {pos, text, color, t}
var _flash := 0.0
var _flash_color := Style.RED
var _overlay: Control
var _sent := false
var _end_text := "TIME!"


func setup(id: String, seed_value: int, color: Color) -> void:
	game_id = id
	rng.seed = seed_value
	truck_color = color
	accent = Data.GAMES[id]["color"]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	time_left = duration
	_build()
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP  # blocks taps during the countdown
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)


func _process(delta: float) -> void:
	_phase_t += delta
	match _phase:
		"count":
			if _phase_t >= 1.8:
				_phase = "play"
				_phase_t = 0.0
				running = true
				_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_start()
		"play":
			if duration > 0.0:
				time_left -= delta
				if time_left <= 0.0:
					time_left = 0.0
					end()
			if running:
				_tick(delta)
		"end":
			if _phase_t >= 1.8 and not _sent:
				_sent = true
				finished.emit(score)
	for f in _floaters:
		f["t"] += delta
		f["pos"] += Vector2(0, -70) * delta
	_floaters = _floaters.filter(func(f: Dictionary) -> bool: return f["t"] < 1.1)
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()
	_overlay.queue_redraw()


func _draw() -> void:
	Draw.background(self, size)
	_draw_game()


func _gui_input(event: InputEvent) -> void:
	if running:
		_input_game(event)


## The play area under the top bar.
func area() -> Rect2:
	return Rect2(0, HUD_H, size.x, size.y - HUD_H)


func add_points(points: int, pos: Vector2, label := "") -> void:
	score += points
	var color := Style.GOOD if points > 0 else Style.RED
	var text := Style.signed(points) if label == "" else "%s %s" % [label, Style.signed(points)]
	if points == 0:
		color = Style.MUTED
		text = label
	_floaters.append({"pos": pos, "text": text, "color": color, "t": 0.0})
	if points < 0:
		_flash = 0.35
		_flash_color = Style.RED


func float_text(text: String, pos: Vector2, color: Color) -> void:
	_floaters.append({"pos": pos, "text": text, "color": color, "t": 0.0})


func end(text := "TIME!") -> void:
	if _phase != "play":
		return
	running = false
	_end_text = text
	_phase = "end"
	_phase_t = 0.0
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_on_end()


## Bottom-anchored row for answer buttons.
func bottom_box(height: float, vertical := false, margin := 30.0, bottom := 40.0) -> BoxContainer:
	var box: BoxContainer = VBoxContainer.new() if vertical else HBoxContainer.new()
	box.anchor_left = 0.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = margin
	box.offset_right = -margin
	box.offset_top = -bottom - height
	box.offset_bottom = -bottom
	box.add_theme_constant_override("separation", 18)
	add_child(box)
	return box


# --- Overridables ---------------------------------------------------------------

func _build() -> void:
	pass


func _start() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _draw_game() -> void:
	pass


func _input_game(_event: InputEvent) -> void:
	pass


func _on_end() -> void:
	pass


# --- Top bar, floaters, countdown -------------------------------------------------

func _draw_overlay() -> void:
	var ci := _overlay
	var w := size.x
	if _flash > 0.0:
		ci.draw_rect(Rect2(Vector2.ZERO, size), Color(_flash_color, _flash * 0.5))
	ci.draw_rect(Rect2(0, 0, w, HUD_H - 40), Color("0b0e13"))
	ci.draw_rect(Rect2(0, HUD_H - 44, w, 4), accent)
	Draw.text_left(ci, Vector2(30, 56), Data.GAMES[game_id]["title"].to_upper(), 38, Style.WHITE)
	var score_text := str(score)
	Draw.text(ci, Vector2(w - 120, 56), score_text, 46, Style.AMBER if score >= 0 else Style.RED, true, 200)
	Draw.text(ci, Vector2(w - 120, 92), "POINTS", 18, Style.MUTED, true, 200)
	if duration > 0.0:
		var frac := clampf(time_left / duration, 0.0, 1.0)
		var bar := Rect2(0, HUD_H - 40, w, 14)
		ci.draw_rect(bar, Color(1, 1, 1, 0.08))
		var col := Style.GOOD if frac > 0.35 else (Style.AMBER if frac > 0.15 else Style.RED)
		ci.draw_rect(Rect2(bar.position, Vector2(w * frac, bar.size.y)), col)
		Draw.text_left(ci, Vector2(30, 92), "%d s left" % ceili(time_left), 24, Style.MUTED)
	for f in _floaters:
		var a := clampf(1.3 - f["t"], 0.0, 1.0)
		Draw.text_outlined(ci, f["pos"], f["text"], 44, Color(f["color"], a), Color(0, 0, 0, 0.8 * a))
	match _phase:
		"count":
			ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
			var words := ["READY", "SET", "ROLL!"]
			var i := mini(int(_phase_t / 0.6), 2)
			var t := fmod(_phase_t, 0.6) / 0.6
			var s := int(lerpf(150, 110, t))
			Draw.text_outlined(ci, size / 2.0, words[i], s, Style.AMBER if i == 2 else Style.WHITE)
		"end":
			var a := clampf(_phase_t * 3.0, 0.0, 1.0)
			ci.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6 * a))
			Draw.text_outlined(ci, size / 2.0 - Vector2(0, 60), _end_text, 110, Color(Style.AMBER, a))
			Draw.text_outlined(ci, size / 2.0 + Vector2(0, 60), "%s points" % Style.signed(score) if score != 0 else "0 points", 56, Color(Style.WHITE, a))
