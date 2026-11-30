extends Control

signal choice_requested(id: String)

const BOARD := preload("res://Assets/Art/UI/Management/sinandi.png")
const SPOON := preload("res://Assets/Art/UI/Management/sinanshao.png")
const POINTER_INK := Color("#9f3025")

var _choices: Dictionary[String, Button] = {}
var _selection := ""
var _dragging := false


func show_choices(choices: Dictionary[String, Button], interactive: bool) -> void:
	_choices = choices
	_selection = ""
	_dragging = false
	mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = CURSOR_DRAG if interactive else CURSOR_ARROW
	queue_redraw()


func set_selection(selection: String) -> void:
	_selection = selection
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _choices.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_dragging = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if _dragging:
			_choose_point(event.position)
			accept_event()


func _choose_point(point: Vector2) -> void:
	var global_point := get_global_transform() * point
	for id in _choices:
		if _choices[id].get_global_rect().has_point(global_point):
			choice_requested.emit(id)
			return


func _draw() -> void:
	var side := minf(size.x, size.y)
	var square := Vector2.ONE * side
	draw_texture_rect(BOARD, Rect2((size - square) * 0.5, square), false)
	# 勺柄原图朝左。固定朝上，用线条连到对应的选项。
	draw_set_transform(size * 0.5, PI * 0.5)
	draw_texture_rect(SPOON, Rect2(-square * 0.5, square), false, Color(1.5, 1.5, 1.5))
	draw_set_transform(Vector2.ZERO)
	var selected := _choices.get(_selection) as Button
	if not is_instance_valid(selected):
		return
	var row := selected.get_global_rect()
	var tip := Vector2(row.end.x + 4.0, row.get_center().y) - global_position
	if tip.y >= 0.0:
		return
	var rail_x := tip.x + 9.0
	draw_polyline(PackedVector2Array([
		Vector2(size.x * 0.5, 3.0), Vector2(size.x * 0.5, -5.0),
		Vector2(rail_x, -5.0), Vector2(rail_x, tip.y), tip,
	]), POINTER_INK, 1.5, true)
	draw_circle(tip, 2.5, POINTER_INK, true, -1.0, true)
