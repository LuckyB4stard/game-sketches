extends CharacterBody2D

## A submarine: the player's, or an enemy's (enemy.gd extends this).
## Faces +x at rotation 0. Steered by `pilot`, anything with move_vec,
## aim_vec and portrait (the on-screen controls, or an enemy's AI).
##
## It is built from `parts` ([body, thruster, guns, sensor] indices, see
## subs.gd); `hp` holds each part's current health. A part at 0 HP is
## broken: thruster -> weak push, guns -> no firing, sensor -> blind.
## Hull (body) at 0 HP = sunk.

const Subs = preload("res://subs.gd")
const BROKEN_THRUST := 0.35
const DASH_SPEED := 700.0      # speed added by a dash (same for every sub)
const DASH_COOLDOWN := 1.5

var pilot: Object
var parts: Array = [0, 0, 0, 0]
var hp: Array = [1.0, 1.0, 1.0, 1.0]
var sub: Dictionary            # built from parts, see subs.gd
var thrust := 0.0
var _prop := 0.0
var _flash := 0.0
var _shape: CircleShape2D
var dash_cd := 0.0             # seconds until the next dash


## Sets the parts; hp = null gives every part full health.
func set_parts(p: Array, part_hp = null) -> void:
	parts = p.duplicate()
	sub = Subs.build(parts)
	if part_hp == null:
		hp = []
		for k in 4:
			hp.append(Subs.max_hp(k, int(parts[k])))
	else:
		hp = part_hp.duplicate()
	_update_broken()
	if _shape:
		_shape.radius = sub.radius


func is_broken(kind: int) -> bool:
	return float(hp[kind]) <= 0.0


func is_sunk() -> bool:
	return is_broken(0)


## A torpedo hit at world position `at`. Which part takes the damage
## depends on where it hit: nose -> guns or sensor, tail -> thruster,
## middle -> body. Hits on a broken part go to the body.
func take_hit(at: Vector2, dmg: float) -> void:
	var local := (at - position).rotated(-rotation)
	# Zones by the hit circle (fast torpedoes are only caught once inside it).
	var zone := float(sub.radius) * 0.35
	var kind := 0
	if local.x > zone:
		kind = 2 if randf() < 0.5 else 3
	elif local.x < -zone:
		kind = 1
	if is_broken(kind):
		kind = 0
	hp[kind] = float(hp[kind]) - dmg
	_flash = 0.12
	_update_broken()


## A quick burst of speed along unit `dir` (if the dash has recharged).
func dash(dir: Vector2) -> bool:
	if dash_cd > 0.0 or dir == Vector2.ZERO:
		return false
	dash_cd = DASH_COOLDOWN
	velocity += dir * DASH_SPEED
	return true


func _update_broken() -> void:
	for k in 4:
		sub.broken[k] = is_broken(k)


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	_shape = CircleShape2D.new()
	_shape.radius = sub.radius
	shape.shape = _shape
	add_child(shape)


# Runs every rendered frame (not at the fixed physics rate) so movement
# stays smooth on 90/120 Hz phone screens.
func _process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	modulate = Color(2.5, 2.5, 2.5) if _flash > 0.0 else Color.WHITE
	dash_cd = maxf(dash_cd - delta, 0.0)
	if pilot.portrait:
		return
	var move: Vector2 = pilot.move_vec
	var aim: Vector2 = pilot.aim_vec
	thrust = move.length()

	# Face where LOOK points; otherwise face where we're going.
	var target := rotation
	if aim != Vector2.ZERO:
		target = aim.angle()
	elif thrust > 0.1:
		target = move.angle()
	rotation = rotate_toward(rotation, target, sub.turn * delta)

	# Full thrust forwards, weaker sideways and backwards.
	var along := 1.0
	if thrust > 0.0:
		along = lerpf(sub.backward, 1.0, (1.0 + cos(move.angle() - rotation)) * 0.5)
	if is_broken(1):
		along *= BROKEN_THRUST
	velocity += move * sub.accel * along * delta
	velocity *= exp(-sub.drag * delta)
	move_and_slide()

	_prop += (3.0 + thrust * 25.0) * delta
	queue_redraw()


func _draw() -> void:
	Subs.draw_sub(self, sub, Vector2.ZERO, 0.0, 1.0, _prop)
