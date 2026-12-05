extends SceneTree

const ENEMY := preload("res://Scenes/enemy_ship.tscn")
const TYPES := [
	["enemy_fast", "kuaichuan", Vector2(76, 76), 57, [Vector2(31, 32), Vector2(32, 53), Vector2(15, 47)]],
	["enemy_e01", "putongchuan", Vector2(80, 80), 57, [Vector2(27, 27), Vector2(32, 52), Vector2(14, 44)]],
	["enemy_heavy", "zhongchuan", Vector2(88, 88), 57, [Vector2(37, 22), Vector2(32, 52), Vector2(7, 39)]],
	["enemy_firepower_1", "huolichuan_1", Vector2(78, 78), 57, [Vector2(35, 26), Vector2(32, 53), Vector2(19, 43)]],
	["enemy_firepower_2", "huolichuan_2", Vector2(82, 82), 57, [Vector2(39, 28), Vector2(32, 52), Vector2(15, 39)]],
	["enemy_boss", "bosschuan", Vector2(176, 132), 88, [Vector2(49, 40), Vector2(64, 76), Vector2(25, 55)]],
]
const PARTS := [ShipParts.Part.SAIL, ShipParts.Part.HULL, ShipParts.Part.CANNON]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for row: Array in TYPES:
		var ship := ENEMY.instantiate() as EnemyShip
		var config := load("res://Data/Combat/%s.tres" % row[0]) as EnemyShipConfig
		ship.config = config
		root.add_child(ship)
		var art := ship.combat.visual_sprite()
		_check(config.sprite.resource_path.get_file() == "%s.png" % row[1]
			and config.size == row[2] and config.tint == Color.WHITE and config.sprite_faces_left
			and art.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "%s artwork setup" % row[1])
		var art_center := config.sprite.get_size() * 0.5
		var keel := art.to_global(Vector2(0, float(row[3]) + 0.5 - art_center.y))
		_check(absf(keel.y - ship.global_position.y - 1.0) < 0.1, "%s waterline" % row[1])
		for index in range(PARTS.size()):
			var point: Vector2 = row[4][index] - art_center
			_check(ship.combat.hitbox(PARTS[index]).has_point(art.to_global(point)),
				"%s hitbox covers art location %d" % [row[1], index])
		_check(not art.flip_h and not ship.has_node("Combat/Visual/WeaponDeck"), "%s faces left without the placeholder" % row[1])
		if config.enemy_type == EnemyShipConfig.Type.BOSS:
			_test_boss_sails(ship, art)
		else:
			for ratio: float in [0.7501, 0.75, 0.10]:
				_set_health(ship, ShipParts.Part.SAIL, ratio)
				var frame := art.texture as AtlasTexture
				_check(frame != null and frame.region.position.x == _frame_at(ratio) * 64,
					"%s sail at health ratio %s" % [row[1], ratio])
		_test_effects(ship, art)
		ship.free()
	print("Enemy art checks: %d/%d passed" % [_checks - _failures, _checks])
	quit(0 if _failures == 0 else 1)


func _test_boss_sails(ship: EnemyShip, art: Sprite2D) -> void:
	var fore := art.get_node_or_null("SailOverlay") as Sprite2D
	var aft := art.get_node_or_null("SecondSail") as Sprite2D
	var flags := art.get_node_or_null("FlagOverlay") as Sprite2D
	_check(art.texture.resource_path.get_file() == "bosschuan_hull.png" and fore != null and aft != null and flags != null,
		"Boss draws a hull, two separate sail layers, and animated flag layer")
	if fore == null or aft == null or flags == null:
		return
	for fore_ratio: float in [1.0, 0.75, 0.10]:
		for aft_ratio: float in [1.0, 0.75, 0.10]:
			_set_health(ship, ShipParts.Part.SAIL, fore_ratio)
			_set_health(ship, ShipParts.Part.SECOND_SAIL, aft_ratio)
			_check((fore.texture as AtlasTexture).region.position.x == _frame_at(fore_ratio) * 128
				and (aft.texture as AtlasTexture).region.position.x == _frame_at(aft_ratio) * 128,
				"Boss combines independent sail conditions %s, %s" % [fore_ratio, aft_ratio])
	ship.combat.face(1.0)
	_check(art.flip_h and fore.flip_h and aft.flip_h and flags.flip_h, "Boss layers face together")
	ship.combat.face(-1.0)


func _test_effects(ship: EnemyShip, art: Sprite2D) -> void:
	var damage := art.get_node_or_null("HullOverlay") as Sprite2D
	var burning := art.get_node_or_null("HullBurning") as AnimatedSprite2D
	var disabled := art.get_node_or_null("WeaponDisabled") as AnimatedSprite2D
	var water := art.get_node_or_null("Wake") as Node2D
	var oars := art.get_node_or_null("Oars") as Node2D
	_check(damage != null and burning != null and disabled != null and water != null and oars != null, "Common effects exist")
	if damage == null or burning == null or disabled == null or water == null or oars == null:
		return
	var bow := water.get_node("BowWake") as AnimatedSprite2D
	var stern := water.get_node("SternTrail") as AnimatedSprite2D
	var controller := art.get_node("EnemyShipArt")
	_set_health(ship, ShipParts.Part.HULL, 0.75)
	_check(damage.visible and not burning.visible, "Hull damage at 75% shows the static damage art")
	_set_health(ship, ShipParts.Part.HULL, 0.10)
	_check(damage.visible and burning.visible and burning.is_playing(), "Hull damage at 10% starts fire")
	_set_health(ship, ShipParts.Part.CANNON, 0.75)
	_check(not disabled.visible, "Damaged but working weapons do not produce disabled smoke")
	_set_health(ship, ShipParts.Part.CANNON, 0.10)
	_check(disabled.visible and disabled.is_playing(), "Weapons smoke upon destruction")
	_set_health(ship, ShipParts.Part.CANNON, 1.0)
	_check(not disabled.visible, "Repair hides disabled weapon art")
	var flame := art.get_node_or_null("Brazier") as AnimatedSprite2D
	var has_brazier := ship.config.enemy_type in [EnemyShipConfig.Type.FIREPOWER_1, EnemyShipConfig.Type.BOSS]
	_check((flame != null) == has_brazier and (not has_brazier or flame.visible), "Brazier appears on the drawn firepots")
	ship.horizontal_speed = -12.0
	controller._process(0.2)
	_check(bow.visible and stern.visible and oars.visible and bow.is_playing() and stern.is_playing(),
		"Moving animates the bow wake, stern trail and oars")
	ship.horizontal_speed = 0.0
	var idle_target: Sprite2D = art.get_node("SailOverlay") as Sprite2D if ship.config.enemy_type == EnemyShipConfig.Type.BOSS else art
	var idle_y_before := (idle_target.texture as AtlasTexture).region.position.y
	controller._process(0.04)
	_check(not bow.visible and stern.visible and stern.self_modulate.a < 1.0, "Stopping fades out the stern trail")
	controller._process(0.45)
	_check(not stern.visible and not stern.is_playing() and not oars.visible, "Stopped ship finishes fading")
	_check((idle_target.texture as AtlasTexture).region.position.y != idle_y_before,
		"Stopped enemy ships keep animating sails and flags gently")
	ship.action = EnemyShip.Action.FLEE
	ship.horizontal_speed = 48.0
	ship.combat.face(1.0)
	controller._process(0.2)
	_check(water.transform.x.x < 0.0 and stern.scale.x > 1.0 and stern.self_modulate.a > 0.8,
		"Retreat reflects, stretches and brightens the trails")
	_set_health(ship, ShipParts.Part.SAIL, 1.0)
	ship.combat.receive_hit(ShipParts.Part.SAIL, ShipParts.Ammo.SOLID, 1.0)
	var flash := art.material as ShaderMaterial
	_check(flash != null and flash.get_shader_parameter("white_flash") == 1.0, "A real enemy hit flashes white")
	controller._advance_flash()
	_check(flash.get_shader_parameter("white_flash") == 1.0, "Enemy stays white during a second render frame")
	controller._advance_flash()
	_check(flash.get_shader_parameter("white_flash") == 0.0, "Enemy returns to its own colors after two render frames")


func _frame_at(ratio: float) -> int:
	return 2 if ratio <= 0.10 else (1 if ratio <= 0.75 else 0)


func _set_health(ship: EnemyShip, part: ShipParts.Part, ratio: float) -> void:
	ship.combat.parts.set_hp(part, ship.combat.parts.max_hp(part) * ratio)


func _check(passed: bool, message: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + message)
