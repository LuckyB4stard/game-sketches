extends Node2D

## Template scene: shows the game name and draws a dot where you tap.
## Replace freely in each game, but keep a Share button on the first
## screen/menu (see share/share.gd).

const Share = preload("res://share/share.gd")

var tap_pos := Vector2(-100, -100)

@onready var label: Label = $Label


func _ready() -> void:
	label.text = "%s\ntap anywhere" % ProjectSettings.get_setting("application/config/name")

	var share := Button.new()
	share.text = "Share"
	share.add_theme_font_size_override("font_size", 40)
	var ui := CanvasLayer.new()  # anchors need a screen-sized parent, Node2D has none
	add_child(ui)
	ui.add_child(share)
	# Bottom centre: 260 x 100, 60 px above the bottom edge.
	share.anchor_left = 0.5
	share.anchor_right = 0.5
	share.anchor_top = 1.0
	share.anchor_bottom = 1.0
	share.offset_left = -130
	share.offset_right = 130
	share.offset_top = -160
	share.offset_bottom = -60
	share.grow_horizontal = Control.GROW_DIRECTION_BOTH
	Share.attach(share)


func _unhandled_input(event: InputEvent) -> void:
	# Touch is emulated as mouse by default, so this covers phone and PC.
	if event is InputEventMouseButton and event.pressed:
		tap_pos = event.position
		queue_redraw()


func _draw() -> void:
	draw_circle(tap_pos, 40.0, Color.ORANGE)
