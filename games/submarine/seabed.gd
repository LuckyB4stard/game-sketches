extends RefCounted

## The ocean floor the dive takes place over (seen from above): sand, rocks
## that block subs, torpedoes and sensors, plus seaweed, coral, shells,
## starfish and pebbles that are only decoration.
##
## The layout comes from a fixed seed, so it's the same every dive.
## Rocks are polygons; a grid of cells finds the ones near a point or ray
## quickly (there are a lot of them).

const SEED := 20261204
const CELL := 400.0
const BORDER := 80.0           # solid rock strip around the edge
const GAP := 150.0             # narrowest passage between rocks

const SAND := Color(0.11, 0.17, 0.19)        # the clear colour: the floor
const SAND_LIGHT := Color(0.2, 0.22, 0.2, 0.45)
const CURRENT := 0.6           # direction the seaweed leans (radians)
const ROCK := Color(0.22, 0.27, 0.27)
const ROCK_LIGHT := Color(0.3, 0.36, 0.34)
const ROCK_EDGE := Color(0.07, 0.1, 0.11)

var world: Rect2
var rocks: Array[PackedVector2Array] = []
var boxes: Array[Rect2] = []
var _tops: Array[PackedVector2Array] = []    # lighter top of each rock
var _rock_cols: PackedColorArray = []
var _grid := {}                              # Vector2i -> PackedInt32Array
var _stamp := PackedInt32Array()
var _stamp_id := 0

# Decoration. Each entry has "pos" and "r" (for skipping off-screen ones).
var _patches: Array[Dictionary] = []    # poly
var _ripples: Array[Dictionary] = []    # lines: Array[PackedVector2Array]
var _pebbles: Array[Dictionary] = []    # col
var _weeds: Array[Dictionary] = []      # strands: [{dir, len, phase}], col
var _corals: Array[Dictionary] = []     # segs (PackedVector2Array pairs), col, tips
var _shells: Array[Dictionary] = []     # ang, col
var _stars: Array[Dictionary] = []      # poly, col

var _rng := RandomNumberGenerator.new()


## Builds the floor for `w`, keeping rocks `clear_r` away from `clear_at`.
func generate(w: Rect2, clear_at: Vector2, clear_r: float) -> void:
	world = w
	_rng.seed = SEED
	_make_border()
	_make_rocks(clear_at, clear_r)
	_build_grid()
	_make_decor()


# --- Rocks ------------------------------------------------------------------

func _make_border() -> void:
	var x0 := world.position.x
	var y0 := world.position.y
	var x1 := world.end.x
	var y1 := world.end.y
	for r in [Rect2(x0, y0, world.size.x, BORDER), Rect2(x0, y1 - BORDER, world.size.x, BORDER),
			Rect2(x0, y0, BORDER, world.size.y), Rect2(x1 - BORDER, y0, BORDER, world.size.y)]:
		_add_rock(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)]))
	# Boulders along the inside of the edge so it isn't a straight line.
	for side in 4:
		var length := world.size.x if side < 2 else world.size.y
		var t := 0.0
		while t < length:
			var size := _rng.randf_range(60.0, 150.0)
			var inset := BORDER + _rng.randf_range(-20.0, size * 0.5)
			var p: Vector2
			match side:
				0: p = Vector2(x0 + t, y0 + inset)
				1: p = Vector2(x0 + t, y1 - inset)
				2: p = Vector2(x0 + inset, y0 + t)
				_: p = Vector2(x1 - inset, y0 + t)
			_add_rock(_blob(p, size, 0.3))
			t += size * _rng.randf_range(1.1, 1.7)


## Rock clusters scattered over the floor, with room to pass between.
func _make_rocks(clear_at: Vector2, clear_r: float) -> void:
	var placed: Array[Vector3] = []   # x, y, radius
	var inner := world.grow(-BORDER - 200.0)
	for attempt in 1500:
		var r := _rng.randf_range(60.0, 200.0)
		if _rng.randf() < 0.25:
			r = _rng.randf_range(240.0, 340.0)
		var p := Vector2(_rng.randf_range(inner.position.x, inner.end.x),
			_rng.randf_range(inner.position.y, inner.end.y))
		if p.distance_to(clear_at) < clear_r + r:
			continue
		var ok := true
		for q in placed:
			if p.distance_to(Vector2(q.x, q.y)) < r + q.z + GAP:
				ok = false
				break
		if not ok:
			continue
		placed.append(Vector3(p.x, p.y, r))
		# A main boulder plus a couple of smaller lumps leaning on it.
		_add_rock(_blob(p, r * 0.8, 0.25))
		for k in _rng.randi_range(0, 2 if r < 200.0 else 4):
			var a := _rng.randf() * TAU
			var lr := r * _rng.randf_range(0.35, 0.5)
			_add_rock(_blob(p + Vector2.from_angle(a) * (r - lr) * 0.9, lr, 0.3))


## A lumpy round outline of about radius `r` (bumpiness 0..1).
func _blob(c: Vector2, r: float, bump: float, n := 0) -> PackedVector2Array:
	if n <= 0:
		n = clampi(int(r / 11.0), 9, 22)
	var pts := PackedVector2Array()
	var stretch := _rng.randf_range(0.75, 1.25)
	var turn := _rng.randf() * TAU
	for i in n:
		var a := (i + _rng.randf_range(-0.3, 0.3)) * TAU / n
		var d := r * (1.0 - bump * _rng.randf())
		pts.append(c + Vector2(cos(a) * d * stretch, sin(a) * d / stretch).rotated(turn))
	return pts


func _add_rock(poly: PackedVector2Array) -> void:
	rocks.append(poly)
	var box := Rect2(poly[0], Vector2.ZERO)
	var c := Vector2.ZERO
	for p in poly:
		box = box.expand(p)
		c += p
	c /= poly.size()
	boxes.append(box)
	var r := box.size.length() * 0.25
	var top := PackedVector2Array()
	for p in poly:
		top.append(c + (p - c) * 0.72 + Vector2(-0.08, -0.1) * r)
	_tops.append(top)
	var v := _rng.randf_range(-0.03, 0.03)
	_rock_cols.append(Color(ROCK.r + v, ROCK.g + v, ROCK.b + v * 0.5))


func _build_grid() -> void:
	for i in rocks.size():
		var b := boxes[i]
		for cx in range(floori(b.position.x / CELL), floori(b.end.x / CELL) + 1):
			for cy in range(floori(b.position.y / CELL), floori(b.end.y / CELL) + 1):
				var key := Vector2i(cx, cy)
				if not _grid.has(key):
					_grid[key] = PackedInt32Array()
				_grid[key].append(i)
	_stamp.resize(rocks.size())


## Indices of the rocks whose box touches `r`.
func near(r: Rect2) -> PackedInt32Array:
	_stamp_id += 1
	var out := PackedInt32Array()
	for cx in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
		for cy in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
			var list = _grid.get(Vector2i(cx, cy))
			if list == null:
				continue
			for i: int in list:
				if _stamp[i] != _stamp_id:
					_stamp[i] = _stamp_id
					if boxes[i].intersects(r, true):
						out.append(i)
	return out


## How far a ray from `o` along unit `d` gets before rock, capped at `max_len`.
func ray_dist(o: Vector2, d: Vector2, max_len: float) -> float:
	var end := o + d * max_len
	var t := max_len
	for i in near(Rect2(o, Vector2.ZERO).expand(end).grow(1.0)):
		var poly := rocks[i]
		var n := poly.size()
		for k in n:
			var hit = Geometry2D.segment_intersects_segment(o, end, poly[k], poly[(k + 1) % n])
			if hit != null:
				t = minf(t, o.distance_to(hit))
	return t


func is_rock(p: Vector2) -> bool:
	if not world.has_point(p):
		return true
	for i in near(Rect2(p, Vector2.ONE)):
		if Geometry2D.is_point_in_polygon(p, rocks[i]):
			return true
	return false


## True if `p` is in rock or closer than `margin` to it.
func near_rock(p: Vector2, margin: float) -> bool:
	if not world.grow(-BORDER - margin).has_point(p):
		return true
	for i in near(Rect2(p - Vector2(margin, margin), Vector2(margin, margin) * 2.0)):
		var poly := rocks[i]
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
		var n := poly.size()
		for k in n:
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % n])) < margin:
				return true
	return false


## Physics bodies for every rock (added under `parent`).
func add_bodies(parent: Node) -> void:
	var body := StaticBody2D.new()
	for poly in rocks:
		var shape := CollisionPolygon2D.new()
		shape.polygon = poly
		body.add_child(shape)
	parent.add_child(body)


# --- Decoration -------------------------------------------------------------

func _free_spot(margin: float) -> Vector2:
	var p := world.get_center()
	for attempt in 30:
		p = Vector2(_rng.randf_range(world.position.x + BORDER, world.end.x - BORDER),
			_rng.randf_range(world.position.y + BORDER, world.end.y - BORDER))
		if not near_rock(p, margin):
			return p
	return p


## A spot on the sand right next to a rock (for coral and seaweed).
func _spot_by_rock(margin: float) -> Vector2:
	for attempt in 30:
		var i := _rng.randi_range(4, rocks.size() - 1)
		var poly := rocks[i]
		var p := poly[_rng.randi_range(0, poly.size() - 1)]
		var out := (p - boxes[i].get_center()).normalized()
		p += out * _rng.randf_range(margin, margin + 30.0)
		if not near_rock(p, margin * 0.6):
			return p
	return _free_spot(margin)


func _make_decor() -> void:
	for i in 45:
		var c := _free_spot(0.0)
		var r := _rng.randf_range(150.0, 380.0)
		var poly := _blob(c, r, 0.12, 32)
		_patches.append({"pos": c, "r": r * 1.3, "poly": poly})
	for i in 90:
		var c := _free_spot(30.0)
		var ang := _rng.randf_range(-0.4, 0.4)
		var lines: Array[PackedVector2Array] = []
		var w := _rng.randf_range(60.0, 140.0)
		for k in _rng.randi_range(2, 4):
			var line := PackedVector2Array()
			for j in 9:
				var f := j / 8.0
				line.append(c + Vector2((f - 0.5) * w, k * 14.0 + sin(f * TAU * 1.5) * 4.0).rotated(ang))
			lines.append(line)
		_ripples.append({"pos": c, "r": w, "lines": lines})
	for i in 500:
		var c := _free_spot(8.0)
		var g := _rng.randf_range(0.25, 0.45)
		_pebbles.append({"pos": c, "r": _rng.randf_range(2.5, 7.0),
			"col": Color(g, g * 1.02, g * 0.95, 0.8)})
	for i in 110:
		var c := _spot_by_rock(18.0) if _rng.randf() < 0.6 else _free_spot(20.0)
		var strands: Array[Dictionary] = []
		for k in _rng.randi_range(3, 6):
			strands.append({"dir": CURRENT + _rng.randf_range(-0.9, 0.9), "len": _rng.randf_range(35.0, 100.0),
				"phase": _rng.randf() * TAU})
		var col := Color(0.2, 0.5, 0.25).lerp(Color(0.45, 0.5, 0.2), _rng.randf())
		_weeds.append({"pos": c, "r": 110.0, "strands": strands, "col": col})
	var coral_cols := [Color(0.95, 0.45, 0.5), Color(1.0, 0.62, 0.3), Color(0.72, 0.45, 0.9),
		Color(0.95, 0.85, 0.4)]
	for i in 60:
		var c := _spot_by_rock(26.0)
		var segs := PackedVector2Array()
		var tips := PackedVector2Array()
		for k in _rng.randi_range(3, 5):
			_branch(c, _rng.randf() * TAU, _rng.randf_range(18.0, 30.0), 3, segs, tips)
		_corals.append({"pos": c, "r": 90.0, "segs": segs, "tips": tips,
			"col": coral_cols[_rng.randi_range(0, coral_cols.size() - 1)]})
	for i in 50:
		var c := _free_spot(10.0)
		_shells.append({"pos": c, "r": 12.0, "ang": _rng.randf() * TAU,
			"col": Color(0.9, 0.82, 0.7).lerp(Color(0.95, 0.65, 0.6), _rng.randf())})
	for i in 22:
		var c := _free_spot(20.0)
		var poly := PackedVector2Array()
		var size := _rng.randf_range(12.0, 20.0)
		var turn := _rng.randf() * TAU
		for k in 10:
			poly.append(c + Vector2.from_angle(turn + k * TAU / 10.0) * (size if k % 2 == 0 else size * 0.4))
		_stars.append({"pos": c, "r": size, "poly": poly,
			"col": Color(0.95, 0.5, 0.25).lerp(Color(0.85, 0.3, 0.35), _rng.randf())})


func _branch(from: Vector2, ang: float, length: float, depth: int, segs: PackedVector2Array,
		tips: PackedVector2Array) -> void:
	var to := from + Vector2.from_angle(ang) * length
	segs.append(from)
	segs.append(to)
	if depth <= 0:
		tips.append(to)
		return
	for s in [-1.0, 1.0]:
		_branch(to, ang + s * _rng.randf_range(0.3, 0.7), length * 0.72, depth - 1, segs, tips)


# --- Drawing ----------------------------------------------------------------
# Nothing here is redrawn per frame: everything is baked once into big
# triangle meshes, one per CHUNK-sized square and layer, so the phone draws
# a handful of meshes instead of thousands of shapes. Godot skips chunks
# that are off-screen. Seaweed sways in a tiny vertex shader.

const CHUNK := 1200.0
const WEED_SHADER := """
shader_type canvas_item;
uniform vec2 side;
// UV.x = distance from the strand's root (px), UV.y = its phase.
void vertex() {
	VERTEX += side * sin(TIME * 1.4 + UV.y + UV.x * 0.035) * UV.x * 0.3;
}
"""


## Triangles with vertex colours (and UVs for the seaweed shader).
class Mesher:
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()

	func tri(a: Vector2, b: Vector2, c: Vector2, col: Color, ua := Vector2.ZERO, ub := Vector2.ZERO,
			uc := Vector2.ZERO) -> void:
		verts.append_array([a, b, c])
		cols.append_array([col, col, col])
		uvs.append_array([ua, ub, uc])

	func poly(p: PackedVector2Array, col: Color) -> void:
		var idx := Geometry2D.triangulate_polygon(p)
		if idx.is_empty():   # not a simple polygon: fan from the middle
			var c := Vector2.ZERO
			for q in p:
				c += q
			c /= p.size()
			for i in p.size():
				tri(c, p[i], p[(i + 1) % p.size()], col)
			return
		for i in range(0, idx.size(), 3):
			tri(p[idx[i]], p[idx[i + 1]], p[idx[i + 2]], col)

	## A thick line; ua/ub are the UVs at its two ends.
	func line(a: Vector2, b: Vector2, w: float, col: Color, ua := Vector2.ZERO, ub := Vector2.ZERO) -> void:
		var d := (b - a).normalized()
		var n := d.orthogonal() * w * 0.5
		a -= d * w * 0.4   # overlap a little so joints have no gaps
		b += d * w * 0.4
		tri(a + n, b + n, b - n, col, ua, ub, ub)
		tri(a + n, b - n, a - n, col, ua, ub, ua)

	func polyline(p: PackedVector2Array, w: float, col: Color, closed := false) -> void:
		for i in p.size() - 1:
			line(p[i], p[i + 1], w, col)
		if closed:
			line(p[p.size() - 1], p[0], w, col)

	func circle(c: Vector2, r: float, col: Color, n := 10) -> void:
		for i in n:
			tri(c, c + Vector2.from_angle(i * TAU / n) * r, c + Vector2.from_angle((i + 1) * TAU / n) * r, col)

	func node(z: int) -> MeshInstance2D:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance2D.new()
		mi.mesh = mesh
		mi.z_index = z
		return mi


## Bakes the floor into mesh nodes under `parent`, below everything the
## parent draws itself (bullets, bubbles, the sensor cone) and the subs.
func add_meshes(parent: Node) -> void:
	var floor_l := {}
	var rock := {}
	var weed := {}
	var m: Mesher

	# Rock beyond the edge (the camera can see a bit past it).
	var out := world.grow(400)
	m = Mesher.new()
	for r: Rect2 in [Rect2(out.position, Vector2(out.size.x, 400)), Rect2(out.position.x, world.end.y, out.size.x, 400),
			Rect2(out.position, Vector2(400, out.size.y)), Rect2(world.end.x, out.position.y, 400, out.size.y)]:
		m.poly(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			ROCK)
	parent.add_child(m.node(-3))

	for d in _patches:
		_at(floor_l, d.pos).poly(d.poly, SAND_LIGHT)
	var rip := Color(0.22, 0.28, 0.27, 0.45)
	for d in _ripples:
		for l: PackedVector2Array in d.lines:
			_at(floor_l, d.pos).polyline(l, 2.0, rip)
	for d in _pebbles:
		_at(floor_l, d.pos).circle(d.pos, d.r, d.col, 8)
	for d in _shells:
		m = _at(floor_l, d.pos)
		var c: Vector2 = d.pos
		var a: float = d.ang
		var col: Color = d.col
		var fan := PackedVector2Array([c])
		for k in 9:
			fan.append(c + Vector2.from_angle(a - 1.1 + k * 2.2 / 8.0) * 10.0)
		m.poly(fan, col)
		for k in 5:
			m.line(c, c + Vector2.from_angle(a - 0.9 + k * 1.8 / 4.0) * 9.0, 1.0, col.darkened(0.3))
	for d in _stars:
		_at(floor_l, d.pos).poly(d.poly, d.col)
		_at(floor_l, d.pos).circle(d.pos, d.r * 0.3, Color(d.col, 1.0).lightened(0.2), 8)

	# Rocks: soft shadow (on the floor layer, so it never covers a rock),
	# body, lighter top, dark outline.
	for i in rocks.size():
		var poly := rocks[i]
		var c := boxes[i].get_center()
		var shadow := PackedVector2Array()
		for p in poly:
			shadow.append(p + Vector2(10, 14))
		_at(floor_l, c).poly(shadow, Color(0, 0, 0, 0.22))
		m = _at(rock, c)
		m.poly(poly, _rock_cols[i])
		m.poly(_tops[i], Color(ROCK_LIGHT, 0.55))
		m.polyline(poly, 3.0, ROCK_EDGE, true)

	for d in _corals:
		m = _at(rock, d.pos)
		var c: Color = d.col
		var segs: PackedVector2Array = d.segs
		for k in range(0, segs.size(), 2):
			m.line(segs[k], segs[k + 1], 5.0, c.darkened(0.25))
		for t in d.tips:
			m.circle(t, 3.5, c, 8)

	# Seaweed: UV carries distance along the strand and its phase.
	for d in _weeds:
		m = _at(weed, d.pos)
		var col: Color = d.col
		var base: Vector2 = d.pos
		for s: Dictionary in d.strands:
			var dir := Vector2.from_angle(s.dir)
			var length: float = s.len
			var ph: float = s.phase
			for pass_i in 2:
				var w := 7.0 if pass_i == 0 else 4.0
				var cc := col.darkened(0.3) if pass_i == 0 else col
				for j in 4:
					var f0 := j / 4.0
					var f1 := (j + 1) / 4.0
					m.line(base + dir * length * f0, base + dir * length * f1, w, cc,
						Vector2(length * f0, ph), Vector2(length * f1, ph))
		m.circle(base, 6.0, col.darkened(0.4), 8)

	for key in floor_l:
		parent.add_child(floor_l[key].node(-3))
	for key in rock:
		parent.add_child(rock[key].node(-2))
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = WEED_SHADER
	mat.set_shader_parameter("side", Vector2.from_angle(CURRENT).orthogonal())
	for key in weed:
		var node: MeshInstance2D = weed[key].node(-1)
		node.material = mat
		parent.add_child(node)


## The chunk's mesher (in layer dict `layer`) for something at `p`.
func _at(layer: Dictionary, p: Vector2) -> Mesher:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.y / CHUNK))
	if not layer.has(key):
		layer[key] = Mesher.new()
	return layer[key]
