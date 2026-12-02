class_name BattleWeatherPalette
extends Resource

@export_group("天空")
@export var sky_tint := Color.WHITE
@export_range(0.0, 2.0, 0.01) var sky_saturation := 1.0
@export_range(0.0, 2.0, 0.01) var sky_brightness := 1.0
@export_range(0.0, 2.0, 0.01) var sky_contrast := 1.0

@export_group("海面")
@export var sea_tint := Color.WHITE
@export_range(0.0, 2.0, 0.01) var sea_saturation := 1.0
@export_range(0.0, 2.0, 0.01) var sea_brightness := 1.0
@export_range(0.0, 2.0, 0.01) var sea_contrast := 1.0
@export_range(0.0, 1.0, 0.01) var reflection_strength := 1.0

@export_group("堡")
@export var fortress_tint := Color.WHITE

@export_group("云")
@export var far_cloud := Color(0.87, 0.96, 0.99, 0.38)
@export var near_cloud := Color(0.94, 0.98, 1.0, 0.67)
@export_range(0.0, 1.0, 0.01) var cloud_height := 0.39
@export_range(0.25, 3.0, 0.05) var cloud_density := 0.9
