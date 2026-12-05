class_name PartBreakReplay
extends Panel

signal queue_drained

const SAMPLE_INTERVAL := 0.05
const SAMPLE_WINDOW := 1.2
const MAX_SAMPLES := 24
const MAX_WAITING := 3
const PLAY_TIME := 0.8
const BOSS_ARRIVAL_TIME := 2.0
const BLACK_TRANSITION := 0.25
const SLIDE_TIME := 0.18
const HOLD_TIME := 0.72
const SCREEN_MARGIN := Vector2(24.0, 90.0)


class ShipPose:
	var recorded_at: float
	var position: Vector2
	var tilt: float
	var flip: bool
	var tint: Color
	var texture: Texture2D
	var sail_texture: Texture2D
	var sail_transform: Transform2D
	var second_sail_texture: Texture2D
	var second_sail_transform: Transform2D
	var hull_texture: Texture2D
	var hull_transform: Transform2D
	var hull_alpha := 0.0

	func _init(combat: ShipCombat, timestamp: float) -> void:
		var art := combat.visual_sprite()
		recorded_at = timestamp
		position = art.global_position
		tilt = art.global_rotation
		flip = art.flip_h
		tint = art.modulate
		texture = art.texture
		var sail := art.get_node_or_null("SailOverlay") as Sprite2D
		if sail != null and sail.visible:
			sail_texture = sail.texture
			sail_transform = sail.transform
		var second_sail := art.get_node_or_null("SecondSail") as Sprite2D
		if second_sail != null and second_sail.visible:
			second_sail_texture = second_sail.texture
			second_sail_transform = second_sail.transform
		var hull := art.get_node_or_null("HullOverlay") as Sprite2D
		if hull != null and hull.visible:
			hull_texture = hull.texture
			hull_transform = hull.transform
			hull_alpha = hull.self_modulate.a


class ShipHistory:
	var ship: EnemyShip
	var samples: Array[ShipPose] = []
	var played := 0

	func _init(target: EnemyShip, timestamp: float) -> void:
		ship = target
		sample(timestamp)

	func sample(timestamp: float) -> void:
		discard_expired(timestamp)
		samples.append(ShipPose.new(ship.combat, timestamp))
		if samples.size() > MAX_SAMPLES:
			samples.pop_front()

	func discard_expired(timestamp: float) -> void:
		while not samples.is_empty() and timestamp - samples[0].recorded_at > SAMPLE_WINDOW:
			samples.pop_front()


class Clip:
	var samples: Array[ShipPose]
	var part: ShipParts.Part
	var art_scale: Vector2
	var zoom: float
	var focus: Vector2
	var is_boss_arrival: bool

	func _init(history: ShipHistory, destroyed_part: ShipParts.Part, timestamp: float, boss_arrival := false) -> void:
		var ship := history.ship
		var art := ship.combat.visual_sprite()
		is_boss_arrival = boss_arrival
		samples = history.samples.duplicate()
		if samples.size() >= MAX_SAMPLES:
			samples.pop_front()
		samples.append(ShipPose.new(ship.combat, timestamp))
		part = destroyed_part
		var art_size := art.texture.get_size() * art.scale
		zoom = minf(128.0 / art_size.x, 66.0 / art_size.y)
		art_scale = art.scale * zoom
		var visible_part := part if part in ship.combat.hittable_parts else ShipParts.Part.HULL
		focus = art.to_local(ship.combat.visible_part_position(visible_part))


var _histories: Dictionary[int, ShipHistory] = {}
var _waiting: Array[Clip] = []
var _current: Clip
var _animation: Tween
var _clock := 0.0
var _sample_time := 0.0
var _open := 0.0
var _suspended := false

@onready var _trace: ColorRect = $Trace
@onready var _art: Sprite2D = $Trace/Ship
@onready var _sail: Sprite2D = $Trace/Ship/Sail
@onready var _second_sail: Sprite2D = $Trace/Ship/SecondSail
@onready var _hull: Sprite2D = $Trace/Ship/Hull
@onready var _crack: Line2D = $Trace/Crack
@onready var _black: ColorRect = $Trace/Black
@onready var _caption: Label = $Caption


func _ready() -> void:
	# Read the visible ship pose after SeaSurface applies its wave tilt.
	process_priority = 10
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func watch(ship: EnemyShip) -> void:
	if ship.combat.visual_sprite().texture == null:
		return
	var id := ship.get_instance_id()
	_histories[id] = ShipHistory.new(ship, _clock)
	ship.combat.parts.parts_destroyed_by_player.connect(_on_parts_destroyed.bind(id))
	ship.tree_exiting.connect(func(): _histories.erase(id), CONNECT_ONE_SHOT)


func show_boss_arrival(ship: EnemyShip) -> void:
	var history: ShipHistory = _histories.get(ship.get_instance_id())
	if _suspended or history == null:
		return
	history.discard_expired(_clock)
	_waiting.push_front(Clip.new(history, ShipParts.Part.HULL, _clock, true))
	if _current == null:
		_play_next()


func set_suspended(value: bool) -> void:
	_suspended = value
	if not value:
		return
	if _animation != null:
		_animation.kill()
	_waiting.clear()
	_sample_time = 0.0
	_close_current()
	for history in _histories.values():
		history.samples.clear()


func is_playing() -> bool:
	return _current != null


func _process(delta: float) -> void:
	if _suspended:
		return
	if visible:
		_layout()
	_clock += delta
	_sample_time += delta
	if _sample_time < SAMPLE_INTERVAL:
		return
	_sample_time = fposmod(_sample_time, SAMPLE_INTERVAL)
	for history in _histories.values():
		if history.ship.combat.targetable:
			history.sample(_clock)


func _on_parts_destroyed(parts: Array[ShipParts.Part], id: int) -> void:
	if _suspended:
		return
	var history := _histories[id]
	history.discard_expired(_clock)
	for part in parts:
		if _waiting.size() >= MAX_WAITING:
			break
		var bit := 1 << part
		if history.played & bit:
			continue
		history.played |= bit
		_waiting.append(Clip.new(history, part, _clock))
		if _current == null:
			_play_next()


func _play_next() -> void:
	if _waiting.is_empty():
		_close_current()
		return
	var play_time := PLAY_TIME * 0.875 if is_playing() else PLAY_TIME
	_current = _waiting.pop_front()
	_art.scale = _current.art_scale
	_crack.hide()
	_caption.text = "贼首" if _current.is_boss_arrival else ""
	_caption.modulate.a = 0.0 if _current.is_boss_arrival else 1.0
	_black.color.a = 0.0
	_draw_pose(0.0)
	_slide(0.0)
	show()

	_animation = create_tween().set_ignore_time_scale(_current.is_boss_arrival)
	_animation.tween_method(_slide, 0.0, 1.0, SLIDE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _current.is_boss_arrival:
		_animation.parallel().tween_property(_caption, "modulate:a", 1.0, SLIDE_TIME)
		_animation.tween_method(_draw_pose, 0.0, 1.0, BOSS_ARRIVAL_TIME)
	else:
		_animation.tween_method(_draw_pose, 0.0, 1.0, play_time)
		_animation.tween_property(_black, "color:a", 1.0, BLACK_TRANSITION * 0.5)
		_animation.tween_callback(_freeze_pose)
		_animation.tween_property(_black, "color:a", 0.0, BLACK_TRANSITION * 0.5)
		_animation.tween_interval(HOLD_TIME)
	_animation.tween_method(_slide, 1.0, 0.0, SLIDE_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_animation.tween_callback(_play_next)


func _close_current() -> void:
	var was_playing := is_playing()
	_current = null
	hide()
	if was_playing:
		queue_drained.emit()


func _slide(amount: float) -> void:
	_open = amount
	_layout()


func _layout() -> void:
	# Keep screen coordinates during the boarding camera's return while drawing under the world reticle.
	var to_world := get_canvas_transform().affine_inverse()
	var right := get_viewport_rect().end.x
	position = to_world * Vector2(lerpf(right, right - SCREEN_MARGIN.x - size.x, _open), SCREEN_MARGIN.y)
	scale = to_world.get_scale()


func _draw_pose(progress: float) -> void:
	var samples := _current.samples
	var last := samples.size() - 1
	var index := progress * last
	var first := floori(index)
	var pose := samples[first]
	var next := samples[mini(first + 1, last)]
	var weight := index - first
	var offset := (pose.position.lerp(next.position, weight) - samples[last].position) * _current.zoom
	var margin := Vector2(53.0, 10.0)
	_art.position = _trace.size * 0.5 + offset.clamp(-margin, margin)
	_art.rotation = lerp_angle(pose.tilt, next.tilt, weight)
	_art.flip_h = pose.flip
	_art.modulate = pose.tint
	_art.texture = pose.texture
	_sail.texture = pose.sail_texture
	if pose.sail_texture != null:
		_sail.transform = pose.sail_transform
		_sail.flip_h = pose.flip
	_second_sail.texture = pose.second_sail_texture
	if pose.second_sail_texture != null:
		_second_sail.transform = pose.second_sail_transform
		_second_sail.flip_h = pose.flip
	_hull.visible = pose.hull_texture != null
	if _hull.visible:
		_hull.texture = pose.hull_texture
		_hull.transform = pose.hull_transform
		_hull.flip_h = pose.flip
		_hull.self_modulate.a = pose.hull_alpha


func _freeze_pose() -> void:
	_crack.position = _art.transform * _current.focus
	_crack.show()
	_caption.text = "%s：被破坏！" % ShipParts.PART_NAMES[_current.part]
	var variant := 0 if ShipParts.is_sail(_current.part) else (
		2 if _current.part in [ShipParts.Part.CANNON, ShipParts.Part.RAM] else 1)
	GameAudio.play(&"ui_part_replay_break", variant)
