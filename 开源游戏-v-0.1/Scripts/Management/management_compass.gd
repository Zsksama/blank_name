extends Control

signal choice_requested(id: String)

const BOARD := preload("res://Assets/Art/UI/Management/sinandi.png")
# 贴图以勺腹为轴，勺柄末端指向当前选项。
const SPOON_PIVOT := Vector2(67.5, 61.0)
const SPOON_HANDLE_TIP := Vector2(13.5, 62.5)
const TURN_SECONDS := 0.24

var _choices: Dictionary[String, Button] = {}
var _selection := ""
var _dragging := false
var _target_angle := NAN
var _turn: Tween

@onready var _spoon: Sprite2D = $Spoon


func _ready() -> void:
	_spoon.offset = -SPOON_PIVOT
	item_rect_changed.connect(update_pointer)
	update_pointer()


func show_choices(choices: Dictionary[String, Button], interactive: bool) -> void:
	_choices = choices
	_selection = ""
	_dragging = false
	mouse_filter = MOUSE_FILTER_STOP if interactive else MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = CURSOR_DRAG if interactive else CURSOR_ARROW
	update_pointer()


func set_selection(selection: String) -> void:
	_selection = selection
	update_pointer()


func update_pointer() -> void:
	_spoon.position = size * 0.5
	_spoon.scale = Vector2.ONE * (minf(size.x, size.y) / BOARD.get_width())
	var direction := Vector2.UP
	var selected := _choices.get(_selection) as Button
	if is_instance_valid(selected):
		var target := get_global_transform().affine_inverse() * selected.get_global_rect().get_center()
		direction = target - _spoon.position
	var angle := (SPOON_HANDLE_TIP - SPOON_PIVOT).angle_to(direction)
	if is_nan(_target_angle):
		_spoon.rotation = angle
	elif not is_zero_approx(angle_difference(_target_angle, angle)):
		if _turn != null:
			_turn.kill()
		var closest := _spoon.rotation + angle_difference(_spoon.rotation, angle)
		_turn = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_turn.tween_property(_spoon, "rotation", closest, TURN_SECONDS)
	_target_angle = angle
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
	var square := Vector2.ONE * minf(size.x, size.y)
	draw_texture_rect(BOARD, Rect2((size - square) * 0.5, square), false)
