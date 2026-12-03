extends CharacterBody2D

## The player's submarine. Faces +x at rotation 0. Reads controls from
## `controls`; handling and looks come from `sub` (see subs.gd).

const Subs = preload("res://subs.gd")

var controls: Node
var sub: Dictionary
var thrust := 0.0
var _prop := 0.0


func _ready() -> void:
	motion_mode = MOTION_MODE_FLOATING
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = sub.radius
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
	rotation = rotate_toward(rotation, target, sub.turn * delta)

	# Full thrust forwards, weaker sideways and backwards.
	var along := 1.0
	if thrust > 0.0:
		along = lerpf(sub.backward, 1.0, (1.0 + cos(move.angle() - rotation)) * 0.5)
	velocity += move * sub.accel * along * delta
	velocity *= exp(-sub.drag * delta)
	move_and_slide()

	_prop += (3.0 + thrust * 25.0) * delta
	queue_redraw()


func _draw() -> void:
	Subs.draw_sub(self, sub, Vector2.ZERO, 0.0, 1.0, _prop, true)
