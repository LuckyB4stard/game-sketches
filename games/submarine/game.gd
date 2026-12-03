extends Node2D

## The dive: an empty cave to drive around in, with walls to get a feel
## for movement, look and fire controls. Set `sub` before adding it.

signal back_to_garage

const ShipScript = preload("res://ship.gd")
const ControlsScript = preload("res://controls.gd")

const WORLD := Rect2(0, 0, 3200, 2400)
const WALL := 80.0
const BULLET_LIFE := 1.2

var sub: Dictionary

var walls: Array[Rect2] = []
var bullets: Array[Dictionary] = []   # pos, vel, life, size
var sparks: Array[Dictionary] = []    # pos, vel, life
var bubbles: Array[Dictionary] = []   # pos, vel, life, r
var fire_timer := 0.0
var bubble_timer := 0.0

var ship: CharacterBody2D
var controls: Control
var fps_label: Label


func _ready() -> void:
	# The clear colour is the water, so no full-screen rectangle is drawn.
	RenderingServer.set_default_clear_color(Color(0.03, 0.12, 0.2))
	_build_walls()

	var ui := CanvasLayer.new()
	add_child(ui)
	controls = ControlsScript.new()
	ui.add_child(controls)

	ship = ShipScript.new()
	ship.controls = controls
	ship.sub = sub
	ship.position = WORLD.get_center()
	add_child(ship)

	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	cam.limit_left = int(WORLD.position.x) - 200
	cam.limit_top = int(WORLD.position.y) - 200
	cam.limit_right = int(WORLD.end.x) + 200
	cam.limit_bottom = int(WORLD.end.y) + 200
	ship.add_child(cam)

	var title := Label.new()
	title.text = "Submarine sketch"
	title.position = Vector2(24, 16)
	title.add_theme_font_size_override("font_size", 28)
	title.modulate = Color(1, 1, 1, 0.6)
	ui.add_child(title)

	fps_label = Label.new()
	fps_label.position = Vector2(24, 52)
	fps_label.add_theme_font_size_override("font_size", 22)
	fps_label.modulate = Color(1, 1, 1, 0.5)
	ui.add_child(fps_label)

	var garage := Button.new()
	garage.text = "Garage"
	garage.add_theme_font_size_override("font_size", 28)
	ui.add_child(garage)
	garage.anchor_left = 1.0
	garage.anchor_right = 1.0
	garage.offset_left = -190
	garage.offset_right = -20
	garage.offset_top = 16
	garage.offset_bottom = 76
	garage.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	garage.pressed.connect(func() -> void: back_to_garage.emit())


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


func _hits_wall(p: Vector2) -> bool:
	for r in walls:
		if r.has_point(p):
			return true
	return not WORLD.has_point(p)


func _process(delta: float) -> void:
	fps_label.text = "%d fps" % Engine.get_frames_per_second()
	if controls.portrait:
		return
	var dir := Vector2.from_angle(ship.rotation)

	# Firing.
	fire_timer = maxf(fire_timer - delta, 0.0)
	if controls.shooting and fire_timer <= 0.0:
		fire_timer = sub.fire_delay
		for gun: Vector2 in sub.guns:
			bullets.append({
				"pos": ship.position + gun.rotated(ship.rotation),
				"vel": dir * sub.bullet_speed + ship.velocity * 0.5,
				"life": BULLET_LIFE,
				"size": sub.bullet_size,
			})

	for i in range(bullets.size() - 1, -1, -1):
		var b := bullets[i]
		b.pos += b.vel * delta
		b.life -= delta
		if _hits_wall(b.pos):
			_burst(b.pos - b.vel.normalized() * 6.0, b.vel)
			bullets.remove_at(i)
		elif b.life <= 0.0:
			bullets.remove_at(i)

	# Bubbles from the propeller while thrusting.
	bubble_timer -= delta * (0.5 + ship.thrust * 3.0)
	if bubble_timer <= 0.0 and bubbles.size() < 30:
		bubble_timer = 0.12
		bubbles.append({
			"pos": ship.position - dir * 44.0 + Vector2(randf_range(-6, 6), randf_range(-6, 6)),
			"vel": -dir * (40.0 + ship.thrust * 80.0) + Vector2(randf_range(-15, 15), randf_range(-15, 15)),
			"life": randf_range(0.6, 1.2),
			"r": randf_range(2.0, 5.0),
		})

	_step(sparks, delta, 4.0)
	_step(bubbles, delta, 1.5)
	queue_redraw()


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
		draw_line(b.pos - d * 12.0 * sz, b.pos + d * 6.0 * sz, Color(1.0, 0.85, 0.35), 6.0 * sz)

	for s in sparks:
		draw_circle(s.pos, 3.0, Color(1.0, 0.8, 0.4, clampf(s.life * 3.0, 0.0, 1.0)))
