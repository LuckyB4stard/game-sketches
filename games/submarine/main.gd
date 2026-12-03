extends Node2D

## Switches between the garage (first screen) and a dive.

const GarageScript = preload("res://garage.gd")
const GameScript = preload("res://game.gd")
const Subs = preload("res://subs.gd")

var _screen: Node


func _ready() -> void:
	_show_garage()


func _show_garage() -> void:
	_clear()
	var layer := CanvasLayer.new()
	var garage := GarageScript.new()
	layer.add_child(garage)
	garage.dive.connect(_start_dive, CONNECT_DEFERRED)
	_set_screen(layer)


func _start_dive(index: int) -> void:
	_clear()
	var game := GameScript.new()
	game.sub = Subs.list()[index]
	game.back_to_garage.connect(_show_garage, CONNECT_DEFERRED)
	_set_screen(game)


func _clear() -> void:
	if _screen:
		_screen.queue_free()
		_screen = null


func _set_screen(node: Node) -> void:
	_screen = node
	add_child(node)
