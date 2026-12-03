extends Control

## On-screen sticks: MOVE and ARMED (left), LOOK (right).
## ARMED moves exactly like MOVE but arms the guns: the sub then fires by
## itself whenever its sensor cone sees an enemy.
## Each is a small circle that grows into a big one while held; the knob
## follows the finger. Mouse works too (as one finger), plus keys:
## WASD move, hold Space to arm, arrow keys look.
## DASH (right, next to LOOK) is a tap button: a quick burst the way MOVE /
## ARMED points (Shift on a keyboard). The game reads `dash_pressed`.

class Stick:
	var rest := Vector2.ZERO
	var color: Color
	var label: String
	var touch := -2      # -2 = free, -1 = mouse, >= 0 = touch index
	var vec := Vector2.ZERO   # finger offset, length 0..1
	var grow := 0.0           # 0 = small, 1 = fully grown

	func _init(c: Color, l: String) -> void:
		color = c
		label = l

const SMALL_R := 44.0
const BIG_R := 130.0
const HIT_R := 100.0   # how close to a small circle a tap must land
const DEAD := 0.15
const DASH_R := 46.0
const DASH_COLOR := Color(1.0, 0.85, 0.35)

var move_stick := Stick.new(Color(0.4, 0.8, 1.0), "MOVE")
var look_stick := Stick.new(Color(0.55, 1.0, 0.55), "LOOK")
var armed_stick := Stick.new(Color(1.0, 0.45, 0.35), "ARMED")
var sticks: Array[Stick] = [move_stick, armed_stick, look_stick]

# Read by the game every frame.
var move_vec := Vector2.ZERO    # length 0..1
var aim_vec := Vector2.ZERO     # unit vector, or ZERO = keep current facing
var armed := false              # ARMED stick (or Space) held
var portrait := false   # phone held upright: game waits
var dash_pressed := false       # set on tap; the game clears it
var dash_ready := 1.0           # set by the game: 0 = just used, 1 = ready

var dash_rest := Vector2.ZERO
var _dash_flash := 0.0

var _touch_seen := false


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _layout() -> void:
	var s := get_viewport_rect().size
	move_stick.rest = Vector2(170, s.y - 260)
	armed_stick.rest = Vector2(370, s.y - 150)
	look_stick.rest = Vector2(s.x - 200, s.y - 200)
	dash_rest = Vector2(s.x - 400, s.y - 110)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		for st in sticks:
			_release(st)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_SHIFT:
		_dash()
	elif event is InputEventScreenTouch:
		_touch_seen = true
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release_id(event.index)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouse:
		# Phones also send each touch as a fake mouse event: ignore those.
		if _touch_seen or event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(-1, event.position)
			else:
				_release_id(-1)
		elif event is InputEventMouseMotion:
			_drag(-1, event.position)


func _press(id: int, p: Vector2) -> void:
	if portrait:
		return
	_layout()
	if p.distance_to(dash_rest) < DASH_R + 30.0:
		_dash()
		get_viewport().set_input_as_handled()
		return
	var best: Stick = null
	var best_d := HIT_R
	for st in sticks:
		if st.touch != -2:
			continue
		var d := p.distance_to(st.rest)
		if d < best_d:
			best = st
			best_d = d
	if best:
		best.touch = id
		_set_vec(best, p)
		get_viewport().set_input_as_handled()


func _drag(id: int, p: Vector2) -> void:
	for st in sticks:
		if st.touch == id:
			_set_vec(st, p)


func _dash() -> void:
	if portrait:
		return
	dash_pressed = true
	_dash_flash = 0.15


func _release_id(id: int) -> void:
	for st in sticks:
		if st.touch == id:
			_release(st)


## Lets go of every stick (after the garage closes, on sinking, ...).
func release_all() -> void:
	for st in sticks:
		_release(st)


func _release(st: Stick) -> void:
	st.touch = -2
	st.vec = Vector2.ZERO


func _set_vec(st: Stick, p: Vector2) -> void:
	st.vec = ((p - st.rest) / BIG_R).limit_length(1.0)


func _process(delta: float) -> void:
	_layout()
	var vs := get_viewport_rect().size
	portrait = vs.x < vs.y
	if portrait:
		for st in sticks:
			_release(st)
			st.grow = 0.0
		move_vec = Vector2.ZERO
		aim_vec = Vector2.ZERO
		armed = false
		dash_pressed = false
		queue_redraw()
		return
	_dash_flash = maxf(_dash_flash - delta, 0.0)
	for st in sticks:
		var target := 1.0 if st.touch != -2 else 0.0
		st.grow = move_toward(st.grow, target, delta * 7.0)

	# Movement: MOVE or ARMED stick (ARMED wins if both are held), or WASD.
	armed = armed_stick.touch != -2 or Input.is_physical_key_pressed(KEY_SPACE)
	var mv := armed_stick.vec if armed_stick.touch != -2 else move_stick.vec
	move_vec = Vector2.ZERO
	if mv.length() > DEAD:
		move_vec = mv.normalized() * (mv.length() - DEAD) / (1.0 - DEAD)
	var k := _keys(KEY_A, KEY_D, KEY_W, KEY_S)
	if k != Vector2.ZERO:
		move_vec = k

	# Look: centred finger = keep facing.
	aim_vec = Vector2.ZERO
	if look_stick.touch != -2 and look_stick.vec.length() > DEAD:
		aim_vec = look_stick.vec.normalized()
	var a := _keys(KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN)
	if a != Vector2.ZERO:
		aim_vec = a

	queue_redraw()


func _keys(left: Key, right: Key, up: Key, down: Key) -> Vector2:
	var v := Vector2(
		float(Input.is_physical_key_pressed(right)) - float(Input.is_physical_key_pressed(left)),
		float(Input.is_physical_key_pressed(down)) - float(Input.is_physical_key_pressed(up)))
	return v.normalized()


func _draw() -> void:
	var font := get_theme_default_font()
	var vs := get_viewport_rect().size
	if portrait:
		draw_rect(Rect2(Vector2.ZERO, vs), Color(0.02, 0.05, 0.09))
		draw_string(font, Vector2(0, vs.y * 0.45), "Turn your phone sideways",
			HORIZONTAL_ALIGNMENT_CENTER, vs.x, 52)
		draw_string(font, Vector2(0, vs.y * 0.45 + 70), "(and turn off rotation lock)",
			HORIZONTAL_ALIGNMENT_CENTER, vs.x, 32, Color(0.7, 0.7, 0.7))
		return
	_draw_dash(font)
	for st in sticks:
		var t := 1.0 - pow(1.0 - st.grow, 3.0)   # ease out
		var r := lerpf(SMALL_R, BIG_R, t)
		draw_circle(st.rest, r, Color(st.color, 0.10 + 0.08 * t))
		draw_arc(st.rest, r, 0.0, TAU, 48, Color(st.color, 0.75), 3.0)

		# Knob follows the finger (only once the circle has grown).
		var knob := st.rest + st.vec * BIG_R * t
		var kr := lerpf(SMALL_R * 0.5, 34.0, t)
		draw_circle(knob, kr, Color(st.color, 0.85))
		if st == armed_stick:
			draw_circle(knob, kr * 0.4, Color(1, 1, 1, 0.8))

		# Arrow on the rim pointing where the finger points.
		if st.vec.length() > DEAD and t > 0.3:
			var dir := st.vec.normalized()
			var perp := dir.orthogonal()
			var tip := st.rest + dir * (r + 22.0)
			var base := tip - dir * 24.0
			draw_colored_polygon(PackedVector2Array([
				tip, base + perp * 15.0, base - perp * 15.0]), Color(st.color, 0.9 * t))

		if t < 0.6:
			draw_string(font, st.rest + Vector2(-80, SMALL_R + 30), st.label,
				HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color(st.color, 0.8 * (1.0 - t)))


## Round DASH button: the rim fills up as the dash recharges.
func _draw_dash(font: Font) -> void:
	var ready := dash_ready >= 1.0
	var r := DASH_R * (0.9 if _dash_flash > 0.0 else 1.0)
	draw_circle(dash_rest, r, Color(DASH_COLOR, 0.35 if _dash_flash > 0.0 else (0.16 if ready else 0.06)))
	draw_arc(dash_rest, r, 0.0, TAU, 40, Color(DASH_COLOR, 0.25), 3.0)
	draw_arc(dash_rest, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(dash_ready, 0.0, 1.0), 40,
		Color(DASH_COLOR, 0.85 if ready else 0.5), 4.0)
	# Double chevron.
	var a := 0.9 if ready else 0.4
	for k in 2:
		var x := dash_rest.x - 12.0 + k * 14.0
		draw_polyline(PackedVector2Array([Vector2(x - 6, dash_rest.y - 13), Vector2(x + 6, dash_rest.y),
			Vector2(x - 6, dash_rest.y + 13)]), Color(DASH_COLOR, a), 4.0)
	draw_string(font, dash_rest + Vector2(-80, DASH_R + 30), "DASH",
		HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color(DASH_COLOR, 0.8))
