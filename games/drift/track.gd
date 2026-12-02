extends Node3D
## A closed-loop road built from a few control points (Catmull-Rom spline),
## plus grass, kerbs, trees and poles. Everything is generated in code.
## Ground plane: 2D (x, y) = 3D (x, z). Units are metres.

const ROAD_W := 14.0
const KERB_W := 1.2
const STEP := 2.0
# A compact drift course (~850 m): long opening sweeper, tight hairpin,
# a looping right-hander, a long sweeper and an S-section back to the start.
const CONTROL := [
	Vector2(0, 0), Vector2(55, 0), Vector2(90, 12), Vector2(108, 40),
	Vector2(102, 72), Vector2(78, 88), Vector2(50, 86), Vector2(32, 100),
	Vector2(30, 128), Vector2(48, 148), Vector2(78, 152), Vector2(100, 140),
	Vector2(125, 135), Vector2(150, 150), Vector2(158, 178), Vector2(140, 200),
	Vector2(100, 206), Vector2(45, 202), Vector2(5, 192), Vector2(-22, 168),
	Vector2(-28, 140), Vector2(-12, 115), Vector2(-20, 88), Vector2(-38, 60),
	Vector2(-38, 30), Vector2(-25, 8),
]

var points := PackedVector2Array()   # centre line, one point every STEP m
var dirs := PackedVector2Array()     # unit direction of travel
var rights := PackedVector2Array()   # unit vector to the right of travel


func build() -> void:
	_make_centre_line()
	_make_ground()
	_make_road()
	_make_scenery()


## Index of the centre-line point closest to pos. Pass the last result as
## hint to search only nearby (fast), or -1 to search everything.
func nearest(pos: Vector2, hint := -1) -> int:
	var n := points.size()
	var best := 0
	var best_d := INF
	if hint < 0:
		for i in n:
			var d := pos.distance_squared_to(points[i])
			if d < best_d:
				best_d = d
				best = i
		return best
	for k in range(-25, 26):
		var i := (hint + k + n) % n
		var d := pos.distance_squared_to(points[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Sideways distance from the centre line (negative = left of it).
func offset_at(pos: Vector2, i: int) -> float:
	return (pos - points[i]).dot(rights[i])


func heading_at(i: int) -> float:
	return atan2(dirs[i].y, dirs[i].x)


# ------------------------------------------------------------------ build

func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 \
			+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)


func _make_centre_line() -> void:
	var dense := PackedVector2Array()
	var n := CONTROL.size()
	for i in n:
		var p0: Vector2 = CONTROL[(i - 1 + n) % n]
		var p1: Vector2 = CONTROL[i]
		var p2: Vector2 = CONTROL[(i + 1) % n]
		var p3: Vector2 = CONTROL[(i + 2) % n]
		for k in 40:
			dense.append(_catmull(p0, p1, p2, p3, k / 40.0))
	# resample evenly by distance
	points.clear()
	points.append(dense[0])
	var acc := 0.0
	var m := dense.size()
	for i in range(1, m + 1):
		var a := dense[i - 1]
		var b := dense[i % m]
		var seg := a.distance_to(b)
		var used := 0.0
		while acc + (seg - used) >= STEP:
			used += STEP - acc
			points.append(a.lerp(b, used / seg))
			acc = 0.0
		acc += seg - used
	if points[points.size() - 1].distance_to(points[0]) < STEP * 0.5:
		points.remove_at(points.size() - 1)
	var c := points.size()
	dirs.resize(c)
	rights.resize(c)
	for i in c:
		var d := (points[(i + 1) % c] - points[(i - 1 + c) % c]).normalized()
		dirs[i] = d
		rights[i] = Vector2(-d.y, d.x)


func _noise_texture(size: int, base: Color, amount: float, grain: float, freq: float, seed_no: int) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_no
	noise.frequency = freq
	var nimg := noise.get_seamless_image(size, size)
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_no
	for y in size:
		for x in size:
			var v := nimg.get_pixel(x, y).r - 0.5
			var g := rng.randf_range(-grain, grain)
			var c := base * (1.0 + v * amount + g)
			c.a = 1.0
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _make_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	var m := _flat_mat(Color.WHITE)
	m.albedo_texture = _noise_texture(128, Color(0.24, 0.38, 0.15), 0.6, 0.12, 0.05, 3)
	m.uv1_scale = Vector3(90, 90, 1)   # 10 m per tile
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	mi.position = Vector3(60, -0.05, 100)
	add_child(mi)


## Adds a band along the whole loop between two sideways offsets.
## color_at(i) gives each segment's vertex colour; v_scale maps metres to UV.
func _band(st: SurfaceTool, from: float, to: float, y: float, color_at: Callable, v_scale := 0.0) -> void:
	var c := points.size()
	var dist := 0.0
	for i in c:
		var j := (i + 1) % c
		var seg := points[i].distance_to(points[j])
		var col: Color = color_at.call(i)
		var a0 := points[i] + rights[i] * from
		var a1 := points[i] + rights[i] * to
		var b0 := points[j] + rights[j] * from
		var b1 := points[j] + rights[j] * to
		var v0 := dist * v_scale
		var v1 := (dist + seg) * v_scale
		var quad := [[a0, Vector2(0, v0)], [a1, Vector2(1, v0)], [b1, Vector2(1, v1)],
				[a0, Vector2(0, v0)], [b1, Vector2(1, v1)], [b0, Vector2(0, v1)]]
		for q in quad:
			var p: Vector2 = q[0]
			st.set_color(col)
			st.set_normal(Vector3.UP)
			st.set_uv(q[1])
			st.add_vertex(Vector3(p.x, y, p.y))
		dist += seg


func _add_mesh(st: SurfaceTool, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)


func _make_road() -> void:
	var half := ROAD_W * 0.5
	var white := func(_i: int) -> Color: return Color.WHITE

	# asphalt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_band(st, -half, half, 0.0, white, 1.0 / ROAD_W)
	var road := _flat_mat(Color.WHITE)
	road.albedo_texture = _noise_texture(128, Color(0.3, 0.3, 0.32), 0.35, 0.18, 0.08, 7)
	road.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_add_mesh(st, road)

	# kerbs (red/white every 4 m), edge lines and centre dashes
	var vc := _flat_mat(Color.WHITE)
	vc.vertex_color_use_as_albedo = true
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kerb := func(i: int) -> Color:
		return Color(0.85, 0.1, 0.1) if (i / 2) % 2 == 0 else Color(0.95, 0.95, 0.95)
	_band(st, -half - KERB_W, -half, 0.03, kerb)
	_band(st, half, half + KERB_W, 0.03, kerb)
	_band(st, -half + 0.35, -half + 0.6, 0.02, white)
	_band(st, half - 0.6, half - 0.35, 0.02, white)
	_add_mesh(st, vc)

	var dash := _flat_mat(Color(0.95, 0.85, 0.3))
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := points.size()
	for i in range(0, c, 4):   # 2 m dash every 8 m
		var j := (i + 1) % c
		var quad := [points[i] - rights[i] * 0.12, points[i] + rights[i] * 0.12,
				points[j] + rights[j] * 0.12, points[j] - rights[j] * 0.12]
		for k in [0, 1, 2, 0, 2, 3]:
			var p: Vector2 = quad[k]
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, 0.02, p.y))
	_add_mesh(st, dash)


func _distance_to_road(p: Vector2) -> float:
	var best := INF
	for i in range(0, points.size(), 2):
		best = minf(best, p.distance_squared_to(points[i]))
	return sqrt(best)


func _multimesh(mesh: Mesh, mat: Material, transforms: Array[Transform3D], colors := PackedColorArray()) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors.size() > 0
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


func _make_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var half := ROAD_W * 0.5

	# trees: dark green cones, kept away from the road
	var trees: Array[Transform3D] = []
	var tree_cols := PackedColorArray()
	var tries := 0
	while trees.size() < 380 and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-170, 290), rng.randf_range(-130, 330))
		if _distance_to_road(p) < half + 9.0:
			continue
		var s := rng.randf_range(0.7, 1.5)
		var sy := s * rng.randf_range(0.9, 1.4)
		trees.append(Transform3D(Basis.from_scale(Vector3(s, sy, s)), Vector3(p.x, 3.0 * sy, p.y)))
		tree_cols.append(Color(0.12, 0.3, 0.12).lerp(Color(0.2, 0.38, 0.12), rng.randf()))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.8
	cone.height = 6.0
	cone.radial_segments = 7
	cone.rings = 1
	var tree_mat := StandardMaterial3D.new()
	tree_mat.vertex_color_use_as_albedo = true
	tree_mat.roughness = 1.0
	_multimesh(cone, tree_mat, trees, tree_cols)

	# poles along the road every 40 m, alternating sides: good speed cues
	var poles: Array[Transform3D] = []
	var c := points.size()
	for i in range(0, c, 20):
		var side := 1.0 if (i / 20) % 2 == 0 else -1.0
		var p := points[i] + rights[i] * side * (half + KERB_W + 3.0)
		poles.append(Transform3D(Basis(), Vector3(p.x, 3.0, p.y)))
	var pole := BoxMesh.new()
	pole.size = Vector3(0.25, 6.0, 0.25)
	_multimesh(pole, _flat_mat(Color(0.85, 0.85, 0.85)), poles)

	# tyre stacks on the outside of the corners
	var tyres: Array[Transform3D] = []
	for i in range(0, c, 3):
		var turn := dirs[i].angle_to(dirs[(i + 6) % c])
		if absf(turn) < 0.12:
			continue
		var side := -1.0 if turn > 0.0 else 1.0   # outside of the bend
		var p := points[i] + rights[i] * side * (half + KERB_W + 2.0)
		tyres.append(Transform3D(Basis(), Vector3(p.x, 0.45, p.y)))
	var stack := CylinderMesh.new()
	stack.top_radius = 0.4
	stack.bottom_radius = 0.4
	stack.height = 0.9
	stack.radial_segments = 10
	var tyre_cols := PackedColorArray()
	for i in tyres.size():
		tyre_cols.append(Color(0.1, 0.1, 0.1) if i % 3 else Color(0.9, 0.9, 0.9))
	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.vertex_color_use_as_albedo = true
	tyre_mat.roughness = 0.9
	_multimesh(stack, tyre_mat, tyres, tyre_cols)

	# a few blocky buildings further out
	var blocks: Array[Transform3D] = []
	var block_cols := PackedColorArray()
	tries = 0
	while blocks.size() < 30 and tries < 2000:
		tries += 1
		var p := Vector2(rng.randf_range(-220, 340), rng.randf_range(-180, 380))
		if _distance_to_road(p) < half + 30.0:
			continue
		var sz := Vector3(rng.randf_range(10, 30), rng.randf_range(6, 22), rng.randf_range(10, 30))
		var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(sz)
		blocks.append(Transform3D(b, Vector3(p.x, sz.y * 0.5, p.y)))
		block_cols.append(Color(0.55, 0.55, 0.6).lerp(Color(0.75, 0.68, 0.6), rng.randf()))
	var box := BoxMesh.new()
	var block_mat := StandardMaterial3D.new()
	block_mat.vertex_color_use_as_albedo = true
	_multimesh(box, block_mat, blocks, block_cols)
