extends Control

signal finished(position_fraction: float)
signal efficiency_changed(percent: int)

const Rules := preload("res://Scripts/Management/management_rules.gd")
const INK := Color("#392c25")
const WHITE := Color("#f8f0df")
const YELLOW := Color("#e4b955")
const GREEN := Color("#68a479")
const HIT_FLASH_SECONDS := 0.48

var _elapsed := 0.0
var _position := 0.0
var _percent := 0
var _hit_timer := 0.0
var _hit_position := 0.5
var _hit_bonus := 0


func _ready() -> void:
	cancel()


func start() -> void:
	_elapsed = 0.0
	_position = 0.0
	_percent = 0
	_hit_timer = 0.0
	show()
	set_process(true)
	set_process_input(true)
	efficiency_changed.emit(_percent)
	queue_redraw()


func cancel() -> void:
	_hit_timer = 0.0
	set_process(false)
	set_process_input(false)
	hide()


func is_active() -> bool:
	return is_processing_input()


func play_hit_effect(position_fraction: float, bonus_percent: int) -> void:
	_hit_position = clampf(position_fraction, 0.0, 1.0)
	_position = _hit_position
	_hit_bonus = bonus_percent
	_hit_timer = HIT_FLASH_SECONDS
	set_process_input(false)
	show()
	set_process(true)
	queue_redraw()


func marker_global_position(position_fraction: float = -1.0) -> Vector2:
	var frac := _position if position_fraction < 0.0 else clampf(position_fraction, 0.0, 1.0)
	var bar_x := 8.0 + maxf(size.x - 16.0, 1.0) * frac
	return global_position + Vector2(bar_x, size.y * 0.5)


func _process(delta: float) -> void:
	if _hit_timer > 0.0:
		_hit_timer = maxf(0.0, _hit_timer - delta)
		queue_redraw()
		if _hit_timer <= 0.0:
			set_process(false)
			hide()
		return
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
		var stopped := _position
		set_process_input(false)
		set_process(false)
		finished.emit(stopped)


func _draw() -> void:
	var bar := Rect2(8, size.y * 0.5 - 8, size.x - 16, 16)
	var green_width := bar.size.x * Rules.FORGE_GREEN_WIDTH
	var yellow_width := green_width + 2.0 * bar.size.x * Rules.FORGE_YELLOW_WIDTH
	var center := bar.get_center()
	draw_rect(bar.grow(2), INK)
	draw_rect(bar, WHITE)
	draw_rect(Rect2(center.x - yellow_width * 0.5, bar.position.y, yellow_width, bar.size.y), YELLOW)
	draw_rect(Rect2(center.x - green_width * 0.5, bar.position.y, green_width, bar.size.y), GREEN)

	var marker := bar.position.x + bar.size.x * (_hit_position if _hit_timer > 0.0 else _position)
	if _hit_timer > 0.0:
		var progress := 1.0 - _hit_timer / HIT_FLASH_SECONDS
		var fade := 1.0 - ease(progress, 0.6)
		var accent := Color("#74f29e") if _hit_bonus >= Rules.FORGE_GREEN_BONUS else (
			Color("#ffd766") if _hit_bonus > 0 else Color("#fff4db"))
		var hit_center := Vector2(marker, center.y)
		# Expanding forged shockwave ring + soft glowing core
		draw_circle(hit_center, lerpf(10.0, 26.0, progress), Color(accent, 0.32 * fade), true, -1.0, true)
		draw_arc(hit_center, lerpf(6.0, 32.0, progress), 0.0, TAU, 32, Color(accent, 0.92 * fade), 3.0 * fade + 1.0, true)
		draw_arc(hit_center, lerpf(3.0, 19.0, progress), 0.0, TAU, 24, Color(Color.WHITE, 0.85 * fade), 1.6 * fade + 0.6, true)
		# 12 flying blacksmith sparks around the cursor
		for i in range(12):
			var angle := float(i) * (TAU / 12.0) + (0.22 if i % 2 == 0 else -0.14)
			var speed := 34.0 if i % 2 == 0 else 23.0
			var dist := lerpf(4.0, speed, ease(progress, 0.45))
			var dir := Vector2.from_angle(angle)
			var tail := hit_center + dir * maxf(2.0, dist - 8.5 * fade)
			var tip := hit_center + dir * dist + Vector2(0.0, progress * progress * 8.0)
			var spark_col := accent.lightened(0.35) if i % 2 == 0 else Color("#fff3c2")
			draw_line(tail, tip, Color(spark_col, fade), 2.2, true)
			draw_circle(tip, 1.8 * fade + 0.5, Color("#ffffff", fade), true, -1.0, true)
		draw_line(Vector2(marker, center.y - 18), Vector2(marker, center.y + 18), Color(accent, 0.95), 5.5, true)
		draw_line(Vector2(marker, center.y - 15), Vector2(marker, center.y + 15), Color.WHITE, 2.0, true)
	else:
		draw_line(Vector2(marker, center.y - 16), Vector2(marker, center.y + 16), INK, 4.0)
		draw_line(Vector2(marker, center.y - 13), Vector2(marker, center.y + 13), WHITE, 1.0)
