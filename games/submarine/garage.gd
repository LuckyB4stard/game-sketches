extends Control

## First screen: pick a preset sub or build your own from parts, then Dive.

signal dive(sub: Dictionary)

const Share = preload("res://share/share.gd")
const Subs = preload("res://subs.gd")
const SAVE_PATH := "user://garage.cfg"
const PART_LABELS := ["Body", "Thruster", "Guns", "Sensor"]

var selected := 0                 # 0..3 = preset, 4 = custom
var custom: Array = [0, 0, 0, 0]  # part indices: body, thruster, guns, sensor
var _time := 0.0
var _buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP

	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		selected = clampi(int(cfg.get_value("garage", "sub", 0)), 0, Subs.PRESETS.size())
		var c = cfg.get_value("garage", "custom", [0, 0, 0, 0])
		if c is Array and c.size() >= 3:
			if c.size() == 3:   # saved before sensors existed: use the body's own sensor
				c = c + [c[0]]
			for i in 4:
				custom[i] = clampi(int(c[i]), 0, Subs.parts(Subs.PART_KINDS[i]).size() - 1)

	var share := _button("Share", 30)
	share.anchor_left = 1.0
	share.anchor_right = 1.0
	share.offset_left = -190
	share.offset_right = -30
	share.offset_top = 24
	share.offset_bottom = 90
	Share.attach(share, "Submarine")

	var go := _button("DIVE", 48)
	go.anchor_left = 1.0
	go.anchor_right = 1.0
	go.anchor_top = 1.0
	go.anchor_bottom = 1.0
	go.offset_left = -330
	go.offset_right = -40
	go.offset_top = -165
	go.offset_bottom = -50
	go.pressed.connect(func() -> void: dive.emit(current_sub()))


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(b)
	_buttons.append(b)
	return b


func _parts_of(i: int) -> Array:
	return custom if i == Subs.PRESETS.size() else Subs.PRESETS[i].parts


func current_sub() -> Dictionary:
	return Subs.build(_parts_of(selected))


func _is_custom() -> bool:
	return selected == Subs.PRESETS.size()


# --- Layout -----------------------------------------------------------------

func _card_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var w := 160.0
	var h := 135.0
	for i in Subs.PRESETS.size() + 1:
		rects.append(Rect2(40 + i * (w + 16), size.y - h - 40, w, h))
	return rects


func _col_x() -> float:
	return size.x * 0.48


## For each part row: [left arrow rect, right arrow rect].
func _picker_rects() -> Array:
	var x := _col_x() + 150
	var rows := []
	for i in 4:
		var y := 140.0 + i * 58.0
		rows.append([Rect2(x, y, 64, 50), Rect2(x + 64 + 230, y, 64, 50)])
	return rows


func _portrait() -> bool:
	return size.x < size.y


# --- Input ------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if _portrait():
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var p: Vector2 = event.position
	var rects := _card_rects()
	for i in rects.size():
		if rects[i].has_point(p):
			_select(i)
			accept_event()
			return
	if _is_custom():
		var rows := _picker_rects()
		for i in 4:
			for side in 2:
				if rows[i][side].grow(8).has_point(p):
					var n := Subs.parts(Subs.PART_KINDS[i]).size()
					custom[i] = posmod(int(custom[i]) + (1 if side == 1 else -1), n)
					_save()
					accept_event()
					return


func _select(i: int) -> void:
	# Opening Custom for the first time starts from the preset you were on.
	if i == Subs.PRESETS.size() and not _is_custom() and custom == [0, 0, 0, 0]:
		custom = Subs.PRESETS[selected].parts.duplicate()
	selected = i
	_save()


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "sub", selected)
	cfg.set_value("garage", "custom", custom)
	cfg.save(SAVE_PATH)


func _process(delta: float) -> void:
	_time += delta
	# Always cover the whole screen (anchors alone don't size us under a CanvasLayer).
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	for b in _buttons:
		b.visible = not _portrait()
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	var s := size
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.1, 0.16))

	if _portrait():
		draw_string(font, Vector2(0, s.y * 0.45), "Turn your phone sideways",
			HORIZONTAL_ALIGNMENT_CENTER, s.x, 52)
		draw_string(font, Vector2(0, s.y * 0.45 + 70), "(and turn off rotation lock)",
			HORIZONTAL_ALIGNMENT_CENTER, s.x, 32, Color(0.7, 0.7, 0.7))
		return

	var sub := current_sub()
	var col: Color = sub.color

	draw_string(font, Vector2(40, 80), "GARAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 52,
		Color(0.8, 0.9, 1.0))

	# Big preview, gently bobbing, on a lit floor pad.
	var pc := Vector2(s.x * 0.25, s.y * 0.42)
	draw_circle(pc, 175.0, Color(0.06, 0.18, 0.27))
	draw_arc(pc, 175.0, 0.0, TAU, 64, Color(col, 0.5), 3.0)
	var bob := Vector2(0, sin(_time * 1.6) * 6.0)
	Subs.draw_sub(self, sub, pc + bob, -0.35 + sin(_time * 0.8) * 0.12, 2.6, _time * 8.0, 0.22)

	var x := _col_x()
	var col_w := s.x - x - 40
	var y := 250.0
	var step := 40.0
	if _is_custom():
		draw_string(font, Vector2(x, 120), "Custom", HORIZONTAL_ALIGNMENT_LEFT, -1, 46, col)
		var rows := _picker_rects()
		for i in 4:
			var kind: String = Subs.PART_KINDS[i]
			var part: Dictionary = Subs.parts(kind)[int(custom[i])]
			var l: Rect2 = rows[i][0]
			var r: Rect2 = rows[i][1]
			var pcol: Color = part.color
			draw_string(font, Vector2(x, l.position.y + 35), PART_LABELS[i], HORIZONTAL_ALIGNMENT_LEFT,
				-1, 28, Color(0.75, 0.8, 0.85))
			for rr in [l, r]:
				draw_rect(rr, Color(1, 1, 1, 0.1))
				draw_rect(rr, Color(1, 1, 1, 0.3), false, 2.0)
			_arrow(l.get_center(), -1.0)
			_arrow(r.get_center(), 1.0)
			draw_rect(Rect2(l.end.x + 8, l.position.y, r.position.x - l.end.x - 16, l.size.y),
				Color(pcol, 0.2))
			draw_string(font, Vector2(l.end.x, l.position.y + 35), part.name,
				HORIZONTAL_ALIGNMENT_CENTER, r.position.x - l.end.x, 30, pcol)
		y = 374.0
		step = 33.0
	else:
		var preset: Dictionary = Subs.PRESETS[selected]
		draw_string(font, Vector2(x, 130), preset.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 52, col)
		draw_multiline_string(font, Vector2(x, 175), preset.desc, HORIZONTAL_ALIGNMENT_LEFT,
			col_w, 26, -1, Color(0.8, 0.85, 0.9))

	# Stats.
	var bar_x := x + 190
	var bar_w := minf(col_w - 190, 360.0)
	for st in Subs.stats(sub):
		draw_string(font, Vector2(x, y + 22), st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			Color(0.75, 0.8, 0.85))
		draw_rect(Rect2(bar_x, y + 4, bar_w, 22), Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar_x, y + 4, bar_w * float(st[1]), 22), col)
		y += step

	# Cards: presets, then Custom.
	var rects := _card_rects()
	for i in rects.size():
		var r := rects[i]
		var csub := Subs.build(_parts_of(i))
		var c: Color = csub.color
		var on := i == selected
		draw_rect(r, Color(c, 0.22) if on else Color(1, 1, 1, 0.05))
		draw_rect(r, c if on else Color(1, 1, 1, 0.25), false, 4.0 if on else 2.0)
		Subs.draw_sub(self, csub, r.position + Vector2(r.size.x * 0.5, 55), 0.0, 1.1,
			_time * 6.0 if on else 0.6)
		var label: String = "Custom" if i == Subs.PRESETS.size() else Subs.PRESETS[i].name
		draw_string(font, Vector2(r.position.x, r.end.y - 16), label,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, Color.WHITE if on else Color(0.75, 0.75, 0.75))


func _arrow(c: Vector2, dir: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(14 * dir, 0), c + Vector2(-10 * dir, -16), c + Vector2(-10 * dir, 16)]),
		Color(0.85, 0.9, 1.0))
