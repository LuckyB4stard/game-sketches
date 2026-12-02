extends Node2D

## Template scene: shows the game name and draws a dot where you tap.
## Replace freely in each game.

var tap_pos := Vector2(-100, -100)

@onready var label: Label = $Label


func _ready() -> void:
	label.text = "%s\ntap anywhere" % ProjectSettings.get_setting("application/config/name")


func _unhandled_input(event: InputEvent) -> void:
	# Touch is emulated as mouse by default, so this covers phone and PC.
	if event is InputEventMouseButton and event.pressed:
		tap_pos = event.position
		queue_redraw()


func _draw() -> void:
	draw_circle(tap_pos, 40.0, Color.ORANGE)
