extends Node2D

## The dive: the ocean floor (seabed.gd: sand, rocks, seaweed, coral) with
## sea creatures (subs.gd CREATURES: a few piranhas, one angler). They roam
## until shot, then fight back for a few seconds by lunging and biting
## (toothed jaws, see ship.gd start_bite()). Torpedoes damage the
## part they hit; a sub whose hull reaches 0 sinks. Sunk enemies drop all
## their parts into your inventory (and a new one of that kind arrives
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
const SeabedScript = preload("res://seabed.gd")
const UI = preload("res://ui.gd")

const WORLD := Rect2(0, 0, 4800, 3600)
const BULLET_LIFE := 2.4   # torpedoes are slow (subs.gd BULLET_SCALE): same range as before
const SENSOR_RAYS := 17
const RESPAWN_TIME := 20.0     # seconds until a sunk enemy's replacement arrives
const CREATURE_SPAWNS := [0, 0, 0, 1]   # subs.gd CREATURES: three piranhas, one angler
const SINK_DELAY := 2.0        # seconds from sinking to the menu
const BITE_REACH := 10.0       # how close the teeth must get to a hull
const BITE_KNOCK := 320.0      # how hard a bite shoves its victim
const SHAKE_MAX := 22.0        # px the camera jumps at full shake
const SHAKE_DECAY := 1.6       # shake lost per second
const TRAIL_TIME := 0.25       # a torpedo's trail = where it was this many seconds ago

var start_parts: Array = [0, 0, 0, 0]
var inventory: Array[Dictionary] = []   # {kind, index, hp}

var seabed := SeabedScript.new()
var bullets: Array[Dictionary] = []   # pos, vel, life, size, dmg, enemy (bool)
var sparks: Array[Dictionary] = []    # pos, vel, life
var bubbles: Array[Dictionary] = []   # pos, vel, life, r
var popups: Array[Dictionary] = []    # floating text: pos, text, color, life
var respawns: Array[Dictionary] = []  # preset, time
var fire_timer := 0.0
var bubble_timer := 0.0
var shake := 0.0                      # 0..1; the camera offset grows with its square

var sensor_origin := Vector2.ZERO
var sensor_ends := PackedVector2Array()   # where each ray stops (wall, enemy or full range)
var sensor_hits := PackedVector2Array()   # rays that hit an enemy
var locked := false                       # an enemy is inside the cone
var locked_enemy: CharacterBody2D         # the nearest one the cone sees

var ship: CharacterBody2D
var enemies: Array[CharacterBody2D] = []
var controls: Control
var sunk_time := -1.0                     # >= 0 once the player has sunk

var _hud: Control
var _cam: Camera2D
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
	RenderingServer.set_default_clear_color(SeabedScript.SAND)
	seabed.generate(WORLD, WORLD.get_center(), 300.0)
	seabed.add_bodies(self)
	seabed.add_meshes(self)

	var ui := CanvasLayer.new()
	add_child(ui)
	controls = ControlsScript.new()
	ui.add_child(controls)

	ship = ShipScript.new()
	ship.pilot = controls
	ship.set_parts(start_parts)
	ship.position = WORLD.get_center()
	add_child(ship)

	for i in CREATURE_SPAWNS:
		_spawn_enemy(i, 700.0)

	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	cam.limit_left = int(WORLD.position.x) - 200
	cam.limit_top = int(WORLD.position.y) - 200
	cam.limit_right = int(WORLD.end.x) + 200
	cam.limit_bottom = int(WORLD.end.y) + 200
	ship.add_child(cam)
	_cam = cam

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


func _spawn_enemy(preset: int, min_from_player: float) -> void:
	var e := EnemyScript.new()
	e.game = self
	e.preset = preset
	e.set_parts(Subs.CREATURES[preset].parts)
	e.position = random_free_point(min_from_player)
	e.rotation = randf() * TAU
	add_child(e)
	enemies.append(e)


## A random open spot (clear of rock), at least `min_from_player` away from the player.
func random_free_point(min_from_player: float) -> Vector2:
	var p := WORLD.get_center()
	for attempt in 50:
		p = Vector2(randf_range(200, WORLD.size.x - 200), randf_range(200, WORLD.size.y - 200))
		if not seabed.near_rock(p, 90.0) and (ship == null or p.distance_to(ship.position) >= min_from_player):
			return p
	return p


## How far a ray from `o` along unit `d` gets before rock, capped at `max_len`.
func ray_dist(o: Vector2, d: Vector2, max_len: float) -> float:
	return seabed.ray_dist(o, d, max_len)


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
	return seabed.is_rock(p)


# --- Garage -----------------------------------------------------------------

func _open_garage() -> void:
	if _garage_layer or sunk_time >= 0.0:
		return
	get_tree().paused = true
	shake = 0.0
	_cam.offset = Vector2.ZERO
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
			if sub.bite.is_empty():
				fire_timer = sub.fire_delay
				fire(ship, false)
			else:
				# Jaws: lunge once the target is within reach.
				var to: Vector2 = locked_enemy.position - ship.position
				var gap: float = to.length() - float(locked_enemy.sub.radius)
				if gap < float(sub.bite.range) and ship.start_bite(to, locked_enemy):
					fire_timer = sub.fire_delay

	for i in range(respawns.size() - 1, -1, -1):
		respawns[i].time -= delta
		if respawns[i].time <= 0.0:
			_spawn_enemy(respawns[i].preset, 900.0)
			respawns.remove_at(i)

	_move_bullets(delta)
	_check_bites()
	_shake_camera(delta)
	_make_bubbles(delta)
	_step(sparks, delta, 4.0)
	_step(bubbles, delta, 1.5)
	for i in range(popups.size() - 1, -1, -1):
		popups[i].pos += Vector2(0, -40) * delta
		popups[i].life -= delta
		if popups[i].life <= 0.0:
			popups.remove_at(i)
	queue_redraw()


## Shake the camera by `amount` (0..1). A bigger shake replaces a smaller
## one instead of piling up, so rapid fire doesn't turn into a blur.
func add_shake(amount: float) -> void:
	shake = clampf(maxf(shake, amount), 0.0, 1.0)


func _shake_camera(delta: float) -> void:
	shake = maxf(shake - SHAKE_DECAY * delta, 0.0)
	var k := shake * shake * SHAKE_MAX
	_cam.offset = Vector2(randf_range(-k, k), randf_range(-k, k))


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
					add_shake(0.25 + float(b.dmg) / 60.0)
					if ship.is_sunk():
						_sink()
			else:
				for e in enemies:
					if b.pos.distance_to(e.position) < float(e.sub.radius) + r:
						hit = true
						e.provoke()
						e.take_hit(b.pos, b.dmg)
						add_shake(0.12 + float(b.dmg) / 150.0)
						if e.is_sunk():
							_kill(e)
						break
		if hit:
			_burst(b.pos - b.vel.normalized() * 6.0, b.vel)
			bullets.remove_at(i)
		elif b.life <= 0.0:
			bullets.remove_at(i)


## Lunging subs bite the first target their teeth touch: enemies bite the
## player, the player (with jaws fitted) bites enemies.
func _check_bites() -> void:
	if sunk_time < 0.0 and ship.lunge_time > 0.0:
		for e in enemies:
			if _try_bite(ship, e):
				e.provoke()
				if e.is_sunk():
					_kill(e)
				break
	for e in enemies:
		if sunk_time < 0.0 and e.lunge_time > 0.0 and _try_bite(e, ship) and ship.is_sunk():
			_sink()


func _try_bite(biter: CharacterBody2D, victim: CharacterBody2D) -> bool:
	var m: Vector2 = biter.mouth_pos()
	if m.distance_to(victim.position) > float(victim.sub.radius) + BITE_REACH:
		return false
	victim.take_hit(m, biter.sub.dmg)
	# Getting bitten shakes hard; landing your own bite a little.
	if victim == ship:
		add_shake(0.35 + float(biter.sub.dmg) / 60.0)
	else:
		add_shake(0.3)
	victim.velocity += biter.lunge_dir * BITE_KNOCK
	biter.bite_landed()
	_burst(m, -biter.lunge_dir * 200.0)
	_burst(m, biter.lunge_dir.orthogonal() * 200.0)
	return true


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
			"pos": s.position + d * float(s.sub.rear) + Vector2(randf_range(-6, 6), randf_range(-6, 6)),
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
	add_shake(0.45 + float(e.sub.radius) / 150.0)
	popups.append({"pos": e.position + Vector2(0, -40), "life": 2.0, "color": Color(0.6, 1.0, 0.6),
		"text": "+4 parts (%s)" % Subs.CREATURES[e.preset].name})
	respawns.append({"preset": e.preset, "time": RESPAWN_TIME})
	enemies.erase(e)
	e.queue_free()


## The player sank: show it, calm the enemies, then back to the menu.
func _sink() -> void:
	sunk_time = 0.0
	_explode(ship.position, sub.color)
	add_shake(1.0)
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
	locked_enemy = null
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
		var seen: CharacterBody2D = null
		for e in enemies:
			var te := _ray_circle(sensor_origin, d, e.position, float(e.sub.radius))
			if te < t:
				t = te
				seen = e
		sensor_ends.append(sensor_origin + d * t)
		if seen:
			sensor_hits.append(sensor_origin + d * t)
			if locked_enemy == null or seen.position.distance_to(sensor_origin) \
					< locked_enemy.position.distance_to(sensor_origin):
				locked_enemy = seen
	locked = not sensor_hits.is_empty()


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

	for b in bubbles:
		draw_arc(b.pos, b.r, 0.0, TAU, 8, Color(0.75, 0.9, 1.0, clampf(b.life, 0.0, 0.6)), 1.5)

	# Torpedoes: fading trail, soft glow (just see-through circles, no real
	# light) and a bright core.
	for b in bullets:
		if not vis.has_point(b.pos):
			continue
		var speed: float = b.vel.length()
		var d: Vector2 = b.vel / maxf(speed, 1.0)
		var sz: float = b.size
		var bc := Color(1.0, 0.4, 0.4) if b.enemy else Color(1.0, 0.85, 0.35)
		# Trail never reaches back past the muzzle.
		var tl := minf(speed * TRAIL_TIME, (BULLET_LIFE - float(b.life)) * speed)
		var n := d.orthogonal() * 4.5 * sz
		draw_polygon(PackedVector2Array([b.pos + n, b.pos - n, b.pos - d * tl]),
			PackedColorArray([Color(bc, 0.55), Color(bc, 0.55), Color(bc, 0.0)]))
		draw_circle(b.pos, 15.0 * sz, Color(bc, 0.1))
		draw_circle(b.pos, 9.0 * sz, Color(bc, 0.22))
		draw_line(b.pos - d * 12.0 * sz, b.pos + d * 6.0 * sz, bc, 6.0 * sz)
		draw_line(b.pos - d * 8.0 * sz, b.pos + d * 4.0 * sz, bc.lerp(Color.WHITE, 0.6), 2.5 * sz)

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
