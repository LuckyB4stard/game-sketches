extends RefCounted

## Submarine parts and presets.
##
## A sub is built from three parts:
##   body      – hull shape, size, water drag and turn speed (colour too)
##   thruster  – fins and propellers: thrust and how well it backs up
##   guns      – launchers: fire rate, torpedo speed and size
##   sensor    – the light cone: range and width. With ARMED movement the
##               sub fires by itself whenever an enemy is inside the cone
##               (rock blocks the cone, so it can't see through walls).
## Every part has its own HP ("hp" = max). Guns also have "dmg" per torpedo.
## Presets are the original four subs. build() turns part indices
## [body, thruster, guns, sensor] into the flat dictionary that ship.gd /
## game.gd use.
## All shapes face +x. Fins are given for the top side and mirrored.

const PART_KINDS := ["body", "thruster", "guns", "sensor"]

# Game pace: every part's numbers below are multiplied by these in build(),
# so the parts keep their differences. Lower = calmer fights.
const SPEED_SCALE := 0.55     # thrust (so top speed)
const TURN_SCALE := 0.55
const BULLET_SCALE := 0.5     # torpedo speed (game.gd's BULLET_LIFE keeps their range)

static var _bodies: Array[Dictionary] = []
static var _thrusters: Array[Dictionary] = []
static var _guns: Array[Dictionary] = []
static var _sensors: Array[Dictionary] = []

const PRESETS := [
	{"name": "Minnow", "desc": "All-rounder. Quick, nimble, steady torpedoes, a handy lamp.", "parts": [0, 0, 0, 0]},
	{"name": "Dart", "desc": "Fastest and sharpest turner. Rapid tiny shots, long thin sensor, bad in reverse.", "parts": [1, 1, 1, 1]},
	{"name": "Hammer", "desc": "Slow, heavy tank. Huge slow torpedoes, short but very wide sensor.", "parts": [2, 2, 2, 2]},
	{"name": "Twin", "desc": "Two hulls, two launchers. Fires pairs, steady in every direction.", "parts": [3, 3, 3, 3]},
]


static func parts(kind: String) -> Array[Dictionary]:
	_init_parts()
	match kind:
		"body":
			return _bodies
		"thruster":
			return _thrusters
		"guns":
			return _guns
	return _sensors


static func part(kind: int, index: int) -> Dictionary:
	return parts(PART_KINDS[kind])[index]


static func max_hp(kind: int, index: int) -> float:
	return float(part(kind, index).hp)


static func _init_parts() -> void:
	if not _bodies.is_empty():
		return
	# nose / rear: x where guns / thrusters attach. half: half-width at the rear.
	_bodies = [
		{
			"name": "Minnow", "color": Color(0.95, 0.72, 0.2),
			"hp": 120.0, "drag": 2.4, "turn": 5.5, "radius": 26.0,
			"nose": 46.0, "rear": -35.0, "half": 13.0,
			"hulls": [PackedVector2Array([
				Vector2(46, 0), Vector2(36, -10), Vector2(12, -15), Vector2(-24, -15),
				Vector2(-35, -8), Vector2(-35, 8), Vector2(-24, 15), Vector2(12, 15), Vector2(36, 10)])],
			"tower": Vector3(0, 0, 10), "window": Vector3(28, 0, 6),
		},
		{
			"name": "Dart", "color": Color(0.3, 0.85, 0.95),
			"hp": 80.0, "drag": 2.6, "turn": 7.5, "radius": 20.0,
			"nose": 58.0, "rear": -38.0, "half": 9.0,
			"hulls": [PackedVector2Array([
				Vector2(58, 0), Vector2(40, -7), Vector2(10, -10), Vector2(-30, -9),
				Vector2(-38, -5), Vector2(-38, 5), Vector2(-30, 9), Vector2(10, 10), Vector2(40, 7)])],
			"tower": Vector3(-4, 0, 7), "window": Vector3(38, 0, 4.5),
		},
		{
			"name": "Hammer", "color": Color(0.85, 0.35, 0.3),
			"hp": 220.0, "drag": 2.4, "turn": 3.0, "radius": 32.0,
			"nose": 46.0, "rear": -40.0, "half": 21.0,
			"hulls": [PackedVector2Array([
				Vector2(46, -9), Vector2(46, 9), Vector2(34, 21), Vector2(-26, 23),
				Vector2(-40, 12), Vector2(-40, -12), Vector2(-26, -23), Vector2(34, -21)])],
			"tower": Vector3(-2, 0, 13), "window": Vector3(32, 0, 7),
		},
		{
			"name": "Twin", "color": Color(0.45, 0.85, 0.4),
			"hp": 160.0, "drag": 2.5, "turn": 4.5, "radius": 30.0,
			"nose": 44.0, "rear": -37.0, "half": 22.0,
			"hulls": [
				PackedVector2Array([Vector2(12, -10), Vector2(12, 10), Vector2(-18, 10), Vector2(-18, -10)]),
				_pod(-15.0), _pod(15.0)],
			"tower": Vector3(-3, 0, 9), "window": Vector3(-3, 0, 5),
		},
	]
	# Fin points: x relative to the body's rear, y relative to its half-width
	# (0 = hull edge, negative = further out). Props: x from the rear;
	# y = spread * (half - 7), so 0 = centre, +-1 = one on each side.
	_thrusters = [
		{
			"name": "Minnow", "color": Color(0.95, 0.72, 0.2),
			"hp": 60.0, "accel": 1100.0, "backward": 0.55,
			"fin": PackedVector2Array([Vector2(31, 0), Vector2(9, -21), Vector2(-1, -18), Vector2(7, 1)]),
			"props": [Vector2(-5, 0)], "prop_len": 14.0,
		},
		{
			"name": "Dart", "color": Color(0.3, 0.85, 0.95),
			"hp": 40.0, "accel": 1550.0, "backward": 0.35,
			"fin": PackedVector2Array([Vector2(26, 0), Vector2(2, -19), Vector2(-6, -17), Vector2(4, 1)]),
			"props": [Vector2(-4, 0)], "prop_len": 11.0,
		},
		{
			"name": "Hammer", "color": Color(0.85, 0.35, 0.3),
			"hp": 100.0, "accel": 800.0, "backward": 0.7,
			"fin": PackedVector2Array([Vector2(30, 0), Vector2(14, -19), Vector2(0, -16), Vector2(4, 3)]),
			"props": [Vector2(-4, 0)], "prop_len": 18.0,
		},
		{
			"name": "Twin", "color": Color(0.45, 0.85, 0.4),
			"hp": 80.0, "accel": 1000.0, "backward": 0.75,
			"fin": PackedVector2Array([Vector2(19, 0), Vector2(5, -12), Vector2(-3, -9), Vector2(3, 0)]),
			"props": [Vector2(-3, -1), Vector2(-3, 1)], "prop_len": 9.0,
		},
	]
	# Barrels: x of the muzzle past the body's nose, y as spread (see above).
	_guns = [
		{
			"name": "Minnow", "color": Color(0.95, 0.72, 0.2),
			"hp": 50.0, "dmg": 10.0, "fire_delay": 0.14, "bullet_speed": 1100.0, "bullet_size": 1.0,
			"barrels": [Vector2(8, 0)], "width": 5.0,
		},
		{
			"name": "Dart", "color": Color(0.3, 0.85, 0.95),
			"hp": 35.0, "dmg": 5.0, "fire_delay": 0.07, "bullet_speed": 1350.0, "bullet_size": 0.65,
			"barrels": [Vector2(12, 0)], "width": 3.0,
		},
		{
			"name": "Hammer", "color": Color(0.85, 0.35, 0.3),
			"hp": 90.0, "dmg": 35.0, "fire_delay": 0.45, "bullet_speed": 800.0, "bullet_size": 2.0,
			"barrels": [Vector2(7, 0)], "width": 12.0,
		},
		{
			"name": "Twin", "color": Color(0.45, 0.85, 0.4),
			"hp": 60.0, "dmg": 8.0, "fire_delay": 0.2, "bullet_speed": 1050.0, "bullet_size": 0.9,
			"barrels": [Vector2(8, -1), Vector2(8, 1)], "width": 5.0,
		},
	]

	# Sensor cone: range in px, half-angle in radians. Its colour lights the
	# sub's window and the cone.
	_sensors = [
		{"name": "Lamp", "color": Color(1.0, 0.95, 0.7), "range": 330.0, "half": 0.34, "hp": 40.0},
		{"name": "Needle", "color": Color(0.6, 0.95, 1.0), "range": 540.0, "half": 0.11, "hp": 30.0},
		{"name": "Flood", "color": Color(1.0, 0.7, 0.55), "range": 210.0, "half": 0.75, "hp": 70.0},
		{"name": "Fan", "color": Color(0.7, 1.0, 0.65), "range": 400.0, "half": 0.24, "hp": 50.0},
	]


static func _pod(y: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(44, y), Vector2(34, y - 8), Vector2(-28, y - 8), Vector2(-37, y),
		Vector2(-28, y + 8), Vector2(34, y + 8)])


## Builds a sub from part indices [body, thruster, guns, sensor].
static func build(p: Array) -> Dictionary:
	_init_parts()
	var b: Dictionary = _bodies[int(p[0])]
	var t: Dictionary = _thrusters[int(p[1])]
	var g: Dictionary = _guns[int(p[2])]
	var sn: Dictionary = _sensors[int(p[3])]
	var nose: float = b.nose
	var rear: float = b.rear
	var half: float = b.half
	var spread := maxf(half - 7.0, 0.0)

	var fin := PackedVector2Array()
	for q: Vector2 in t.fin:
		fin.append(Vector2(rear + q.x, -half + q.y))
	var props: Array[Vector2] = []
	for q: Vector2 in t.props:
		props.append(Vector2(rear + q.x, q.y * spread))
	var guns: Array[Vector2] = []
	for q: Vector2 in g.barrels:
		guns.append(Vector2(nose + q.x, q.y * spread))

	return {
		"color": b.color, "thruster_color": t.color, "gun_color": g.color,
		"accel": t.accel * SPEED_SCALE, "drag": b.drag, "turn": b.turn * TURN_SCALE, "backward": t.backward,
		"fire_delay": g.fire_delay, "bullet_speed": g.bullet_speed * BULLET_SCALE, "bullet_size": g.bullet_size,
		"radius": b.radius, "nose": nose, "rear": rear, "dmg": g.dmg,
		"broken": [false, false, false, false],   # set by ship.gd as parts break
		"hulls": b.hulls, "tower": b.tower, "window": b.window,
		"fin": fin, "props": props, "prop_len": t.prop_len,
		"guns": guns, "gun_width": g.width,
		"sensor_color": sn.color, "sensor_range": sn.range, "sensor_half": sn.half,
	}


## Stats scaled 0..1 for the garage bars.
static func stats(sub: Dictionary) -> Array:
	return [
		["Speed", clampf(sub.accel / sub.drag / (620.0 * SPEED_SCALE), 0.0, 1.0)],
		["Turning", clampf(sub.turn / (8.0 * TURN_SCALE), 0.0, 1.0)],
		["Fire rate", clampf(1.0 / sub.fire_delay / 14.0, 0.0, 1.0)],
		["Torpedo size", clampf(sub.bullet_size / 2.0, 0.0, 1.0)],
		["Sensor range", clampf(sub.sensor_range / 540.0, 0.0, 1.0)],
	]


## Draws a built sub on `ci` at `at`, facing `angle`. `prop` animates the
## propeller. cone_scale > 0 also draws the sensor cone at that fraction of
## its range (the game draws its own cone, clipped by walls).
## `only` = a part kind ("body", "thruster", ...) draws just that part.
static func draw_sub(ci: CanvasItem, sub: Dictionary, at: Vector2, angle: float,
		scale: float, prop: float, cone_scale := 0.0, only := "") -> void:
	ci.draw_set_transform(at, angle, Vector2(scale, scale))
	var all := only == ""
	if cone_scale > 0.0 and (all or only == "sensor"):
		_draw_cone(ci, sub, Vector2(sub.nose * 0.6, 0), sub.sensor_range * cone_scale)
	if all or only == "thruster":
		_draw_thruster(ci, sub, prop)
	if all or only == "guns":
		_draw_guns(ci, sub)
	if all or only == "body":
		_draw_body(ci, sub)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A sensor on its own (for the garage tray): its eye and a cone whose
## length shows its range relative to the longest sensor.
static func draw_sensor_icon(ci: CanvasItem, sensor: Dictionary, at: Vector2, max_len: float) -> void:
	var sub := {"sensor_color": sensor.color, "sensor_half": sensor.half}
	ci.draw_set_transform(at, 0.0, Vector2.ONE)
	_draw_cone(ci, sub, Vector2.ZERO, max_len * (0.25 + 0.75 * sensor.range / 540.0), 0.35)
	ci.draw_circle(Vector2.ZERO, 9.0, sensor.color)
	ci.draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 16, Color(0, 0, 0, 0.5), 2.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _draw_cone(ci: CanvasItem, sub: Dictionary, o: Vector2, length: float, alpha := 0.12) -> void:
	var pts := PackedVector2Array([o])
	for i in 13:
		var a: float = lerpf(-sub.sensor_half, sub.sensor_half, i / 12.0)
		pts.append(o + Vector2.from_angle(a) * length)
	ci.draw_colored_polygon(pts, Color(sub.sensor_color, alpha))


## Broken parts are drawn dark and grey.
static func _tint(sub: Dictionary, kind: int, c: Color) -> Color:
	if sub.has("broken") and sub.broken[kind]:
		return c.lerp(Color(0.3, 0.3, 0.32), 0.75)
	return c


static func _draw_thruster(ci: CanvasItem, sub: Dictionary, prop: float) -> void:
	var tcol := _tint(sub, 1, sub.thruster_color)
	var fin: PackedVector2Array = sub.fin
	for s in [1.0, -1.0]:
		var f := PackedVector2Array()
		for p in fin:
			f.append(Vector2(p.x, p.y * s))
		ci.draw_colored_polygon(f, tcol.darkened(0.2))
		ci.draw_polyline(_closed(f), tcol.darkened(0.6), 2.0)
	var blade: float = sub.prop_len * sin(prop)
	for p: Vector2 in sub.props:
		ci.draw_line(p + Vector2(0, -blade), p + Vector2(0, blade), Color(0.7, 0.7, 0.75), 5.0)
		ci.draw_circle(p + Vector2(2, 0), 4.0, Color(0.5, 0.5, 0.55))


## Barrels stick out past the nose; their base hides under the hull.
static func _draw_guns(ci: CanvasItem, sub: Dictionary) -> void:
	var gcol := _tint(sub, 2, sub.gun_color)
	var gw: float = sub.gun_width
	var guns: Array = sub.guns
	var nose: float = sub.nose
	if guns.size() > 1:
		ci.draw_line(Vector2(nose - 14, guns[0].y), Vector2(nose - 14, guns[-1].y), gcol.darkened(0.4), 6.0)
	for g: Vector2 in guns:
		ci.draw_line(Vector2(nose - 30, g.y), g, gcol.darkened(0.6), gw + 3.0)
		ci.draw_line(Vector2(nose - 30, g.y), g - Vector2(1.5, 0), gcol.darkened(0.15), gw)


static func _draw_body(ci: CanvasItem, sub: Dictionary) -> void:
	var col := _tint(sub, 0, sub.color)
	var dark := col.darkened(0.55)
	for h: PackedVector2Array in sub.hulls:
		ci.draw_colored_polygon(h, col)
		ci.draw_polyline(_closed(h), dark, 2.5)
	var t: Vector3 = sub.tower
	ci.draw_circle(Vector2(t.x, t.y), t.z, col.darkened(0.25))
	ci.draw_arc(Vector2(t.x, t.y), t.z, 0.0, TAU, 24, dark, 2.0)
	var w: Vector3 = sub.window
	if w.z > 0.0:
		ci.draw_circle(Vector2(w.x, w.y), w.z, _tint(sub, 3, sub.sensor_color))
		ci.draw_arc(Vector2(w.x, w.y), w.z, 0.0, TAU, 16, dark, 2.0)


## One part on its own, centred on `c` (for garage tiles and dragging).
static func draw_part_icon(ci: CanvasItem, kind: int, i: int, c: Vector2, scale: float, sensor_len: float) -> void:
	var sub := build([i, i, i, i])   # each part on its own matching body
	var nose: float = sub.nose
	var rear: float = sub.rear
	match kind:
		0:
			draw_sub(ci, sub, c - Vector2((nose + rear) * 0.5 * scale, 6), 0.0, scale, 0.6, 0.0, "body")
		1:   # fins are wide: draw a bit smaller
			var sc := scale * 0.68
			draw_sub(ci, sub, c - Vector2((rear + 15) * sc, 8), 0.0, sc, 0.6, 0.0, "thruster")
		2:
			draw_sub(ci, sub, c - Vector2((nose - 12) * scale, 6), 0.0, scale, 0.6, 0.0, "guns")
		3:
			draw_sensor_icon(ci, part(3, i), c - Vector2(sensor_len * 0.5, 6), sensor_len)


static func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var c := p.duplicate()
	c.append(p[0])
	return c
