class_name EnemySpawner
extends Node

signal batch_announced(formation: EnemySpawnLevel.Formation, arrivals: Array[Arrival])

const MAX_ALIVE := 15
const MAX_PER_LANE := 2
const MAX_PER_BATCH := 5
const MIN_SNAKE_SIZE := 4
const OPENING_FRACTION := 0.2
const CONCH_LEAD := 0.65
const BOSS_ENTRY_INTERVAL := 6.0
const BOSS_ENTRY_OFFSET := -20.0
const DIFFICULTY_MULTIPLIERS := {"easy": 1.0, "normal": 1.5, "hard": 2.0, "inferno": 2.0}
const TYPES: Dictionary[EnemyShipConfig.Type, EnemyShipConfig] = {
	EnemyShipConfig.Type.FAST: preload("res://Data/Combat/enemy_fast.tres"),
	EnemyShipConfig.Type.NORMAL: preload("res://Data/Combat/enemy_e01.tres"),
	EnemyShipConfig.Type.HEAVY: preload("res://Data/Combat/enemy_heavy.tres"),
	EnemyShipConfig.Type.FIREPOWER_1: preload("res://Data/Combat/enemy_firepower_1.tres"),
	EnemyShipConfig.Type.FIREPOWER_2: preload("res://Data/Combat/enemy_firepower_2.tres"),
	EnemyShipConfig.Type.BOSS: preload("res://Data/Combat/enemy_boss.tres"),
}
const LEVELS: Array[EnemySpawnLevel] = [
	preload("res://Data/Combat/Levels/level_01.tres"),
	preload("res://Data/Combat/Levels/level_02.tres"),
	preload("res://Data/Combat/Levels/level_03.tres"),
	preload("res://Data/Combat/Levels/level_04.tres"),
	preload("res://Data/Combat/Levels/level_05.tres"),
	preload("res://Data/Combat/Levels/level_06.tres"),
	preload("res://Data/Combat/Levels/level_07.tres"),
]


class Arrival:
	var config: EnemyShipConfig
	var lane: int
	var offset_x: float
	var leads_snake := false
	var keep_entry_spacing := true
	var opens_battle := false
	var predecessor: Arrival
	var ship: EnemyShip

	func _init(ship_config: EnemyShipConfig, lane_index: int, entry_offset: float = 0.0) -> void:
		config = ship_config
		lane = lane_index
		offset_x = entry_offset


var enemy_total := 0
var required: Array[EnemyShipConfig] = []
var purchased: Array[EnemyShipConfig] = []

var _level: EnemySpawnLevel
var _rng := RandomNumberGenerator.new()
var _interval: Vector2
var _time_to_batch := 0.0
var _time_to_entry := 0.0
var _opening_count := 0
var _opening_ships: Array[EnemyShipConfig] = []
var _opening_snake_pending := false
var _remaining: Array[EnemyShipConfig] = []
var _snake_escorts: Array[EnemyShipConfig] = []
var _announced: Array[Arrival] = []
var _formation := EnemySpawnLevel.Formation.NONE
var _cue: AudioStreamPlayer


func _ready() -> void:
	_cue = AudioStreamPlayer.new()
	_cue.name = "Conch"
	_cue.bus = GameAudio.resolve_bus(&"SFX")
	add_child(_cue)


func begin(level: EnemySpawnLevel, difficulty: String, fixed_seed: int, interval: Vector2, sound_path: String) -> void:
	_level = level
	_interval = Vector2(minf(interval.x, interval.y), maxf(interval.x, interval.y))
	_cue.stop()
	_cue.stream = null
	if not sound_path.is_empty() and ResourceLoader.exists(sound_path, "AudioStream"):
		_cue.stream = load(sound_path) as AudioStream
	if fixed_seed == -1:
		_rng.randomize()
	else:
		_rng.seed = fixed_seed
	var multiplier: float = DIFFICULTY_MULTIPLIERS.get(difficulty, 1.5)
	var budget := maxf(0.0, level.budget * multiplier)
	var money := budget
	_opening_ships.clear()
	required.clear()
	var free_ships: Array[EnemyShipConfig] = []
	var guaranteed := level.must_spawn.duplicate()
	if not level.boss_counts_by_difficulty.is_empty():
		var fallback_key := "hard" if difficulty == "inferno" else "normal"
		guaranteed[EnemyShipConfig.Type.BOSS] = level.boss_counts_by_difficulty.get(
			difficulty, level.boss_counts_by_difficulty.get(fallback_key, 0))
	for type in guaranteed:
		var config: EnemyShipConfig = TYPES.get(type)
		if config == null:
			continue
		var destination := _opening_ships if type == EnemyShipConfig.Type.BOSS else free_ships
		for i in range(guaranteed[type]):
			required.append(config)
			destination.append(config)

	purchased.clear()
	var affordable: Array[EnemyShipConfig] = []
	for type in level.allowed_types:
		var config: EnemyShipConfig = TYPES.get(type)
		if config != null and type != EnemyShipConfig.Type.BOSS and config.cost > 0 and not affordable.has(config):
			affordable.append(config)
	for type in level.opening_types:
		var config: EnemyShipConfig = TYPES.get(type)
		var required_index := free_ships.find(config)
		if required_index >= 0:
			_opening_ships.append(free_ships.pop_at(required_index))
		elif affordable.has(config) and config.cost <= money:
			purchased.append(config)
			_opening_ships.append(config)
			money -= config.cost
	var opening_purchases := purchased.size()
	while not affordable.is_empty():
		# 等价于重抽买不起的类型，直接从买得起的类型里均匀抽取。
		affordable = affordable.filter(func(config: EnemyShipConfig) -> bool: return config.cost <= money)
		if affordable.is_empty():
			break
		var config := affordable[_rng.randi_range(0, affordable.size() - 1)]
		purchased.append(config)
		money -= config.cost

	enemy_total = required.size() + purchased.size()
	_opening_count = ceili(enemy_total * OPENING_FRACTION)
	_remaining.assign(purchased.slice(opening_purchases))
	_snake_escorts.clear()
	if level.reserve_required_for_snake and level.formation_pool.has(EnemySpawnLevel.Formation.SNAKE) \
		and free_ships.size() >= 2 and enemy_total - _opening_ships.size() >= MIN_SNAKE_SIZE \
		and level.max_alive >= MIN_SNAKE_SIZE:
		_snake_escorts.assign(free_ships.slice(0, 2))
	_remaining.append_array(free_ships.slice(_snake_escorts.size()))
	_opening_snake_pending = level.open_with_snake and level.formation_pool.has(EnemySpawnLevel.Formation.SNAKE) \
		and level.max_alive >= MIN_SNAKE_SIZE and _remaining.size() + _snake_escorts.size() >= MIN_SNAKE_SIZE \
		and _remaining.has(TYPES[EnemyShipConfig.Type.FIREPOWER_1])
	_announced.clear()
	_time_to_entry = 0.0
	_time_to_batch = _next_interval()
	print("[M14] 第 %d 关 · %s · 种子 %d · 预算 %d × %.1f = %.1f · 余额 %.1f · 共 %d 艘 · 必出 %s · 购入 %s" % [
		level.level_id, level.display_name, _rng.seed, level.budget, multiplier, budget, money, enemy_total,
		_composition(required), _composition(purchased),
	])


func advance(delta: float, occupied: PackedInt32Array, suspended: bool) -> Array[Arrival]:
	_cue.stream_paused = suspended
	var entering: Array[Arrival] = []
	if suspended:
		return entering

	_time_to_batch -= delta
	if not _announced.is_empty():
		_time_to_entry -= delta
		var is_snake := _formation == EnemySpawnLevel.Formation.SNAKE
		# 长蛇阵整队使用一条空道，预告后也要重新核对入场容量。
		var room_for_batch := not is_snake or (occupied[_announced[0].lane] == 0 and _room(occupied) >= _announced.size())
		if _time_to_entry <= 0.0 and room_for_batch:
			for arrival in _announced:
				if is_snake or _can_enter(arrival.lane, occupied):
					_enter(arrival, occupied, entering)
					if arrival.config.enemy_type == EnemyShipConfig.Type.BOSS \
						and _opening_ships.has(TYPES[EnemyShipConfig.Type.BOSS]):
						_time_to_batch = BOSS_ENTRY_INTERVAL - CONCH_LEAD
				elif arrival.opens_battle:
					_opening_ships.push_front(arrival.config)
				else:
					_remaining.append(arrival.config)
			_announced.clear()

	if _pool_size() > 0:
		if _time_to_batch <= 0.0 and _announced.is_empty():
			_time_to_batch = _next_interval()
			_announced = _select_batch(occupied)
			if not _announced.is_empty():
				_time_to_entry = CONCH_LEAD
				if _cue.stream != null:
					_cue.play()
					GameAudio.note_external(&"enemy_spawn")
				_log_batch()
				batch_announced.emit(_formation, _announced.duplicate())
	return entering


func is_exhausted() -> bool:
	return _pool_size() == 0 and _announced.is_empty()


func has_pending_boss() -> bool:
	return _opening_ships.has(TYPES[EnemyShipConfig.Type.BOSS]) or _announced.any(
		func(arrival: Arrival) -> bool: return arrival.config.enemy_type == EnemyShipConfig.Type.BOSS)


func resolve_unspawned() -> int:
	var reserve := _pool_size()
	var announced := _announced.size()
	if reserve + announced == 0:
		return 0
	_opening_ships.clear()
	_remaining.clear()
	_snake_escorts.clear()
	_announced.clear()
	_cue.stop()
	print("[M14] 全场撤退 · 未出场 %d 艘已解决（名单 %d，已预告取消 %d）" % [
		reserve + announced, reserve, announced,
	])
	return reserve + announced


func _select_batch(occupied: PackedInt32Array) -> Array[Arrival]:
	_formation = EnemySpawnLevel.Formation.NONE
	var empty: Array[Arrival] = []
	var room := _room(occupied)
	if room <= 0:
		return empty
	var slots: Array[int] = []
	var open_lanes: Array[int] = []
	var empty_lanes: Array[int] = []
	for lane in range(occupied.size()):
		if occupied[lane] < MAX_PER_LANE:
			open_lanes.append(lane)
			for slot in range(MAX_PER_LANE - occupied[lane]):
				slots.append(lane)
		if occupied[lane] == 0:
			empty_lanes.append(lane)
	if slots.is_empty():
		return empty
	if not _opening_ships.is_empty():
		var config: EnemyShipConfig = _opening_ships.pop_front()
		var is_boss := config.enemy_type == EnemyShipConfig.Type.BOSS
		# 首领优先走空道，保持每艘到达画面边缘所需的时间一致。
		var lanes := empty_lanes if is_boss and not empty_lanes.is_empty() else open_lanes
		var lane := lanes[_rng.randi_range(0, lanes.size() - 1)]
		var offset := BOSS_ENTRY_OFFSET if is_boss else _rng.randf_range(-28.0, 0.0)
		var arrival := Arrival.new(config, lane, offset)
		arrival.opens_battle = true
		return [arrival]

	var regular_count := _remaining.size() + _snake_escorts.size()
	if regular_count == 0:
		return empty
	var snake_limit := mini(MAX_PER_BATCH, mini(room, regular_count))
	var center_index := _remaining.find(TYPES[EnemyShipConfig.Type.FIREPOWER_1])
	var can_queue_snake := snake_limit >= MIN_SNAKE_SIZE and not empty_lanes.is_empty() \
		and (center_index >= 0 or not _snake_escorts.is_empty())
	if _opening_snake_pending:
		if can_queue_snake:
			_opening_snake_pending = false
			return _snake(empty_lanes, snake_limit, center_index)
		return empty
	var available := _remaining.size()
	if not _snake_escorts.is_empty():
		# 为预留的头尾留足中间船，随机抽取结束后仍可成阵。
		available -= MIN_SNAKE_SIZE - _snake_escorts.size()
		if available == 0:
			if can_queue_snake:
				return _snake(empty_lanes, snake_limit, center_index)
			return empty

	if not _level.formation_pool.is_empty() and _rng.randf() < _level.formation_chance:
		var pattern := _level.formation_pool[_rng.randi_range(0, _level.formation_pool.size() - 1)]
		match pattern:
			EnemySpawnLevel.Formation.SNAKE:
				if not _in_opening() and can_queue_snake:
					return _snake(empty_lanes, snake_limit, center_index)
			EnemySpawnLevel.Formation.BUTTERFLY:
				var count := mini(occupied.size(), MAX_PER_BATCH)
				if count >= 2 and mini(room, mini(available, open_lanes.size())) >= count:
					_formation = pattern
					return _spread(open_lanes, count, false)

	var batch_limit := mini(MAX_PER_BATCH, mini(available, mini(room, slots.size())))
	return _spread(slots, _rng.randi_range(1, batch_limit))


func _spread(slots: Array[int], count: int, keep_entry_spacing: bool = true) -> Array[Arrival]:
	var batch: Array[Arrival] = []
	for i in range(count):
		var lane: int = slots.pop_at(_rng.randi_range(0, slots.size() - 1))
		var arrival := Arrival.new(_take(_in_opening(), false), lane, _rng.randf_range(-28.0, 0.0))
		arrival.keep_entry_spacing = keep_entry_spacing
		batch.append(arrival)
	return batch


func _snake(empty_lanes: Array[int], max_count: int, center_index: int) -> Array[Arrival]:
	_formation = EnemySpawnLevel.Formation.SNAKE
	var lane := empty_lanes[_rng.randi_range(0, empty_lanes.size() - 1)]
	var count := _rng.randi_range(MIN_SNAKE_SIZE, max_count)
	var center_slot := floori(count * 0.5)
	var center: EnemyShipConfig = _remaining.pop_at(center_index) if center_index >= 0 else null
	var head := Arrival.new(_take_snake_end(), lane, -20.0)
	head.leads_snake = true
	var tail := Arrival.new(_take_snake_end(), lane)
	var column: Array[Arrival] = [head]
	for i in range(1, count - 1):
		var config := center if center != null and i == center_slot else _take(true, false)
		var member := Arrival.new(config, lane)
		member.predecessor = column.back()
		column.append(member)
	tail.predecessor = column.back()
	column.append(tail)
	return column


func _take_snake_end() -> EnemyShipConfig:
	if not _snake_escorts.is_empty():
		return _snake_escorts.pop_front()
	return _take(false, true)


func _take(cheapest: bool, strongest: bool) -> EnemyShipConfig:
	var index := _rng.randi_range(0, _remaining.size() - 1)
	if cheapest or strongest:
		for i in range(_remaining.size()):
			if (cheapest and _remaining[i].cost < _remaining[index].cost) or (strongest and _remaining[i].cost > _remaining[index].cost):
				index = i
	return _remaining.pop_at(index)


func _in_opening() -> bool:
	return enemy_total - _pool_size() < _opening_count


func _pool_size() -> int:
	return _opening_ships.size() + _remaining.size() + _snake_escorts.size()


func _next_interval() -> float:
	return _rng.randf_range(_interval.x, _interval.y)


func _room(occupied: PackedInt32Array) -> int:
	var live := 0
	for count in occupied:
		live += count
	return clampi(_level.max_alive, 1, MAX_ALIVE) - live


func _can_enter(lane: int, occupied: PackedInt32Array) -> bool:
	return _room(occupied) > 0 and occupied[lane] < MAX_PER_LANE


func _enter(arrival: Arrival, occupied: PackedInt32Array, entering: Array[Arrival]) -> void:
	occupied[arrival.lane] += 1
	entering.append(arrival)


func _log_batch() -> void:
	var formation_name: String = ["普通", "长蛇阵", "蝴蝶阵"][_formation]
	var entries := PackedStringArray()
	for arrival in _announced:
		entries.append("%d 道 %s" % [arrival.lane + 1, arrival.config.display_name])
	print("[M14] 批次 · %s · %s" % [formation_name, "、".join(entries)])


func _composition(configs: Array[EnemyShipConfig]) -> String:
	var counts := PackedStringArray()
	for config: EnemyShipConfig in TYPES.values():
		var count := configs.count(config)
		if count > 0:
			counts.append("%s×%d" % [config.display_name, count])
	return "、".join(counts) if not counts.is_empty() else "无"
