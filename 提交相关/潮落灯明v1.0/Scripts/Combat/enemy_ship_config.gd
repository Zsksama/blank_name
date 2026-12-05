class_name EnemyShipConfig
extends Resource

enum Type { FAST, NORMAL, HEAVY, FIREPOWER_1, FIREPOWER_2, BOSS }

const MAX_SPEED := 24.0

@export_group("身份")
@export var id: StringName
@export var display_name: String
@export var enemy_type := Type.NORMAL
@export_range(1, 100, 1, "or_greater") var cost := 5
@export_group("美术")
@export var sprite: Texture2D = preload("res://Assets/Art/Characters/Enemy/putongchuan.png")
@export var sail_sheet: Texture2D = preload("res://Assets/Art/Characters/Enemy/putongchuan_sails.png")
@export var hull_sprite: Texture2D
@export var second_sail_sheet: Texture2D
@export var flag_sheet: Texture2D
@export var size := Vector2(80.0, 80.0)
@export var tint := Color.WHITE
@export var sprite_faces_left := true
## 船底相对于贴图中心的纵向比例。
@export var art_keel_ratio := 0.398
## 以下坐标使用朝左原图上的像素位置。
@export var wake_x := Vector2(10, 57)
@export var oarlocks := PackedVector2Array([Vector2(15, 49), Vector2(22, 49),
	Vector2(29, 49), Vector2(36, 49), Vector2(43, 49)])
@export var brazier_anchor := Vector2.ZERO
## 接舷船员在原图上的落脚点，船首和船尾各两个，按横坐标从小到大填写。
@export var boarding_deck_points := PackedVector2Array()

@export_group("航行")
## 保留换道间距和靠岸距离使用的宽度，贴图大小单独设置。
@export var navigation_width := 120.0
@export var speed := 16.0
@export var speed_variance := 0.0
@export var stop_distance := 320.0
## 为 0 时，发现射程内玩家后原地开火。
@export var player_stop_distance := 0.0
@export var min_gap := 144.0
@export var can_change_lane := false
@export var lane_change_margin := 180.0
## 船体中心到堡前沿进入这个距离后，才会沿水线躲闪。
@export var sway_fortress_range := 400.0
## 推进时的回摆强度，配合频率换算成沿水线的回摆速度。
@export var sway_advance := 0.0
@export var sway_advance_hz := 0.0

@export_group("攻击")
@export var attack_style := Projectile.Visual.ARROW
@export var attack_range := 200.0
@export var attack_damage := 4.0
@export var attack_interval := 3.0
@export_range(1, 5) var volley_size := 1
@export var target_switch_delay := 0.3
@export var projectile_speed := 850.0
@export var projectile_gravity := 0.0
## 出弹点相对于船尺寸的比例。X 按船头方向取正值。
@export var muzzle_offset := Vector2(0.42, -0.02)

@export_group("接舷")
@export var approaches_for_boarding := false
@export var boarding_tonnage := 1.0
@export var boarding_power := 80.0
@export var boarding_power_variance := 10.0

@export_group("部位")
@export var damage_profile: ShipDamageProfile = preload("res://Data/Combat/enemy_parts.tres")
## 可用 [帆, 舰体, 火器与弓手, 舵, 撞角, 可选的第二面帆] 覆盖默认耐久。
@export var part_hp := PackedFloat64Array()


func build_damage_profile() -> ShipDamageProfile:
	if part_hp.is_empty():
		return damage_profile
	var profile := damage_profile.duplicate() as ShipDamageProfile
	profile.max_hp = part_hp
	return profile
