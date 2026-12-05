extends Control

signal ammo_pressed(index: int)

const SELECT_RADIUS := 34.0
const RELOAD_RADIUS := 47.0
const FIRST_SECTOR := -PI * 7.0 / 6.0
const SECTOR_SIZE := TAU / 3.0
const AMMO_NAMES := ["实心弹", "绳链弹", "爆炸弹"]
const GOLD := Color("#ffe7ac")
const BRASS := Color("#b79358")
const READY := Color("#88e3ad")
const LOADING := Color("#f5ae62")

var weapon: PlayerWeapon
var _last_reload := PackedFloat64Array([0.0, 0.0])
var _last_switch_lock := 0.0
var _flash_index := -1
var _flash_left := 0.0
var _clock := 0.0
var _seconds_background := StyleBoxFlat.new()


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_seconds_background.bg_color = Color("#101e29f0")
	_seconds_background.border_color = Color("#8f7a53aa")
	_seconds_background.set_border_width_all(1)
	_seconds_background.set_corner_radius_all(5)


func _process(delta: float) -> void:
	if weapon == null:
		return
	var step := delta / maxf(Engine.time_scale, 0.001)
	_clock = fposmod(_clock + step, TAU)
	var needs_redraw := _flash_left > 0.0 or _last_switch_lock != weapon.switch_lock
	_last_switch_lock = weapon.switch_lock
	_flash_left = maxf(0.0, _flash_left - step)
	var all_ready := true
	for index in range(mini(2, weapon.reload_left.size())):
		var remaining := weapon.reload_left[index]
		if remaining > 0.0:
			all_ready = false
		needs_redraw = needs_redraw or not is_equal_approx(remaining, _last_reload[index])
		_last_reload[index] = remaining
	if needs_redraw or all_ready:
		queue_redraw()


func flash_empty(index: int) -> void:
	_flash_index = index
	_flash_left = 0.36
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	return point.distance_squared_to(size / 2.0) <= 55.0 * 55.0


func _get_tooltip(at_position: Vector2) -> String:
	var index := _ammo_at(at_position)
	if weapon == null or index == -1:
		return "双炮装填"
	return "%d  %s  ·  余 %d" % [index + 1, AMMO_NAMES[index], weapon.ammo[index]]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and weapon != null:
		var index := _ammo_at(event.position)
		if index >= 0:
			ammo_pressed.emit(index)
		accept_event()


func _ammo_at(point: Vector2) -> int:
	var relative := point - size * 0.5
	if relative.length_squared() > SELECT_RADIUS * SELECT_RADIUS:
		return -1
	return mini(2, floori(fposmod(relative.angle() - FIRST_SECTOR, TAU) / SECTOR_SIZE))


func _draw() -> void:
	if weapon == null:
		return
	var center := size * 0.5
	var pulse := 0.5 + 0.5 * sin(_clock * 2.4)
	# Ornate bronze-rimmed sea-ink dial base
	draw_circle(center, 55.0, Color("#0c1821eb"), true, -1.0, true)
	draw_arc(center, 54.5, 0.0, TAU, 56, Color(BRASS, 0.72), 2.0, true)
	draw_arc(center, 52.0, 0.0, TAU, 56, Color("#243947"), 1.0, true)
	# Cardinal bronze ticks
	for tick in range(4):
		var dir := Vector2.from_angle(tick * PI * 0.5)
		draw_line(center + dir * 51.0, center + dir * 55.5, Color(GOLD, 0.65), 1.6, true)

	for index in range(2):
		var start := PI * (0.5 - float(index)) + 0.13
		var span := PI - 0.26
		var remaining := weapon.reload_left[index] if index < weapon.reload_left.size() else 0.0
		var fill := weapon.reload_progress(index)
		var is_ready := remaining <= 0.0
		var tint := READY.lightened(0.08 * pulse) if is_ready else LOADING
		draw_arc(center, RELOAD_RADIUS, start, start + span, 44, Color("#273946"), 7.5, true)
		draw_arc(center, RELOAD_RADIUS, start, start + span, 44, Color("#15242f"), 4.5, true)
		if fill > 0.0:
			if is_ready:
				draw_arc(center, RELOAD_RADIUS, start, start + span, 44, Color(READY, 0.22 + 0.14 * pulse), 10.5, true)
			draw_arc(center, RELOAD_RADIUS, start, start + span * fill, 44, tint, 6.2, true)
			var head_angle := start + span * fill
			draw_circle(center + Vector2.from_angle(head_angle) * RELOAD_RADIUS, 3.2, tint.lightened(0.35), true, -1.0, true)

		var label_at := center + Vector2(float(index * 2 - 1) * (RELOAD_RADIUS - 2.0), -5.0)
		draw_style_box(_seconds_background, Rect2(label_at - Vector2(16, 8), Vector2(32, 16)))
		_center_text("%.1fs" % remaining, label_at, 10, tint)

	# Inner brass divider ring
	draw_circle(center, SELECT_RADIUS + 3.0, Color("#101f2b"), true, -1.0, true)
	draw_arc(center, SELECT_RADIUS + 2.5, 0.0, TAU, 48, Color(BRASS, 0.55), 1.5, true)

	for index in range(AMMO_NAMES.size()):
		var start := FIRST_SECTOR + index * SECTOR_SIZE
		var points := PackedVector2Array([center])
		for step in range(21):
			var angle := start + lerpf(0.06, SECTOR_SIZE - 0.06, float(step) / 20.0)
			points.append(center + Vector2.from_angle(angle) * SELECT_RADIUS)
		var selected := index == weapon.ammo_selected
		var empty := weapon.ammo[index] <= 0
		var fill := Color("#7d5d33") if selected else Color("#2f4c5f")
		if empty:
			fill = Color("#343c42")
		var flashing := index == _flash_index and _flash_left > 0.0 and fposmod(_flash_left, 0.18) > 0.09
		if flashing:
			fill = Color("#a74b41")
		draw_colored_polygon(points, fill)
		if selected:
			draw_arc(center, SELECT_RADIUS - 1.0, start + 0.06, start + SECTOR_SIZE - 0.06, 24, GOLD, 2.4, true)
			draw_arc(center, SELECT_RADIUS - 4.0, start + 0.10, start + SECTOR_SIZE - 0.10, 20, Color(GOLD, 0.35), 1.2, true)
		else:
			draw_arc(center, SELECT_RADIUS - 0.5, start + 0.06, start + SECTOR_SIZE - 0.06, 20, Color("#56748680"), 1.0, true)
		var digit_at := center + Vector2.from_angle(start + SECTOR_SIZE * 0.5) * 21.0
		var tint := GOLD if selected else Color("#eef3e8")
		if empty and not selected:
			tint = Color("#8f9fa7")
		if flashing:
			tint = Color("#ffd7ce")
		_center_text(str(index + 1), digit_at, 19, tint)

	# Central brass hub
	draw_circle(center, 6.0, Color("#152530"), true, -1.0, true)
	draw_arc(center, 6.0, 0.0, TAU, 24, Color(BRASS, 0.85), 1.4, true)
	draw_circle(center, 2.2, GOLD, true, -1.0, true)

	if weapon.switch_lock > 0.0:
		var label_at := center + Vector2(0, -37)
		draw_style_box(_seconds_background, Rect2(label_at - Vector2(16, 8), Vector2(32, 16)))
		_center_text("%.1fs" % weapon.switch_lock, label_at, 10, LOADING)


func _center_text(message: String, point: Vector2, font_size: int, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, point + Vector2(-14.0, 0.35 * font_size), message,
		HORIZONTAL_ALIGNMENT_CENTER, 28.0, font_size, tint)
