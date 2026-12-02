extends Node3D
## The drift car.
##
## Physics is a simple top-down tyre model in the ground plane (2D), with a
## rear-wheel-drive drivetrain: engine, clutch and an automatic gearbox.
## The 3D body is only for show. Ground plane: 2D (x, y) = 3D (x, z).
## Car frame: x = forward, y = right; positive yaw/steer = turning right.
## The model's forward is -Z locally (Godot convention).

# ---------------- tuning: change these to change the feel ----------------
const G := 9.81
const MASS := 1200.0
const INERTIA := 1800.0        # yaw inertia: lower = rotates quicker
const CG_FRONT := 1.2          # centre of mass to front axle (m)
const CG_REAR := 1.3           # centre of mass to rear axle (m)
const CG_HEIGHT := 0.45        # for weight transfer under throttle/brake
const WHEEL_R := 0.31
const TRACK_HALF := 0.78       # half the distance between left and right wheels

const MU_FRONT := 1.1          # tyre grip (x load)
const MU_REAR := 0.9
const SLIDE_GRIP := 0.85       # rear grip once it's sliding (keeps drifts going)
const MIN_SIDE_GRIP := 0.4     # spinning rear tyres keep this much side grip
const CORNER_FRONT := 80000.0  # cornering stiffness (N per unit slip)
const CORNER_REAR := 95000.0
const SLIP_STIFF := 18000.0    # rear tyres: N of push per m/s of wheelspin
const RELAX_SPEED := 3.0       # below this the tyres act as plain damping
const YAW_DAMP := 0.4          # a little arcade stability
const ASSIST_ANGLE := 0.9      # drift angle (rad, ~52 deg) where the anti-spin assist starts
const ASSIST_PUSH := 12.0      # how hard it rotates the car back (0 = no assist)
const ASSIST_DAMP := 10.0

const MAX_STEER := 0.75        # rad (about 43 deg): drift-car steering lock
const STEER_RATE := 4.5        # rad/s
const GRASS_GRIP := 0.6
const ROAD_DRAG := 30.0
const GRASS_DRAG := 180.0
const AIR_DRAG := 0.42

const GEARS := [3.3, 2.15, 1.55, 1.18, 0.95]
const FINAL_DRIVE := 4.1
const IDLE_RPM := 900.0
const LIMIT_RPM := 7600.0
const ENGINE_INERTIA := 0.2
const PEAK_TORQUE := 250.0     # Nm
const BRAKE_FRONT := 7000.0    # N
const BRAKE_REAR := 3200.0
const REVERSE_FORCE := 2600.0
const WHEEL_MASS := 50.0       # rolling inertia of the rear wheels, as a mass
const RPM_PER_RAD := 9.5493    # rad/s -> rpm
const PAINT := Color(0.95, 0.5, 0.08)

# Drift mode: once the car is sliding, the arrows rotate it and gas/brake
# only change its speed (the car works the throttle for you).
const DRIFT_ENTER_ANGLE := 0.17  # rad (~10 deg) of slide that starts drift mode
const DRIFT_ENTER_SPEED := 4.0   # m/s
const DRIFT_EXIT_ANGLE := 0.07   # below this (and no arrow held) it grips again
const DRIFT_EXIT_SPEED := 3.0
const DRIFT_ROTATE := 1.7        # rad/s the arrows turn the nose
const DRIFT_RETURN := 0.3        # rad/s (~17 deg/s) the nose drifts back straight with no arrow held
const DRIFT_UNSTABLE := 1.2      # rad (~69 deg): past this the car keeps rotating by itself
const DRIFT_TIP := 2.5           # how fast it runs away past DRIFT_UNSTABLE (rad/s per rad)
const DRIFT_SPIN_ANGLE := 1.75   # rad (~100 deg): past this you've spun out
const DRIFT_TURN_G := 1.15       # how hard the path bends at a big angle (in g)
const DRIFT_SCRUB := 0.35        # speed lost to sliding sideways (in g at 90 deg)
const DRIFT_BRAKE := 6.0         # m/s^2

# ---------------- inputs (set every frame) ----------------
var gas := 0.0
var brake := 0.0
var clutch := false
var steer_input := 0.0
var on_road := true

# ---------------- state ----------------
var pos := Vector2.ZERO
var heading := 0.0
var vel := Vector2.ZERO
var yaw_rate := 0.0
var steer := 0.0
var wheel_v := 0.0             # rear wheel surface speed (m/s)
var rpm := IDLE_RPM
var gear := 1
var reversing := false
var shift_timer := 0.0
var slide := 0.0               # 0 = gripping, 1 = rear sliding
var accel_x := 0.0
var accel_y := 0.0
var limiter := false
var rear_slip := 0.0           # m/s, for tyre marks and smoke
var front_slip := 0.0
var drifting := false
var beta := 0.0                # drift mode: nose angle from travel (+ = right)
var _beta_carry := 0.0         # rotation still going when drift mode started
var _calm := 0.0
var _spin_timer := 0.0         # after a spin-out: no assists for a moment
var _clutch_was_in := false
var _rev_timer := 0.0

var _body: Node3D
var _front_pivots: Array[Node3D] = []
var _spinners: Array[Node3D] = []
var _smoke: Array[CPUParticles3D] = []
var _spin_angle_front := 0.0
var _spin_angle_rear := 0.0


func _ready() -> void:
	_build_model()


func place(p: Vector2, h: float) -> void:
	pos = p
	heading = h
	vel = Vector2.ZERO
	yaw_rate = 0.0
	steer = 0.0
	wheel_v = 0.0
	rpm = IDLE_RPM
	gear = 1
	reversing = false
	slide = 0.0
	drifting = false
	beta = 0.0
	_update_transform()


func forward() -> Vector2:
	return Vector2(cos(heading), sin(heading))


func speed_kmh() -> float:
	return vel.length() * 3.6


## Angle between where the car points and where it's going (radians).
func drift_angle() -> float:
	if vel.length() < 1.0:
		return 0.0
	return wrapf(atan2(vel.y, vel.x) - heading, -PI, PI)


func simulate(delta: float) -> void:
	_update_modes(delta)
	_spin_timer = maxf(0.0, _spin_timer - delta)
	limiter = false
	if drifting:
		_drift_step(delta)
	else:
		_update_steer(delta)
		var path_before := atan2(vel.y, vel.x)
		var steps := maxi(1, ceili(delta / 0.0021))
		var dt := delta / steps
		for i in steps:
			_step(dt)
		_maybe_start_drift(wrapf(atan2(vel.y, vel.x) - path_before, -PI, PI) / delta)
	_update_transform()
	_update_visuals(delta)


## World position of a wheel's contact patch: 0/1 front left/right, 2/3 rear.
func wheel_ground_pos(i: int) -> Vector3:
	var local := Vector3(-TRACK_HALF if i % 2 == 0 else TRACK_HALF, 0.0,
			-CG_FRONT if i < 2 else CG_REAR)
	return global_transform * local


# ------------------------------------------------------------------ physics

func _ratio(g: int) -> float:
	var r: float = GEARS[g - 1]
	return r * FINAL_DRIVE


func _update_modes(delta: float) -> void:
	var vx := vel.dot(forward())
	# Brake held at a standstill = reverse (brake pedal drives backwards).
	if reversing:
		if gas > 0.05:
			reversing = false
			wheel_v = maxf(vx, 0.0)
	elif brake > 0.5 and gas < 0.05 and vel.length() < 0.7:
		_rev_timer += delta
		if _rev_timer > 0.35:
			reversing = true
			gear = 1
	else:
		_rev_timer = 0.0

	# Automatic gearbox, by road speed (so wheelspin doesn't change gear).
	# Holding the clutch also holds the gear.
	shift_timer = maxf(0.0, shift_timer - delta)
	if reversing or clutch or shift_timer > 0.0:
		return
	var road_rpm := vel.length() / WHEEL_R * _ratio(gear) * RPM_PER_RAD
	if road_rpm > LIMIT_RPM - 350.0 and gear < GEARS.size():
		gear += 1
		shift_timer = 0.18
	elif gear > 1 and road_rpm < 2800.0:
		gear -= 1
		shift_timer = 0.15


func _update_steer(delta: float) -> void:
	var f := forward()
	var r := Vector2(-f.y, f.x)
	var vx := vel.dot(f)
	var vy := vel.dot(r)
	var speed := vel.length()
	# Neutral = front wheels lined up with where the car is going, like a real
	# steering wheel let go. In a drift that is the counter-steer.
	var neutral := 0.0
	if vx > -0.5:
		neutral = atan2(vy + yaw_rate * CG_FRONT, maxf(absf(vx), 2.0))
		neutral *= clampf(speed / 4.0, 0.0, 1.0)
	# The arrows steer away from neutral. Gripping at speed: less lock.
	var lock := MAX_STEER
	var gripping := 1.0 - clampf(maxf(slide, absf(drift_angle()) * 4.0), 0.0, 1.0)
	lock *= lerpf(1.0, lerpf(1.0, 0.3, clampf((speed - 8.0) / 25.0, 0.0, 1.0)), gripping)
	var target := clampf(neutral + steer_input * lock, -MAX_STEER, MAX_STEER)
	var rate := STEER_RATE if absf(steer_input) > 0.01 else STEER_RATE * 1.6
	steer = move_toward(steer, target, rate * delta)


func _step(dt: float) -> void:
	var f := forward()
	var r := Vector2(-f.y, f.x)
	var vx := vel.dot(f)
	var vy := vel.dot(r)
	var wb := CG_FRONT + CG_REAR
	var grip := 1.0 if on_road else GRASS_GRIP

	# weight moves back under throttle, forward under braking
	var shift := clampf(MASS * accel_x * CG_HEIGHT / wb, -MASS * G * 0.3, MASS * G * 0.3)
	var load_f := MASS * G * CG_REAR / wb - shift
	var load_r := MASS * G * CG_FRONT / wb + shift

	# --- front tyres (steered, braked) ---
	var cs := cos(steer)
	var sn := sin(steer)
	var vfy := vy + yaw_rate * CG_FRONT
	var f_long := vx * cs + vfy * sn
	var f_lat := -vx * sn + vfy * cs
	var f_max := MU_FRONT * grip * load_f
	var fxf := 0.0
	if not reversing:
		fxf = -brake * BRAKE_FRONT * clampf(f_long * 2.0, -1.0, 1.0)
	fxf = clampf(fxf, -f_max * 0.95, f_max * 0.95)
	var f_use := fxf / f_max
	var f_side_cap := f_max * sqrt(maxf(0.0, 1.0 - f_use * f_use))
	var fyf_want := -CORNER_FRONT * f_lat / maxf(absf(f_long), RELAX_SPEED)
	var fyf := clampf(fyf_want, -f_side_cap, f_side_cap)
	front_slip = absf(f_lat) if absf(fyf_want) > f_side_cap * 1.2 else 0.0

	# --- rear tyres (driven) ---
	var vry := vy - yaw_rate * CG_REAR
	var r_max := MU_REAR * grip * load_r * lerpf(1.0, SLIDE_GRIP, slide)
	var fxr := _drivetrain(dt, vx, r_max)
	var r_use := clampf(absf(fxr) / r_max, 0.0, 1.0)
	var r_side_cap := r_max * maxf(MIN_SIDE_GRIP, sqrt(1.0 - r_use * r_use))
	var fyr_want := -CORNER_REAR * vry / maxf(absf(vx), RELAX_SPEED)
	var fyr := clampf(fyr_want, -r_side_cap, r_side_cap)
	var spinning := absf(wheel_v - vx) > 1.5
	var sliding := absf(fyr_want) > r_side_cap * 1.05 or spinning
	slide = move_toward(slide, 1.0 if sliding else 0.0, dt * (5.0 if sliding else 1.2))
	rear_slip = Vector2(wheel_v - vx, vry).length() if sliding else 0.0

	# --- sum it up ---
	var fx := fxr + fxf * cs - fyf * sn
	var fy := fyr + fxf * sn + fyf * cs
	var force := f * fx + r * fy
	force -= vel * vel.length() * AIR_DRAG
	force -= vel * (ROAD_DRAG if on_road else GRASS_DRAG)
	vel += force / MASS * dt
	var torque := CG_FRONT * (fxf * sn + fyf * cs) - CG_REAR * fyr
	yaw_rate += torque / INERTIA * dt
	yaw_rate *= exp(-YAW_DAMP * dt)
	# Anti-spin assist: past ASSIST_ANGLE, nudge the nose back toward travel.
	if vel.length() > 4.0 and _spin_timer <= 0.0:
		var ang := wrapf(atan2(vel.y, vel.x) - heading, -PI, PI)
		var excess := absf(ang) - ASSIST_ANGLE
		if excess > 0.0 and absf(ang) < 2.4:
			yaw_rate += signf(ang) * excess * ASSIST_PUSH * dt
			if signf(yaw_rate) != signf(ang):
				yaw_rate *= exp(-ASSIST_DAMP * excess * dt)
	heading = wrapf(heading + yaw_rate * dt, -PI, PI)
	pos += vel * dt
	var k := 1.0 - exp(-dt * 8.0)
	accel_x = lerpf(accel_x, fx / MASS, k)
	accel_y = lerpf(accel_y, fy / MASS, k)


## Updates engine and rear wheels, returns the rear tyres' push (N, forward).
func _drivetrain(dt: float, vx: float, r_max: float) -> float:
	var ratio := _ratio(gear)
	var to_rpm := ratio / WHEEL_R * RPM_PER_RAD   # wheel m/s -> engine rpm
	if reversing:
		wheel_v = vx
		rpm = move_toward(rpm, IDLE_RPM + brake * 2500.0, 6000.0 * dt)
		var want := -brake * REVERSE_FORCE if vx > -6.0 else 0.0
		return clampf(want, -r_max, r_max)

	var engaged := not clutch and shift_timer <= 0.0
	var m_eng := ENGINE_INERTIA * ratio * ratio / (WHEEL_R * WHEEL_R)
	if engaged and _clutch_was_in:
		# Clutch dropped: engine and wheels snap together. With the engine
		# revved up this spins the rear wheels - the clutch kick.
		var engine_v := rpm / to_rpm
		wheel_v = (engine_v * m_eng + wheel_v * WHEEL_MASS) / (m_eng + WHEEL_MASS)
	_clutch_was_in = clutch

	var drive := 0.0
	var mass := WHEEL_MASS
	if engaged:
		mass += m_eng
		var wheel_rpm := wheel_v * to_rpm
		var launch_rpm := IDLE_RPM + gas * 2400.0
		var torque: float
		if wheel_rpm < launch_rpm:
			# pulling away: the clutch slips, the engine holds launch revs
			rpm = move_toward(rpm, launch_rpm, 8000.0 * dt)
			torque = maxf(_engine_torque(rpm, gas), 0.0)
		else:
			rpm = wheel_rpm
			torque = _engine_torque(rpm, gas)
		drive = torque * ratio / WHEEL_R
	else:
		# engine revs freely (clutch pedal in, or changing gear)
		if shift_timer > 0.0:
			var target := clampf(vel.length() * to_rpm, IDLE_RPM, LIMIT_RPM)
			rpm = move_toward(rpm, target, 20000.0 * dt)
		else:
			rpm += _engine_torque(rpm, gas) / ENGINE_INERTIA * RPM_PER_RAD * dt
			rpm = clampf(rpm, IDLE_RPM, LIMIT_RPM + 100.0)

	var fx := clampf((wheel_v - vx) * SLIP_STIFF, -r_max, r_max)
	var brake_f := brake * BRAKE_REAR * clampf(wheel_v * 4.0, -1.0, 1.0)
	wheel_v += (drive - fx - brake_f) / mass * dt
	if wheel_v < 0.0 and vx > -0.5:
		wheel_v = 0.0
	return fx


func _engine_torque(r: float, throttle: float) -> float:
	if r >= LIMIT_RPM:
		limiter = true
		return -30.0
	var x := clampf((r - 1000.0) / 6500.0, 0.0, 1.0)
	var full := PEAK_TORQUE * (0.62 + 0.38 * sin(x * PI))
	var engine_brake := 18.0 + r * 0.0035
	return full * throttle - engine_brake * (1.0 - throttle)


# ------------------------------------------------------------------ drift mode

func _maybe_start_drift(path_rate: float) -> void:
	var speed := vel.length()
	if reversing or speed < DRIFT_ENTER_SPEED or vel.dot(forward()) <= 0.0 or slide < 0.6:
		return
	var ang := -drift_angle()
	if absf(ang) < DRIFT_ENTER_ANGLE or absf(ang) > DRIFT_SPIN_ANGLE or _spin_timer > 0.0:
		return
	drifting = true
	beta = ang
	# keep some of the swing the car already had, so the entry feels natural
	_beta_carry = clampf(yaw_rate - path_rate, -1.5, 1.5)
	_calm = 0.0


func _drift_step(dt: float) -> void:
	var speed := vel.length()
	var path := atan2(vel.y, vel.x)
	var grip := 1.0 if on_road else GRASS_GRIP

	# Rotation: only the arrows. Nothing held = slowly straightens out.
	_beta_carry *= exp(-4.0 * dt)
	var excess := absf(beta) - DRIFT_UNSTABLE
	if excess > 0.0:
		# Over-rotated: it keeps swinging round unless you counter-steer hard.
		beta += signf(beta) * excess * DRIFT_TIP * dt
	elif absf(steer_input) < 0.01:
		beta = move_toward(beta, 0.0, DRIFT_RETURN * dt)
	beta += (steer_input * DRIFT_ROTATE + _beta_carry) * dt

	# The path bends toward where the nose points: more angle = tighter line.
	var lat_g := DRIFT_TURN_G * grip * sin(minf(absf(beta) * 1.6, PI / 2.0))
	var path_rate := signf(beta) * lat_g * G / maxf(speed, 5.0)
	path += path_rate * dt

	# Speed: gas pushes, brake slows, sliding sideways scrubs speed.
	var to_rpm := _ratio(gear) / WHEEL_R * RPM_PER_RAD
	var road_rpm := clampf(speed * to_rpm, IDLE_RPM, LIMIT_RPM)
	var push := 0.0
	if not clutch and shift_timer <= 0.0:
		var drive := maxf(_engine_torque(maxf(road_rpm, 4500.0), 1.0), 0.0) * _ratio(gear) / WHEEL_R
		push = gas * minf(drive, MU_REAR * G * MASS * 0.6) / MASS * cos(beta)
	var acc := push - brake * DRIFT_BRAKE - G * DRIFT_SCRUB * grip * absf(sin(beta))
	acc -= (speed * speed * AIR_DRAG + speed * (ROAD_DRAG if on_road else GRASS_DRAG)) / MASS
	speed = maxf(0.0, speed + acc * dt)
	vel = Vector2(cos(path), sin(path)) * speed
	var new_heading := wrapf(path + beta, -PI, PI)
	yaw_rate = wrapf(new_heading - heading, -PI, PI) / dt
	heading = new_heading
	pos += vel * dt
	var k := 1.0 - exp(-dt * 8.0)
	accel_x = lerpf(accel_x, acc, k)
	accel_y = lerpf(accel_y, path_rate * speed, k)

	# Engine and wheels, for the rev bar, smoke and tyre marks.
	var vx := speed * cos(beta)
	var target_rpm := road_rpm
	if clutch:
		target_rpm = LIMIT_RPM if gas > 0.0 else IDLE_RPM
	elif gas > 0.0:
		target_rpm = maxf(road_rpm, 6900.0)
	rpm = move_toward(rpm, target_rpm, 9000.0 * dt)
	limiter = rpm >= LIMIT_RPM - 60.0
	wheel_v = rpm / to_rpm if gas > 0.0 and not clutch else vx
	rear_slip = Vector2(wheel_v - vx, speed * sin(beta)).length()
	front_slip = 0.0
	slide = 1.0
	_clutch_was_in = clutch

	# Front wheels point along the path (counter-steer), arrows add a bit.
	var steer_target := clampf(-beta + steer_input * 0.25, -MAX_STEER, MAX_STEER)
	steer = move_toward(steer, steer_target, STEER_RATE * 1.5 * dt)

	# Back to normal grip once straight again, or too slow.
	if absf(beta) < DRIFT_EXIT_ANGLE and absf(steer_input) < 0.01:
		_calm += dt
	else:
		_calm = 0.0
	if absf(beta) > DRIFT_SPIN_ANGLE:
		# Spun out: hand over to the normal physics, still rotating.
		drifting = false
		_spin_timer = 1.5
		yaw_rate = path_rate + signf(beta) * maxf(DRIFT_ROTATE, absf(yaw_rate - path_rate))
		wheel_v = maxf(vx, 0.0)
		slide = 1.0
	elif _calm > 0.15 or speed < DRIFT_EXIT_SPEED:
		drifting = false
		yaw_rate = path_rate
		wheel_v = vx
		slide = 0.4


# ------------------------------------------------------------------ visuals

func _update_transform() -> void:
	var f := forward()
	var right3 := Vector3(-f.y, 0.0, f.x)
	var fwd3 := Vector3(f.x, 0.0, f.y)
	global_transform = Transform3D(Basis(right3, Vector3.UP, -fwd3), Vector3(pos.x, 0.0, pos.y))


func _update_visuals(delta: float) -> void:
	for p in _front_pivots:
		p.rotation.y = -steer
	var vx := vel.dot(forward())
	_spin_angle_front = wrapf(_spin_angle_front - vx / WHEEL_R * delta, -PI, PI)
	_spin_angle_rear = wrapf(_spin_angle_rear - wheel_v / WHEEL_R * delta, -PI, PI)
	for i in _spinners.size():
		_spinners[i].rotation.x = _spin_angle_front if i < 2 else _spin_angle_rear
	# body roll and pitch
	# stiff suspension: a little body roll and pitch, settling quickly
	var k := 1.0 - exp(-delta * 14.0)
	_body.rotation.z = lerpf(_body.rotation.z, clampf(accel_y * 0.003, -0.025, 0.025), k)
	_body.rotation.x = lerpf(_body.rotation.x, clampf(accel_x * 0.002, -0.015, 0.015), k)
	var smoking := rear_slip > 4.0 and on_road
	for s in _smoke:
		s.emitting = smoking


func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	var paint := _mat(PAINT, 0.35, 0.2)
	var dark := _mat(Color(0.08, 0.08, 0.1), 0.3)
	var black := _mat(Color(0.05, 0.05, 0.05), 0.9)

	_body = Node3D.new()
	add_child(_body)
	var mid := (CG_REAR - CG_FRONT) * 0.5
	_box(_body, Vector3(1.76, 0.5, 4.3), Vector3(0, 0.58, mid), paint)            # chassis
	_box(_body, Vector3(1.48, 0.46, 2.0), Vector3(0, 1.05, mid + 0.25), dark)      # windows
	_box(_body, Vector3(1.5, 0.07, 1.6), Vector3(0, 1.3, mid + 0.3), paint)        # roof
	_box(_body, Vector3(1.66, 0.06, 0.4), Vector3(0, 1.08, mid + 2.0), black)      # wing
	_box(_body, Vector3(0.06, 0.25, 0.2), Vector3(-0.6, 0.93, mid + 2.0), black)
	_box(_body, Vector3(0.06, 0.25, 0.2), Vector3(0.6, 0.93, mid + 2.0), black)
	_box(_body, Vector3(1.8, 0.16, 0.2), Vector3(0, 0.36, mid - 2.12), black)      # bumpers
	_box(_body, Vector3(1.8, 0.16, 0.2), Vector3(0, 0.36, mid + 2.12), black)
	var head := _mat(Color(1, 0.95, 0.75))
	head.emission_enabled = true
	head.emission = Color(1, 0.95, 0.7)
	var tail := _mat(Color(0.9, 0.05, 0.05))
	tail.emission_enabled = true
	tail.emission = Color(0.8, 0.0, 0.0)
	for side in [-1.0, 1.0]:
		_box(_body, Vector3(0.42, 0.12, 0.06), Vector3(side * 0.6, 0.66, mid - 2.16), head)
		_box(_body, Vector3(0.42, 0.1, 0.06), Vector3(side * 0.6, 0.7, mid + 2.16), tail)

	var tyre_mesh := CylinderMesh.new()
	tyre_mesh.top_radius = WHEEL_R
	tyre_mesh.bottom_radius = WHEEL_R
	tyre_mesh.height = 0.24
	tyre_mesh.radial_segments = 16
	var rim_mesh := BoxMesh.new()   # a bar across the rim so you can see it spin
	rim_mesh.size = Vector3(0.26, 0.4, 0.08)
	var rim_mat := _mat(Color(0.75, 0.75, 0.78), 0.3, 0.8)
	for i in 4:
		var pivot := Node3D.new()
		pivot.position = Vector3(-TRACK_HALF if i % 2 == 0 else TRACK_HALF, WHEEL_R,
				-CG_FRONT if i < 2 else CG_REAR)
		add_child(pivot)
		var spinner := Node3D.new()
		pivot.add_child(spinner)
		var tyre := MeshInstance3D.new()
		tyre.mesh = tyre_mesh
		tyre.material_override = black
		tyre.rotation.z = PI / 2.0
		spinner.add_child(tyre)
		var rim := MeshInstance3D.new()
		rim.mesh = rim_mesh
		rim.material_override = rim_mat
		spinner.add_child(rim)
		_spinners.append(spinner)
		if i < 2:
			_front_pivots.append(pivot)
		else:
			_smoke.append(_make_smoke(pivot))


func _make_smoke(parent: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 1.6
	p.local_coords = false
	p.emitting = false
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var puff := GradientTexture2D.new()   # soft round puff
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(1.0, 0.5)
	puff.width = 64
	puff.height = 64
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	puff.gradient = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = puff
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	quad.material = m
	p.mesh = quad
	p.direction = Vector3(0, 1, 0)
	p.spread = 60.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 0.5
	p.damping_max = 1.0
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.max_value = 4.0
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 3.5))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.92, 0.92, 0.92, 0.45))
	ramp.set_color(1, Color(0.85, 0.85, 0.85, 0.0))
	p.color_ramp = ramp
	parent.add_child(p)
	return p
