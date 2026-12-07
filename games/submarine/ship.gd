extends CharacterBody2D

## A submarine: the player's, or an enemy's (enemy.gd extends this).
## Faces +x at rotation 0. Steered by `pilot`, anything with move_vec,
## aim_vec and portrait (the on-screen controls, or an enemy's AI).
##
## It is built from `parts` ([body, thruster, guns, sensor] indices, see
## subs.gd); `hp` holds each part's current health. A part at 0 HP is
## broken: thruster -> weak push, guns -> no firing (or biting), sensor -> blind.
## Hull (body) at 0 HP = sunk.

const Subs = preload("res://subs.gd")
const BROKEN_THRUST := 0.35
const DASH_SPEED := 420.0      # speed added by a dash (same for every sub)
const DASH_COOLDOWN := 1.5
const LUNGE_TIME := 0.45       # how long a bite lunge lasts (if it doesn't connect first)
const LUNGE_DRAG := 0.3        # water drag during a lunge, as a fraction of normal

var pilot: Object
var parts: Array = [0, 0, 0, 0]
var hp: Array = [1.0, 1.0, 1.0, 1.0]
var sub: Dictionary            # built from parts, see subs.gd
var thrust := 0.0
var _prop := 0.0
var _flash := 0.0
var _shape: CircleShape2D
var dash_cd := 0.0             # seconds until the next dash

# Bite attack (toothed jaws, see subs.gd): wind-up -> lunge. game.gd checks
# the mouth against targets while `lunge_time` > 0 and calls bite_landed().
var windup := 0.0              # seconds of wind-up left (sub slows, mouth opens)
var lunge_time := 0.0          # seconds of lunge left
var lunge_dir := Vector2.ZERO
var bite_target: Node2D        # re-aimed at when the wind-up ends


## Sets the parts; hp = null gives every part full health.
func set_parts(p: Array, part_hp = null) -> void:
	parts = p.duplicate()
	sub = Subs.build(parts)
	windup = 0.0
	lunge_time = 0.0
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


## Toothed jaws only: wind up, then lunge at `target` (or along `dir`).
func start_bite(dir: Vector2, target: Node2D = null) -> bool:
	if sub.bite.is_empty() or is_biting() or is_broken(2):
		return false
	lunge_dir = dir.normalized()
	bite_target = target
	windup = float(sub.bite.windup)
	return true


func is_biting() -> bool:
	return windup > 0.0 or lunge_time > 0.0


## Where the teeth are, in world space.
func mouth_pos() -> Vector2:
	return position + Vector2.from_angle(rotation) * (float(sub.nose) + float(sub.tooth) * 0.5)


## The bite connected: stop the lunge and bounce back a little.
func bite_landed() -> void:
	lunge_time = 0.0
	velocity = -lunge_dir * float(sub.bite.speed) * 0.35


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
	if is_biting():
		_bite_step(delta)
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


## Wind-up: brake, turn to the target, open the mouth. Then lunge straight
## ahead (committed: no steering, so it can be dodged).
func _bite_step(delta: float) -> void:
	thrust = 0.0
	if windup > 0.0:
		if is_instance_valid(bite_target):
			var to := bite_target.position - position
			if to != Vector2.ZERO:
				lunge_dir = to.normalized()
		rotation = rotate_toward(rotation, lunge_dir.angle(), sub.turn * 1.5 * delta)
		velocity *= exp(-6.0 * delta)
		windup -= delta
		sub.gape = clampf(1.0 - windup / float(sub.bite.windup), 0.0, 1.0)
		if windup <= 0.0:
			windup = 0.0
			lunge_dir = Vector2.from_angle(rotation)
			lunge_time = LUNGE_TIME
			velocity = lunge_dir * float(sub.bite.speed)
	else:
		lunge_time = maxf(lunge_time - delta, 0.0)
		thrust = 1.0
		velocity *= exp(-sub.drag * LUNGE_DRAG * delta)
		sub.gape = 1.0 if lunge_time > 0.0 else 0.0
	if not is_biting():
		sub.gape = 0.0
	move_and_slide()
	_prop += 30.0 * delta
	queue_redraw()


func _draw() -> void:
	Subs.draw_sub(self, sub, Vector2.ZERO, 0.0, 1.0, _prop)
