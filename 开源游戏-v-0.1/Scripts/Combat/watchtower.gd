class_name Watchtower
extends Node2D

const MARK_YELLOW := Color(1.0, 0.84, 0.23)
const MARK_RED := Color(1.0, 0.27, 0.16)
const MARK_CONTRAST := Color(0.10, 0.07, 0.06, 0.9)
const BREAK_FLASH_TIME := 0.25

@export_range(1.0, 3.0, 0.05) var damage_multiplier := 1.5

var target: EnemyShip
var target_part := ShipParts.Part.CANNON
var marker_color := MARK_YELLOW

var _enemies: Node2D
var _lane_front_x: Callable
var _frozen := false
var _phase := 0.0
var _target_part_destroyed := false
var _break_flash_left := 0.0
var _brackets := PackedVector2Array()


func _ready() -> void:
	z_as_relative = false
	z_index = 54
	process_physics_priority = 16
	process_priority = 10
	for corner in range(4):
		var angle := corner * PI * 0.5
		_brackets.append(Vector2(8.0, -12.0).rotated(angle))
		_brackets.append(Vector2(14.0, -12.0).rotated(angle))
		_brackets.append(Vector2(14.0, -12.0).rotated(angle))
		_brackets.append(Vector2(14.0, -6.0).rotated(angle))
	hide()
	set_process(false)


func track(enemies: Node2D, lane_front_x: Callable) -> void:
	_enemies = enemies
	_lane_front_x = lane_front_x


func set_frozen(value: bool) -> void:
	_frozen = value
	if not _frozen:
		refresh_target()
	set_process(not _frozen and visible)


func _physics_process(_delta: float) -> void:
	refresh_target()


func refresh_target() -> void:
	if _frozen or not is_instance_valid(_enemies):
		return
	var just_broken: EnemyShip
	if is_instance_valid(target) and _is_targetable(target):
		if target.combat.parts.condition(target_part) != ShipParts.Condition.DESTROYED:
			_target_part_destroyed = false
			return
		if _target_part_destroyed:
			return
		just_broken = target
		_target_part_destroyed = true
		_break_flash_left = BREAK_FLASH_TIME
	var intact: EnemyShip
	var fallback: EnemyShip
	var intact_distance := INF
	var fallback_distance := INF
	for child in _enemies.get_children():
		var candidate := child as EnemyShip
		if candidate == just_broken or not _is_targetable(candidate):
			continue
		var distance := absf(candidate.global_position.x - float(_lane_front_x.call(candidate.lane_index)))
		if distance < fallback_distance:
			fallback = candidate
			fallback_distance = distance
		if candidate.combat.parts.condition(_preferred_part(candidate)) != ShipParts.Condition.DESTROYED \
			and distance < intact_distance:
			intact = candidate
			intact_distance = distance
	var next := intact if intact != null else fallback
	if next == null:
		next = just_broken
	if is_instance_valid(target) and next == target:
		_process(0.0)
		return
	_set_target(next)


func _preferred_part(ship: EnemyShip) -> ShipParts.Part:
	return ShipParts.Part.SAIL if ship.config.enemy_type == EnemyShipConfig.Type.FAST else ShipParts.Part.CANNON


func _set_target(next: EnemyShip) -> void:
	_release_target()
	target = next
	visible = target != null
	set_process(visible)
	if target == null:
		_break_flash_left = 0.0
		return

	target_part = _preferred_part(target)
	_target_part_destroyed = target.combat.parts.condition(target_part) == ShipParts.Condition.DESTROYED
	target.combat.hit_damage_multiplier = damage_multiplier
	target.combat.parts.part_changed.connect(_on_target_part_changed)
	target.sunk.connect(_on_target_left)
	target.retreated.connect(_on_target_left)
	GameAudio.play(&"fort_watchtower_lock")
	_phase = 0.0
	_process(0.0)


func _on_target_part_changed(part: ShipParts.Part, _hp: float, _condition: ShipParts.Condition) -> void:
	if part == target_part:
		refresh_target()


func _on_target_left(_ship: EnemyShip) -> void:
	refresh_target()


func _is_targetable(ship: EnemyShip) -> bool:
	return is_instance_valid(ship) and not ship.is_queued_for_deletion() and ship.combat.targetable


func _process(delta: float) -> void:
	if not is_instance_valid(target) or not _is_targetable(target):
		refresh_target()
		return
	_phase = fposmod(_phase + delta * 3.5, TAU * 2.0)
	global_position = target.combat.visible_part_position(target_part)
	rotation = _phase * 0.5
	scale = Vector2.ONE * (1.0 + 0.17 * sin(_phase))
	_break_flash_left = maxf(0.0, _break_flash_left - delta)
	marker_color = Color.BLACK if _break_flash_left > 0.0 else MARK_YELLOW.lerp(MARK_RED, 0.5 - 0.5 * cos(_phase))
	queue_redraw()


func _draw() -> void:
	var outline := Color(1.0, 0.90, 0.65, 0.8) if marker_color == Color.BLACK else MARK_CONTRAST
	draw_multiline(_brackets, outline, 4.2, true)
	draw_arc(Vector2.ZERO, 7.2, 0.0, TAU, 25, marker_color, 1.6, true)
	draw_multiline(_brackets, marker_color, 1.8, true)


func _release_target() -> void:
	if is_instance_valid(target) and is_instance_valid(target.combat):
		target.combat.hit_damage_multiplier = 1.0
		target.combat.parts.part_changed.disconnect(_on_target_part_changed)
		target.sunk.disconnect(_on_target_left)
		target.retreated.disconnect(_on_target_left)


func _exit_tree() -> void:
	_release_target()
