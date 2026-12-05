extends Control
## 图鉴顶部动态展示窗：敌人条目直接挂载活的 EnemyShip 节点并支持三态切换；
## 游戏设定与史料条目使用实机美术资源呈现动态示意图。

const ENEMY_SCENE := preload("res://Scenes/enemy_ship.tscn")
const LanternArt := preload("res://Scripts/ui/lantern_art.gd")
const AmmoArt := preload("res://Scripts/ui/ammo_art.gd")
const PlayerOars := preload("res://Scripts/Combat/player_oars.gd")

const SKY_DAY := preload("res://Assets/Art/Environment/sky_day.png")
const HARBOR_ART := preload("res://Assets/Art/UI/management_harbor.png")
const FORT_INTACT := preload("res://Assets/Art/Environment/fort_coastal_intact.png")
const FORT_DAMAGED := preload("res://Assets/Art/Environment/fort_coastal_damaged.png")
const FORT_BROKEN := preload("res://Assets/Art/Environment/fort_coastal_broken.png")
const FORT_OPEN := preload("res://Assets/Art/Environment/fort_coastal_open.png")
const PLAYER_SAILS := preload("res://Assets/Art/Characters/player_ship_sails.png")
const MATERIAL_ART := preload("res://Assets/Art/UI/Management/materials.png")
const COMPASS_BASE := preload("res://Assets/Art/UI/Management/sinandi.png")
const COMPASS_SPOON := preload("res://Assets/Art/UI/Management/sinanshao.png")
const HAMMER_ART := preload("res://Assets/Art/UI/Management/hammer_1.png")

const ENEMY_VISUALS := {
	"enemy_fast": EnemyShipConfig.Type.FAST,
	"enemy_normal": EnemyShipConfig.Type.NORMAL,
	"enemy_heavy": EnemyShipConfig.Type.HEAVY,
	"enemy_fp1": EnemyShipConfig.Type.FIREPOWER_1,
	"enemy_fp2": EnemyShipConfig.Type.FIREPOWER_2,
	"enemy_boss": EnemyShipConfig.Type.BOSS,
}

const STATE_LABELS := ["完好", "受损", "破坏"]
const FORT_LABELS := ["完好", "破损", "破坏", "门毁"]
const PART_GLYPHS := ["撞", "炮", "舰", "帆", "舵"]
const PART_COLORS := [Color("#7be1a7"), Color("#ffd070"), Color("#ff7675")]

var _visual_key := ""
var _clock := 0.0
var _state_index := 0
var _stage_world: Node2D
var _qa_overlay: Node2D
var _live_ships: Array[EnemyShip] = []
var _primary_ship: EnemyShip
var _player_demo: Node2D
var _player_sprite: Sprite2D
var _player_oars: Node2D
var _state_bar: HBoxContainer
var _state_buttons: Array[Button] = []
var _caption_label: Label
var _fort_atlases: Array[AtlasTexture] = []
var _player_frames: Array = []
var _player_wind_row := 0


func _ready() -> void:
	clip_contents = true
	custom_minimum_size = Vector2(0, 224)
	_build_cached_atlases()

	_stage_world = Node2D.new()
	_stage_world.name = "StageWorld"
	add_child(_stage_world)

	_qa_overlay = Node2D.new()
	_qa_overlay.name = "QAOverlay"
	_qa_overlay.draw.connect(_draw_qa_overlay)
	_qa_overlay.hide()
	add_child(_qa_overlay)

	_state_bar = HBoxContainer.new()
	_state_bar.name = "StateBar"
	_state_bar.add_theme_constant_override(&"separation", 6)
	_state_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_state_bar.offset_left = -260.0
	_state_bar.offset_top = 10.0
	_state_bar.offset_right = -12.0
	_state_bar.offset_bottom = 40.0
	_state_bar.alignment = BoxContainer.ALIGNMENT_END
	add_child(_state_bar)

	var caption_panel := PanelContainer.new()
	caption_panel.name = "StageCaptionPanel"
	caption_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	caption_panel.offset_left = 10.0
	caption_panel.offset_top = -34.0
	caption_panel.offset_right = 460.0
	caption_panel.offset_bottom = -8.0
	caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_style := StyleBoxFlat.new()
	cap_style.bg_color = Color(0.05, 0.09, 0.13, 0.80)
	cap_style.border_width_left = 1
	cap_style.border_width_top = 1
	cap_style.border_width_right = 1
	cap_style.border_width_bottom = 1
	cap_style.border_color = Color(0.68, 0.76, 0.79, 0.42)
	cap_style.corner_radius_top_left = 4
	cap_style.corner_radius_top_right = 4
	cap_style.corner_radius_bottom_right = 4
	cap_style.corner_radius_bottom_left = 4
	cap_style.content_margin_left = 10.0
	cap_style.content_margin_right = 10.0
	cap_style.content_margin_top = 3.0
	cap_style.content_margin_bottom = 3.0
	cap_style.anti_aliasing = false
	caption_panel.add_theme_stylebox_override(&"panel", cap_style)
	add_child(caption_panel)

	_caption_label = Label.new()
	_caption_label.name = "StageCaption"
	_caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption_label.add_theme_font_size_override(&"font_size", 13)
	_caption_label.add_theme_color_override(&"font_color", Color(0.97, 0.94, 0.84, 0.98))
	caption_panel.add_child(_caption_label)


func show_visual(visual_key: String) -> void:
	_visual_key = visual_key
	_qa_overlay.visible = visual_key == "qa"
	_clock = 0.0
	_state_index = 0
	_clear_stage()

	if ENEMY_VISUALS.has(visual_key):
		var enemy_type: EnemyShipConfig.Type = ENEMY_VISUALS[visual_key]
		_primary_ship = _spawn_live_enemy(enemy_type)
		_build_state_buttons(STATE_LABELS)
		_apply_state(0)
		_caption_label.text = "实机敌船动态展示 · 可切换完好 / 受损 / 破坏三态"
	elif visual_key == "fort":
		_build_state_buttons(FORT_LABELS)
		_apply_state(0)
		_caption_label.text = "沿海石堡四档损伤示意 · 可点击右上切换档位"
	elif visual_key == "watchtower":
		_primary_ship = _spawn_live_enemy(EnemyShipConfig.Type.FAST)
		_caption_label.text = "望楼红黄准星实时锁定快船舰体（其余船型锁甲板火器）"
	elif visual_key == "difficulty":
		_caption_label.text = "晏年 / 常年 / 警年 / 炼狱四档年景 · 炼狱支持 1.1–1.3 双倍率"
	elif visual_key == "qa":
		_primary_ship = _spawn_live_enemy(EnemyShipConfig.Type.NORMAL)
		_qa_overlay.z_index = _primary_ship.z_index + 1
		_caption_label.text = "实弹瞄准舰体与高抛越过船头火器示意"
	elif visual_key == "morale":
		_primary_ship = _spawn_live_enemy(EnemyShipConfig.Type.NORMAL)
		_caption_label.text = "气焰跌破临界线后，敌船调头全速溃退"
	elif visual_key == "parts":
		_spawn_player_demo()
		_build_state_buttons(STATE_LABELS)
		_apply_state(0)
		_caption_label.text = "唬船五部位与三档伤态 · 可点击右上切换损伤档位"
	elif visual_key == "boarding":
		_spawn_player_demo()
		_primary_ship = _spawn_live_enemy(EnemyShipConfig.Type.NORMAL)
		_caption_label.text = "同航道贴舷交锋 · 空格鼓气顶击，长按 T 强行脱身"
	elif visual_key == "lanes":
		_spawn_player_demo()
		_caption_label.text = "五条平行航道 · 中道直通永昌堡水门"
	elif visual_key == "hist_wako":
		_spawn_live_enemy(EnemyShipConfig.Type.NORMAL)
		_spawn_live_enemy(EnemyShipConfig.Type.HEAVY)
		_caption_label.text = "低平单桅矮船与较大海舟并航对比"
	elif visual_key == "lamp":
		_caption_label.text = "城中灯火三档 · 渺茫 / 温和 / 明亮"
	elif visual_key == "ammo":
		_caption_label.text = "三仓弹药实机素材 · 实心弹 / 绳链弹 / 爆炸弹"
	elif visual_key == "management":
		_caption_label.text = "港口五段休整 · 剧情 → 经营 → 修理 → 铸造 → 升级"
	elif visual_key == "upgrades":
		_caption_label.text = "堡 / 船 / 经营三线并进 · 匠户以材换研"
	elif visual_key == "hist_era":
		_caption_label.text = "浙南滨海平原 · 西倚大罗山，东临浅涂东海"
	elif visual_key == "hist_sources":
		_caption_label.text = "地方志略、明代兵书与正史实录分档互证"
	elif visual_key == "hist_glossary":
		_caption_label.text = "永昌堡敌台、铳眼、水门与唬船构件对照"
	else:
		_caption_label.text = ""
	queue_redraw()


func active_enemy_ship() -> EnemyShip:
	return _primary_ship


func set_preview_state(index: int) -> void:
	_apply_state(index)


func _clear_stage() -> void:
	for ship in _live_ships:
		if is_instance_valid(ship):
			ship.queue_free()
	_live_ships.clear()
	_primary_ship = null
	if is_instance_valid(_player_demo):
		_player_demo.queue_free()
	_player_demo = null
	_player_sprite = null
	_player_oars = null
	for child in _state_bar.get_children():
		child.queue_free()
	_state_buttons.clear()


func _build_cached_atlases() -> void:
	var fort_specs := [
		[FORT_INTACT, Rect2(0, 0, 224, 720)],
		[FORT_DAMAGED, Rect2(0, 0, 224, 720)],
		[FORT_BROKEN, Rect2(0, 0, 224, 720)],
		[FORT_OPEN, Rect2(0, 0, 224, 720)],
	]
	for spec: Array in fort_specs:
		var atlas := AtlasTexture.new()
		atlas.atlas = spec[0]
		atlas.region = spec[1]
		atlas.filter_clip = true
		_fort_atlases.append(atlas)
	var player_rows := maxi(1, int(PLAYER_SAILS.get_height() / 64.0))
	for i in range(3):
		var state_rows: Array[AtlasTexture] = []
		for row in range(player_rows):
			var frame := AtlasTexture.new()
			frame.atlas = PLAYER_SAILS
			frame.region = Rect2(i * 64, row * 64, 64, 64)
			frame.filter_clip = true
			state_rows.append(frame)
		_player_frames.append(state_rows)


func _build_state_buttons(labels: Array) -> void:
	for i in range(labels.size()):
		var btn := Button.new()
		btn.name = "State%d" % i
		btn.text = str(labels[i])
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(54, 26)
		btn.add_theme_font_size_override(&"font_size", 13)
		btn.pressed.connect(_on_state_pressed.bind(i))
		_state_bar.add_child(btn)
		_state_buttons.append(btn)


func _on_state_pressed(index: int) -> void:
	GameAudio.play(&"ui_button_click")
	_apply_state(index)


func _apply_state(index: int) -> void:
	if _state_buttons.is_empty():
		return
	_state_index = clampi(index, 0, _state_buttons.size() - 1)
	for i in range(_state_buttons.size()):
		_state_buttons[i].set_pressed_no_signal(i == _state_index)
	if ENEMY_VISUALS.has(_visual_key) and is_instance_valid(_primary_ship):
		var ratios := [1.0, 0.55, 0.05]
		var ratio: float = ratios[_state_index]
		var parts := _primary_ship.combat.parts
		for part: ShipParts.Part in [ShipParts.Part.SAIL, ShipParts.Part.HULL, ShipParts.Part.CANNON]:
			parts.set_hp(part, parts.max_hp(part) * ratio)
		if parts.has_part(ShipParts.Part.SECOND_SAIL):
			parts.set_hp(ShipParts.Part.SECOND_SAIL, parts.max_hp(ShipParts.Part.SECOND_SAIL) * ratio)
	elif _visual_key == "parts" and is_instance_valid(_player_sprite):
		var rows: Array = _player_frames[_state_index]
		_player_sprite.texture = rows[_player_wind_row % rows.size()]
	queue_redraw()


func _spawn_live_enemy(enemy_type: EnemyShipConfig.Type) -> EnemyShip:
	var ship := ENEMY_SCENE.instantiate() as EnemyShip
	ship.config = EnemySpawner.TYPES[enemy_type]
	_stage_world.add_child(ship)
	ship.horizontal_speed = -maxf(12.0, ship.config.speed)
	_live_ships.append(ship)
	return ship


func _spawn_player_demo() -> void:
	_player_demo = Node2D.new()
	_player_demo.name = "PlayerDemo"
	_player_demo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player_sprite = Sprite2D.new()
	_player_sprite.texture = _player_frames[0][0]
	_player_demo.add_child(_player_sprite)
	_player_oars = PlayerOars.new()
	_player_sprite.add_child(_player_oars)
	_stage_world.add_child(_player_demo)


func _process(delta: float) -> void:
	_clock += delta
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		return

	if ENEMY_VISUALS.has(_visual_key) and is_instance_valid(_primary_ship):
		var is_boss := _visual_key == "enemy_boss"
		var ship_scale := 1.18 if is_boss else 2.05
		var bob := sin(_clock * 2.1) * (3.0 if is_boss else 4.0)
		var tilt := sin(_clock * 1.5 + 0.5) * 0.04
		var drift := sin(_clock * 0.7) * (16.0 if _visual_key == "enemy_fast" else 7.0)
		_primary_ship.position = Vector2(view.x * 0.5 + drift, view.y * (0.77 if is_boss else 0.74) + bob)
		_primary_ship.scale = Vector2.ONE * ship_scale
		_primary_ship.combat.set_wave_pose(0.0, tilt)
		_primary_ship.horizontal_speed = -maxf(12.0, _primary_ship.config.speed)
	elif _visual_key == "watchtower" and is_instance_valid(_primary_ship):
		var bob := sin(_clock * 2.3) * 4.0
		var sway := sin(_clock * 0.9) * 28.0
		_primary_ship.position = Vector2(view.x * 0.56 + sway, view.y * 0.72 + bob)
		_primary_ship.scale = Vector2.ONE * 2.0
		_primary_ship.combat.set_wave_pose(0.0, sin(_clock * 1.7) * 0.04)
		_primary_ship.horizontal_speed = -20.0
	elif _visual_key == "qa" and is_instance_valid(_primary_ship):
		var bob := sin(_clock * 2.1) * 3.0
		_primary_ship.position = Vector2(view.x * 0.68, view.y * 0.72 + bob)
		_primary_ship.scale = Vector2.ONE * 2.05
		_primary_ship.combat.set_wave_pose(0.0, sin(_clock * 1.5) * 0.035)
		_qa_overlay.queue_redraw()
	elif _visual_key == "morale" and is_instance_valid(_primary_ship):
		var cycle := fposmod(_clock * 0.24, 1.0)
		var fleeing := cycle > 0.45
		_primary_ship.action = EnemyShip.Action.FLEE if fleeing else EnemyShip.Action.ADVANCE
		_primary_ship.combat.face(1.0 if fleeing else -1.0)
		_primary_ship.horizontal_speed = 46.0 if fleeing else -16.0
		var x_ratio := lerpf(0.56, 0.78, (cycle - 0.45) / 0.55) if fleeing else lerpf(0.66, 0.54, cycle / 0.45)
		_primary_ship.position = Vector2(view.x * x_ratio, view.y * 0.73 + sin(_clock * 2.2) * 3.5)
		_primary_ship.scale = Vector2.ONE * 1.9
	elif _visual_key == "parts" and is_instance_valid(_player_demo):
		_player_demo.position = Vector2(view.x * 0.30, view.y * 0.58 + sin(_clock * 2.0) * 4.0)
		_player_demo.scale = Vector2.ONE * 2.25
		_player_demo.rotation = sin(_clock * 1.4) * 0.04
		_player_oars.update_stroke(delta, 1.0, 1.1)
	elif _visual_key == "boarding" and is_instance_valid(_player_demo) and is_instance_valid(_primary_ship):
		var surge := sin(_clock * 7.5) * 4.5
		_player_demo.position = Vector2(view.x * 0.41 + surge, view.y * 0.56 + sin(_clock * 2.0) * 2.5)
		_player_demo.scale = Vector2.ONE * 2.15
		_player_demo.rotation = 0.03 + surge * 0.005
		_player_oars.update_stroke(delta, 0.35, 0.8)
		_primary_ship.position = Vector2(view.x * 0.59 + surge * 0.7, view.y * 0.70 + sin(_clock * 2.0 + 1.1) * 2.5)
		_primary_ship.scale = Vector2.ONE * 1.95
		_primary_ship.horizontal_speed = -6.0
	elif _visual_key == "lanes" and is_instance_valid(_player_demo):
		var lane_wave := 0.5 + 0.5 * sin(_clock * 0.85)
		var ship_y := lerpf(view.y * 0.32, view.y * 0.78, lane_wave)
		_player_demo.position = Vector2(view.x * 0.42 + sin(_clock * 0.5) * 30.0, ship_y)
		_player_demo.scale = Vector2.ONE * 1.35
		_player_demo.rotation = cos(_clock * 0.85) * 0.04
		_player_oars.update_stroke(delta, 1.0, 1.35)
	elif _visual_key == "hist_wako" and _live_ships.size() >= 2:
		var small := _live_ships[0]
		var large := _live_ships[1]
		small.position = Vector2(view.x * 0.34, view.y * 0.72 + sin(_clock * 2.2) * 3.5)
		small.scale = Vector2.ONE * 1.85
		small.horizontal_speed = -16.0
		large.position = Vector2(view.x * 0.68, view.y * 0.73 + sin(_clock * 1.7 + 0.8) * 3.0)
		large.scale = Vector2.ONE * 1.95
		large.horizontal_speed = -10.0

	if is_instance_valid(_player_sprite) and not _player_frames.is_empty():
		var p_state := _state_index if _visual_key == "parts" else 0
		var p_rows: Array = _player_frames[clampi(p_state, 0, _player_frames.size() - 1)]
		var p_fps := 5.2 if _visual_key == "lanes" else 3.4
		var next_row := int(floor(_clock * p_fps)) % p_rows.size()
		if next_row != _player_wind_row:
			_player_wind_row = next_row
			_player_sprite.texture = p_rows[_player_wind_row]
	queue_redraw()


func _draw() -> void:
	var view := size
	if view.x <= 1.0 or view.y <= 1.0:
		return

	if _visual_key in ["management", "upgrades", "difficulty", "hist_era", "hist_sources", "hist_glossary"]:
		_draw_parchment_diorama(view)
	else:
		_draw_coastal_backdrop(view)

	match _visual_key:
		"fort":
			_draw_fort_showcase(view)
		"lamp":
			_draw_lamp_showcase(view)
		"watchtower":
			_draw_watchtower_overlay(view)
		"morale":
			_draw_morale_overlay(view)
		"parts":
			_draw_parts_rings(view)
		"boarding":
			_draw_boarding_overlay(view)
		"ammo":
			_draw_ammo_showcase(view)
		"lanes":
			_draw_lanes_overlay(view)
		"management":
			_draw_management_overlay(view)
		"upgrades":
			_draw_upgrades_overlay(view)
		"difficulty":
			_draw_difficulty_overlay(view)
		"hist_era":
			_draw_era_overlay(view)
		"hist_wako":
			_draw_wako_labels(view)
		"hist_sources":
			_draw_sources_overlay(view)
		"hist_glossary":
			_draw_glossary_overlay(view)

	# Crisp frame border around stage.
	draw_rect(Rect2(Vector2.ONE, view - Vector2(2, 2)), Color(0.18, 0.24, 0.26, 0.85), false, 2.0)


func _draw_coastal_backdrop(view: Vector2) -> void:
	var horizon := view.y * 0.42
	var is_night := _visual_key in ["enemy_boss", "lamp"]
	var sky_tint := Color(0.32, 0.40, 0.56, 1.0) if is_night else Color(0.62, 0.72, 0.80, 1.0)
	draw_texture_rect(SKY_DAY, Rect2(0, 0, view.x, horizon + 12.0), false, sky_tint)
	draw_rect(Rect2(0, horizon, view.x, view.y - horizon), Color(0.11, 0.21, 0.28) if not is_night else Color(0.06, 0.11, 0.17))

	var band_count := 4
	for b in range(band_count):
		var frac := float(b) / float(band_count)
		var y0 := lerpf(horizon + 4.0, view.y * 0.86, frac)
		var pts := PackedVector2Array()
		for i in range(25):
			var x := view.x * float(i) / 24.0
			var y := y0 + sin(x * 0.02 - _clock * (1.2 + b * 0.3) + b * 1.5) * (2.5 + frac * 3.0)
			pts.append(Vector2(x, y))
		var poly := pts.duplicate()
		poly.append(Vector2(view.x, view.y))
		poly.append(Vector2(0, view.y))
		var shade := lerpf(0.18, 0.08, frac) if not is_night else lerpf(0.11, 0.05, frac)
		draw_colored_polygon(poly, Color(shade * 0.8, shade * 1.35, shade * 1.65, 0.94))
		draw_polyline(pts, Color(0.76, 0.85, 0.86, 0.22), 1.4, true)


func _draw_parchment_diorama(view: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, view), Color(0.95, 0.91, 0.82))
	if _visual_key in ["management", "hist_era"]:
		draw_texture_rect(HARBOR_ART, Rect2(Vector2.ZERO, view), false, Color(0.96, 0.93, 0.86, 0.72))
		draw_rect(Rect2(Vector2.ZERO, view), Color(0.08, 0.12, 0.14, 0.34))
	else:
		draw_texture_rect(HARBOR_ART, Rect2(Vector2.ZERO, view), false, Color(0.94, 0.90, 0.81, 0.24))


func _draw_fort_showcase(view: Vector2) -> void:
	var tex := _fort_atlases[clampi(_state_index, 0, _fort_atlases.size() - 1)]
	var fh := view.y * 0.96
	var fw := fh * (112.0 / 360.0)
	var fx := 4.0
	draw_texture_rect(tex, Rect2(fx, view.y - fh, fw, fh), false)

	# Firing cannon flash & trajectory arc from bastion well below the description card.
	if _state_index < 3:
		var phase := fposmod(_clock * 0.7, 1.0)
		var muzzle := Vector2(fx + fw * 0.90, view.y * 0.64)
		var end_x := view.x * 0.88
		var shell_x := lerpf(muzzle.x, end_x, phase)
		draw_dashed_line(muzzle, Vector2(end_x, muzzle.y), Color(0.98, 0.86, 0.52, 0.36), 1.6, 8.0)
		draw_circle(Vector2(shell_x, muzzle.y), 4.2, Color(1.0, 0.90, 0.58, 0.98))
		if phase < 0.16:
			draw_circle(muzzle, 10.0 * (1.0 - phase / 0.16), Color(1.0, 0.78, 0.32, 0.78))

	var font := ThemeDB.fallback_font
	var tier_desc: String = ["完好 · 城墙稳固，炮位齐备", "破损 · 墙面现裂，灯火受损", "破坏 · 垛口崩塌，形势危急", "门毁 · 水门崩破，本战落败"][_state_index]
	var card_rect := Rect2(view.x * 0.24, view.y * 0.24, view.x * 0.52, 42.0)
	draw_rect(card_rect, Color(0.07, 0.12, 0.16, 0.86))
	draw_rect(card_rect, Color(0.84, 0.74, 0.50, 0.65), false, 1.5)
	draw_string(font, Vector2(card_rect.position.x + 14.0, card_rect.position.y + 27.0), tier_desc, HORIZONTAL_ALIGNMENT_LEFT, card_rect.size.x - 24.0, 15, Color(1.0, 0.92, 0.72))


func _draw_lamp_showcase(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var tiers := [
		["faint", "渺茫", "烟火微弱 · 补给有限", Color(0.65, 0.62, 0.58)],
		["warm", "温和", "街巷渐明 · 供给平稳", Color(0.96, 0.76, 0.36)],
		["bright", "明亮", "灯火通明 · 物资充盈", Color(1.0, 0.89, 0.50)],
	]
	for i in range(tiers.size()):
		var cx := view.x * (0.20 + float(i) * 0.30)
		var cy := view.y * 0.46
		var pulse := 1.0 + 0.12 * sin(_clock * 2.5 + float(i))
		var glow: Color = tiers[i][3]
		draw_circle(Vector2(cx, cy), (26.0 + float(i) * 12.0) * pulse, Color(glow.r, glow.g, glow.b, 0.14 + float(i) * 0.08))
		var tex := LanternArt.frame(tiers[i][0])
		draw_texture_rect(tex, Rect2(cx - 24.0, cy - 36.0, 48.0, 72.0), false)
		draw_string(font, Vector2(cx - 80.0, cy + 54.0), tiers[i][1], HORIZONTAL_ALIGNMENT_CENTER, 160.0, 17, glow)
		draw_string(font, Vector2(cx - 95.0, cy + 75.0), tiers[i][2], HORIZONTAL_ALIGNMENT_CENTER, 190.0, 13, Color(0.88, 0.90, 0.86, 0.9))


func _draw_watchtower_overlay(view: Vector2) -> void:
	# Distant fort tower on left + dashed sighting beam + pulsing reticle on fast ship HULL.
	var fh := view.y * 0.86
	var fw := fh * (112.0 / 360.0)
	draw_texture_rect(_fort_atlases[0], Rect2(0.0, view.y - fh, fw, fh), false, Color(0.85, 0.88, 0.92, 0.88))
	if not is_instance_valid(_primary_ship):
		return
	var target_pos := _primary_ship.position + Vector2(0.0, 6.0)
	var tower_eye := Vector2(fw * 0.18, view.y - fh + fh * 0.08)
	draw_dashed_line(tower_eye, target_pos, Color(1.0, 0.84, 0.25, 0.42), 1.6, 8.0)

	var phase := fposmod(_clock * 3.5, TAU)
	var col := Color(1.0, 0.84, 0.23).lerp(Color(1.0, 0.27, 0.16), 0.5 - 0.5 * cos(phase))
	var r := 22.0 * (1.0 + 0.14 * sin(phase))
	draw_arc(target_pos, r * 0.42, 0.0, TAU, 24, col, 2.0, true)
	for corner in range(4):
		var a := corner * PI * 0.5 + phase * 0.35
		var p1 := target_pos + Vector2(r * 0.55, -r).rotated(a)
		var p2 := target_pos + Vector2(r, -r).rotated(a)
		var p3 := target_pos + Vector2(r, -r * 0.55).rotated(a)
		draw_line(p1, p2, col, 2.4, true)
		draw_line(p2, p3, col, 2.4, true)


func _draw_morale_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var cycle := fposmod(_clock * 0.24, 1.0)
	var ratio := lerpf(0.82, 0.04, clampf(cycle / 0.65, 0.0, 1.0))
	var fleeing := cycle > 0.45
	var bar_rect := Rect2(view.x * 0.10, view.y * 0.28, 18.0, view.y * 0.48)
	draw_rect(bar_rect, Color(0.08, 0.13, 0.17, 0.9))
	var fill_h := bar_rect.size.y * ratio
	var fill_col := Color(0.95, 0.44, 0.32) if fleeing else Color(0.95, 0.65, 0.38)
	draw_rect(Rect2(bar_rect.position.x + 2.0, bar_rect.end.y - fill_h, bar_rect.size.x - 4.0, fill_h), fill_col)
	draw_rect(bar_rect, Color(0.75, 0.83, 0.86, 0.8), false, 1.6)
	var thresh_y := bar_rect.end.y - bar_rect.size.y * 0.18
	draw_line(Vector2(bar_rect.position.x - 5.0, thresh_y), Vector2(bar_rect.end.x + 5.0, thresh_y), Color(1.0, 0.35, 0.25), 2.0)
	draw_string(font, Vector2(bar_rect.position.x - 10.0, bar_rect.position.y - 10.0), "气焰", HORIZONTAL_ALIGNMENT_CENTER, 40.0, 15, Color(1.0, 0.90, 0.65))
	var status := "气焰已崩 · 敌船调头溃退" if fleeing else "敌众列阵推进中"
	draw_string(font, Vector2(view.x * 0.18, view.y * 0.28 + 18.0), status, HORIZONTAL_ALIGNMENT_LEFT, 280.0, 15, fill_col.lightened(0.25))


func _draw_parts_rings(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var ratios := [1.0, 0.55, 0.08]
	var ratio: float = ratios[_state_index]
	var tint: Color = PART_COLORS[_state_index]
	var descriptions := [
		"撞：近身护持", "炮：装填开火", "舰：归零即沉", "帆：影响航速", "舵：掌管换道",
	]
	for i in range(PART_GLYPHS.size()):
		var cx := view.x * (0.50 + float(i) * 0.095)
		var cy := view.y * 0.48
		draw_circle(Vector2(cx, cy), 22.0, Color(0.09, 0.15, 0.19, 0.92))
		draw_arc(Vector2(cx, cy), 20.0, -PI * 0.5, TAU - PI * 0.5, 40, tint.darkened(0.65), 3.5, true)
		draw_arc(Vector2(cx, cy), 20.0, -PI * 0.5, TAU * ratio - PI * 0.5, 40, tint, 3.5, true)
		draw_string(font, Vector2(cx - 16.0, cy + 6.0), PART_GLYPHS[i], HORIZONTAL_ALIGNMENT_CENTER, 32.0, 16, tint.lightened(0.35))
		draw_string(font, Vector2(cx - 38.0, cy + 44.0), descriptions[i].split("：")[1], HORIZONTAL_ALIGNMENT_CENTER, 76.0, 11, Color(0.92, 0.92, 0.86))


func _draw_boarding_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var clash := Vector2(view.x * 0.50, view.y * 0.54)
	for i in range(6):
		var a := _clock * 4.0 + float(i) * TAU / 6.0
		var d := 10.0 + fposmod(_clock * 32.0 + float(i) * 7.0, 22.0)
		var p1 := clash + Vector2(cos(a), sin(a)) * (d * 0.5)
		var p2 := clash + Vector2(cos(a), sin(a)) * d
		draw_line(p1, p2, Color(1.0, 0.82, 0.36, 0.82), 2.0)
	var badge := Rect2(view.x * 0.30, 14.0, view.x * 0.40, 32.0)
	draw_rect(badge, Color(0.11, 0.16, 0.20, 0.86))
	draw_rect(badge, Color(0.95, 0.78, 0.44, 0.85), false, 1.5)
	draw_string(font, Vector2(badge.position.x, badge.position.y + 22.0), "连按空格顶击　·　长按 T 脱身", HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 14, Color(1.0, 0.92, 0.70))


func _draw_ammo_showcase(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var items := [
		[AmmoArt.SOLID, "实心弹", "主攻舰体 · 基础 20 伤", Color(0.95, 0.88, 0.72)],
		[AmmoArt.ANTI_SAIL, "绳链弹", "产量多 · 攻火器尤擅破帆", Color(0.75, 0.93, 1.0)],
		[AmmoArt.EXPLOSIVE, "爆炸弹", "落地炸裂 · 震散成群", Color(1.0, 0.66, 0.44)],
	]
	for i in range(items.size()):
		var cx := view.x * (0.20 + float(i) * 0.30)
		var cy := view.y * 0.42
		var col: Color = items[i][3]
		var bob := sin(_clock * 2.4 + float(i) * 1.3) * 3.5
		draw_circle(Vector2(cx, cy + bob), 36.0, Color(0.95, 0.91, 0.81, 0.95))
		draw_arc(Vector2(cx, cy + bob), 36.0, 0.0, TAU, 36, col, 2.8, true)
		draw_arc(Vector2(cx, cy + bob), 32.0, 0.0, TAU, 36, Color(0.16, 0.20, 0.20, 0.42), 1.2, true)
		var tex: Texture2D = items[i][0]
		draw_texture_rect(tex, Rect2(cx - 25.0, cy - 25.0 + bob, 50.0, 50.0), false)
		draw_string(font, Vector2(cx - 75.0, cy + 56.0), items[i][1], HORIZONTAL_ALIGNMENT_CENTER, 150.0, 17, col)
		draw_string(font, Vector2(cx - 95.0, cy + 77.0), items[i][2], HORIZONTAL_ALIGNMENT_CENTER, 190.0, 13, Color(0.90, 0.92, 0.88))


func _draw_lanes_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var fh := view.y * 0.92
	var fw := fh * (112.0 / 360.0)
	draw_texture_rect(_fort_atlases[0], Rect2(14.0, view.y - fh, fw, fh), false)
	var sea_x := 14.0 + fw + 6.0
	for lane in range(5):
		var ly := lerpf(view.y * 0.24, view.y * 0.82, float(lane) / 4.0)
		var is_gate := lane == 2
		var col := Color(1.0, 0.84, 0.46, 0.62) if is_gate else Color(0.78, 0.88, 0.90, 0.28)
		draw_dashed_line(Vector2(sea_x, ly), Vector2(view.x - 24.0, ly), col, 2.0 if is_gate else 1.3, 10.0)
		var lane_names := PackedStringArray(["一", "二", "三", "四", "五"])
		var tag := "中道 · 水门" if is_gate else "第 %s 航道" % lane_names[lane]
		draw_string(font, Vector2(view.x - 118.0, ly + 4.0), tag, HORIZONTAL_ALIGNMENT_RIGHT, 96.0, 12, Color(1.0, 0.91, 0.68) if is_gate else Color(0.84, 0.90, 0.90, 0.82))


func _draw_management_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var stages := ["一 · 剧情", "二 · 经营", "三 · 修理", "四 · 铸造", "五 · 升级"]
	var active := int(fposmod(_clock * 0.65, float(stages.size())))
	var start_x := view.x * 0.08
	var step_w := view.x * 0.84 / float(stages.size())
	for i in range(stages.size()):
		var box := Rect2(start_x + float(i) * step_w + 4.0, view.y * 0.60, step_w - 8.0, 34.0)
		var is_cur := i == active
		draw_rect(box, Color(0.64, 0.20, 0.14, 0.92) if is_cur else Color(0.11, 0.16, 0.19, 0.82))
		draw_rect(box, Color(0.98, 0.84, 0.50, 0.95) if is_cur else Color(0.75, 0.72, 0.62, 0.7), false, 1.6)
		draw_string(font, Vector2(box.position.x, box.position.y + 22.0), stages[i], HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 14, Color(1.0, 0.96, 0.86))

	# Compass & tools icons hovering gently above the stage strip.
	var comp_center := Vector2(view.x * 0.26, view.y * 0.32)
	draw_texture_rect(COMPASS_BASE, Rect2(comp_center - Vector2(36, 36), Vector2(72, 72)), false)
	draw_set_transform(comp_center, sin(_clock * 1.1) * 0.9, Vector2.ONE)
	draw_texture_rect(COMPASS_SPOON, Rect2(-26, -26, 52, 52), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_texture_rect(MATERIAL_ART, Rect2(view.x * 0.47 - 24.0, view.y * 0.22, 48.0, 44.0), false)
	draw_texture_rect(HAMMER_ART, Rect2(view.x * 0.64 - 24.0, view.y * 0.20, 48.0, 48.0), false)
	draw_texture_rect(LanternArt.frame("bright"), Rect2(view.x * 0.78 - 18.0, view.y * 0.19, 36.0, 54.0), false)


func _draw_upgrades_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var tracks := [
		["堡", "堡体 · 炮位 · 火炮 · 望楼（36 点）", Color(0.62, 0.20, 0.14)],
		["舟", "船体 · 机动 · 乡兵 · 船炮 · 军中工匠（30 点）", Color(0.16, 0.36, 0.42)],
		["营", "市集 · 匠户(42材) · 铸坊 · 修理（15 点）", Color(0.48, 0.34, 0.14)],
	]
	for i in range(tracks.size()):
		var y := view.y * (0.24 + float(i) * 0.24)
		var seal := Rect2(view.x * 0.12, y - 18.0, 38.0, 38.0)
		draw_rect(seal, tracks[i][2])
		draw_rect(seal, Color(0.97, 0.92, 0.80), false, 2.0)
		draw_string(font, Vector2(seal.position.x, seal.position.y + 26.0), tracks[i][0], HORIZONTAL_ALIGNMENT_CENTER, 38.0, 20, Color(1.0, 0.96, 0.88))
		draw_line(Vector2(seal.end.x + 8.0, y), Vector2(view.x * 0.86, y), Color(0.32, 0.28, 0.22, 0.55), 2.0)
		draw_rect(Rect2(view.x * 0.22, y - 15.0, view.x * 0.62, 30.0), Color(0.98, 0.95, 0.87, 0.92))
		draw_rect(Rect2(view.x * 0.22, y - 15.0, view.x * 0.62, 30.0), Color(0.28, 0.26, 0.22, 0.75), false, 1.4)
		draw_string(font, Vector2(view.x * 0.24, y + 6.0), tracks[i][1], HORIZONTAL_ALIGNMENT_LEFT, view.x * 0.58, 15, Color(0.16, 0.19, 0.17))


func _draw_difficulty_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var rows := [
		["晏年", "预算×1.0  灯火75  兜底3  修堡+32  火器不挡弹", Color(0.18, 0.48, 0.38)],
		["常年", "预算×1.5  灯火60  兜底2  修堡+24  火器不挡弹", Color(0.24, 0.40, 0.52)],
		["警年", "预算×2.0  灯火45  兜底1  修堡+16  火器挡弹", Color(0.66, 0.38, 0.16)],
		["炼狱", "警年基底 + 费用×1.1–1.3(小数累计) + 敌舰体×1.1–1.3", Color(0.64, 0.18, 0.16)],
	]
	for i in range(rows.size()):
		var y := 24.0 + float(i) * 44.0
		var card := Rect2(view.x * 0.08, y, view.x * 0.84, 34.0)
		draw_rect(card, Color(0.08, 0.14, 0.19, 0.92))
		draw_rect(card, rows[i][2], false, 1.8)
		var tag := Rect2(card.position.x, card.position.y, 68.0, card.size.y)
		draw_rect(tag, rows[i][2])
		draw_string(font, Vector2(tag.position.x, tag.position.y + 23.0), rows[i][0], HORIZONTAL_ALIGNMENT_CENTER, tag.size.x, 15, Color(1.0, 0.96, 0.88))
		draw_string(font, Vector2(tag.end.x + 12.0, card.position.y + 22.0), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, card.size.x - 86.0, 14, Color(0.95, 0.94, 0.88))


func _draw_qa_overlay() -> void:
	if not is_instance_valid(_primary_ship):
		return
	var font := ThemeDB.fallback_font
	var hull_pt := _qa_overlay.to_local(_primary_ship.combat.visible_part_position(ShipParts.Part.HULL))
	var launch_pos := Vector2(size.x * 0.12, hull_pt.y - 4.0)
	var t := fposmod(_clock * 0.65, 1.0)
	for s in range(18):
		var u := float(s) / 17.0
		var p := launch_pos.lerp(hull_pt, u)
		p.y -= 4.0 * 74.0 * u * (1.0 - u)
		_qa_overlay.draw_circle(p, 2.0, Color(1.0, 0.88, 0.54, 0.35 + 0.5 * u), true, -1.0, true)
	var cur := launch_pos.lerp(hull_pt, t)
	cur.y -= 4.0 * 74.0 * t * (1.0 - t)
	_qa_overlay.draw_circle(cur, 4.6, Color(1.0, 0.90, 0.58), true, -1.0, true)
	_qa_overlay.draw_arc(hull_pt, 16.0, 0.0, TAU, 24, Color(1.0, 0.38, 0.30, 0.9), 2.0, true)
	var tip := Rect2(size.x * 0.08, 14.0, size.x * 0.52, 28.0)
	_qa_overlay.draw_rect(tip, Color(0.08, 0.14, 0.19, 0.86))
	_qa_overlay.draw_rect(tip, Color(0.95, 0.78, 0.44, 0.75), false, 1.3)
	_qa_overlay.draw_string(font, Vector2(tip.position.x + 10.0, tip.position.y + 19.0),
		"高抛越过船头火器，实心弹直击舰体！", HORIZONTAL_ALIGNMENT_LEFT, tip.size.x - 16.0, 14, Color(1.0, 0.92, 0.70))


func _draw_era_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var landmarks := [
		[0.14, "西倚大罗山"],
		[0.39, "永嘉场 · 永昌堡"],
		[0.64, "水门河渠"],
		[0.86, "浅涂东海"],
	]
	var line_y := view.y * 0.52
	draw_line(Vector2(view.x * 0.10, line_y), Vector2(view.x * 0.90, line_y), Color(1.0, 0.88, 0.62, 0.82), 2.2)
	for lm: Array in landmarks:
		var x := view.x * float(lm[0])
		draw_circle(Vector2(x, line_y), 6.0, Color(0.82, 0.26, 0.18))
		draw_circle(Vector2(x, line_y), 3.0, Color(1.0, 0.94, 0.78))
		draw_rect(Rect2(x - 66.0, line_y - 42.0, 132.0, 28.0), Color(0.08, 0.12, 0.16, 0.82))
		draw_string(font, Vector2(x - 66.0, line_y - 22.0), str(lm[1]), HORIZONTAL_ALIGNMENT_CENTER, 132.0, 14, Color(1.0, 0.93, 0.76))


func _draw_wako_labels(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(view.x * 0.14, 24.0), "原生矮小单桅倭舟", HORIZONTAL_ALIGNMENT_CENTER, view.x * 0.40, 14, Color(1.0, 0.92, 0.74))
	draw_string(font, Vector2(view.x * 0.48, 24.0), "大型运兵舟与沿海假倭大船", HORIZONTAL_ALIGNMENT_CENTER, view.x * 0.40, 14, Color(1.0, 0.92, 0.74))


func _draw_sources_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var slips := [
		["地方志略", "《永昌堡》录请筑堡疏、始末与战例"],
		["明代兵书", "《筹海图编》《纪效新书》《武备志》"],
		["正史实录", "《明史》《大明会典》《虔台倭纂》"],
		["图像画卷", "《倭寇图卷》器物形制参照"],
	]
	for i in range(slips.size()):
		var col_idx := i % 2
		@warning_ignore("integer_division")
		var row_idx := i / 2
		var w := view.x * 0.43
		var h := 62.0
		var x := view.x * (0.05 + float(col_idx) * 0.47)
		var y := 24.0 + float(row_idx) * 78.0
		var rect := Rect2(x, y, w, h)
		draw_rect(rect, Color(0.98, 0.95, 0.88, 0.95))
		draw_rect(rect, Color(0.24, 0.22, 0.19, 0.85), false, 1.6)
		draw_rect(Rect2(x + 8.0, y + 10.0, 4.0, h - 20.0), Color(0.64, 0.20, 0.14))
		draw_string(font, Vector2(x + 20.0, y + 26.0), slips[i][0], HORIZONTAL_ALIGNMENT_LEFT, w - 28.0, 16, Color(0.45, 0.12, 0.08))
		draw_string(font, Vector2(x + 20.0, y + 48.0), slips[i][1], HORIZONTAL_ALIGNMENT_LEFT, w - 28.0, 13, Color(0.18, 0.21, 0.19))


func _draw_glossary_overlay(view: Vector2) -> void:
	var font := ThemeDB.fallback_font
	var fh := view.y * 0.82
	var fw := fh * (112.0 / 360.0)
	draw_texture_rect(_fort_atlases[0], Rect2(view.x * 0.12, view.y - fh - 12.0, fw, fh), false)
	draw_texture_rect(_player_frames[0][0], Rect2(view.x * 0.56, view.y * 0.24, 118.0, 118.0), false)
	var callouts := [
		[Vector2(view.x * 0.12 + fw * 0.82, view.y * 0.34), Vector2(view.x * 0.30, view.y * 0.26), "敌台 · 雉堞"],
		[Vector2(view.x * 0.12 + fw * 0.86, view.y * 0.56), Vector2(view.x * 0.30, view.y * 0.54), "铳眼 · 水门"],
		[Vector2(view.x * 0.56 + 44.0, view.y * 0.24 + 22.0), Vector2(view.x * 0.77, view.y * 0.28), "望斗 · 帆桅"],
		[Vector2(view.x * 0.56 + 72.0, view.y * 0.24 + 84.0), Vector2(view.x * 0.77, view.y * 0.62), "唬船 · 尖底多桨"],
	]
	for c: Array in callouts:
		draw_line(c[0], c[1], Color(0.62, 0.19, 0.14, 0.85), 1.8)
		draw_circle(c[0], 3.5, Color(0.62, 0.19, 0.14))
		draw_string(font, Vector2(c[1].x + 6.0, c[1].y + 5.0), str(c[2]), HORIZONTAL_ALIGNMENT_LEFT, 150.0, 14, Color(0.18, 0.20, 0.18))
