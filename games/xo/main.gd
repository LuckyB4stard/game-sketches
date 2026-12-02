extends Node2D

## XO – tic-tac-toe for two players on one phone, with way too many effects.
## Everything is drawn in _draw(); no extra nodes needed.

const X_COLOR := Color(1.0, 0.25, 0.45)
const O_COLOR := Color(0.2, 0.85, 1.0)
const BG_COLOR := Color(0.05, 0.04, 0.09)
const LINES := [
	[0, 1, 2], [3, 4, 5], [6, 7, 8],
	[0, 3, 6], [1, 4, 7], [2, 5, 8],
	[0, 4, 8], [2, 4, 6],
]
const MAX_PARTICLES := 2000
const Share = preload("res://share/share.gd")

var board: Array[int] = []        # 0 empty, 1 X, 2 O
var cell_age: Array[float] = []   # seconds since the mark was placed
var shattered: Array[bool] = []   # mark was blown to bits
var cell_wobble: Array[float] = []
var turn := 1
var starter := 1
var game_over := false
var winner := 0                   # 0 = draw
var win_line: Array = []
var win_line_t := 0.0
var end_time := 0.0
var restart_lock := 1.2
var scores := {0: 0, 1: 0, 2: 0}

var particles: Array = []
var rings: Array = []
var events: Array = []
var trauma := 0.0
var shake_offset := Vector2.ZERO
var shake_rot := 0.0
var flash := 0.0
var flash_color := Color.WHITE
var time := 0.0
var font: Font

# Sound: every effect is synthesised in code at startup (no audio files).
const RATE := 22050
var sounds := {}
var players: Array[AudioStreamPlayer] = []
var next_player := 0

var board_rect := Rect2()
var cell_size := 100.0
var base_xf := Transform2D.IDENTITY


func _ready() -> void:
	font = ThemeDB.fallback_font
	_build_sounds()
	_add_share_button()
	_reset()


## Small "Share" button in the top-right corner (the only screen is the board).
func _add_share_button() -> void:
	var b := Button.new()
	b.text = "Share"
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 30)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color(0.85, 0.8, 1.0))
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.14 if st == "pressed" else 0.06)
		sb.border_color = Color(0.75, 0.7, 1.0, 0.45)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(35)
		b.add_theme_stylebox_override(st, sb)
	var ui := CanvasLayer.new()  # anchors need a screen-sized parent, Node2D has none
	add_child(ui)
	ui.add_child(b)
	# Top-right corner: 150 x 70, 24 px from the edges.
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -174
	b.offset_right = -24
	b.offset_top = 24
	b.offset_bottom = 94
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	Share.attach(b)


func _reset() -> void:
	board.clear()
	cell_age.clear()
	shattered.clear()
	cell_wobble.clear()
	for i in 9:
		board.append(0)
		cell_age.append(0.0)
		shattered.append(false)
		cell_wobble.append(0.0)
	events.clear()
	game_over = false
	winner = 0
	win_line = []
	win_line_t = 0.0
	end_time = 0.0
	turn = starter
	starter = 3 - starter
	Engine.time_scale = 1.0
	_layout()
	_ring(board_rect.get_center(), _color(turn), cell_size * 2.5, 0.6)


# ---------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	# Touch is emulated as mouse by default, so this covers phone and PC.
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if game_over:
		if end_time > restart_lock:
			_sfx("whoosh", 1.0, -4.0)
			_reset()
		return
	if not board_rect.has_point(event.position):
		return
	var local: Vector2 = event.position - board_rect.position
	var cx := clampi(int(local.x / cell_size), 0, 2)
	var cy := clampi(int(local.y / cell_size), 0, 2)
	var i := cy * 3 + cx
	if board[i] != 0:
		# Occupied: angry little wobble.
		cell_wobble[i] = 1.0
		_add_trauma(0.25)
		_vibrate(15)
		_sfx("bonk", randf_range(0.9, 1.1))
		return
	_place(i)


func _place(i: int) -> void:
	board[i] = turn
	cell_age[i] = 0.0
	var c := _cell_center(i)
	var col := _color(turn)
	_explode(c, col, 35, 550.0)
	_explode(c, Color.WHITE, 10, 300.0)
	_ring(c, col, cell_size * 0.9, 0.35)
	_add_trauma(0.4)
	flash = 0.15
	flash_color = col
	_vibrate(30)
	_sfx("place_x" if turn == 1 else "place_o", randf_range(0.92, 1.08))
	_sfx("thump", randf_range(0.9, 1.1), -2.0)

	var line := _check_win()
	if line.size() > 0:
		_win(line)
	elif not board.has(0):
		_tie()
	else:
		turn = 3 - turn


func _check_win() -> Array:
	for l in LINES:
		if board[l[0]] != 0 and board[l[0]] == board[l[1]] and board[l[1]] == board[l[2]]:
			return l
	return []


# ---------------------------------------------------------------- endings

func _win(line: Array) -> void:
	game_over = true
	winner = turn
	win_line = line
	win_line_t = 0.0
	end_time = 0.0
	restart_lock = 1.3
	scores[winner] += 1
	var col := _color(winner)

	# Dramatic slow motion, restored on a real-time timer.
	Engine.time_scale = 0.3
	get_tree().create_timer(0.7, true, false, true).timeout.connect(_end_slowmo)

	for k in 3:
		_schedule(0.12 + k * 0.12, _win_burst.bind(int(line[k]), col))
	_schedule(0.55, _win_finale.bind(col))


func _win_burst(idx: int, col: Color) -> void:
	var c := _cell_center(idx)
	_explode(c, col, 80, 950.0)
	_explode(c, Color.WHITE, 25, 600.0)
	_ring(c, col, cell_size * 1.6, 0.5)
	_add_trauma(0.55)
	_vibrate(40)
	_sfx("boom", 0.8 + 0.2 * win_line.find(idx), -3.0)


func _win_finale(col: Color) -> void:
	var center := board_rect.get_center()
	_explode(center, col, 220, 1500.0)
	_explode(center, Color.WHITE, 60, 1100.0)
	_explode(center, Color(1.0, 0.8, 0.2), 80, 1200.0)
	_ring(center, Color.WHITE, cell_size * 5.0, 0.8)
	_ring(center, col, cell_size * 4.0, 1.0)
	_add_trauma(1.0)
	flash = 0.9
	flash_color = Color.WHITE
	_vibrate(250)
	_sfx("big_boom", 1.0, 2.0)
	_schedule(0.15, _sfx.bind("fanfare", 1.0, -3.0))
	# The loser's marks get blown away.
	for j in 9:
		if board[j] != 0 and board[j] != winner:
			_shatter(j)


func _tie() -> void:
	game_over = true
	winner = 0
	end_time = 0.0
	restart_lock = 1.6
	scores[0] += 1
	var order := range(9)
	order.shuffle()
	for k in order.size():
		_schedule(0.1 + k * 0.08, _tie_pop.bind(int(order[k])))
	_schedule(0.95, _tie_finale)


func _tie_pop(idx: int) -> void:
	_shatter(idx)
	_add_trauma(0.35)
	_vibrate(20)


func _tie_finale() -> void:
	var center := board_rect.get_center()
	_explode(center, X_COLOR, 120, 1300.0)
	_explode(center, O_COLOR, 120, 1300.0)
	_ring(center, Color.WHITE, cell_size * 5.0, 0.8)
	_add_trauma(0.9)
	flash = 0.7
	flash_color = Color(0.8, 0.6, 1.0)
	_vibrate(200)
	_sfx("big_boom", 0.85, 1.0)
	_schedule(0.2, _sfx.bind("sad", 1.0, -3.0))


func _end_slowmo() -> void:
	Engine.time_scale = 1.0


func _shatter(i: int) -> void:
	if shattered[i] or board[i] == 0:
		return
	shattered[i] = true
	_sfx("shatter", randf_range(0.8, 1.25), -4.0)
	var c := _cell_center(i)
	var col := _color(board[i])
	var r := cell_size * 0.3
	# Spawn particles along the shape of the mark so it looks like it breaks apart.
	for n in 40:
		var p := Vector2.ZERO
		if board[i] == 1:
			var t := randf_range(-1.0, 1.0)
			var diag: Vector2 = Vector2(t, t) if n % 2 == 0 else Vector2(t, -t)
			p = c + diag * r
		else:
			p = c + Vector2.RIGHT.rotated(randf() * TAU) * r
		var dir: Vector2 = (p - c).normalized() if p != c else Vector2.UP
		var v := dir * randf_range(200.0, 700.0) + Vector2(randf_range(-150, 150), randf_range(-400, 0))
		_spawn(p, v, col, randf_range(6.0, 14.0), randf_range(0.6, 1.4))
	_ring(c, col, cell_size * 0.8, 0.3)


# ---------------------------------------------------------------- effects

func _explode(pos: Vector2, col: Color, count: int, speed: float) -> void:
	for n in count:
		var v := Vector2.RIGHT.rotated(randf() * TAU) * speed * randf_range(0.15, 1.0)
		var c := col.lerp(Color.WHITE, randf() * 0.3)
		_spawn(pos, v, c, randf_range(3.0, 12.0), randf_range(0.4, 1.2))


func _spawn(pos: Vector2, vel: Vector2, col: Color, size: float, life: float) -> void:
	if particles.size() >= MAX_PARTICLES:
		particles.pop_front()
	particles.append({
		"p": pos, "v": vel, "c": col, "s": size,
		"life": life, "max": life, "spark": randf() < 0.45,
	})


func _ring(pos: Vector2, col: Color, max_r: float, life: float) -> void:
	rings.append({"p": pos, "c": col, "r": max_r, "life": life, "max": life})


func _add_trauma(amount: float) -> void:
	trauma = minf(trauma + amount, 1.0)


func _schedule(delay: float, f: Callable) -> void:
	events.append({"t": delay, "f": f})


func _vibrate(ms: int) -> void:
	Input.vibrate_handheld(ms)


# ---------------------------------------------------------------- sound

func _sfx(sound: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not sounds.has(sound):
		return
	var pl := players[next_player]
	next_player = (next_player + 1) % players.size()
	pl.stream = sounds[sound]
	# Sounds drop in pitch during the slow-motion win moment.
	pl.pitch_scale = pitch * lerpf(0.6, 1.0, Engine.time_scale)
	pl.volume_db = volume_db
	pl.play()


func _build_sounds() -> void:
	for n in 16:
		var pl := AudioStreamPlayer.new()
		add_child(pl)
		players.append(pl)
	#                       dur   f_start f_end noise decay square lowpass
	sounds["place_x"] = _synth(0.18, 900.0, 450.0, 0.1, 2.0, true, 0.5)
	sounds["place_o"] = _synth(0.2, 500.0, 760.0, 0.05, 2.0, false, 0.7)
	sounds["thump"] = _synth(0.25, 140.0, 40.0, 0.4, 3.0, false, 0.2)
	sounds["bonk"] = _synth(0.16, 150.0, 110.0, 0.0, 1.5, true, 0.25)
	sounds["boom"] = _synth(0.7, 100.0, 30.0, 0.85, 2.5, false, 0.3)
	sounds["big_boom"] = _synth(1.8, 80.0, 20.0, 0.9, 1.8, false, 0.2)
	sounds["shatter"] = _synth(0.35, 2400.0, 1600.0, 0.85, 3.0, false, 0.9)
	sounds["whoosh"] = _synth(0.4, 300.0, 900.0, 0.95, 1.2, false, 0.08)
	# C E G C' arpeggio for a win, a sad slide down for a draw.
	sounds["fanfare"] = _melody([523.3, 659.3, 784.0, 1046.5], [0.1, 0.1, 0.1, 0.45])
	sounds["sad"] = _melody([392.0, 370.0, 349.2, 311.1], [0.18, 0.18, 0.18, 0.6])


## One sweep from f0 to f1 mixed with noise, a fading envelope and a simple
## low-pass filter that closes over time (makes explosions rumble).
func _synth(dur: float, f0: float, f1: float, noise: float, decay: float, square: bool, lowpass: float) -> AudioStreamWAV:
	var n := int(RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	var filtered := 0.0
	for i in n:
		var t := float(i) / n
		phase += f0 * pow(f1 / f0, t) / RATE
		var tone := sin(phase * TAU)
		if square:
			tone = 0.6 if fmod(phase, 1.0) < 0.5 else -0.6
		var raw := lerpf(tone, randf_range(-1.0, 1.0), noise)
		filtered += (raw - filtered) * lowpass * (1.0 - 0.7 * t)
		var env := pow(1.0 - t, decay) * minf(i / (RATE * 0.004), 1.0)
		data.encode_s16(i * 2, int(clampf(filtered * env * 1.4, -1.0, 1.0) * 32000.0))
	return _wav(data)


## Square-wave notes played one after another.
func _melody(freqs: Array, durs: Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	var offset := 0
	for k in freqs.size():
		var f: float = freqs[k]
		var n := int(RATE * float(durs[k]))
		data.resize(data.size() + n * 2)
		var phase := 0.0
		for i in n:
			var t := float(i) / n
			phase += f * (1.0 + 0.01 * sin(i * 0.004)) / RATE
			var tone := 0.35 if fmod(phase, 1.0) < 0.5 else -0.35
			tone += 0.15 * sin(phase * TAU * 2.0)
			var env := minf(i / (RATE * 0.005), 1.0) * (1.0 - t * 0.6)
			data.encode_s16(offset, int(clampf(tone * env, -1.0, 1.0) * 32000.0))
			offset += 2
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


# ---------------------------------------------------------------- update

func _process(delta: float) -> void:
	time += delta
	_layout()

	for i in 9:
		cell_age[i] += delta
		cell_wobble[i] = maxf(cell_wobble[i] - delta * 3.0, 0.0)
	if game_over:
		end_time += delta
		win_line_t += delta

	# Timed events (callbacks may schedule more, so swap the list first).
	var due: Array = []
	var keep: Array = []
	for e in events:
		e["t"] -= delta
		if e["t"] <= 0.0:
			due.append(e)
		else:
			keep.append(e)
	events = keep
	for e in due:
		var f: Callable = e["f"]
		f.call()

	# Particles.
	var alive: Array = []
	for p in particles:
		p["life"] -= delta
		if p["life"] <= 0.0:
			continue
		var v: Vector2 = p["v"]
		v *= maxf(1.0 - 1.8 * delta, 0.0)
		v.y += 900.0 * delta
		p["v"] = v
		p["p"] += v * delta
		alive.append(p)
	particles = alive

	var alive_rings: Array = []
	for r in rings:
		r["life"] -= delta
		if r["life"] > 0.0:
			alive_rings.append(r)
	rings = alive_rings

	# Screen shake: trauma squared feels punchier.
	trauma = maxf(trauma - delta * 1.4, 0.0)
	var amt := trauma * trauma
	shake_offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 45.0 * amt
	shake_rot = randf_range(-1, 1) * 0.09 * amt
	flash = maxf(flash - delta * 2.5, 0.0)

	queue_redraw()


func _layout() -> void:
	var vs := get_viewport_rect().size
	var side := minf(vs.x * 0.88, vs.y * 0.58)
	cell_size = side / 3.0
	board_rect = Rect2(Vector2((vs.x - side) * 0.5, (vs.y - side) * 0.5 + vs.y * 0.02), Vector2(side, side))


func _cell_center(i: int) -> Vector2:
	return board_rect.position + Vector2((i % 3) + 0.5, floori(i / 3.0) + 0.5) * cell_size


func _color(player: int) -> Color:
	return X_COLOR if player == 1 else O_COLOR


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var vs := get_viewport_rect().size
	var center := vs * 0.5

	# Background (unshaken, oversized so rotation never shows edges).
	var bg := BG_COLOR.lerp(_color(turn), 0.06 + 0.03 * sin(time * 3.0))
	if game_over and winner != 0:
		bg = BG_COLOR.lerp(_color(winner), 0.12 + 0.08 * sin(time * 8.0))
	draw_rect(Rect2(-vs, vs * 3.0), bg)

	# Everything else is shaken: rotate around the screen center, then offset.
	base_xf = Transform2D(shake_rot, center + shake_offset - center.rotated(shake_rot))
	draw_set_transform_matrix(base_xf)

	_draw_grid()
	_draw_marks()
	_draw_win_line()
	_draw_rings()
	_draw_particles()
	_draw_hud(vs)

	# Flash overlay.
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if flash > 0.0:
		var fc := flash_color
		fc.a = clampf(flash, 0.0, 1.0) * 0.6
		draw_rect(Rect2(-vs, vs * 3.0), fc)


func _draw_grid() -> void:
	var col := Color(0.75, 0.7, 1.0).lerp(_color(turn), 0.35)
	var pulse := 0.5 + 0.5 * sin(time * 4.0)
	var glow := col
	glow.a = 0.12 + 0.08 * pulse
	var p := board_rect.position
	var s := board_rect.size.x
	var pad := cell_size * 0.08
	for k in [1, 2]:
		var off: float = k * cell_size
		var a1 := p + Vector2(off, pad)
		var b1 := p + Vector2(off, s - pad)
		var a2 := p + Vector2(pad, off)
		var b2 := p + Vector2(s - pad, off)
		draw_line(a1, b1, glow, 22.0)
		draw_line(a2, b2, glow, 22.0)
		draw_line(a1, b1, col, 6.0)
		draw_line(a2, b2, col, 6.0)


func _draw_marks() -> void:
	for i in 9:
		if board[i] == 0 or shattered[i]:
			continue
		var age := cell_age[i]
		# Elastic pop-in.
		var s := minf(age * 9.0, 1.0) * (1.0 + sin(age * 18.0) * exp(-age * 6.0) * 0.5)
		var c := _cell_center(i)
		if cell_wobble[i] > 0.0:
			c.x += sin(time * 60.0) * 10.0 * cell_wobble[i]
		var col := _color(board[i])
		var winning := game_over and winner == board[i] and win_line.has(i)
		if winning:
			s *= 1.0 + 0.12 * sin(time * 14.0)
			col = col.lerp(Color.WHITE, 0.3 + 0.3 * sin(time * 20.0))
		var r := cell_size * 0.3 * s
		var w := cell_size * 0.09
		var glow := col
		glow.a = 0.25
		if board[i] == 1:
			var rot := (1.0 - minf(age * 5.0, 1.0)) * PI
			var d1 := Vector2(r, r).rotated(rot)
			var d2 := Vector2(r, -r).rotated(rot)
			draw_line(c - d1, c + d1, glow, w * 2.6)
			draw_line(c - d2, c + d2, glow, w * 2.6)
			draw_line(c - d1, c + d1, col, w)
			draw_line(c - d2, c + d2, col, w)
		else:
			draw_arc(c, r, 0.0, TAU, 48, glow, w * 2.6)
			draw_arc(c, r, 0.0, TAU, 48, col, w)


func _draw_win_line() -> void:
	if win_line.is_empty():
		return
	var a := _cell_center(win_line[0])
	var b := _cell_center(win_line[2])
	var dir := (b - a).normalized()
	a -= dir * cell_size * 0.45
	b += dir * cell_size * 0.45
	var t := clampf(win_line_t / 0.35, 0.0, 1.0)
	var end := a.lerp(b, t)
	var col := _color(winner)
	var flicker := 1.0 + 0.25 * sin(time * 40.0)
	var glow := col
	glow.a = 0.35
	draw_line(a, end, glow, 40.0 * flicker)
	draw_line(a, end, col, 18.0 * flicker)
	draw_line(a, end, Color.WHITE, 6.0)


func _draw_rings() -> void:
	for r in rings:
		var k: float = 1.0 - r["life"] / r["max"]
		var grow := 1.0 - pow(1.0 - k, 3.0)
		var col: Color = r["c"]
		col.a = 1.0 - k
		draw_arc(r["p"], r["r"] * grow, 0.0, TAU, 64, col, 4.0 + 16.0 * (1.0 - k))


func _draw_particles() -> void:
	for p in particles:
		var k: float = p["life"] / p["max"]
		var col: Color = p["c"]
		col.a = clampf(k * 1.5, 0.0, 1.0)
		var pos: Vector2 = p["p"]
		var size: float = p["s"] * (0.3 + 0.7 * k)
		if p["spark"]:
			var v: Vector2 = p["v"]
			draw_line(pos, pos - v * 0.035, col, maxf(size * 0.5, 2.0))
		else:
			draw_circle(pos, size, col)


func _draw_hud(vs: Vector2) -> void:
	var top := board_rect.position.y
	var bottom := board_rect.end.y

	# Title.
	var title_y := top * 0.3
	_text("X", Vector2(vs.x * 0.5 - 45, title_y), 110, X_COLOR, 1.0 + 0.05 * sin(time * 3.0), -0.1)
	_text("O", Vector2(vs.x * 0.5 + 45, title_y), 110, O_COLOR, 1.0 + 0.05 * sin(time * 3.0 + PI), 0.1)

	# Turn / result.
	var msg_pos := Vector2(vs.x * 0.5, top * 0.72)
	if game_over:
		var k := clampf(end_time / 0.25, 0.0, 1.0)
		var punch := 2.5 - 1.5 * k + 0.08 * sin(time * 10.0)
		var text := "DRAW!" if winner == 0 else ("X WINS!" if winner == 1 else "O WINS!")
		var col := Color(0.85, 0.7, 1.0) if winner == 0 else _color(winner)
		_text(text, msg_pos, 72, col, punch, 0.05 * sin(time * 7.0))
	else:
		var who := "X" if turn == 1 else "O"
		_text("%s's turn" % who, msg_pos, 52, _color(turn), 1.0 + 0.04 * sin(time * 5.0))

	# Scores.
	var score_y := bottom + (vs.y - bottom) * 0.35
	_text("X  %d" % scores[1], Vector2(vs.x * 0.25, score_y), 48, X_COLOR)
	_text("draw  %d" % scores[0], Vector2(vs.x * 0.5, score_y), 36, Color(0.7, 0.65, 0.85))
	_text("O  %d" % scores[2], Vector2(vs.x * 0.75, score_y), 48, O_COLOR)

	if game_over and end_time > restart_lock:
		var a := 0.5 + 0.5 * sin(time * 5.0)
		_text("tap to play again", Vector2(vs.x * 0.5, bottom + (vs.y - bottom) * 0.65), 40, Color(1, 1, 1, a))


func _text(s: String, pos: Vector2, size: int, col: Color, sc := 1.0, rot := 0.0) -> void:
	draw_set_transform_matrix(base_xf * Transform2D(rot, Vector2(sc, sc), 0.0, pos))
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var shadow := Color(0, 0, 0, 0.5 * col.a)
	draw_string(font, Vector2(-w * 0.5 + 4, size * 0.35 + 4), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, shadow)
	draw_string(font, Vector2(-w * 0.5, size * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
	draw_set_transform_matrix(base_xf)
