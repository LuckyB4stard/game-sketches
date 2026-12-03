extends RefCounted

## The submarines you can pick in the garage: stats and looks.
## All shapes face +x. Fins are given for the top side and mirrored.

static var _list: Array[Dictionary] = []


static func list() -> Array[Dictionary]:
	if _list.is_empty():
		_list = [
			{
				"name": "Minnow",
				"desc": "All-rounder. Quick, nimble, steady torpedoes.",
				"color": Color(0.95, 0.72, 0.2),
				"accel": 1100.0, "drag": 2.4, "turn": 5.5, "backward": 0.55,
				"fire_delay": 0.14, "bullet_speed": 1100.0, "bullet_size": 1.0,
				"radius": 26.0,
				"hulls": [PackedVector2Array([
					Vector2(46, 0), Vector2(36, -10), Vector2(12, -15), Vector2(-24, -15),
					Vector2(-35, -8), Vector2(-35, 8), Vector2(-24, 15), Vector2(12, 15), Vector2(36, 10)])],
				"fin": PackedVector2Array([Vector2(-4, -13), Vector2(-26, -34), Vector2(-36, -31), Vector2(-28, -12)]),
				"tower": Vector3(0, 0, 10), "window": Vector3(28, 0, 6),
				"props": [Vector2(-40, 0)], "prop_len": 14.0,
				"guns": [Vector2(48, 0)],
			},
			{
				"name": "Dart",
				"desc": "Fastest and sharpest turner. Rapid tiny shots, bad in reverse.",
				"color": Color(0.3, 0.85, 0.95),
				"accel": 1550.0, "drag": 2.6, "turn": 7.5, "backward": 0.35,
				"fire_delay": 0.07, "bullet_speed": 1350.0, "bullet_size": 0.65,
				"radius": 20.0,
				"hulls": [PackedVector2Array([
					Vector2(58, 0), Vector2(40, -7), Vector2(10, -10), Vector2(-30, -9),
					Vector2(-38, -5), Vector2(-38, 5), Vector2(-30, 9), Vector2(10, 10), Vector2(40, 7)])],
				"fin": PackedVector2Array([Vector2(-12, -9), Vector2(-36, -28), Vector2(-44, -26), Vector2(-34, -8)]),
				"tower": Vector3(-4, 0, 7), "window": Vector3(38, 0, 4.5),
				"props": [Vector2(-42, 0)], "prop_len": 11.0,
				"guns": [Vector2(60, 0)],
			},
			{
				"name": "Hammer",
				"desc": "Slow, heavy tank. Turns lazily, fires huge slow torpedoes.",
				"color": Color(0.85, 0.35, 0.3),
				"accel": 800.0, "drag": 2.4, "turn": 3.0, "backward": 0.7,
				"fire_delay": 0.45, "bullet_speed": 800.0, "bullet_size": 2.0,
				"radius": 32.0,
				"hulls": [PackedVector2Array([
					Vector2(46, -9), Vector2(46, 9), Vector2(34, 21), Vector2(-26, 23),
					Vector2(-40, 12), Vector2(-40, -12), Vector2(-26, -23), Vector2(34, -21)])],
				"fin": PackedVector2Array([Vector2(-10, -21), Vector2(-26, -40), Vector2(-40, -37), Vector2(-36, -18)]),
				"tower": Vector3(-2, 0, 13), "window": Vector3(32, 0, 7),
				"props": [Vector2(-44, 0)], "prop_len": 18.0,
				"guns": [Vector2(50, 0)],
			},
			{
				"name": "Twin",
				"desc": "Two hulls, two launchers. Fires pairs, steady in every direction.",
				"color": Color(0.45, 0.85, 0.4),
				"accel": 1000.0, "drag": 2.5, "turn": 4.5, "backward": 0.75,
				"fire_delay": 0.2, "bullet_speed": 1050.0, "bullet_size": 0.9,
				"radius": 30.0,
				"hulls": [
					PackedVector2Array([Vector2(12, -10), Vector2(12, 10), Vector2(-18, 10), Vector2(-18, -10)]),
					_pod(-15.0), _pod(15.0)],
				"fin": PackedVector2Array([Vector2(-18, -22), Vector2(-32, -34), Vector2(-40, -31), Vector2(-34, -22)]),
				"tower": Vector3(-3, 0, 9), "window": Vector3(0, 0, 0),
				"props": [Vector2(-40, -15), Vector2(-40, 15)], "prop_len": 9.0,
				"guns": [Vector2(46, -15), Vector2(46, 15)],
			},
		]
	return _list


static func _pod(y: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(44, y), Vector2(34, y - 8), Vector2(-28, y - 8), Vector2(-37, y),
		Vector2(-28, y + 8), Vector2(34, y + 8)])


## Stats scaled 0..1 for the garage bars.
static func stats(sub: Dictionary) -> Array:
	return [
		["Speed", clampf(sub.accel / sub.drag / 620.0, 0.0, 1.0)],
		["Turning", clampf(sub.turn / 8.0, 0.0, 1.0)],
		["Fire rate", clampf(1.0 / sub.fire_delay / 14.0, 0.0, 1.0)],
		["Torpedo size", clampf(sub.bullet_size / 2.0, 0.0, 1.0)],
	]


## Draws a sub on `ci` at `at`, facing `angle`. `prop` animates the propeller.
static func draw_sub(ci: CanvasItem, sub: Dictionary, at: Vector2, angle: float,
		scale: float, prop: float, headlight := false) -> void:
	ci.draw_set_transform(at, angle, Vector2(scale, scale))
	var col: Color = sub.color
	var dark := col.darkened(0.55)

	if headlight:
		ci.draw_colored_polygon(PackedVector2Array([
			Vector2(40, -8), Vector2(330, -110), Vector2(330, 110), Vector2(40, 8)]),
			Color(1.0, 0.95, 0.7, 0.07))

	var fin: PackedVector2Array = sub.fin
	for s in [1.0, -1.0]:
		var f := PackedVector2Array()
		for p in fin:
			f.append(Vector2(p.x, p.y * s))
		ci.draw_colored_polygon(f, col.darkened(0.2))
		ci.draw_polyline(_closed(f), dark, 2.0)

	var blade: float = sub.prop_len * sin(prop)
	for p: Vector2 in sub.props:
		ci.draw_line(p + Vector2(0, -blade), p + Vector2(0, blade), Color(0.7, 0.7, 0.75), 5.0)
		ci.draw_circle(p + Vector2(2, 0), 4.0, Color(0.5, 0.5, 0.55))

	for h: PackedVector2Array in sub.hulls:
		ci.draw_colored_polygon(h, col)
		ci.draw_polyline(_closed(h), dark, 2.5)

	var t: Vector3 = sub.tower
	ci.draw_circle(Vector2(t.x, t.y), t.z, col.darkened(0.25))
	ci.draw_arc(Vector2(t.x, t.y), t.z, 0.0, TAU, 24, dark, 2.0)
	var w: Vector3 = sub.window
	if w.z > 0.0:
		ci.draw_circle(Vector2(w.x, w.y), w.z, Color(0.55, 0.85, 1.0))
		ci.draw_arc(Vector2(w.x, w.y), w.z, 0.0, TAU, 16, dark, 2.0)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var c := p.duplicate()
	c.append(p[0])
	return c
