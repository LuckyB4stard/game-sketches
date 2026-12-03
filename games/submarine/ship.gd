extends CharacterBody2D

## The submarine. Faces +x at rotation 0. Reads controls from `controls`.

const ACCEL := 1100.0     # thrust; top speed is about ACCEL / DRAG
const DRAG := 2.4         # water drag, per second
const TURN := 5.5         # turn speed, radians per second
const BACKWARD := 0.55    # thrust multiplier when moving against the nose

var controls: Node
var thrust := 0.0
var _prop := 0.0


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 26.0
	shape.shape = circle
	add_child(shape)


# Runs every rendered frame (not at the fixed physics rate) so movement
# stays smooth on 90/120 Hz phone screens.
func _process(delta: float) -> void:
	if controls.portrait:
		return
	var move: Vector2 = controls.move_vec
	var aim: Vector2 = controls.aim_vec
	thrust = move.length()

	# Face where LOOK/FIRE points; otherwise face where we're going.
	var target := rotation
	if aim != Vector2.ZERO:
		target = aim.angle()
	elif thrust > 0.1:
		target = move.angle()
	rotation = rotate_toward(rotation, target, TURN * delta)

	# Full thrust forwards, weaker sideways and backwards.
	var along := 1.0
	if thrust > 0.0:
		along = lerpf(BACKWARD, 1.0, (1.0 + cos(move.angle() - rotation)) * 0.5)
	velocity += move * ACCEL * along * delta
	velocity *= exp(-DRAG * delta)
	move_and_slide()

	_prop += (3.0 + thrust * 25.0) * delta
	queue_redraw()


func _draw() -> void:
	# Headlight.
	draw_colored_polygon(PackedVector2Array([
		Vector2(40, -8), Vector2(330, -110), Vector2(330, 110), Vector2(40, 8)]),
		Color(1.0, 0.95, 0.7, 0.07))

	var hull_col := Color(0.95, 0.72, 0.2)
	var dark := Color(0.45, 0.3, 0.08)

	# Fins.
	for s in [-1.0, 1.0]:
		var fin := PackedVector2Array([
			Vector2(-4, 13 * s), Vector2(-26, 34 * s), Vector2(-36, 31 * s), Vector2(-28, 12 * s)])
		draw_colored_polygon(fin, hull_col.darkened(0.2))
		draw_polyline(_closed(fin), dark, 2.0)

	# Propeller (seen from above it looks like a blade flicking side to side).
	var blade := 14.0 * sin(_prop)
	draw_line(Vector2(-40, -blade), Vector2(-40, blade), Color(0.7, 0.7, 0.75), 5.0)
	draw_circle(Vector2(-38, 0), 4.0, Color(0.5, 0.5, 0.55))

	# Hull.
	var hull := PackedVector2Array([
		Vector2(46, 0), Vector2(36, -10), Vector2(12, -15), Vector2(-24, -15),
		Vector2(-35, -8), Vector2(-35, 8), Vector2(-24, 15), Vector2(12, 15), Vector2(36, 10)])
	draw_colored_polygon(hull, hull_col)
	draw_polyline(_closed(hull), dark, 2.5)
	draw_line(Vector2(-30, 0), Vector2(30, 0), hull_col.lightened(0.3), 3.0)

	# Conning tower and nose window.
	draw_circle(Vector2(0, 0), 10.0, hull_col.darkened(0.25))
	draw_arc(Vector2(0, 0), 10.0, 0.0, TAU, 24, dark, 2.0)
	draw_circle(Vector2(28, 0), 6.0, Color(0.55, 0.85, 1.0))
	draw_arc(Vector2(28, 0), 6.0, 0.0, TAU, 16, dark, 2.0)


func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var c := p.duplicate()
	c.append(p[0])
	return c
