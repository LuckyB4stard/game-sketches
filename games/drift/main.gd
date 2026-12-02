extends Node3D
## Drift sketch: one car on a looping road. Sets up the world, camera,
## tyre marks and the on-screen controls, and runs the car every frame.

const Share = preload("res://share/share.gd")
const CarScript = preload("res://car.gd")
const TrackScript = preload("res://track.gd")
const HudScript = preload("res://hud.gd")

## Camera modes, cycled with the CAM button.
## follow_vel: 0 = sits behind the car's nose, 1 = sits behind where the car
## is going (shows the car side-on in a drift). lag: higher = snappier.
const CAMS := [
	{"name": "Chase", "dist": 4.6, "height": 1.7, "look": 0.9, "follow_vel": 0.7, "lag": 3.5, "fov": 70.0},
	{"name": "Close", "dist": 3.6, "height": 1.3, "look": 0.8, "follow_vel": 0.0, "lag": 10.0, "fov": 75.0},
	{"name": "Wide", "dist": 8.0, "height": 4.0, "look": 0.0, "follow_vel": 0.85, "lag": 2.0, "fov": 60.0},
	{"name": "Top", "dist": 7.0, "height": 32.0, "look": 0.0, "follow_vel": 0.6, "lag": 2.0, "fov": 55.0},
]
const SKID_MAX := 3000

var track: TrackScript
var car: CarScript
var hud: HudScript
var camera: Camera3D
var cam_button: Button
var edit_button: Button
var default_button: Button

var cam_mode := 0
var cam_yaw := 0.0
var cam_pos := Vector3.ZERO
var track_index := 0

var skids: MultiMesh
var skid_next := 0
var skid_used := 0
var skid_last: Array = [null, null, null, null]

var drift_idle := 0.0
var flash_time := 0.0


func _ready() -> void:
	_make_environment()

	track = TrackScript.new()
	add_child(track)
	track.build()

	_make_skids()

	car = CarScript.new()
	add_child(car)

	camera = Camera3D.new()
	camera.near = 0.3
	camera.far = 1200.0
	add_child(camera)
	camera.make_current()

	_make_ui()
	_reset_car(0)


func _make_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.45, 0.8)
	sky_mat.sky_horizon_color = Color(0.75, 0.82, 0.9)
	sky_mat.ground_horizon_color = Color(0.75, 0.82, 0.9)
	sky_mat.ground_bottom_color = Color(0.3, 0.35, 0.3)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.8, 0.88)
	env.fog_density = 0.0015
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)


func _make_skids() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.04, 0.04, 0.04, 0.5)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	skids = MultiMesh.new()
	skids.transform_format = MultiMesh.TRANSFORM_3D
	skids.mesh = plane
	skids.instance_count = SKID_MAX
	skids.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = skids
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _make_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	hud = HudScript.new()
	ui.add_child(hud)

	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 16)
	bar.add_theme_constant_override("separation", 12)
	ui.add_child(bar)
	var share := _button("Share")
	bar.add_child(share)
	Share.attach(share)
	cam_button = _button("Cam: Chase")
	cam_button.custom_minimum_size.x = 200
	cam_button.pressed.connect(_next_camera)
	bar.add_child(cam_button)
	var reset := _button("Reset")
	reset.pressed.connect(func() -> void: _reset_car(track_index))
	bar.add_child(reset)
	var restart := _button("Restart")
	restart.pressed.connect(_restart)
	bar.add_child(restart)
	edit_button = _button("Controls")
	edit_button.custom_minimum_size.x = 150
	edit_button.pressed.connect(_toggle_edit)
	bar.add_child(edit_button)
	default_button = _button("Default")
	default_button.pressed.connect(func() -> void: hud.reset_layout())
	default_button.visible = false
	bar.add_child(default_button)


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(130, 64)
	b.add_theme_font_size_override("font_size", 28)
	return b


## Edit mode: game paused, controls can be dragged around.
func _toggle_edit() -> void:
	hud.set_editing(not hud.editing)
	edit_button.text = "Done" if hud.editing else "Controls"
	default_button.visible = hud.editing


func _next_camera() -> void:
	cam_mode = (cam_mode + 1) % CAMS.size()
	cam_button.text = "Cam: %s" % CAMS[cam_mode]["name"]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_C:
			_next_camera()
		elif event.physical_keycode == KEY_R:
			_reset_car(track_index)


## Back to the start: car on the start point, tyre marks and score cleared.
func _restart() -> void:
	skid_next = 0
	skid_used = 0
	skids.visible_instance_count = 0
	hud.drift_total = 0.0
	hud.drift_best = 0.0
	hud.drift_flash = ""
	drift_idle = 0.0
	_reset_car(0)


func _reset_car(i: int) -> void:
	car.place(track.points[i], track.heading_at(i))
	track_index = i
	cam_yaw = car.heading
	_place_camera(0.0, true)
	skid_last = [null, null, null, null]
	hud.drift_points = 0.0


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	hud.read_controls()
	if hud.editing:
		return   # paused while moving the controls
	car.gas = hud.gas
	car.brake = hud.brake
	car.clutch = hud.clutch
	car.steer_input = hud.steer

	track_index = track.nearest(car.pos, track_index)
	var off: float = absf(track.offset_at(car.pos, track_index))
	car.on_road = off < TrackScript.ROAD_W * 0.5 + TrackScript.KERB_W
	if off > 160.0:   # wandered far away: back to the road
		_reset_car(track_index)

	car.simulate(delta)
	_update_skids()
	_update_drift(delta)
	_place_camera(delta, false)

	hud.speed_kmh = car.speed_kmh()
	hud.rpm = car.rpm
	hud.limit_rpm = CarScript.LIMIT_RPM
	hud.limiter = car.limiter
	hud.gear_text = "R" if car.reversing else ("N" if car.clutch else str(car.gear))


func _place_camera(delta: float, snap: bool) -> void:
	var c: Dictionary = CAMS[cam_mode]
	var speed: float = car.vel.length()
	var forward_speed: float = car.vel.dot(car.forward())
	var w: float = clampf((speed - 2.0) / 8.0, 0.0, 1.0) * float(c["follow_vel"])
	if forward_speed < 0.0:
		w = 0.0
	var vel_yaw := atan2(car.vel.y, car.vel.x)
	var target_yaw := lerp_angle(car.heading, vel_yaw, w)
	var k := 1.0 if snap else 1.0 - exp(-float(c["lag"]) * delta)
	cam_yaw = lerp_angle(cam_yaw, target_yaw, k)

	var car3 := Vector3(car.pos.x, 0.0, car.pos.y)
	var dir := Vector3(cos(cam_yaw), 0.0, sin(cam_yaw))
	var dist: float = float(c["dist"]) + speed * 0.02
	var want: Vector3 = car3 - dir * dist + Vector3.UP * float(c["height"])
	cam_pos = want if snap else cam_pos.lerp(want, 1.0 - exp(-12.0 * delta))
	camera.global_position = cam_pos
	camera.look_at(car3 + Vector3.UP * float(c["look"]) + dir * 1.5, Vector3.UP)
	camera.fov = float(c["fov"]) + clampf(speed * 0.25, 0.0, 12.0)


func _update_skids() -> void:
	for i in 4:
		var slipping: bool = (car.rear_slip if i >= 2 else car.front_slip) > 2.5
		var p: Vector3 = car.wheel_ground_pos(i)
		if not slipping:
			skid_last[i] = null
			continue
		if skid_last[i] == null:
			skid_last[i] = p
			continue
		var last: Vector3 = skid_last[i]
		if p.distance_to(last) > 0.4:
			_add_skid(last, p)
			skid_last[i] = p


func _add_skid(a: Vector3, b: Vector3) -> void:
	var d := b - a
	var length := d.length()
	if length > 3.0:   # a jump (reset): don't draw a streak
		return
	var fwd := d / length
	var side := Vector3.UP.cross(fwd).normalized()
	var basis := Basis(side * 0.24, Vector3.UP, fwd * length)
	skids.set_instance_transform(skid_next, Transform3D(basis, (a + b) * 0.5 + Vector3(0, 0.04, 0)))
	skid_next = (skid_next + 1) % SKID_MAX
	skid_used = mini(skid_used + 1, SKID_MAX)
	skids.visible_instance_count = skid_used


func _update_drift(delta: float) -> void:
	var angle := rad_to_deg(absf(car.drift_angle()))
	var speed: float = car.vel.length()
	hud.drift_angle = angle
	flash_time = maxf(0.0, flash_time - delta)
	if flash_time <= 0.0:
		hud.drift_flash = ""
	var drifting: bool = speed > 6.0 and angle > 12.0 and angle < 120.0 and car.on_road and not car.reversing
	if drifting:
		hud.drift_points += angle * speed * delta * 0.5
		drift_idle = 0.0
		return
	drift_idle += delta
	if hud.drift_points <= 0.0:
		return
	if not car.on_road or angle >= 120.0:
		hud.drift_flash = "Lost it!"
		hud.drift_points = 0.0
		flash_time = 1.5
	elif drift_idle > 1.2:
		hud.drift_total += hud.drift_points
		hud.drift_best = maxf(hud.drift_best, hud.drift_points)
		hud.drift_flash = "+%d" % int(hud.drift_points)
		hud.drift_points = 0.0
		flash_time = 1.5
