extends Node

const ROWING := preload("res://Scripts/Combat/player_oars.gd")
const OAR := preload("res://Assets/Art/Characters/Enemy/enemy_oar.png")
const HULL_DAMAGE := preload("res://Assets/Art/Effects/Enemy/fx_hull_damaged_px.png")
const HULL_FIRE := preload("res://Assets/Art/Effects/Enemy/fx_hull_burning_px.png")
const WEAPON_SMOKE := preload("res://Assets/Art/Effects/Enemy/fx_weapon_disabled_px.png")
const ShipWake := preload("res://Scripts/Combat/ship_wake.gd")
const BRAZIER := preload("res://Assets/Art/Effects/Enemy/fx_brazier_flame.png")
const HIT_FLASH := preload("res://Scripts/Combat/enemy_hit_flash.gdshader")
const CLIP := &"default"

static var _atlas_strips: Dictionary[Texture2D, Array] = {}
static var _animation_strips: Dictionary[Texture2D, SpriteFrames] = {}

var ship: EnemyShip

var _art: Sprite2D
var _art_center: Vector2
var _fore: Sprite2D
var _aft: Sprite2D
var _hull_damage: Sprite2D
var _hull_fire: AnimatedSprite2D
var _weapon_smoke: AnimatedSprite2D
var _brazier: AnimatedSprite2D
var _wake := ShipWake.new()
var _oars: Node2D
var _anchors: Dictionary[Node2D, Vector2] = {}
var _retreat_boost := 0.0
var _flash: ShaderMaterial
var _flash_frames := 0


func configure(enemy: EnemyShip) -> void:
	ship = enemy
	var combat := ship.combat
	var config := ship.config
	_art = combat.visual_sprite()
	_art_center = config.sprite.get_size() * 0.5
	_flash = ShaderMaterial.new()
	_flash.shader = HIT_FLASH
	_art.material = _flash

	_fore = _art
	if config.hull_sprite != null and config.second_sail_sheet != null:
		_art.texture = config.hull_sprite
		_fore = _new_sprite("SailOverlay")
		_fore.material = _flash
		_aft = _new_sprite("SecondSail")
		_aft.material = _flash

	var hull := _art.get_global_transform().affine_inverse() * combat.hitbox(ShipParts.Part.HULL)
	var weapon := _art.to_local(combat.visible_part_position(ShipParts.Part.CANNON))
	_hull_damage = _new_sprite("HullOverlay", HULL_DAMAGE)
	_hull_damage.scale = Vector2.ONE * 0.70
	_anchors[_hull_damage] = hull.get_center()
	_hull_fire = _new_animation(_art, "HullBurning", HULL_FIRE, 3, 7.0)
	_hull_fire.scale = Vector2.ONE * (1.25 if _aft != null else 0.85)
	_anchors[_hull_fire] = Vector2(hull.get_center().x, hull.position.y - 5.0)
	_weapon_smoke = _new_animation(_art, "WeaponDisabled", WEAPON_SMOKE, 3, 5.5)
	_anchors[_weapon_smoke] = weapon - Vector2(0, 4)

	if config.brazier_anchor != Vector2.ZERO:
		_brazier = _new_animation(_art, "Brazier", BRAZIER, 3, 8.0)
		_anchors[_brazier] = config.brazier_anchor - _art_center

	_setup_movement_fx(config)
	_sync_facing(-1.0)
	combat.heading_changed.connect(_sync_facing)
	combat.parts.part_changed.connect(_on_part_changed)
	combat.struck.connect(_on_struck)
	for part in combat.hittable_parts:
		_on_part_changed(part, combat.parts.hp(part), combat.parts.condition(part))


func _setup_movement_fx(config: EnemyShipConfig) -> void:
	var water_y := _art_center.y + config.sprite.get_height() * config.art_keel_ratio
	var bow_scale := 1.35 if _aft != null else 1.0
	_wake.configure(ship.lanes, Vector2(config.wake_x.x, water_y - 6.0 * bow_scale) - _art_center,
		Vector2(config.wake_x.y, water_y) - _art_center, bow_scale)
	_art.add_child(_wake)

	var oars := ROWING.new()
	oars.name = "Oars"
	oars.oar_texture = OAR
	oars.oarlocks = config.oarlocks
	oars.art_center = _art_center
	oars.pivot = Vector2(11, 3)
	_art.add_child(oars)
	_oars = oars
	_oars.hide()


func _process(delta: float) -> void:
	if _brazier != null and _brazier.visible:
		var charging := ship.is_barrage_charging()
		_brazier.speed_scale = 1.65 if charging else 1.0
		_brazier.scale = Vector2.ONE * (1.35 if charging else 1.0)
	var speed := absf(ship.horizontal_speed) if ship.combat.targetable else 0.0
	if speed > 0.1:
		var extra_speed := speed / maxf(ship.config.speed, 1.0) - 1.0
		_retreat_boost = clampf(extra_speed * 0.5, 0.0, 1.0) if ship.action == EnemyShip.Action.FLEE else 0.0
	_wake.update_motion(delta, speed, EnemyShipConfig.MAX_SPEED, _retreat_boost)
	_oars.visible = _wake.trail_alpha > 0.0 and ship.combat.targetable
	if _oars.visible:
		_oars.modulate.a = _wake.trail_alpha
		var rowing_direction := signf(ship.horizontal_speed) * (-1.0 if _art.flip_h else 1.0)
		var stroke_rate := 1.38 + (1.0 - ship.combat.parts.speed_multiplier()) * 1.4
		_oars.update_stroke(delta, rowing_direction, stroke_rate)


func _on_part_changed(part: ShipParts.Part, _hp: float, condition: ShipParts.Condition) -> void:
	var destroyed := condition == ShipParts.Condition.DESTROYED
	match part:
		ShipParts.Part.SAIL:
			if ship.config.sail_sheet != null:
				_fore.texture = _frames_in_strip(ship.config.sail_sheet, 3)[condition]
		ShipParts.Part.SECOND_SAIL:
			if _aft != null:
				_aft.texture = _frames_in_strip(ship.config.second_sail_sheet, 3)[condition]
		ShipParts.Part.HULL:
			_hull_damage.visible = condition != ShipParts.Condition.NORMAL
			_show_loop(_hull_fire, destroyed)
		ShipParts.Part.CANNON:
			_show_loop(_weapon_smoke, destroyed)
			if _brazier != null:
				_show_loop(_brazier, not destroyed)


func _sync_facing(_heading: float) -> void:
	var flip := -1.0 if _art.flip_h else 1.0
	_fore.flip_h = _art.flip_h
	if _aft != null:
		_aft.flip_h = _art.flip_h
	for effect in _anchors:
		effect.position = _anchors[effect] * Vector2(flip, 1.0)
		effect.flip_h = _art.flip_h
	var orientation := Transform2D(Vector2(flip, 0.0), Vector2.DOWN, Vector2.ZERO)
	_wake.transform = orientation
	_oars.transform = orientation


func _on_struck(_part: ShipParts.Part, _point: Vector2, _hp_loss: float) -> void:
	if _flash_frames == 0:
		RenderingServer.frame_post_draw.connect(_advance_flash)
		_flash.set_shader_parameter(&"white_flash", 1.0)
	_flash_frames = 2


func _advance_flash() -> void:
	_flash_frames -= 1
	if _flash_frames == 0:
		_flash.set_shader_parameter(&"white_flash", 0.0)
		RenderingServer.frame_post_draw.disconnect(_advance_flash)


func _new_sprite(node_name: String, texture: Texture2D = null) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = node_name
	sprite.texture = texture
	_art.add_child(sprite)
	return sprite


static func _new_animation(parent: Node, node_name: String, texture: Texture2D, count: int, fps: float) -> AnimatedSprite2D:
	if not _animation_strips.has(texture):
		var frames := SpriteFrames.new()
		frames.set_animation_speed(CLIP, fps)
		for frame: AtlasTexture in _frames_in_strip(texture, count):
			frames.add_frame(CLIP, frame)
		_animation_strips[texture] = frames
	var effect := AnimatedSprite2D.new()
	effect.name = node_name
	effect.sprite_frames = _animation_strips[texture]
	effect.hide()
	parent.add_child(effect)
	return effect


static func _frames_in_strip(texture: Texture2D, count: int) -> Array:
	if not _atlas_strips.has(texture):
		var frame_size := Vector2(texture.get_width() / float(count), texture.get_height())
		var frames: Array[AtlasTexture] = []
		for index in count:
			var frame := AtlasTexture.new()
			frame.atlas = texture
			frame.region = Rect2(Vector2(index * frame_size.x, 0), frame_size)
			frame.filter_clip = true
			frames.append(frame)
		_atlas_strips[texture] = frames
	return _atlas_strips[texture]


static func _show_loop(effect: AnimatedSprite2D, active: bool) -> void:
	if effect.visible == active:
		return
	effect.visible = active
	if active:
		effect.play(CLIP)
	else:
		effect.stop()
