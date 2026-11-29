extends Control

signal choice_requested(id: String)

const BOARD := preload("res://Assets/Art/UI/Management/sinandi.png")
const SPOON := preload("res://Assets/Art/UI/Management/sinanshao.png")
const FIRST_DIRECTION := -PI * 0.5

var _choices: Array[String] = []
var _recommended := ""
var _target_angle := 0.0
var _spoon_angle := 0.0
var _dragging := false


func show_choices(choices: Array[String], selection: String, recommendation: String) -> void:
	_choices = choices
	_recommended = recommendation
	_dragging = false
	mouse_filter = MOUSE_FILTER_IGNORE if choices.is_empty() else MOUSE_FILTER_STOP
	mouse_default_cursor_shape = CURSOR_ARROW if choices.is_empty() else CURSOR_DRAG
	set_selection(selection)
	_spoon_angle = _target_angle
	queue_redraw()


func set_selection(selection: String) -> void:
	var index := _choices.find(_recommended if selection.is_empty() else selection)
	# 勺柄原图朝左。旋转后让勺柄对准选项所在的方位。
	_target_angle = 0.0 if index < 0 else FIRST_DIRECTION + TAU * index / _choices.size() - PI
	set_process(true)


func _process(delta: float) -> void:
	_spoon_angle = lerp_angle(_spoon_angle, _target_angle, 1.0 - exp(-18.0 * delta))
	if absf(angle_difference(_spoon_angle, _target_angle)) < 0.01:
		_spoon_angle = _target_angle
		set_process(false)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _choices.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if _dragging:
			_choose_point(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_dragging = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if _dragging:
			_choose_point(event.position)
			accept_event()


func _choose_point(point: Vector2) -> void:
	var direction := point - size * 0.5
	if direction.length_squared() < 225.0:
		return
	var angle := wrapf(direction.angle() - FIRST_DIRECTION, 0.0, TAU)
	var index := roundi(angle * _choices.size() / TAU) % _choices.size()
	choice_requested.emit(_choices[index])


func _draw() -> void:
	var side := minf(size.x, size.y)
	var square := Vector2.ONE * side
	draw_texture_rect(BOARD, Rect2((size - square) * 0.5, square), false)
	draw_set_transform(size * 0.5, _spoon_angle)
	draw_texture_rect(SPOON, Rect2(-square * 0.5, square), false, Color(1.5, 1.5, 1.5))