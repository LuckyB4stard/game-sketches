extends Node2D

## Switches between the menu (preset picker, first screen) and a dive.
## Sinking in a dive brings you back to the menu.

const MenuScript = preload("res://menu.gd")
const GameScript = preload("res://game.gd")

var _screen: Node


func _ready() -> void:
	_show_menu()


func _show_menu() -> void:
	_clear()
	var layer := CanvasLayer.new()
	var menu := MenuScript.new()
	layer.add_child(menu)
	menu.dive.connect(_start_dive, CONNECT_DEFERRED)
	_set_screen(layer)


func _start_dive(parts: Array) -> void:
	_clear()
	var game := GameScript.new()
	game.start_parts = parts
	game.died.connect(_show_menu, CONNECT_DEFERRED)
	game.left.connect(_show_menu, CONNECT_DEFERRED)
	_set_screen(game)


func _clear() -> void:
	get_tree().paused = false
	if _screen:
		_screen.queue_free()
		_screen = null


func _set_screen(node: Node) -> void:
	_screen = node
	add_child(node)
