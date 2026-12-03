extends Node2D

## The dive: a cave with rock walls and one enemy sub of each preset. They
## roam until shot, then fight back for a few seconds. Torpedoes damage the
## part they hit; a sub whose hull reaches 0 sinks. Sunk enemies drop all
## their parts into your inventory (and a new one of that preset arrives
## later). Swap parts in the Garage (pauses the dive). If you sink,
## `died` is emitted and main.gd returns to the menu; the Menu button
## (tap twice to confirm) emits `left` and does the same.
##
## Set `start_parts` before adding it.

signal died
signal left

const ShipScript = preload("res://ship.gd")
const EnemyScript = preload("res://enemy.gd")
const ControlsScript = preload("res://controls.gd")
const GarageScript = preload("res://garage.gd")
const Subs = preload("res://subs.gd")
const UI = preload("res://ui.gd")

const WORLD := Rect2(0, 0, 3200, 2400)
const WALL := 80.0
const BULLET_LIFE := 2.4   # torpedoes are slow (subs.gd BULLET_SCALE): same range as before
const SENSOR_RAYS := 17
const RESPAWN_TIME := 20.0     # seconds until a sunk enemy's replacement arrives
const SINK_DELAY := 2.0        # seconds from sinking to the menu

var start_parts: Array = [0, 0, 0, 0]
var inventory: Array[Dictionary] = []   # {kind, index, hp}

var walls: Array[Rect2] = []
var bullets: Array[Dictionary] = []   # pos, vel, life, size, dmg, enemy (bool)
var sparks: Array[Dictionary] = []    # pos, vel, life
var bubbles: Array[Dictionary] = []   # pos, vel, life, r
var popups: Array[Dictionary] = []    # floating text: pos, text, color, life
var respawns: Array[Dictionary] = []  # preset, time
var fire_timer := 0.0
var bubble_timer := 0.0

var sensor_origin := Vector2.ZERO
var sensor_ends := PackedVector2Array()   # where each ray stops (wall, enemy or full range)
var sensor_hits := PackedVector2Array()   # rays that hit an enemy
var locked := false                       # an enemy is inside the cone

var ship: CharacterBody2D
var enemies: Array[CharacterBody2D] = []
var controls: Control
var sunk_time := -1.0                     # >= 0 once the player has sunk

var _hud: Control
var _fps_label: Label
var _garage_layer: CanvasLayer
var _died_sent := false
var _menu_button: Button
var _menu_confirm := 0.0                  # > 0 while "Leave dive?" waits for a second tap

## The player's built sub (see subs.gd).
var sub: Dictionary:
	get:
		return ship.sub


func _ready() -> void:
	# The clear colour is the water, so no full-screen rectangle is drawn.
	RenderingServer.set_default_clear_color(Color(0.03, 0.12, 0.2))
	_build_walls()

	var ui := CanvasLayer.new()
	add_child(ui)
	controls = ControlsScript.new()
	ui.add_child(controls)

	ship = ShipScript.new()
	ship.pilot = controls
	ship.set_parts(start_parts)
	ship.position = WORLD.get_center()
	add_child(ship)

	for i in Subs.PRESETS.size():
		_spawn_enemy(i, 700.0)

	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	cam.limit_left = int(WORLD.position.x) - 200
	cam.limit_top = int(WORLD.position.y) - 200
	cam.limit_right = int(WORLD.end.x) + 200
	cam.limit_bottom = int(WORLD.end.y) + 200
	ship.add_child(cam)

	# HUD: part health, inventory count, fps.
	_hud = Control.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	ui.add_child(_hud)
	_fps_label = Label.new()
	_fps_label.position = Vector2(24, 168)
	_fps_label.add_theme_font_size_override("font_size", 18)
	_fps_label.modulate = Color(1, 1, 1, 0.45)
	ui.add_child(_fps_label)

	var garage := UI.corner_button(ui, "Garage", 28, Vector2(1, 0), Rect2(-190, 16, 170, 60))
	garage.pressed.connect(_open_garage)
	_menu_button = UI.corner_button(ui, "Menu", 28, Vector2(1, 0), Rect2(-410, 16, 200, 60))
	_menu_button.pressed.connect(_on_menu_pressed)


## First tap asks, second tap (within 3 s) leaves the dive.
func _on_menu_pressed() -> void:
	if _menu_confirm > 0.0:
		left.emit()
	else:
		_menu_confirm = 3.0
		_menu_button.text = "Leave dive?"


func _build_walls() -> void:
	var w := WORLD.size.x
	var h := WORLD.size.y
	walls = [
		Rect2(0, 0, w, WALL), Rect2(0, h - WALL, w, WALL),
		Rect2(0, 0, WALL, h), Rect2(w - WALL, 0, WALL, h),
		Rect2(500, 400, 420, 120), Rect2(1150, 250, 120, 480),
		Rect2(2100, 380, 520, 150), Rect2(2650, 800, 140, 620),
		Rect2(420, 1100, 160, 720), Rect2(900, 1750, 620, 140),
		Rect2(1950, 1650, 160, 500), Rect2(2350, 1950, 520, 140),
		Rect2(1300, 860, 260, 90), Rect2(1850, 1120, 90, 260),
		Rect2(800, 900, 90, 90), Rect2(2200, 1000, 110, 110),
	]
	for r in walls:
		var body := StaticBody2D.new()
		body.position = r.get_center()
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = r.size
		shape.shape = rect
		body.add_child(shape)
		add_child(body)


func _spawn_enemy(preset: int, min_from_player: float) -> void:
	var e := EnemyScript.new()
	e.game = self
	e.preset = preset
	e.set_parts(Subs.PRESETS[preset].parts)
	e.position = random_free_point(min_from_player)
	e.rotation = randf() * TAU
	add_child(e)
	enemies.append(e)


## A random open spot (clear of rock), at least `min_from_player` away from the player.
func random_free_point(min_from_player: float) -> Vector2:
	var p := WORLD.get_center()
	for attempt in 50:
		p = Vector2(randf_range(WALL + 120, WORLD.size.x - WALL - 120),
			randf_range(WALL + 120, WORLD.size.y - WALL - 120))
		var clear := true
		for r in walls:
			if r.grow(90).has_point(p):
				clear = false
				break
		if clear and (ship == null or p.distance_to(ship.position) >= min_from_player):
			return p
	return p


## How far a ray from `o` along unit `d` gets before rock, capped at `max_len`.
func ray_dist(o: Vector2, d: Vector2, max_len: float) -> float:
	var t := max_len
	for r in walls:
		t = minf(t, _ray_rect(o, d, r))
	return t


## Fires all of `shooter`'s guns (unless they're broken).
func fire(shooter: CharacterBody2D, from_enemy: bool) -> void:
	if shooter.is_broken(2):
		return
	var s: Dictionary = shooter.sub
	var dir := Vector2.from_angle(shooter.rotation)
	for gun: Vector2 in s.guns:
		bullets.append({
			"pos": shooter.position + gun.rotated(shooter.rotation),
			"vel": dir * float(s.bullet_speed) + shooter.velocity * 0.5,
			"life": BULLET_LIFE,
			"size": s.bullet_size,
			"dmg": s.dmg,
			"enemy": from_enemy,
		})


func _hits_wall(p: Vector2) -> bool:
	for r in walls:
		if r.has_point(p):
			return true
	return not WORLD.has_point(p)


# --- Garage -----------------------------------------------------------------

func _open_garage() -> void:
	if _garage_layer or sunk_time >= 0.0:
		return
	get_tree().paused = true
	_garage_layer = CanvasLayer.new()
	_garage_layer.layer = 10
	_garage_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var g := GarageScript.new()
	g.game = self
	g.closed.connect(_close_garage, CONNECT_DEFERRED)
	_garage_layer.add_child(g)
	add_child(_garage_layer)


func _close_garage() -> void:
	if _garage_layer:
		_garage_layer.queue_free()
		_garage_layer = null
	controls.release_all()
	get_tree().paused = false


func _exit_tree() -> void:
	get_tree().paused = false


# --- Every frame ------------------------------------------------------------

func _process(delta: float) -> void:
	_fps_label.text = "%d fps" % Engine.get_frames_per_second()
	if _menu_confirm > 0.0:
		_menu_confirm -= delta
		if _menu_confirm <= 0.0:
			_menu_button.text = "Menu"
	_hud.queue_redraw()
	if controls.portrait:
		return

	if sunk_time >= 0.0:
		sunk_time += delta
		if sunk_time > SINK_DELAY and not _died_sent:
			_died_sent = true
			died.emit()
	else:
		_try_dash()
		_scan()
		# Firing: only while ARMED and the sensor sees an enemy.
		fire_timer = maxf(fire_timer - delta, 0.0)
		if controls.armed and locked and fire_timer <= 0.0:
			fire_timer = sub.fire_delay
			fire(ship, false)

	for i in range(respawns.size() - 1, -1, -1):
		respawns[i].time -= delta
		if respawns[i].time <= 0.0:
			_spawn_enemy(respawns[i].preset, 900.0)
			respawns.remove_at(i)

	_move_bullets(delta)
	_make_bubbles(delta)
	_step(sparks, delta, 4.0)
	_step(bubbles, delta, 1.5)
	for i in range(popups.size() - 1, -1, -1):
		popups[i].pos += Vector2(0, -40) * delta
		popups[i].life -= delta
		if popups[i].life <= 0.0:
			popups.remove_at(i)
	queue_redraw()


## DASH tapped: burst the way MOVE / ARMED points, or straight ahead if
## neither is held.
func _try_dash() -> void:
	controls.dash_ready = 1.0 - ship.dash_cd / ship.DASH_COOLDOWN
	if not controls.dash_pressed:
		return
	controls.dash_pressed = false
	var dir: Vector2 = controls.move_vec.normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.from_angle(ship.rotation)
	if ship.dash(dir):
		for i in 10:
			bubbles.append({
				"pos": ship.position - dir * 30.0 + Vector2(randf_range(-12, 12), randf_range(-12, 12)),
				"vel": -dir * randf_range(60, 200) + Vector2(randf_range(-30, 30), randf_range(-30, 30)),
				"life": randf_range(0.5, 1.0),
				"r": randf_range(2.0, 5.0),
			})


func _move_bullets(delta: float) -> void:
	for i in range(bullets.size() - 1, -1, -1):
		var b := bullets[i]
		b.pos += b.vel * delta
		b.life -= delta
		var hit := _hits_wall(b.pos)
		if not hit:
			var r: float = 4.0 * float(b.size)
			if b.enemy:
				if sunk_time < 0.0 and b.pos.distance_to(ship.position) < float(sub.radius) + r:
					hit = true
					ship.take_hit(b.pos, b.dmg)
					if ship.is_sunk():
						_sink()
			else:
				for e in enemies:
					if b.pos.distance_to(e.position) < float(e.sub.radius) + r:
						hit = true
						e.provoke()
						e.take_hit(b.pos, b.dmg)
						if e.is_sunk():
							_kill(e)
						break
		if hit:
			_burst(b.pos - b.vel.normalized() * 6.0, b.vel)
			bullets.remove_at(i)
		elif b.life <= 0.0:
			bullets.remove_at(i)


## Bubbles from every sub's propeller, more while thrusting.
func _make_bubbles(delta: float) -> void:
	bubble_timer -= delta
	if bubble_timer > 0.0:
		return
	bubble_timer = 0.06
	var subs: Array = enemies.duplicate()
	if sunk_time < 0.0:
		subs.append(ship)
	for s: CharacterBody2D in subs:
		if bubbles.size() >= 70 or randf() > 0.25 + s.thrust:
			continue
		var d := Vector2.from_angle(s.rotation)
		bubbles.append({
			"pos": s.position - d * 44.0 + Vector2(randf_range(-6, 6), randf_range(-6, 6)),
			"vel": -d * (40.0 + s.thrust * 80.0) + Vector2(randf_range(-15, 15), randf_range(-15, 15)),
			"life": randf_range(0.6, 1.2),
			"r": randf_range(2.0, 5.0),
		})


## An enemy sank: its parts go into the inventory (salvaged at full health)
## and a new one of the same preset comes later.
func _kill(e: CharacterBody2D) -> void:
	for k in 4:
		var idx := int(e.parts[k])
		inventory.append({"kind": k, "index": idx, "hp": Subs.max_hp(k, idx)})
	_explode(e.position, e.sub.color)
	popups.append({"pos": e.position + Vector2(0, -40), "life": 2.0, "color": Color(0.6, 1.0, 0.6),
		"text": "+4 parts (%s)" % Subs.PRESETS[e.preset].name})
	respawns.append({"preset": e.preset, "time": RESPAWN_TIME})
	enemies.erase(e)
	e.queue_free()


## The player sank: show it, calm the enemies, then back to the menu.
func _sink() -> void:
	sunk_time = 0.0
	_explode(ship.position, sub.color)
	ship.visible = false
	ship.process_mode = Node.PROCESS_MODE_DISABLED
	ship.collision_layer = 0
	controls.release_all()
	for e in enemies:
		e.angry = 0.0


func _explode(pos: Vector2, col: Color) -> void:
	for i in 40:
		sparks.append({
			"pos": pos + Vector2(randf_range(-15, 15), randf_range(-15, 15)),
			"vel": Vector2.from_angle(randf() * TAU) * randf_range(60, 420),
			"life": randf_range(0.4, 1.0),
		})
	for i in 20:
		bubbles.append({
			"pos": pos + Vector2(randf_range(-25, 25), randf_range(-25, 25)),
			"vel": Vector2.from_angle(randf() * TAU) * randf_range(20, 120),
			"life": randf_range(0.8, 1.6),
			"r": randf_range(3.0, 8.0),
		})


## Casts the sensor cone's rays: walls block them, enemies are targets.
## A broken sensor sees nothing.
func _scan() -> void:
	sensor_origin = ship.position + Vector2.from_angle(ship.rotation) * float(sub.nose) * 0.6
	sensor_ends.clear()
	sensor_hits.clear()
	locked = false
	if ship.is_broken(3):
		return
	var rng: float = sub.sensor_range
	var half: float = sub.sensor_half
	for i in SENSOR_RAYS:
		var d := Vector2.from_angle(ship.rotation + lerpf(-half, half, float(i) / (SENSOR_RAYS - 1)))
		# Rock stops the light (so enemies behind it stay hidden) but only
		# an enemy counts as a target.
		var t_wall := ray_dist(sensor_origin, d, rng)
		var t := t_wall
		for e in enemies:
			t = minf(t, _ray_circle(sensor_origin, d, e.position, float(e.sub.radius)))
		sensor_ends.append(sensor_origin + d * t)
		if t < t_wall:
			sensor_hits.append(sensor_origin + d * t)
	locked = not sensor_hits.is_empty()


## Distance along ray (o, unit d) to rect r, or INF if it misses.
func _ray_rect(o: Vector2, d: Vector2, r: Rect2) -> float:
	var tmin := -INF
	var tmax := INF
	for axis in 2:
		var oa := o[axis]
		var da := d[axis]
		var lo := r.position[axis]
		var hi := r.end[axis]
		if absf(da) < 0.000001:
			if oa < lo or oa > hi:
				return INF
		else:
			var t1 := (lo - oa) / da
			var t2 := (hi - oa) / da
			tmin = maxf(tmin, minf(t1, t2))
			tmax = minf(tmax, maxf(t1, t2))
			if tmin > tmax:
				return INF
	if tmax < 0.0:
		return INF
	return maxf(tmin, 0.0)


## Distance along ray (o, unit d) to a circle, or INF if it misses.
func _ray_circle(o: Vector2, d: Vector2, c: Vector2, r: float) -> float:
	var oc := c - o
	var along := oc.dot(d)
	var miss2 := oc.length_squared() - along * along
	if miss2 > r * r:
		return INF
	var t := along - sqrt(r * r - miss2)
	if t < 0.0:
		return 0.0 if along + sqrt(r * r - miss2) >= 0.0 else INF
	return t


func _step(list: Array[Dictionary], delta: float, drag: float) -> void:
	for i in range(list.size() - 1, -1, -1):
		var p := list[i]
		p.pos += p.vel * delta
		p.vel *= exp(-drag * delta)
		p.life -= delta
		if p.life <= 0.0:
			list.remove_at(i)


func _burst(pos: Vector2, vel: Vector2) -> void:
	var back := -vel.normalized()
	for i in 8:
		sparks.append({
			"pos": pos,
			"vel": back.rotated(randf_range(-1.3, 1.3)) * randf_range(80, 320),
			"life": randf_range(0.2, 0.45),
		})


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	var view := get_viewport_rect().size
	var center := get_viewport().get_camera_2d().get_screen_center_position() if get_viewport().get_camera_2d() else ship.position
	var vis := Rect2(center - view * 0.5, view).grow(60)

	# Rock beyond the cave edge (the camera can see a bit past it).
	for r in [Rect2(-400, -400, WORLD.size.x + 800, 400), Rect2(-400, WORLD.size.y, WORLD.size.x + 800, 400),
			Rect2(-400, 0, 400, WORLD.size.y), Rect2(WORLD.size.x, 0, 400, WORLD.size.y)]:
		if r.intersects(vis):
			draw_rect(r, Color(0.1, 0.22, 0.24))

	# Drifting specks fixed to the world, so movement is easy to see.
	var step := 150.0
	var gx0 := int(floor(vis.position.x / step))
	var gy0 := int(floor(vis.position.y / step))
	for gx in range(gx0, int(ceil(vis.end.x / step)) + 1):
		for gy in range(gy0, int(ceil(vis.end.y / step)) + 1):
			var hsh := absi(hash(Vector2i(gx, gy)))
			var off := Vector2(float(hsh % 90), float((hsh / 90) % 90))
			var r := 1.5 + float((hsh / 8100) % 3)
			draw_circle(Vector2(gx, gy) * step + off, r, Color(0.5, 0.75, 0.85, 0.18))

	# Sensor cone, stopped by walls. Brighter while armed, red when it sees an enemy.
	if sunk_time < 0.0 and sensor_ends.size() == SENSOR_RAYS:
		var c: Color = sub.sensor_color
		if locked and controls.armed:
			c = c.lerp(Color(1.0, 0.3, 0.25), 0.6)
		c.a = (0.18 if locked else 0.13) if controls.armed else 0.07
		var cols := PackedColorArray([c, c, c])
		for i in SENSOR_RAYS - 1:
			draw_primitive(PackedVector2Array([sensor_origin, sensor_ends[i], sensor_ends[i + 1]]),
				cols, PackedVector2Array())

	# Rock walls.
	for w in walls:
		if not w.intersects(vis):
			continue
		draw_rect(w, Color(0.13, 0.28, 0.3))
		draw_rect(w, Color(0.35, 0.6, 0.55), false, 3.0)

	for b in bubbles:
		draw_arc(b.pos, b.r, 0.0, TAU, 8, Color(0.75, 0.9, 1.0, clampf(b.life, 0.0, 0.6)), 1.5)

	for b in bullets:
		var d: Vector2 = b.vel.normalized()
		var sz: float = b.size
		var bc := Color(1.0, 0.4, 0.4) if b.enemy else Color(1.0, 0.85, 0.35)
		draw_line(b.pos - d * 12.0 * sz, b.pos + d * 6.0 * sz, bc, 6.0 * sz)

	# Where the sensor touches an enemy.
	var mark := Color(1.0, 0.4, 0.3, 0.8) if controls.armed else Color(sub.sensor_color, 0.5)
	for h in sensor_hits:
		draw_circle(h, 3.0, mark)

	for s in sparks:
		draw_circle(s.pos, 3.0, Color(1.0, 0.8, 0.4, clampf(s.life * 3.0, 0.0, 1.0)))

	var font := ThemeDB.fallback_font
	for p in popups:
		var c: Color = p.color
		c.a = clampf(p.life, 0.0, 1.0)
		draw_string_outline(font, p.pos - Vector2(150, 0), p.text, HORIZONTAL_ALIGNMENT_CENTER, 300, 26, 5,
			Color(0, 0, 0, c.a * 0.7))
		draw_string(font, p.pos - Vector2(150, 0), p.text, HORIZONTAL_ALIGNMENT_CENTER, 300, 26, c)

	# Arrows at the screen edge pointing to angry enemies that are off-screen.
	var inner := Rect2(center - view * 0.5, view).grow(-40)
	for e in enemies:
		if e.angry <= 0.0 or inner.grow(40).has_point(e.position):
			continue
		var to: Vector2 = e.position - center
		var p := center + to * minf(inner.size.x * 0.5 / maxf(absf(to.x), 1.0),
			inner.size.y * 0.5 / maxf(absf(to.y), 1.0))
		var dn := to.normalized()
		draw_colored_polygon(PackedVector2Array([p + dn * 18.0, p - dn * 10.0 + dn.orthogonal() * 13.0,
			p - dn * 10.0 - dn.orthogonal() * 13.0]), Color(1.0, 0.3, 0.25, 0.9))


func _draw_hud() -> void:
	var font := ThemeDB.fallback_font
	var vs := get_viewport_rect().size
	if controls.portrait:
		return
	_hud.draw_rect(Rect2(14, 12, 330, 150), Color(0, 0, 0, 0.3))
	UI.draw_part_hp(_hud, font, ship.parts, ship.hp, 24, 20, 310, 26, 20)
	_hud.draw_string(font, Vector2(24, 148), "Inventory: %d parts" % inventory.size(),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.75, 0.85, 0.95))
	if sunk_time >= 0.0:
		_hud.draw_string_outline(font, Vector2(0, vs.y * 0.42), "SUNK", HORIZONTAL_ALIGNMENT_CENTER,
			vs.x, 90, 10, Color(0, 0, 0, 0.7))
		_hud.draw_string(font, Vector2(0, vs.y * 0.42), "SUNK", HORIZONTAL_ALIGNMENT_CENTER,
			vs.x, 90, Color(1.0, 0.35, 0.3))
