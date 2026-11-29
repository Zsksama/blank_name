extends Control

signal finished(position_fraction: float)
signal efficiency_changed(percent: int)

const Rules := preload("res://Scripts/Management/management_rules.gd")
const INK := Color("#392c25")
const WHITE := Color("#f8f0df")
const YELLOW := Color("#e4b955")
const GREEN := Color("#68a479")

var _elapsed := 0.0
var _position := 0.0
var _percent := 0


func _ready() -> void:
	cancel()


func start() -> void:
	_elapsed = 0.0
	_position = 0.0
	_percent = 0
	show()
	set_process(true)
	set_process_input(true)
	efficiency_changed.emit(_percent)
	queue_redraw()


func cancel() -> void:
	set_process(false)
	set_process_input(false)
	hide()


func _process(delta: float) -> void:
	var one_way := Rules.FORGE_ONE_WAY_SECONDS
	_elapsed = fposmod(_elapsed + delta, 2.0 * one_way)
	_position = 1.0 - absf(_elapsed / one_way - 1.0)
	var percent := Rules.forge_bonus_percent(_position)
	if percent != _percent:
		_percent = percent
		efficiency_changed.emit(_percent)
	queue_redraw()


func _input(event: InputEvent) -> void:
	var left_click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	var space: bool = event is InputEventKey and event.keycode == KEY_SPACE and not event.echo
	if (left_click or space) and event.is_pressed():
		get_viewport().set_input_as_handled()
		cancel()
		finished.emit(_position)


func _draw() -> void:
	var bar := Rect2(8, size.y * 0.5 - 8, size.x - 16, 16)
	var green_width := bar.size.x * Rules.FORGE_GREEN_WIDTH
	var yellow_width := green_width + 2.0 * bar.size.x * Rules.FORGE_YELLOW_WIDTH
	var center := bar.get_center()
	draw_rect(bar.grow(2), INK)
	draw_rect(bar, WHITE)
	draw_rect(Rect2(center.x - yellow_width * 0.5, bar.position.y, yellow_width, bar.size.y), YELLOW)
	draw_rect(Rect2(center.x - green_width * 0.5, bar.position.y, green_width, bar.size.y), GREEN)

	var marker := bar.position.x + bar.size.x * _position
	draw_line(Vector2(marker, center.y - 16), Vector2(marker, center.y + 16), INK, 4.0)
	draw_line(Vector2(marker, center.y - 13), Vector2(marker, center.y + 13), WHITE, 1.0)
