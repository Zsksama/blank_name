extends Node2D

const BOW_WAKE := preload("res://Assets/Art/Effects/Enemy/fx_bow_wake.png")
const STERN_TRAIL := preload("res://Assets/Art/Effects/Enemy/fx_stern_trail.png")
const CLIP := &"default"

static var _strips: Dictionary[Texture2D, SpriteFrames] = {}

var trail_alpha := 0.0
var _lanes: Lanes
var _bow: AnimatedSprite2D
var _stern: AnimatedSprite2D


func configure(lanes: Lanes, bow_anchor: Vector2, stern_anchor: Vector2, bow_scale := 1.0) -> void:
	_lanes = lanes
	name = "Wake"
	show_behind_parent = true
	_bow = _make_strip("BowWake", BOW_WAKE, 4, 8.0)
	_bow.position = bow_anchor
	_bow.scale = Vector2.ONE * bow_scale
	_stern = _make_strip("SternTrail", STERN_TRAIL, 3, 6.0)
	_stern.centered = false
	_stern.offset = Vector2(0.0, -4.0)
	_stern.position = stern_anchor


func update_motion(delta: float, speed: float, max_speed: float, boost := 0.0) -> void:
	var water_grade := _lanes.water_effect_material if _lanes != null else null
	if material != water_grade:
		material = water_grade
	var moving := speed > 0.1
	var progress := clampf(speed / maxf(1.0, max_speed), 0.0, 1.0)
	trail_alpha = move_toward(trail_alpha, 1.0 if moving else 0.0, delta * 6.0)
	_set_playing(_bow, moving)
	_bow.speed_scale = lerpf(6.0, 10.0, progress) / 8.0
	_set_playing(_stern, trail_alpha > 0.0)
	_stern.speed_scale = lerpf(5.0, 8.0, progress) / 6.0
	_stern.scale.x = lerpf(1.0, 1.65, boost)
	_stern.self_modulate.a = trail_alpha * lerpf(0.70, 1.0, boost)


func _make_strip(label: String, texture: Texture2D, count: int, fps: float) -> AnimatedSprite2D:
	if not _strips.has(texture):
		var frames := SpriteFrames.new()
		frames.set_animation_speed(CLIP, fps)
		var frame_size := Vector2(texture.get_width() / float(count), texture.get_height())
		for index in count:
			var frame := AtlasTexture.new()
			frame.atlas = texture
			frame.region = Rect2(Vector2(frame_size.x * index, 0.0), frame_size)
			frame.filter_clip = true
			frames.add_frame(CLIP, frame)
		_strips[texture] = frames
	var sprite := AnimatedSprite2D.new()
	sprite.name = label
	sprite.sprite_frames = _strips[texture]
	sprite.use_parent_material = true
	sprite.hide()
	add_child(sprite)
	return sprite


static func _set_playing(sprite: AnimatedSprite2D, active: bool) -> void:
	if sprite.visible == active:
		return
	sprite.visible = active
	if active:
		sprite.play(CLIP)
	else:
		sprite.stop()
