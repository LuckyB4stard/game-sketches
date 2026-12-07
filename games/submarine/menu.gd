extends Control

## First screen: pick one of the preset subs, then Dive.

signal dive(parts: Array)

const Share = preload("res://share/share.gd")
const Subs = preload("res://subs.gd")
const UI = preload("res://ui.gd")
const SAVE_PATH := "user://menu.cfg"
const PAD_R := 140.0

var selected := 0
var _time := 0.0
var _buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		selected = clampi(int(cfg.get_value("menu", "preset", 0)), 0, Subs.PRESETS.size() - 1)

	var share := UI.corner_button(self, "Share", 30, Vector2(1, 0), Rect2(-190, 24, 160, 66))
	Share.attach(share, "Submarine")
	_buttons.append(share)
	var go := UI.corner_button(self, "DIVE", 48, Vector2(1, 1), Rect2(-330, -165, 290, 115))
	go.pressed.connect(func() -> void: dive.emit(Subs.PRESETS[selected].parts.duplicate()))
	_buttons.append(go)


func _pad_center() -> Vector2:
	return Vector2(size.x * 0.45 * 0.5 + 20, 238)


func _card_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for i in Subs.PRESETS.size():
		rects.append(Rect2(40 + i * 196, size.y - 175, 180, 135))
	return rects


func _portrait() -> bool:
	return size.x < size.y


func _gui_input(event: InputEvent) -> void:
	if _portrait():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var rects := _card_rects()
		for i in rects.size():
			if rects[i].has_point(event.position):
				selected = i
				var cfg := ConfigFile.new()
				cfg.set_value("menu", "preset", i)
				cfg.save(SAVE_PATH)
				accept_event()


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


func _draw() -> void:
	var s := size
	var font := get_theme_default_font()
	if _portrait():
		UI.draw_portrait_screen(self, font, s)
		return
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.1, 0.16))

	var preset: Dictionary = Subs.PRESETS[selected]
	var parts: Array = preset.parts
	var sub := Subs.build(parts)
	var col: Color = sub.color

	draw_string(font, Vector2(40, 62), "CHOOSE YOUR SUB", HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
		Color(0.8, 0.9, 1.0))

	# Preview on its pad, stats under it.
	var pc := _pad_center()
	draw_circle(pc, PAD_R, Color(0.06, 0.18, 0.27))
	draw_arc(pc, PAD_R, 0.0, TAU, 64, Color(col, 0.5), 3.0)
	var bob := Vector2(0, sin(_time * 1.6) * 5.0)
	Subs.draw_sub(self, sub, pc + bob, -0.3 + sin(_time * 0.8) * 0.1, 2.3, _time * 8.0, 0.2)
	UI.draw_stats(self, font, sub, sub, 40, 396, s.x * 0.45 - 50, 26.0)

	# Name, description and its parts with their health.
	var x := s.x * 0.47
	var w := s.x - x - 40
	draw_string(font, Vector2(x, 140), preset.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 52, col)
	draw_multiline_string(font, Vector2(x, 185), preset.desc, HORIZONTAL_ALIGNMENT_LEFT,
		w, 26, -1, Color(0.8, 0.85, 0.9))
	var y := 270.0
	for k in 4:
		var part := Subs.part(k, int(parts[k]))
		draw_string(font, Vector2(x, y + 22), UI.KIND_LABELS[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
			Color(0.75, 0.8, 0.85))
		draw_string(font, Vector2(x + 150, y + 22), part.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, part.color)
		draw_string(font, Vector2(x + 300, y + 22), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
			Color(0.75, 0.8, 0.85))
		UI.draw_pips(self, Rect2(x + 336, y + 7, 130, 16), int(part.lv.hp), part.color)
		y += 36
	draw_multiline_string(font, Vector2(x, y + 30),
		"Sink enemies to collect their parts, then swap them in the Garage.",
		HORIZONTAL_ALIGNMENT_LEFT, w, 20, -1, Color(0.6, 0.7, 0.8))

	# Preset cards.
	var rects := _card_rects()
	for i in rects.size():
		var r := rects[i]
		var csub := Subs.build(Subs.PRESETS[i].parts)
		var c: Color = csub.color
		var on := i == selected
		draw_rect(r, Color(c, 0.22) if on else Color(1, 1, 1, 0.05))
		draw_rect(r, c if on else Color(1, 1, 1, 0.25), false, 4.0 if on else 2.0)
		Subs.draw_sub(self, csub, r.position + Vector2(r.size.x * 0.5, 55), 0.0, 1.2,
			_time * 6.0 if on else 0.6)
		draw_string(font, Vector2(r.position.x, r.end.y - 16), Subs.PRESETS[i].name,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, Color.WHITE if on else Color(0.75, 0.75, 0.75))
