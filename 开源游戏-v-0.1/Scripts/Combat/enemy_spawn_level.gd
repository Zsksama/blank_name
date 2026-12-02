class_name EnemySpawnLevel
extends Resource

enum Formation { NONE, SNAKE, BUTTERFLY }

@export var level_id := 1
@export var display_name: String
@export_enum("day", "night") var time_of_day := "day"
@export_enum("clear", "storm") var weather := "clear"
@export_range(0, 500, 1, "or_greater") var budget := 30
## 单波最多同时排几艘（默认 5，与 enemy_spawner 的 MAX_PER_BATCH 一致）。
@export_range(1, 5) var max_per_batch := 5

@export var allowed_types: Array[EnemyShipConfig.Type] = []
@export var must_spawn: Dictionary[EnemyShipConfig.Type, int] = {}
## 开场优先派出的船型，有必出项则直接使用，否则从预算购买。
@export var opening_types: Array[EnemyShipConfig.Type] = []
@export var formation_pool: Array[Formation] = []
## 有火力船 1 且有足够空间时，开场先出完整长蛇阵。
@export var open_with_snake := false
## 为自定义关卡保留两个必出船作为长蛇阵的头尾。
@export var reserve_required_for_snake := false
@export_range(0.0, 1.0, 0.01) var formation_chance := 0.4
@export_range(1, 15) var max_alive := 15
@export var storm_wave_scale := 1.8
@export var storm_wave_speed := 1.28


func wave_amplitude_scale() -> float:
	return storm_wave_scale if weather == "storm" else 1.0


func wave_speed_scale() -> float:
	return storm_wave_speed if weather == "storm" else 1.0
