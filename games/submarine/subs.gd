extends RefCounted

## Submarine parts and presets.
##
## A sub is built from three parts:
##   body      – hull shape, size and turn speed (colour too)
##   thruster  – fins and propellers: thrust and how well it backs up
##   guns      – launchers: fire rate, torpedo speed and size. Toothed
##               jaws ("bite") fire nothing: the sub winds up, lunges at a
##               target in range and bites on contact (fire_delay = time
##               between bites). See ship.gd start_bite() and game.gd.
##   sensor    – the light cone: range and width. With ARMED movement the
##               sub fires by itself whenever an enemy is inside the cone
##               (rock blocks the cone, so it can't see through walls).
## Every part has its own HP ("hp" = max). Guns also have "dmg" per torpedo.
##
## Levels: a part's main stats are given as levels 1..5 ("lv"), never as
## raw numbers. LEVELS turns a level into its value, so every part at the
## same level gets exactly the same number (HP also depends on the kind of
## part, HP_KIND: a hull at 3/5 always has 120, a thruster at 3/5 always 60).
## The garage and menu show the levels as 5 pips. To rebalance, change
## LEVELS (every part follows) or a part's "lv" (moves it a step).
## Sea creatures (enemies) are built from the same four kinds of part:
## their bodies have eyes instead of a tower, "tail" thrusters wag a tail
## fin instead of spinning propellers, "teeth" guns are a toothed mouth and
## a "lure" sensor dangles a glowing bulb. Every part fits every hull.
## Presets are the original four subs. build() turns part indices
## [body, thruster, guns, sensor] into the flat dictionary that ship.gd /
## game.gd use.
## All shapes face +x. Fins are given for the top side and mirrored.

const PART_KINDS := ["body", "thruster", "guns", "sensor"]

# The value of each level 1..5 (index 0 = level 1). Not evenly spaced on purpose.
const LEVELS := {
	"hp": [50.0, 80.0, 120.0, 220.0, 400.0],     # hull HP (other parts: x HP_KIND)
	"speed": [180.0, 210.0, 250.0, 280.0, 330.0],  # top speed forwards, px/s
	"turn": [2.2, 3.0, 4.5, 6.0, 8.0],            # turn speed (x TURN_SCALE)
	"dmg": [5.0, 8.0, 11.0, 22.0, 40.0],          # damage per torpedo / bite
	"rate": [0.45, 0.3, 0.2, 0.14, 0.07],         # torpedoes: seconds between shots
	"bite_rate": [3.0, 2.2, 1.6, 1.1, 0.8],       # jaws: seconds between bites
	"range": [210.0, 270.0, 330.0, 420.0, 560.0], # sensor range, px
}
const HP_KIND := [1.0, 0.5, 0.4, 0.33]   # body, thruster, guns, sensor
const DRAG := 2.4             # water drag, the same for every body (so "speed" is exact)
const TURN_SCALE := 0.55      # game pace: lower = calmer fights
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


# The cave's creatures (game.gd spawns them). parts: indices as above.
const CREATURES := [
	{"name": "Piranha", "parts": [4, 4, 4, 4]},
	{"name": "Angler", "parts": [5, 5, 5, 5]},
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
			"lv": {"hp": 3, "turn": 4}, "radius": 26.0,
			"nose": 46.0, "rear": -35.0, "half": 13.0,
			"hulls": [PackedVector2Array([
				Vector2(46, 0), Vector2(36, -10), Vector2(12, -15), Vector2(-24, -15),
				Vector2(-35, -8), Vector2(-35, 8), Vector2(-24, 15), Vector2(12, 15), Vector2(36, 10)])],
			"tower": Vector3(0, 0, 10), "window": Vector3(28, 0, 6),
		},
		{
			"name": "Dart", "color": Color(0.3, 0.85, 0.95),
			"lv": {"hp": 2, "turn": 5}, "radius": 20.0,
			"nose": 58.0, "rear": -38.0, "half": 9.0,
			"hulls": [PackedVector2Array([
				Vector2(58, 0), Vector2(40, -7), Vector2(10, -10), Vector2(-30, -9),
				Vector2(-38, -5), Vector2(-38, 5), Vector2(-30, 9), Vector2(10, 10), Vector2(40, 7)])],
			"tower": Vector3(-4, 0, 7), "window": Vector3(38, 0, 4.5),
		},
		{
			"name": "Hammer", "color": Color(0.85, 0.35, 0.3),
			"lv": {"hp": 4, "turn": 2}, "radius": 32.0,
			"nose": 46.0, "rear": -40.0, "half": 21.0,
			"hulls": [PackedVector2Array([
				Vector2(46, -9), Vector2(46, 9), Vector2(34, 21), Vector2(-26, 23),
				Vector2(-40, 12), Vector2(-40, -12), Vector2(-26, -23), Vector2(34, -21)])],
			"tower": Vector3(-2, 0, 13), "window": Vector3(32, 0, 7),
		},
		{
			"name": "Twin", "color": Color(0.45, 0.85, 0.4),
			"lv": {"hp": 3, "turn": 3}, "radius": 30.0,
			"nose": 44.0, "rear": -37.0, "half": 22.0,
			"hulls": [
				PackedVector2Array([Vector2(12, -10), Vector2(12, 10), Vector2(-18, 10), Vector2(-18, -10)]),
				_pod(-15.0), _pod(15.0)],
			"tower": Vector3(-3, 0, 9), "window": Vector3(-3, 0, 5),
		},
		{
			"name": "Piranha", "color": Color(0.6, 0.66, 0.76),
			"lv": {"hp": 1, "turn": 5}, "radius": 15.0,
			"nose": 24.0, "rear": -18.0, "half": 10.0,
			"hulls": [_oval(24.0, -18.0, 10.0, 0.35)],
			"tower": Vector3.ZERO, "window": Vector3(14, 6, 3), "eyes": true,
			"spots": [Vector3(-2, 0, 4), Vector3(6, 0, 3)],
		},
		{
			"name": "Angler", "color": Color(0.46, 0.33, 0.4),
			"lv": {"hp": 5, "turn": 1}, "radius": 46.0,
			"nose": 56.0, "rear": -46.0, "half": 40.0,
			"hulls": [_oval(56.0, -46.0, 40.0, 0.2)],
			"tower": Vector3.ZERO, "window": Vector3(28, 27, 5), "eyes": true,
			"spots": [Vector3(-10, -18, 7), Vector3(-22, 12, 9), Vector3(4, 16, 6), Vector3(-30, -6, 5),
				Vector3(10, -24, 5)],
		},
	]
	# Fin points: x relative to the body's rear, y relative to its half-width
	# (0 = hull edge, negative = further out). Props: x from the rear;
	# y = spread * (half - 7), so 0 = centre, +-1 = one on each side.
	_thrusters = [
		{
			"name": "Minnow", "color": Color(0.95, 0.72, 0.2),
			"lv": {"hp": 3, "speed": 3}, "backward": 0.55,
			"fin": PackedVector2Array([Vector2(31, 0), Vector2(9, -21), Vector2(-1, -18), Vector2(7, 1)]),
			"props": [Vector2(-5, 0)], "prop_len": 14.0,
		},
		{
			"name": "Dart", "color": Color(0.3, 0.85, 0.95),
			"lv": {"hp": 2, "speed": 5}, "backward": 0.35,
			"fin": PackedVector2Array([Vector2(26, 0), Vector2(2, -19), Vector2(-6, -17), Vector2(4, 1)]),
			"props": [Vector2(-4, 0)], "prop_len": 11.0,
		},
		{
			"name": "Hammer", "color": Color(0.85, 0.35, 0.3),
			"lv": {"hp": 4, "speed": 1}, "backward": 0.7,
			"fin": PackedVector2Array([Vector2(30, 0), Vector2(14, -19), Vector2(0, -16), Vector2(4, 3)]),
			"props": [Vector2(-4, 0)], "prop_len": 18.0,
		},
		{
			"name": "Twin", "color": Color(0.45, 0.85, 0.4),
			"lv": {"hp": 3, "speed": 2}, "backward": 0.75,
			"fin": PackedVector2Array([Vector2(19, 0), Vector2(5, -12), Vector2(-3, -9), Vector2(3, 0)]),
			"props": [Vector2(-3, -1), Vector2(-3, 1)], "prop_len": 9.0,
		},
		{
			"name": "Piranha", "color": Color(0.9, 0.35, 0.3),
			"lv": {"hp": 1, "speed": 4}, "backward": 0.3,
			"fin": PackedVector2Array([Vector2(26, 0), Vector2(18, -8), Vector2(12, -7), Vector2(16, 1)]),
			"props": [], "prop_len": 0.0,
			"tail": PackedVector2Array([Vector2(3, 0), Vector2(-6, -4), Vector2(-17, -12), Vector2(-12, 0),
				Vector2(-17, 12), Vector2(-6, 4)]),
		},
		{
			"name": "Angler", "color": Color(0.55, 0.38, 0.45),
			"lv": {"hp": 5, "speed": 2}, "backward": 0.5,   # speed 2: faster than any sub backing away
			"fin": PackedVector2Array([Vector2(62, 0), Vector2(46, -16), Vector2(32, -13), Vector2(40, 2)]),
			"props": [], "prop_len": 0.0,
			"tail": PackedVector2Array([Vector2(6, -10), Vector2(-14, -16), Vector2(-34, -26), Vector2(-28, 0),
				Vector2(-34, 26), Vector2(-14, 16), Vector2(6, 10)]),
		},
	]
	# Barrels: x of the muzzle past the body's nose, y as spread (see above).
	_guns = [
		{
			"name": "Minnow", "color": Color(0.95, 0.72, 0.2),
			"lv": {"hp": 3, "dmg": 3, "rate": 4}, "bullet_speed": 1100.0, "bullet_size": 1.0,
			"barrels": [Vector2(8, 0)], "width": 5.0,
		},
		{
			"name": "Dart", "color": Color(0.3, 0.85, 0.95),
			"lv": {"hp": 2, "dmg": 1, "rate": 5}, "bullet_speed": 1350.0, "bullet_size": 0.65,
			"barrels": [Vector2(12, 0)], "width": 3.0,
		},
		{
			"name": "Hammer", "color": Color(0.85, 0.35, 0.3),
			"lv": {"hp": 4, "dmg": 5, "rate": 1}, "bullet_speed": 800.0, "bullet_size": 2.0,
			"barrels": [Vector2(7, 0)], "width": 12.0,
		},
		{
			"name": "Twin", "color": Color(0.45, 0.85, 0.4),
			"lv": {"hp": 3, "dmg": 2, "rate": 3}, "bullet_speed": 1050.0, "bullet_size": 0.9,
			"barrels": [Vector2(8, -1), Vector2(8, 1)], "width": 5.0,
		},
		{
			"name": "Piranha", "color": Color(0.95, 0.92, 0.85),
			"lv": {"hp": 1, "dmg": 3, "rate": 4}, "bullet_speed": 900.0, "bullet_size": 0.6,
			"barrels": [Vector2(4, 0)], "width": 3.0, "teeth": 4, "tooth": 5.0,
			"bite": {"range": 210.0, "speed": 680.0, "windup": 0.3},
		},
		{
			"name": "Angler", "color": Color(0.9, 0.88, 0.75),
			"lv": {"hp": 5, "dmg": 5, "rate": 2}, "bullet_speed": 650.0, "bullet_size": 2.6,
			"barrels": [Vector2(6, 0)], "width": 4.0, "teeth": 9, "tooth": 11.0,
			"bite": {"range": 280.0, "speed": 600.0, "windup": 0.6},
		},
	]

	# Sensor cone: range in px, half-angle in radians. Its colour lights the
	# sub's window and the cone.
	_sensors = [
		{"name": "Lamp", "color": Color(1.0, 0.95, 0.7), "lv": {"hp": 3, "range": 3}, "half": 0.34},
		{"name": "Needle", "color": Color(0.6, 0.95, 1.0), "lv": {"hp": 2, "range": 5}, "half": 0.11},
		{"name": "Flood", "color": Color(1.0, 0.7, 0.55), "lv": {"hp": 4, "range": 1}, "half": 0.75},
		{"name": "Fan", "color": Color(0.7, 1.0, 0.65), "lv": {"hp": 3, "range": 4}, "half": 0.24},
		{"name": "Piranha", "color": Color(1.0, 0.85, 0.3), "lv": {"hp": 1, "range": 2}, "half": 0.5},
		{"name": "Angler", "color": Color(0.55, 1.0, 0.85), "lv": {"hp": 5, "range": 5}, "half": 0.3,
			"lure": true},
	]
	_apply_levels()


## Fills in each part's real numbers from its levels ("lv", see LEVELS).
static func _apply_levels() -> void:
	var lists: Array = [_bodies, _thrusters, _guns, _sensors]
	for k in 4:
		for p: Dictionary in lists[k]:
			var lv: Dictionary = p.lv
			p.hp = roundf(level_value("hp", lv.hp) * HP_KIND[k])
			match k:
				0:
					p.turn = level_value("turn", lv.turn)
				1:
					p.speed = level_value("speed", lv.speed)
				2:
					p.dmg = level_value("dmg", lv.dmg)
					p.fire_delay = level_value("rate" if p.get("bite", {}).is_empty() else "bite_rate", lv.rate)
				3:
					p.range = level_value("range", lv.range)


## The value of `stat` at `level` (1..5).
static func level_value(stat: String, level: int) -> float:
	return float(LEVELS[stat][clampi(level, 1, 5) - 1])


## A fish-shaped outline from nose to rear, `half` wide; `point` (0..1)
## makes the tail end narrower than the head.
static func _oval(nose: float, rear: float, half: float, point: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var cx := (nose + rear) * 0.5
	var rx := (nose - rear) * 0.5
	for i in 24:
		var a := i * TAU / 24.0
		var x := cos(a)
		var y := sin(a) * half * (1.0 - point * (1.0 - x) * 0.5)
		pts.append(Vector2(cx + x * rx, y))
	return pts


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
	var tail := PackedVector2Array()
	for q: Vector2 in t.get("tail", PackedVector2Array()):
		tail.append(Vector2(rear + q.x, q.y))
	var guns: Array[Vector2] = []
	for q: Vector2 in g.barrels:
		guns.append(Vector2(nose + q.x, q.y * spread))

	return {
		"color": b.color, "thruster_color": t.color, "gun_color": g.color,
		"accel": t.speed * DRAG, "drag": DRAG, "turn": b.turn * TURN_SCALE, "backward": t.backward,
		"lv": {"speed": t.lv.speed, "turn": b.lv.turn, "rate": g.lv.rate, "dmg": g.lv.dmg, "range": sn.lv.range},
		"fire_delay": g.fire_delay, "bullet_speed": g.bullet_speed * BULLET_SCALE, "bullet_size": g.bullet_size,
		"radius": b.radius, "nose": nose, "rear": rear, "dmg": g.dmg,
		"broken": [false, false, false, false],   # set by ship.gd as parts break
		"hulls": b.hulls, "tower": b.tower, "window": b.window,
		"fin": fin, "props": props, "prop_len": t.prop_len,
		"bite": g.get("bite", {}), "gape": 0.0,
		"guns": guns, "gun_width": g.width, "teeth": int(g.get("teeth", 0)), "tooth": float(g.get("tooth", 0.0)),
		"tail": tail, "eyes": b.get("eyes", false), "spots": b.get("spots", []),
		"half": half, "lure": sn.get("lure", false),
		"sensor_color": sn.color, "sensor_range": sn.range, "sensor_half": sn.half,
	}


## A built sub's stat levels (1..5) for the garage / menu pips.
static func stats(sub: Dictionary) -> Array:
	return [
		["Speed", int(sub.lv.speed)],
		["Turning", int(sub.lv.turn)],
		["Attack rate", int(sub.lv.rate)],
		["Hit power", int(sub.lv.dmg)],
		["Sensor range", int(sub.lv.range)],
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
	var mouth: bool = sub.teeth > 0
	if (all or only == "guns") and not mouth:
		_draw_guns(ci, sub)
	if all or only == "body":
		_draw_body(ci, sub)
	if (all or only == "guns") and mouth:
		_draw_mouth(ci, sub)
	if all and sub.lure:
		_draw_lure(ci, sub, prop)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A sensor on its own (for the garage tray): its eye and a cone whose
## length shows its range relative to the longest sensor.
static func draw_sensor_icon(ci: CanvasItem, sensor: Dictionary, at: Vector2, max_len: float) -> void:
	var sub := {"sensor_color": sensor.color, "sensor_half": sensor.half}
	ci.draw_set_transform(at, 0.0, Vector2.ONE)
	_draw_cone(ci, sub, Vector2.ZERO, max_len * (0.25 + 0.75 * sensor.range / level_value("range", 5)), 0.35)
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
	var tail: PackedVector2Array = sub.tail
	if not tail.is_empty():
		# Tail fin wags around where it joins the body.
		var pivot := Vector2(sub.rear, 0)
		var wag := sin(prop * 0.35) * 0.35
		var tp := PackedVector2Array()
		for p in tail:
			tp.append(pivot + (p - pivot).rotated(wag))
		ci.draw_colored_polygon(tp, tcol.darkened(0.1))
		ci.draw_polyline(_closed(tp), tcol.darkened(0.6), 2.0)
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
	for sp: Vector3 in sub.spots:
		ci.draw_circle(Vector2(sp.x, sp.y), sp.z, col.darkened(0.2))
	var t: Vector3 = sub.tower
	if t.z > 0.0:
		ci.draw_circle(Vector2(t.x, t.y), t.z, col.darkened(0.25))
		ci.draw_arc(Vector2(t.x, t.y), t.z, 0.0, TAU, 24, dark, 2.0)
	var w: Vector3 = sub.window
	if w.z > 0.0:
		for side in ([1.0, -1.0] if sub.eyes else [1.0]):
			var e := Vector2(w.x, w.y * side)
			ci.draw_circle(e, w.z, _tint(sub, 3, sub.sensor_color))
			ci.draw_arc(e, w.z, 0.0, TAU, 16, dark, 2.0)
			if sub.eyes:
				ci.draw_circle(e + Vector2(w.z * 0.25, 0), w.z * 0.45, Color(0.05, 0.05, 0.08))


## A toothed mouth across the nose (drawn over the body). The curve follows
## an oval nose; teeth point forwards.
static func _draw_mouth(ci: CanvasItem, sub: Dictionary) -> void:
	var gcol := _tint(sub, 2, sub.gun_color)
	var half: float = sub.half
	var nose: float = sub.nose
	var depth := (nose - float(sub.rear)) * 0.5
	var w := maxf(half * 0.75, 5.0)
	var n: int = sub.teeth
	var edge := func(y: float) -> float:
		var f := clampf(y / maxf(half, 1.0), -1.0, 1.0)
		return nose - depth * (1.0 - sqrt(1.0 - f * f))
	var line := PackedVector2Array()
	for i in 13:
		var y := lerpf(-w, w, i / 12.0)
		line.append(Vector2(edge.call(y) - 3.0, y))
	# Winding up to bite: the mouth gapes open (dark inside) and the teeth grow.
	var gape := float(sub.get("gape", 0.0))
	if gape > 0.0:
		var inside := line.duplicate()
		inside.append(Vector2(nose - depth * (0.35 + 0.4 * gape), 0))
		ci.draw_colored_polygon(inside, Color(0.35, 0.02, 0.06))
	ci.draw_polyline(line, Color(0.1, 0.03, 0.05), sub.gun_width + 1.0)
	var len: float = sub.tooth * (1.0 + 0.6 * gape)
	var bw := minf(w * 2.0 / n * 0.45, len * 0.5)
	for i in n:
		var y := lerpf(-w * 0.9, w * 0.9, (i + 0.5) / n)
		var x: float = edge.call(y) - 3.0
		var l := len * (1.0 - 0.4 * absf(y) / w)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, y - bw), Vector2(x + l, y), Vector2(x, y + bw)]),
			gcol)


## The angler's lure: a stalk from the head arching forward to a glowing bulb.
static func _draw_lure(ci: CanvasItem, sub: Dictionary, prop: float) -> void:
	var nose: float = sub.nose
	var c := _tint(sub, 3, sub.sensor_color)
	var sway := sin(prop * 0.2) * 5.0
	var pts := PackedVector2Array()
	for i in 9:
		var f := i / 8.0
		pts.append(Vector2(lerpf(nose * 0.2, nose + 22.0, f), sway * f * f - sin(f * PI) * 6.0))
	ci.draw_polyline(pts, _tint(sub, 0, sub.color).darkened(0.35), 3.0)
	var bulb := pts[pts.size() - 1]
	if not sub.broken[3]:
		ci.draw_circle(bulb, 14.0, Color(c, 0.18))
	ci.draw_circle(bulb, 6.0, c)


## One part on its own, centred on `c` (for garage tiles and dragging).
static func draw_part_icon(ci: CanvasItem, kind: int, i: int, c: Vector2, scale: float, sensor_len: float) -> void:
	var sub := build([i, i, i, i])   # each part on its own matching body
	var nose: float = sub.nose
	var rear: float = sub.rear
	# Big parts (the angler's) shrink to fit a tile.
	scale *= minf(1.0, 84.0 / (nose - rear))
	match kind:
		0:
			draw_sub(ci, sub, c - Vector2((nose + rear) * 0.5 * scale, 6), 0.0, scale, 0.6, 0.0, "body")
		1 when not sub.tail.is_empty():
			# Centre between the tail tip and the front of the side fins.
			var lo := INF
			var hi := -INF
			var tall := 0.0   # fins are mirrored: height = 2 * furthest y
			for q: Vector2 in sub.tail + sub.fin:
				lo = minf(lo, q.x)
				hi = maxf(hi, q.x)
				tall = maxf(tall, absf(q.y) * 2.0)
			var sc := scale * minf(1.0, minf(80.0 / (hi - lo), 70.0 / tall))
			draw_sub(ci, sub, c - Vector2((lo + hi) * 0.5 * sc, 6), 0.0, sc, 0.6, 0.0, "thruster")
		1:   # fins are wide: draw a bit smaller
			var sc := scale * 0.68
			draw_sub(ci, sub, c - Vector2((rear + 15) * sc, 8), 0.0, sc, 0.6, 0.0, "thruster")
		2:
			var back := 12.0 if sub.teeth == 0 else -2.0
			draw_sub(ci, sub, c - Vector2((nose - back) * scale, 6), 0.0, scale, 0.6, 0.0, "guns")
		3:
			draw_sensor_icon(ci, part(3, i), c - Vector2(sensor_len * 0.5, 6), sensor_len)


static func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var c := p.duplicate()
	c.append(p[0])
	return c
