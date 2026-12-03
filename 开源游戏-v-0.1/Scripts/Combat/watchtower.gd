class_name Watchtower
extends Node2D

signal target_locked

const MARK_YELLOW := Color(1.0, 0.84, 0.23)
const MARK_RED := Color(1.0, 0.27, 0.16)
const MARK_CONTRAST := Color(0.10, 0.07, 0.06, 0.9)
const BREAK_FLASH_TIME := 0.25

@export_range(1.0, 3.0, 0.05) var damage_multiplier := 1.5

class Lock:
	var ship: EnemyShip
	var part := ShipParts.Part.CANNON
	var part_destroyed := false
	var phase := 0.0
	var break_flash_left := 0.0
	var pose := Transform2D.IDENTITY
	var color := Color.WHITE

var target: EnemyShip:
	get: return _locks[0].ship
var target_part: ShipParts.Part:
	get: return _locks[0].part
var marker_color: Color:
	get: return _locks[0].color

var _enemies: Node2D
var _lane_front_x: Callable
var _locks: Array[Lock] = [Lock.new()]
var _frozen := false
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


func track(enemies: Node2D, lane_front_x: Callable, lock_limit: int = 1) -> void:
	for lock in _locks:
		_release_target(lock)
	_locks.clear()
	for index in range(maxi(1, lock_limit)):
		_locks.append(Lock.new())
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
	var updated := false
	for lock in _locks:
		if _refresh_lock(lock):
			updated = true
	visible = _locks.any(func(lock): return is_instance_valid(lock.ship))
	set_process(visible)
	if updated and visible:
		_process(0.0)


func _refresh_lock(lock: Lock) -> bool:
	var just_broken: EnemyShip
	if is_instance_valid(lock.ship) and _is_targetable(lock.ship):
		if lock.ship.combat.parts.condition(lock.part) != ShipParts.Condition.DESTROYED:
			lock.part_destroyed = false
			return false
		if lock.part_destroyed:
			return false
		just_broken = lock.ship
		lock.part_destroyed = true
		lock.break_flash_left = BREAK_FLASH_TIME
	var intact: EnemyShip
	var fallback: EnemyShip
	var intact_distance := INF
	var fallback_distance := INF
	for child in _enemies.get_children():
		var candidate := child as EnemyShip
		if candidate == just_broken or not _is_targetable(candidate):
			continue
		if _locks.any(func(other): return other != lock and other.ship == candidate):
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
	if is_instance_valid(lock.ship) and next == lock.ship:
		return true
	_set_target(lock, next)
	return true


func _preferred_part(ship: EnemyShip) -> ShipParts.Part:
	return ShipParts.Part.SAIL if ship.config.enemy_type == EnemyShipConfig.Type.FAST else ShipParts.Part.CANNON


func _set_target(lock: Lock, next: EnemyShip) -> void:
	_release_target(lock)
	lock.ship = next
	if next == null:
		lock.break_flash_left = 0.0
		return

	lock.part = _preferred_part(next)
	lock.part_destroyed = next.combat.parts.condition(lock.part) == ShipParts.Condition.DESTROYED
	next.combat.hit_damage_multiplier = damage_multiplier
	next.combat.parts.part_changed.connect(_on_target_part_changed.bind(lock))
	next.sunk.connect(_on_target_left)
	next.retreated.connect(_on_target_left)
	GameAudio.play(&"fort_watchtower_lock")
	lock.phase = 0.0
	target_locked.emit()


func _on_target_part_changed(part: ShipParts.Part, _hp: float, _condition: ShipParts.Condition, lock: Lock) -> void:
	if part == lock.part:
		refresh_target()


func _on_target_left(_ship: EnemyShip) -> void:
	refresh_target()


func _is_targetable(ship: EnemyShip) -> bool:
	return is_instance_valid(ship) and not ship.is_queued_for_deletion() and ship.combat.targetable


func _process(delta: float) -> void:
	for lock in _locks:
		if not is_instance_valid(lock.ship) or not _is_targetable(lock.ship):
			continue
		lock.phase = fposmod(lock.phase + delta * 3.5, TAU * 2.0)
		var pulse := Vector2.ONE * (1.0 + 0.17 * sin(lock.phase))
		var point := lock.ship.combat.visible_part_position(lock.part)
		lock.pose = Transform2D(lock.phase * 0.5, pulse, 0.0, point)
		lock.break_flash_left = maxf(0.0, lock.break_flash_left - delta)
		lock.color = Color.BLACK if lock.break_flash_left > 0.0 \
			else MARK_YELLOW.lerp(MARK_RED, 0.5 - 0.5 * cos(lock.phase))
	global_transform = _locks[0].pose
	queue_redraw()


func _draw() -> void:
	var local_from_world := global_transform.affine_inverse()
	for lock in _locks:
		if not is_instance_valid(lock.ship):
			continue
		draw_set_transform_matrix(local_from_world * lock.pose)
		var outline := Color(1.0, 0.90, 0.65, 0.8) if lock.color == Color.BLACK else MARK_CONTRAST
		draw_multiline(_brackets, outline, 4.2, true)
		draw_arc(Vector2.ZERO, 7.2, 0.0, TAU, 25, lock.color, 1.6, true)
		draw_multiline(_brackets, lock.color, 1.8, true)


func _release_target(lock: Lock) -> void:
	if not is_instance_valid(lock.ship):
		return
	var ship := lock.ship
	if is_instance_valid(ship.combat):
		ship.combat.hit_damage_multiplier = 1.0
		ship.combat.parts.part_changed.disconnect(_on_target_part_changed.bind(lock))
		ship.sunk.disconnect(_on_target_left)
		ship.retreated.disconnect(_on_target_left)


func _exit_tree() -> void:
	for lock in _locks:
		_release_target(lock)
