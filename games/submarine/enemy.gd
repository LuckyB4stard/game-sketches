extends "res://ship.gd"

## An enemy (a sea creature, see subs.gd CREATURES): roams peacefully until shot, then chases the player and
## fights back for CHASE_TIME seconds (each hit restarts the timer). With toothed jaws (every creature) it
## closes in, winds up (mouth gapes, red ring) and lunges to bite, then backs off and circles until its
## jaws are ready again. Other guns would fire torpedoes.
## It is its own pilot: it fills move_vec / aim_vec for ship.gd.
## Set its parts with set_parts() before adding it.

const UI = preload("res://ui.gd")
const CHASE_TIME := 5.0
const ROAM_THROTTLE := 0.45
const FEELER := 150.0          # how far ahead it looks for rock
const KEEP_AWAY := 230.0       # chasing: back off when closer than this
const STRAFE_RANGE := 340.0    # chasing: circle the player inside this
const FIRE_RANGE := 750.0
const BLIND_FIRE_RANGE := 350.0  # with a broken sensor
const PERSONAL_SPACE := 130.0  # enemies push apart inside this
const BLIND_BITE := 0.6        # bite range multiplier with a broken sensor
const RECOVER_TIME := 0.7      # backing off after a lunge

var game: Node                 # game.gd: walls, player, firing

# Pilot interface read by ship.gd.
var move_vec := Vector2.ZERO
var aim_vec := Vector2.ZERO
var portrait := false

var preset := 0                # index into Subs.CREATURES (for respawning)
var angry := 0.0               # seconds of chasing left
var fire_timer := 0.0
var _waypoint := Vector2.ZERO
var _waypoint_time := 0.0
var _strafe := 1.0
var _check_pos := Vector2.ZERO
var _check_time := 0.0
var _unstick := 0.0
var _unstick_dir := Vector2.ZERO
var _recover := 0.0


func _ready() -> void:
	pilot = self
	super._ready()
	_strafe = 1.0 if randf() < 0.5 else -1.0
	_new_waypoint()
	_check_pos = position


## Called when a player torpedo hits it.
func provoke() -> void:
	angry = CHASE_TIME


func _process(delta: float) -> void:
	if game.controls.portrait:
		return
	_think(delta)
	super._process(delta)


func _think(delta: float) -> void:
	angry = maxf(angry - delta, 0.0)
	fire_timer = maxf(fire_timer - delta, 0.0)
	var to_player: Vector2 = game.ship.position - position
	var dist := to_player.length()
	var want := Vector2.ZERO
	var throttle := ROAM_THROTTLE

	if angry > 0.0:
		var toward := to_player / maxf(dist, 1.0)
		var side := toward.orthogonal() * _strafe
		if not sub.bite.is_empty():
			want = _bite_plan(delta, dist, toward, side)
		elif dist < KEEP_AWAY:
			want = -toward * 0.7 + side * 0.7
		elif dist < STRAFE_RANGE:
			want = side + toward * 0.2
		else:
			want = toward
		throttle = 1.0
		aim_vec = toward
		# Fire when roughly facing the player with a clear line.
		var facing := absf(angle_difference(rotation, to_player.angle())) < 0.3
		var fire_range := BLIND_FIRE_RANGE if is_broken(3) else FIRE_RANGE
		if sub.bite.is_empty() and facing and dist < fire_range and fire_timer <= 0.0 and not is_broken(2) \
				and game.ray_dist(position, toward, dist) >= dist - 10.0:
			fire_timer = float(sub.fire_delay) * 1.4
			game.fire(self, true)
	else:
		aim_vec = Vector2.ZERO
		_waypoint_time -= delta
		if position.distance_to(_waypoint) < 100.0 or _waypoint_time <= 0.0:
			_new_waypoint()
		want = (_waypoint - position).normalized()

	want = _steer((want.normalized() + _separation()).normalized())

	# Stuck check: barely moved in the last second -> back out at an angle
	# and head somewhere else.
	_check_time += delta
	if is_biting():
		_check_time = 0.0
		_check_pos = position
	if _check_time > 1.0:
		if position.distance_to(_check_pos) < 35.0 and _unstick <= 0.0:
			_unstick = 0.8
			_unstick_dir = _most_open()
			_strafe = -_strafe
			_new_waypoint()
		_check_time = 0.0
		_check_pos = position
	if _unstick > 0.0:
		_unstick -= delta
		want = _unstick_dir

	move_vec = want * throttle


## Jaws: close in, lunge when in reach and facing the player with a clear
## line, then back off and circle just outside reach while the jaws recharge.
func _bite_plan(delta: float, dist: float, toward: Vector2, side: Vector2) -> Vector2:
	_recover = maxf(_recover - delta, 0.0)
	var reach := float(sub.bite.range) * (BLIND_BITE if is_broken(3) else 1.0)
	var gap := dist - float(game.ship.sub.radius)
	if _recover > 0.0:
		return -toward * 0.6 + side
	if fire_timer > 0.0 or is_broken(2):
		if gap < reach * 1.1:
			return -toward * 0.5 + side
		if gap < reach * 1.8:
			return side + toward * 0.2
		return toward
	var facing := absf(angle_difference(rotation, toward.angle())) < 0.35
	if gap < reach and facing and game.ray_dist(position, toward, dist) >= dist - 10.0 \
			and start_bite(toward, game.ship):
		fire_timer = float(sub.fire_delay) * 1.3
		_recover = float(sub.bite.windup) + LUNGE_TIME + RECOVER_TIME
	return toward


## Turns `want` away from rock: tries directions fanning out from it and
## takes the first with a clear path; if none, the most open one.
func _steer(want: Vector2) -> Vector2:
	if want == Vector2.ZERO:
		return want
	var best := want
	var best_d := -1.0
	for a in [0.0, 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 2.0, -2.0, PI]:
		var d: Vector2 = want.rotated(a * _strafe)
		var free: float = game.ray_dist(position, d, FEELER)
		# Check the sub's width too, not just its centre line.
		var o := d.orthogonal() * float(sub.radius) * 0.8
		free = minf(free, game.ray_dist(position + o, d, FEELER))
		free = minf(free, game.ray_dist(position - o, d, FEELER))
		if free >= FEELER:
			return d
		if free > best_d:
			best_d = free
			best = d
	return best


## Push away from other enemies that are too close, so a pack spreads out
## instead of jamming together.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	for e in game.enemies:
		if e == self:
			continue
		var away: Vector2 = position - e.position
		var d := away.length()
		if d < PERSONAL_SPACE and d > 0.01:
			push += away / d * (1.0 - d / PERSONAL_SPACE) * 1.5
	return push


## The direction (of 12) with the most room: away from rock and other subs.
func _most_open() -> Vector2:
	var best := -Vector2.from_angle(rotation)
	var best_score := -INF
	for i in 12:
		var d := Vector2.from_angle(i * TAU / 12.0 + randf_range(-0.2, 0.2))
		var score: float = game.ray_dist(position, d, 300.0)
		for e in game.enemies:
			if e != self:
				var to: Vector2 = e.position - position
				if to.length() < 200.0 and to.normalized().dot(d) > 0.7:
					score -= 150.0
		if score > best_score:
			best_score = score
			best = d
	return best


func _new_waypoint() -> void:
	_waypoint = game.random_free_point(0.0)
	_waypoint_time = randf_range(6.0, 10.0)


func _draw() -> void:
	super._draw()
	# Faint red ring marks every enemy.
	var r := float(sub.radius) + 14.0
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, Color(1.0, 0.3, 0.25, 0.3), 2.0)
	if windup > 0.0:
		# About to lunge: thick pulsing ring.
		var pulse := 0.6 + 0.4 * sin(windup * 40.0)
		draw_arc(Vector2.ZERO, r + 4.0, 0.0, TAU, 40, Color(1.0, 0.2, 0.15, pulse), 6.0)
	if angry > 0.0:
		# Bright ring that runs down with the chase timer.
		var start := -PI / 2.0 - rotation
		draw_arc(Vector2.ZERO, r, start, start + TAU * angry / CHASE_TIME, 40,
			Color(1.0, 0.3, 0.25, 0.85), 3.0)
	# Hull health above it once damaged (drawn unrotated).
	var max_hull := Subs.max_hp(0, int(parts[0]))
	if float(hp[0]) < max_hull:
		draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
		UI.draw_hp_bar(self, Rect2(-30, -r - 18, 60, 7), hp[0], max_hull)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
