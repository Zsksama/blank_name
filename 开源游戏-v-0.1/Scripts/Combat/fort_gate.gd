extends Node2D
## 永昌堡水门升降开关动画层（位于水门道船只之下 z = content_z(2) - 1，海面之上）。
## 配合 FortVisual 的水门镂空着色器实现真实 3D 穿门遮挡：
##   1. 远侧暗渠内景 + 向上拉起的包铁木闸门 + 远侧石券墩（z=18，位于船后）
##   2. 主角船 / 破门敌船（z=19..27，居中穿行）
##   3. FortVisual 左侧城墙 + 拱券顶 + 3 号敌台北侧垛口（z=50，位于船前）

const GATE_CANAL := preload("res://Assets/Art/Environment/fort_gate_canal.png")
const GATE_DOOR := preload("res://Assets/Art/Environment/fort_gate_door.png")
const GATE_FAR_JAMB := preload("res://Assets/Art/Environment/fort_gate_far_jamb.png")
const GATE_ART_RECT := Rect2(120.0, 368.0, 40.0, 96.0)
const MAX_LIFT_ART_PX := 54.0

var _fortress: Node2D
var _lanes: Lanes
var _open_amount := 0.0
var _breached := false
var _damage_tier := 0
var _weather_tint := Color.WHITE
var _clock := 0.0
var _drip_timer := 0.0
var _drips: Array[Dictionary] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_as_relative = false
	visible = false


func configure(fortress: Node2D, lanes: Lanes, water_gate_lane: int = 2) -> void:
	_fortress = fortress
	_lanes = lanes
	if _lanes != null:
		z_index = _lanes.content_z(water_gate_lane) - 1
	else:
		z_index = 18
	queue_redraw()


func set_open_amount(amount: float) -> void:
	var prev := _open_amount
	_open_amount = clampf(amount, 0.0, 1.0)
	var is_moving := absf(_open_amount - prev) > 0.002 and not _breached
	if is_moving and _open_amount > 0.08 and _open_amount < 0.95:
		_spawn_gate_drip()
	visible = _breached or _open_amount > 0.001
	queue_redraw()


func set_damage_tier(tier: int) -> void:
	_damage_tier = tier
	_breached = tier >= 3
	visible = _breached or _open_amount > 0.001
	queue_redraw()


func set_weather_tint(tint: Color) -> void:
	_weather_tint = tint
	queue_redraw()


func _spawn_gate_drip() -> void:
	if _drips.size() >= 10:
		return
	var rx := randf_range(134.0, 146.0)
	var ry := clampf(452.0 - _open_amount * MAX_LIFT_ART_PX, 394.0, 452.0)
	_drips.append({
		"x": rx,
		"y": ry,
		"vy": randf_range(26.0, 52.0),
		"age": 0.0,
		"life": randf_range(0.28, 0.50),
	})


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	if _drips.is_empty():
		# Subtle slow canal water ripple refresh while gate is open
		_drip_timer += delta
		if _drip_timer >= 0.08:
			_drip_timer = 0.0
			queue_redraw()
		return
	var i := _drips.size() - 1
	while i >= 0:
		var d := _drips[i]
		d.age = float(d.age) + delta
		if float(d.age) >= float(d.life):
			_drips.remove_at(i)
		else:
			d.vy = float(d.vy) + 180.0 * delta
			d.y = float(d.y) + float(d.vy) * delta
		i -= 1
	queue_redraw()


func _art_rect_local(art_rect: Rect2) -> Rect2:
	if _fortress == null:
		return art_rect
	var bounds: Rect2 = _fortress.art_bounds()
	var sx := bounds.size.x / 224.0
	var sy := bounds.size.y / 720.0
	var pos := to_local(bounds.position + Vector2(art_rect.position.x * sx, art_rect.position.y * sy))
	return Rect2(pos, Vector2(art_rect.size.x * sx, art_rect.size.y * sy))


func _draw() -> void:
	if not visible or _fortress == null:
		return
	var base_dest := _art_rect_local(GATE_ART_RECT)
	var sy := base_dest.size.y / GATE_ART_RECT.size.y
	var sx := base_dest.size.x / GATE_ART_RECT.size.x

	# 1. Deep shadowed vaulted inner canal behind the open archway
	if GATE_CANAL != null:
		draw_texture_rect(GATE_CANAL, base_dest, false, _weather_tint)
		# Subtle animated canal surface shimmer inside the sheltered arch opening
		var rip_y := 442.0 + sin(_clock * 2.8) * 2.0
		var r1 := _art_rect_local(Rect2(134.0, rip_y, 10.0, 2.0))
		draw_rect(r1, Color(Color("#6cbcd0") * _weather_tint, 0.28 + 0.14 * sin(_clock * 3.4)))

	# 2. Rising / lowering iron-bound Ming wooden sluice gate (hidden when breached!)
	#    Top part rises smoothly behind FortVisual's opaque stone arch crown (z=50);
	#    right edge stays framed cleanly behind GATE_FAR_JAMB drawn next!
	if not _breached and GATE_DOOR != null:
		var lift_art := roundf(_open_amount * MAX_LIFT_ART_PX * 0.5) * 2.0
		var door_dest := Rect2(base_dest.position + Vector2(0.0, -lift_art * sy), base_dest.size)
		var door_tint := _weather_tint
		if _damage_tier == 1:
			door_tint = _weather_tint.darkened(0.08)
		elif _damage_tier == 2:
			door_tint = _weather_tint.darkened(0.22)
		draw_texture_rect(GATE_DOOR, door_dest, false, door_tint)

	# 3. Tiny pixel water droplets dripping off the rising wet timber gate edge
	for d in _drips:
		var frac := 1.0 - float(d.age) / maxf(0.01, float(d.life))
		var drop_rect := _art_rect_local(Rect2(roundf(float(d.x) * 0.5) * 2.0, roundf(float(d.y) * 0.5) * 2.0, 2.0, 4.0))
		draw_rect(drop_rect, Color(Color("#9bd6e8") * _weather_tint, clampf(frac * 0.85, 0.0, 0.85)))

	# 4. Far (North / Right) stone jamb & barrel-vault side wall (z=18 -> BEHIND passing ships z=19!)
	if GATE_FAR_JAMB != null:
		draw_texture_rect(GATE_FAR_JAMB, base_dest, false, _weather_tint)
		# Crisp tiny wet waterline shadow along bottom of far jamb
		var sill_sh := Rect2(base_dest.position + Vector2(24.0 * sx, 84.0 * sy), Vector2(12.0 * sx, 4.0 * sy))
		draw_rect(sill_sh, Color(0.03, 0.10, 0.15, 0.32))
