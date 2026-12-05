class_name BattleWeather
extends Node

const GRADE := preload("res://Scripts/Combat/weather_grade.gdshader")
const CLOUDS := preload("res://Scripts/Combat/sky_clouds.gdshader")
const CLOUD_TRAVEL_PER_SECOND := Vector2(1.0 / 78.0, 1.0 / 52.0)

@export var day: BattleWeatherPalette
@export var night: BattleWeatherPalette
@export var storm: BattleWeatherPalette

var _neutral := BattleWeatherPalette.new()
var _sky_material := ShaderMaterial.new()
var _sea_material := ShaderMaterial.new()
var _cloud_material := ShaderMaterial.new()
var _cloud_travel := Vector2.ZERO
var _camera_margin := 0.0

@onready var _sky: TextureRect = $"../DaySky"
@onready var _lanes: Lanes = $"../Lanes"
@onready var _fortress: Fortress = $"../Fortress"
@onready var _sea_backdrop: TextureRect = $SeaBackdrop
@onready var _clouds: ColorRect = $Clouds


func _ready() -> void:
	_sky_material.shader = GRADE
	_sea_material.shader = GRADE
	_cloud_material.shader = CLOUDS
	_clouds.material = _cloud_material
	get_viewport().size_changed.connect(_fit_to_view)
	_fit_to_view()
	set_process(false)


func apply(level: EnemySpawnLevel, enabled: bool, enable_clouds: bool) -> void:
	var palette := day
	if level.weather == "storm":
		palette = storm
	elif level.time_of_day == "night":
		palette = night
	if not enabled:
		palette = _neutral

	var sky_adjust := Vector3(palette.sky_saturation, palette.sky_brightness, palette.sky_contrast)
	var sea_adjust := Vector3(palette.sea_saturation, palette.sea_brightness, palette.sea_contrast)
	_grade_layer(_sky, _sky_material, palette.sky_tint, sky_adjust)
	_grade_layer(_sea_backdrop, _sea_material, palette.sea_tint, sea_adjust)
	_lanes.water_effect_material = _sea_backdrop.material as ShaderMaterial
	_lanes.sea.set_weather(level.wave_amplitude_scale(), level.wave_speed_scale())
	_lanes.sea.set_water_grade(palette.sea_tint, sea_adjust, palette.reflection_strength)
	_fortress.set_weather_surf(palette.fortress_tint, level.wave_amplitude_scale(), level.wave_speed_scale())

	_clouds.visible = enabled and enable_clouds
	set_process(_clouds.visible)
	if _clouds.visible:
		_cloud_material.set_shader_parameter(&"far_cloud", palette.far_cloud)
		_cloud_material.set_shader_parameter(&"near_cloud", palette.near_cloud)
		_cloud_material.set_shader_parameter(&"cloud_height", palette.cloud_height)
		_cloud_material.set_shader_parameter(&"cloud_density", palette.cloud_density)


func _process(delta: float) -> void:
	_cloud_travel = (_cloud_travel + CLOUD_TRAVEL_PER_SECOND * delta).posmod(1.0)
	_cloud_material.set_shader_parameter(&"travel", _cloud_travel)


func set_camera_margin(right_margin: float) -> void:
	if is_equal_approx(_camera_margin, right_margin):
		return
	_camera_margin = right_margin
	_lanes.sea.set_camera_margin(right_margin)
	_fit_to_view()


func _fit_to_view() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var width := viewport_size.x + _camera_margin
	var sky_size := Vector2(width, _lanes.sea_top)
	_sky.size = sky_size
	_clouds.size = sky_size
	_sea_backdrop.position.y = _lanes.sea_top
	_sea_backdrop.size = Vector2(width, maxf(viewport_size.y, _lanes.sea_bottom) - _lanes.sea_top)


func _grade_layer(layer: TextureRect, filter: ShaderMaterial, tint: Color, adjustment: Vector3) -> void:
	if tint == Color.WHITE and adjustment == Vector3.ONE:
		layer.material = null
		return
	filter.set_shader_parameter(&"weather_tint", tint)
	filter.set_shader_parameter(&"weather_adjust", adjustment)
	layer.material = filter
