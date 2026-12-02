extends Control
## On-screen pedals and steering (multi-touch) plus the dashboard.
## Left thumb: CLUTCH above the two steering arrows. Right thumb: BRAKE, GAS.
## Keyboard extra: arrows / WASD, Space = clutch.
## Edit mode (the "Controls" button): drag the controls around. The layout is
## saved in user:// (in the browser that's IndexedDB, so it survives reloads).

const PAD := 24.0
const SAVE_PATH := "user://controls.cfg"
const TOP_BAR := 90.0   # keep controls below the top buttons

# read by main every frame
var gas := 0.0
var brake := 0.0
var clutch := false
var steer := 0.0

# set by main for the dashboard
var speed_kmh := 0.0
var gear_text := "1"
var rpm := 0.0
var limit_rpm := 7600.0
var limiter := false
var drift_angle := 0.0
var drift_points := 0.0
var drift_total := 0.0
var drift_best := 0.0
var drift_flash := ""
var hint_time := 10.0
var editing := false

var _touches := {}          # touch index -> position
var _touch_seen := false    # once a real touch arrives, ignore the mouse
var _mouse_down := false
var _mouse_pos := Vector2.ZERO
var _rects := {}
var _down := {}
var _saved := {}            # control name -> centre as a fraction of the screen
var _drags := {}            # pointer id -> [control name, grab offset]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_layout()
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var s := size
	_rects = {
		"left": Rect2(PAD, s.y - PAD - 190, 170, 190),
		"right": Rect2(PAD + 190, s.y - PAD - 190, 170, 190),
		"clutch": Rect2(PAD + 60, s.y - PAD - 350, 240, 135),
		"gas": Rect2(s.x - PAD - 170, s.y - PAD - 320, 170, 320),
		"brake": Rect2(s.x - PAD - 370, s.y - PAD - 220, 180, 220),
	}
	for key in _saved:
		if _rects.has(key):
			var r: Rect2 = _rects[key]
			var frac: Vector2 = _saved[key]
			_rects[key] = _clamped(Rect2(frac * s - r.size * 0.5, r.size))


func _clamped(r: Rect2) -> Rect2:
	var s := size
	r.position.x = clampf(r.position.x, 0.0, maxf(0.0, s.x - r.size.x))
	r.position.y = clampf(r.position.y, TOP_BAR, maxf(TOP_BAR, s.y - r.size.y))
	return r


# ------------------------------------------------------------------ editing

func set_editing(on: bool) -> void:
	editing = on
	_drags.clear()
	if not on:
		_save_layout()
	queue_redraw()


func reset_layout() -> void:
	_saved.clear()
	_layout()
	_save_layout()
	queue_redraw()


func _load_layout() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for key in cfg.get_section_keys("layout") if cfg.has_section("layout") else PackedStringArray():
		var v = cfg.get_value("layout", key)
		if v is Vector2:
			_saved[key] = v


func _save_layout() -> void:
	var s := size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	var cfg := ConfigFile.new()
	for key in _rects:
		var r: Rect2 = _rects[key]
		_saved[key] = r.get_center() / s
		cfg.set_value("layout", key, _saved[key])
	cfg.save(SAVE_PATH)


func _drag_start(id: int, p: Vector2) -> void:
	if not editing:
		return
	for key in ["gas", "brake", "clutch", "left", "right"]:
		var r: Rect2 = _rects[key]
		if r.has_point(p):
			_drags[id] = [key, r.position - p]
			return


func _drag_move(id: int, p: Vector2) -> void:
	if not _drags.has(id):
		return
	var key: String = _drags[id][0]
	var offset: Vector2 = _drags[id][1]
	var r: Rect2 = _rects[key]
	_rects[key] = _clamped(Rect2(p + offset, r.size))
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_touches.clear()
		_mouse_down = false


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		# Phones also send each touch as a fake mouse click; once we know it's
		# a touch screen, drop any mouse press so it can't stay held down.
		_touch_seen = true
		_mouse_down = false
		if event.pressed:
			_touches[event.index] = event.position
			_drag_start(event.index, event.position)
		else:
			_touches.erase(event.index)
			_drags.erase(event.index)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		_drag_move(event.index, event.position)
	elif event is InputEventMouse:
		if _touch_seen or event.device == InputEvent.DEVICE_ID_EMULATION:
			return   # touch already handled above
		_mouse_pos = event.position
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_mouse_down = event.pressed
			if event.pressed:
				_drag_start(-1, event.position)
			else:
				_drags.erase(-1)
		elif event is InputEventMouseMotion:
			_drag_move(-1, event.position)


## Works out pedal and steering state from touches and keys.
func read_controls() -> void:
	if editing:
		gas = 0.0
		brake = 0.0
		clutch = false
		steer = 0.0
		_down.clear()
		return
	var spots: Array[Vector2] = []
	for p in _touches.values():
		spots.append(p)
	if _mouse_down:
		spots.append(_mouse_pos)
	for key in _rects:
		var r: Rect2 = _rects[key]
		r = r.grow(14)
		_down[key] = false
		for p in spots:
			if r.has_point(p):
				_down[key] = true
	var k_gas := Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W)
	var k_brake := Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)
	var k_left := Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A)
	var k_right := Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)
	var k_clutch := Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_SHIFT)
	gas = 1.0 if _down["gas"] or k_gas else 0.0
	brake = 1.0 if _down["brake"] or k_brake else 0.0
	clutch = _down["clutch"] or k_clutch
	steer = 0.0
	if _down["left"] or k_left:
		steer -= 1.0
	if _down["right"] or k_right:
		steer += 1.0
	_down["gas"] = gas > 0.0
	_down["brake"] = brake > 0.0
	_down["clutch"] = clutch
	_down["left"] = _down["left"] or k_left
	_down["right"] = _down["right"] or k_right
	queue_redraw()


func _process(delta: float) -> void:
	hint_time = maxf(0.0, hint_time - delta)


# ------------------------------------------------------------------ drawing

func _panel(r: Rect2, pressed: bool, tint: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = tint if pressed else Color(0.1, 0.1, 0.12, 0.45)
	sb.border_color = tint.lightened(0.3)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(22)
	draw_style_box(sb, r)


func _text(at: Vector2, text: String, font_size: int, width := -1.0, color := Color.WHITE,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, text, align, width, font_size, 6, Color(0, 0, 0, 0.7))
	draw_string(font, at, text, align, width, font_size, color)


func _arrow(r: Rect2, dir: float, col: Color) -> void:
	var c := r.get_center()
	var w := 46.0 * dir
	draw_colored_polygon(PackedVector2Array([c + Vector2(w, 0), c + Vector2(-w, -54), c + Vector2(-w, 54)]), col)


func _draw() -> void:
	var s := size
	if s.x < s.y:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.05, 0.05, 0.08))
		_text(Vector2(0, s.y * 0.45), "Turn your phone sideways", 52, s.x)
		_text(Vector2(0, s.y * 0.45 + 70), "(and turn off rotation lock)", 32, s.x, Color(0.7, 0.7, 0.7))
		return

	if editing:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0, 0, 0, 0.45))
	var orange := Color(1.0, 0.55, 0.1, 0.75)
	var red := Color(0.9, 0.2, 0.15, 0.75)
	var blue := Color(0.2, 0.55, 1.0, 0.75)
	var r: Rect2 = _rects["left"]
	_panel(r, _down.get("left", false), orange)
	_arrow(r, -1.0, Color.WHITE)
	r = _rects["right"]
	_panel(r, _down.get("right", false), orange)
	_arrow(r, 1.0, Color.WHITE)
	r = _rects["clutch"]
	_panel(r, _down.get("clutch", false), blue)
	_text(Vector2(r.position.x, r.get_center().y + 14), "CLUTCH", 38, r.size.x)
	r = _rects["brake"]
	_panel(r, _down.get("brake", false), red)
	_text(Vector2(r.position.x, r.get_center().y + 14), "BRAKE", 38, r.size.x)
	r = _rects["gas"]
	_panel(r, _down.get("gas", false), Color(0.2, 0.8, 0.3, 0.75))
	for i in 5:   # pedal grooves
		var y := r.position.y + 50 + i * 30
		draw_line(Vector2(r.position.x + 35, y), Vector2(r.end.x - 35, y), Color(1, 1, 1, 0.25), 4)
	_text(Vector2(r.position.x, r.end.y - 50), "GAS", 42, r.size.x)

	if editing:
		var held := {}
		for d in _drags.values():
			held[d[0]] = true
		for key in _rects:
			var er: Rect2 = _rects[key]
			draw_rect(er.grow(6), Color(1, 0.9, 0.2) if held.has(key) else Color(1, 1, 1, 0.8), false, 4)
		_text(Vector2(0, s.y * 0.3), "PAUSED - drag the controls where you like them", 34, s.x)
		_text(Vector2(0, s.y * 0.3 + 44), "Tap Done to save", 28, s.x, Color(0.85, 0.85, 0.85))
		return

	_draw_dash(s)

	if hint_time > 0.0:
		var a := clampf(hint_time, 0.0, 1.0)
		_text(Vector2(0, s.y * 0.42), "Hold GAS, steer, tap CLUTCH (while on gas) to kick the rear out.",
				26, s.x, Color(1, 1, 1, a))
		_text(Vector2(0, s.y * 0.42 + 36), "In a drift the arrows rotate the car (it slowly straightens itself). GAS / BRAKE = speed.",
				26, s.x, Color(1, 1, 1, a))


func _draw_dash(s: Vector2) -> void:
	# rev bar
	var bar := Rect2(s.x * 0.5 - 220, 96, 440, 22)
	draw_rect(bar, Color(0, 0, 0, 0.5))
	var frac := clampf(rpm / limit_rpm, 0.0, 1.0)
	var col := Color(0.3, 0.9, 0.4)
	if frac > 0.85:
		col = Color(1.0, 0.25, 0.2) if not limiter or int(Time.get_ticks_msec() / 60.0) % 2 == 0 else Color.WHITE
	elif frac > 0.7:
		col = Color(1.0, 0.75, 0.2)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * frac, bar.size.y)), col)
	draw_rect(bar, Color(1, 1, 1, 0.6), false, 2)
	# speed and gear
	_text(Vector2(s.x * 0.5 - 220, 182), str(int(speed_kmh)), 60, 200, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(s.x * 0.5 - 12, 182), "km/h", 26, 100, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(s.x * 0.5 + 90, 182), gear_text, 60, 130, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_LEFT)
	# drift
	var right := s.x - 24.0
	if drift_points > 0.0:
		_text(Vector2(right - 360, 80), "DRIFT %d" % int(drift_points), 44, 360,
				Color(1, 0.8, 0.2), HORIZONTAL_ALIGNMENT_RIGHT)
		_text(Vector2(right - 360, 122), "%d deg" % int(absf(drift_angle)), 34, 360,
				Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	elif drift_flash != "":
		_text(Vector2(right - 360, 80), drift_flash, 40, 360, Color(0.7, 1, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(right - 360, 165), "Total %d   Best %d" % [int(drift_total), int(drift_best)], 24, 360,
			Color(0.85, 0.85, 0.85), HORIZONTAL_ALIGNMENT_RIGHT)
