class_name BattleHUD
extends CanvasLayer

const ReloadDial := preload("res://Scripts/ui/reload_ring.gd")
const BattlePauseMenu := preload("res://Scripts/ui/battle_pause_menu.gd")
const BattleNotices := preload("res://Scripts/ui/battle_notices.gd")
const LanternArt := preload("res://Scripts/ui/lantern_art.gd")
const ManagementRules := preload("res://Scripts/Management/management_rules.gd")
const GRAYSCALE := preload("res://Scripts/ui/pause_grayscale.gdshader")
const EMPTY_CLICK := preload("res://Assets/Audio/SFX/player_ammo_empty.ogg")
const AmmoArt := preload("res://Scripts/ui/ammo_art.gd")
const AMMO_NAMES := ["实心", "绳链", "爆炸"]
const LEFT_PARTS := [
	ShipParts.Part.RAM, ShipParts.Part.CANNON, ShipParts.Part.HULL,
	ShipParts.Part.SAIL, ShipParts.Part.RUDDER,
]
const PART_GLYPHS := ["撞", "炮", "舰", "帆", "舵"]
const PART_COLORS := [Color("#7be1a7"), Color("#ffd070"), Color("#ff7675")]
const LEVEL_MARKS := ["Ⅰ", "Ⅱ", "Ⅲ", "Ⅳ"]
const PANEL := Color("#12212cef")
const EDGE := Color("#887451")
const BRASS := Color("#c6a265")
const INK := Color("#f1f5e8")
const GOLD := Color("#ffe7ac")
const MUTED := Color("#a5b4bc")
const MORALE_HIGH := Color("#f0654a")
const MORALE_MID := Color("#f0a54e")
const MORALE_LOW := Color("#e4ce6a")
const MORALE_CRIT := Color("#dc4e49")
const MORALE_LOCK := Color("#f2c15a")
const MORALE_BACKING_HEIGHT := 226.0
const MORALE_LOCKED_BACKING_HEIGHT := 244.0


class MoraleBackdrop extends Control:
	var ratio := 1.0
	var morale_floor := 0.0
	var tint := Color("#f0a54e")
	var bar_rect := Rect2(24, 56, 12, 154)
	var _clock := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_clock = fposmod(_clock + delta, TAU * 4.0)
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		var locked := morale_floor > 0.0
		var at_floor := locked and ratio <= morale_floor + 0.001
		var crit := not locked and ratio < EnemyShip.RETREAT_MORALE_THRESHOLD
		var low := ratio < 0.30
		var pulse := 0.5 + 0.5 * sin(_clock * (7.5 if crit else (4.6 if at_floor else (3.6 if low else 2.2))))

		# Lacquered dark wood & sea-ink military tally frame
		draw_rect(box, Color("#0d1a24f0"), true)
		if crit:
			draw_rect(box, Color(MORALE_CRIT, 0.14 + 0.16 * pulse), true)
		elif at_floor:
			draw_rect(box, Color(MORALE_LOCK, 0.09 + 0.09 * pulse), true)
		elif ratio > 0.85:
			draw_rect(box, Color(MORALE_HIGH, 0.07 + 0.04 * pulse), true)
		var border := (MORALE_CRIT.lightened(0.2 * pulse) if crit
			else (MORALE_LOCK.lightened(0.18 * pulse) if at_floor
			else (MORALE_LOW if low else (MORALE_LOCK.darkened(0.16) if locked else BRASS.darkened(0.18)))))
		draw_rect(box, border, false, 1.8 if (crit or at_floor) else 1.4, true)
		draw_rect(box.grow(-3.0), Color(border, 0.32), false, 1.0, true)

		# Ming corner brackets
		var accent := border.lightened(0.24)
		for corner in [
			[box.position, Vector2(1, 0), Vector2(0, 1)],
			[Vector2(box.end.x, box.position.y), Vector2(-1, 0), Vector2(0, 1)],
			[Vector2(box.position.x, box.end.y), Vector2(1, 0), Vector2(0, -1)],
			[box.end, Vector2(-1, 0), Vector2(0, -1)],
		]:
			var p: Vector2 = corner[0]
			draw_line(p, p + corner[1] * 6.0, accent, 2.0, true)
			draw_line(p, p + corner[2] * 6.0, accent, 2.0, true)

		# Header divider under title/percent
		draw_line(Vector2(8, 49), Vector2(size.x - 8, 49), Color(BRASS, 0.42), 1.0, true)

		# Brass bezel around the gauge well
		draw_rect(bar_rect.grow(2.0), Color("#081118"), true)
		draw_rect(bar_rect.grow(2.0), Color(border, 0.58), false, 1.2, true)

		# Four-tier graduation notches: 85% (嚣), 30% (稳), 10% (溃)
		for mark: float in [0.85, 0.60, 0.30]:
			var my: float = bar_rect.position.y + bar_rect.size.y * (1.0 - mark)
			var tick_col := Color(GOLD, 0.55) if mark == 0.85 or mark == 0.30 else Color(EDGE, 0.38)
			draw_line(Vector2(bar_rect.position.x - 5.0, my), Vector2(bar_rect.position.x - 1.5, my), tick_col, 1.2, true)
			draw_line(Vector2(bar_rect.end.x + 1.5, my), Vector2(bar_rect.end.x + 5.0, my), tick_col, 1.2, true)

		# Well-padded "溃" tag on left of the 10% retreat threshold
		var retreat_y := bar_rect.position.y + bar_rect.size.y * (1.0 - EnemyShip.RETREAT_MORALE_THRESHOLD)
		var retreat_alpha := 0.45 if locked else 1.0
		var retreat_col := Color("#ffe6a8", (0.85 + 0.15 * pulse) * retreat_alpha) if crit else Color("#f4c4a2", 0.88 * retreat_alpha)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(6.0, retreat_y + 4.0), "溃", HORIZONTAL_ALIGNMENT_LEFT, 16.0, 11, Color("#0a141c", retreat_alpha))
		draw_string(font, Vector2(5.0, retreat_y + 3.5), "溃", HORIZONTAL_ALIGNMENT_LEFT, 16.0, 11, retreat_col)

		if locked:
			var lock_col := MORALE_LOCK.lightened(0.24 * pulse) if at_floor else MORALE_LOCK
			# Bottom lock compartment with brass padlock icon
			var footer_top := 215.0
			draw_line(Vector2(8.0, footer_top), Vector2(size.x - 8.0, footer_top), Color(lock_col, 0.55 if at_floor else 0.36), 1.0, true)
			var pill := Rect2(5.0, footer_top + 3.0, size.x - 10.0, maxf(0.0, size.y - footer_top - 8.0))
			if pill.size.y > 4.0:
				draw_rect(pill, Color("#3a2216", 0.88 if at_floor else 0.62), true)
				draw_rect(pill, Color(lock_col, 0.82 if at_floor else 0.48), false, 1.1, true)
				_draw_padlock(Vector2(13.0, pill.get_center().y + 1.0), lock_col)

		# Rising ember aura right at the active fill meniscus
		var fill_y := bar_rect.position.y + bar_rect.size.y * (1.0 - clampf(ratio, 0.0, 1.0))
		if ratio > 0.02:
			var glow_r := 9.0 + 3.0 * pulse
			var glow_col := MORALE_LOCK if at_floor else tint
			draw_circle(Vector2(bar_rect.get_center().x, fill_y), glow_r, Color(glow_col, 0.16 + 0.10 * pulse), true, -1.0, true)

	func _draw_padlock(center: Vector2, color: Color) -> void:
		draw_arc(center + Vector2(0.0, -3.2), 2.5, PI, TAU, 12, color, 1.3, true)
		var body := Rect2(center.x - 3.6, center.y - 2.6, 7.2, 6.2)
		draw_rect(body, color, true)
		draw_rect(body, Color("#2a170e"), false, 0.9, true)
		draw_circle(center + Vector2(0.0, -0.2), 1.0, Color("#1a100c"), true, -1.0, true)
		draw_line(center + Vector2(0.0, 0.4), center + Vector2(0.0, 2.2), Color("#1a100c"), 1.0, true)


class MoraleGaugeOverlay extends Control:
	var ratio := 1.0
	var morale_floor := 0.0
	var bar_rect := Rect2(24, 56, 12, 154)
	var _clock := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_clock = fposmod(_clock + delta, TAU * 4.0)
		queue_redraw()

	func _draw() -> void:
		var locked := morale_floor > 0.0
		var at_floor := locked and ratio <= morale_floor + 0.001
		var crit := not locked and ratio < EnemyShip.RETREAT_MORALE_THRESHOLD
		var low := ratio < 0.30
		var pulse := 0.5 + 0.5 * sin(_clock * (7.5 if crit else (4.6 if at_floor else (3.6 if low else 2.2))))

		# Retreat threshold line (10%) drawn across the gauge track
		var retreat_y := bar_rect.position.y + bar_rect.size.y * (1.0 - EnemyShip.RETREAT_MORALE_THRESHOLD)
		var retreat_alpha := 0.45 if locked else 1.0
		var retreat_line_col := Color("#ff6a5c", (0.78 + 0.22 * pulse) * retreat_alpha) if crit else Color("#f0a287", 0.80 * retreat_alpha)
		draw_line(Vector2(bar_rect.position.x - 5.0, retreat_y), Vector2(bar_rect.end.x + 6.0, retreat_y), retreat_line_col, 1.8 if crit else 1.4, true)

		if locked:
			var floor_y := bar_rect.position.y + bar_rect.size.y * (1.0 - clampf(morale_floor, 0.0, 1.0))
			var lock_col := MORALE_LOCK.lightened(0.24 * pulse) if at_floor else MORALE_LOCK
			# Sealed zone underneath the 15% boss morale floor
			var sealed := Rect2(bar_rect.position.x, floor_y, bar_rect.size.x, maxf(0.0, bar_rect.end.y - floor_y))
			draw_rect(sealed, Color("#2c1d13", 0.46 if at_floor else 0.34), true)
			var stripe_y := floor_y + 4.0
			while stripe_y < bar_rect.end.y - 1.0:
				draw_line(Vector2(bar_rect.position.x + 1.5, stripe_y), Vector2(bar_rect.end.x - 1.5, stripe_y),
					Color(lock_col, 0.55 if at_floor else 0.36), 1.0, true)
				stripe_y += 4.5
			# Brass floor stop clamp blocking morale from dropping to 10%
			if at_floor:
				draw_line(Vector2(bar_rect.position.x - 6.0, floor_y), Vector2(bar_rect.end.x + 6.0, floor_y),
					Color(MORALE_LOCK, 0.28 + 0.24 * pulse), 4.4, true)
			draw_line(Vector2(bar_rect.position.x - 5.5, floor_y), Vector2(bar_rect.end.x + 5.5, floor_y),
				lock_col, 2.2 if at_floor else 1.8, true)
			draw_line(Vector2(bar_rect.position.x - 5.5, floor_y), Vector2(bar_rect.position.x - 5.5, floor_y - 3.5), lock_col, 1.6, true)
			draw_line(Vector2(bar_rect.end.x + 5.5, floor_y), Vector2(bar_rect.end.x + 5.5, floor_y - 3.5), lock_col, 1.6, true)


class MoralePennant extends Control:
	var tint := Color("#f0a54e")
	var ratio := 1.0
	var locked_at_floor := false
	var _clock := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var speed := 8.5 if ratio > 0.85 else (6.2 if ratio >= 0.30 or locked_at_floor else 3.8)
		_clock = fposmod(_clock + delta * speed, TAU * 8.0)
		queue_redraw()

	func _draw() -> void:
		var crit := not locked_at_floor and ratio < EnemyShip.RETREAT_MORALE_THRESHOLD
		var droop := 0.0 if (ratio > 0.50 or locked_at_floor) else lerpf(0.0, 4.0, 1.0 - ratio * 2.0)
		var amp := 2.2 if ratio > 0.85 else (1.5 if (ratio >= 0.30 or locked_at_floor) else 0.9)
		var pole_x := 4.0
		var top_y := 2.0
		var bot_y := 13.0
		var length := 21.0

		# Waving Ming swallowtail war pennant polygon
		var top_pts := PackedVector2Array()
		var bot_pts := PackedVector2Array()
		for i in range(6):
			var u := float(i) / 5.0
			var wave := sin(_clock - u * 4.2) * amp * u
			var x := pole_x + u * length
			var taper := lerpf(1.0, 0.38, u)
			var mid := lerpf(top_y + 4.5, top_y + 4.5 + droop, u) + wave
			var half_h := 4.6 * taper
			top_pts.append(Vector2(x, mid - half_h))
			bot_pts.append(Vector2(x, mid + half_h))
		# Swallowtail notch at the trailing tip
		var tip_mid := (top_pts[-1] + bot_pts[-1]) * 0.5
		var notch := tip_mid + Vector2(-4.8, 0.0)
		var poly := PackedVector2Array()
		poly.append_array(top_pts)
		poly.append(notch)
		bot_pts.reverse()
		poly.append_array(bot_pts)

		var draw_tint := tint
		if crit:
			var flash := 0.5 + 0.5 * sin(_clock * 2.4)
			draw_tint = tint.lerp(Color("#ffd6b5"), 0.35 * flash)
		elif locked_at_floor:
			var shimmer := 0.5 + 0.5 * sin(_clock * 1.4)
			draw_tint = MORALE_LOCK.lerp(Color("#fff1bd"), 0.22 * shimmer)
		draw_colored_polygon(poly, draw_tint)

		# Inner gilt chevron accent stripe on the banner
		var stripe_end := Vector2(pole_x + length * 0.62, top_y + 4.5 + droop * 0.62 + sin(_clock - 2.6) * amp * 0.62)
		draw_line(Vector2(pole_x + 2.5, top_y + 4.5), stripe_end, Color("#fff0c0bb"), 1.3, true)

		# Crisp dark-ink outline around the swallowtail cloth
		var outline := poly.duplicate()
		outline.append(poly[0])
		draw_polyline(outline, Color("#241512f2"), 1.2, true)

		# Pole, bronze spear finial & red silk tassel
		draw_line(Vector2(pole_x, 0.5), Vector2(pole_x, bot_y + 3.0), Color("#f2e3c2"), 2.0, true)
		draw_line(Vector2(pole_x, 0.5), Vector2(pole_x, bot_y + 3.0), Color("#503824"), 0.8, true)
		draw_circle(Vector2(pole_x, 0.5), 2.1, Color("#ffe39a"), true, -1.0, true)
		if locked_at_floor:
			draw_arc(Vector2(pole_x, 0.5), 3.6, 0.0, TAU, 16, Color(MORALE_LOCK, 0.85), 1.1, true)
		draw_line(Vector2(pole_x, 2.2), Vector2(pole_x - 2.2, 5.8 + sin(_clock) * 0.7), Color("#d94436"), 1.3, true)


class FortGaugeBackdrop extends Control:
	var ratio := 1.0
	var _clock := 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_clock = fposmod(_clock + delta, TAU * 2.0)
		if ratio <= 0.25:
			queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		var low := ratio <= 0.25
		var pulse := 0.5 + 0.5 * sin(_clock * 6.0)
		var border := Color("#e86258").lightened(0.18 * pulse) if low else Color("#8f8368")
		draw_rect(box, Color("#0d1a24ec"), true)
		if low:
			draw_rect(box, Color("#e86258", 0.12 + 0.12 * pulse), true)
		draw_rect(box, border, false, 1.4, true)
		# Top gold seal badge frame behind fort level roman numeral
		var seal := Rect2(4.0, 4.0, size.x - 8.0, 24.0)
		draw_rect(seal, Color("#1f2e38"), true)
		draw_rect(seal, Color(BRASS, 0.72), false, 1.1, true)
		# Damage tier ticks at 60% and 25% matching fortress damage thresholds
		var bar_top := 34.0
		var bar_h := 172.0
		for mark: float in [0.60, 0.25]:
			var my: float = bar_top + bar_h * (1.0 - mark)
			var col := Color("#ff8f70") if mark == 0.25 else Color("#ffe29e")
			draw_line(Vector2(6.0, my), Vector2(11.0, my), col, 1.5, true)
			draw_line(Vector2(size.x - 11.0, my), Vector2(size.x - 6.0, my), col, 1.5, true)


class HeaderPlaque extends Control:
	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		draw_rect(box, Color("#0e1c26df"), true)
		draw_rect(box, Color(BRASS, 0.55), false, 1.3, true)
		draw_line(Vector2(10.0, size.y * 0.56), Vector2(size.x - 10.0, size.y * 0.56), Color(BRASS, 0.26), 1.0, true)
		var c := 5.0
		var hi := Color(GOLD, 0.75)
		draw_line(box.position, box.position + Vector2(c, 0), hi, 1.8, true)
		draw_line(box.position, box.position + Vector2(0, c), hi, 1.8, true)
		draw_line(box.end, box.end - Vector2(c, 0), hi, 1.8, true)
		draw_line(box.end, box.end - Vector2(0, c), hi, 1.8, true)


class RingMeter extends Control:
	var ratio := 1.0
	var tint := Color.WHITE
	var title := ""
	const STROKE := 3.2

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - STROKE
		draw_circle(center, radius + 2.5, Color("#0c1822f0"), true, -1.0, true)
		draw_arc(center, radius + 2.2, 0.0, TAU, 44, Color(BRASS, 0.42), 1.0, true)
		draw_arc(center, radius, -PI / 2.0, TAU - PI / 2.0, 56, tint.darkened(0.68), STROKE, true)
		if ratio > 0.0:
			draw_arc(center, radius, -PI / 2.0, TAU * ratio - PI / 2.0, 56, tint, STROKE, true)
			var head := center + Vector2.from_angle(TAU * ratio - PI / 2.0) * radius
			draw_circle(head, 2.0, tint.lightened(0.45), true, -1.0, true)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(0, center.y + 5), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, tint.lightened(0.42))


var _player: PlayerShip
var _weapon: PlayerWeapon
var _capsules: Array[Button] = []
var _part_meters: Array[RingMeter] = []
var _modes: Array[Button] = []
var _ammo_group: Control
var _ammo_message: Label
var _lamp: LanternArt
var _lamp_value: Label
var _lamp_tier_label: Label
var _kills: Label
var _level: Label
var _enemy_count: Label
var _fort: Control
var _fort_backdrop: FortGaugeBackdrop
var _fort_bar: ProgressBar
var _fort_fill: StyleBoxFlat
var _fort_level: Label
var _morale_backdrop: MoraleBackdrop
var _morale_overlay: MoraleGaugeOverlay
var _morale_bar: ProgressBar
var _morale_percent: Label
var _morale_lock_tag: Label
var _morale_flag: MoralePennant
var _morale_fill: StyleBoxFlat
var _morale_clock := 0.0
var _morale_ratio := 1.0
var _morale_floor := 0.0
var _ring = ReloadDial.new()
var _mode_group: Control
var _mode_glow: Panel
var _hint: Label
var _pause: Button
var _pause_bars: Control
var _screen: ColorRect
var _pause_menu: BattlePauseMenu
var _empty_click: AudioStreamPlayer
var _boarding := false
var _ended := false
var _owns_pause := false
var _last_kills := -1
var _last_ammo := PackedInt32Array([0, 0, 0])
var _displayed_mode := -1
var _boarding_shift := 0.0
var _boarding_tween: Tween
var _mode_tween: Tween
var _kills_tween: Tween
var _empty_tween: Tween
var _notices := BattleNotices.new()


func _ready() -> void:
	_build_ammo_and_parts()
	_build_battle_readouts()
	_build_weapons()
	_build_pause()
	_notices.name = "BattleNotices"
	add_child(_notices)
	_notices.configure($BossHint)
	_empty_click = AudioStreamPlayer.new()
	_empty_click.name = "EmptyClick"
	_empty_click.stream = EMPTY_CLICK
	_empty_click.bus = GameAudio.resolve_bus(&"UI")
	_empty_click.volume_db = -5.0
	add_child(_empty_click)


func _exit_tree() -> void:
	if _owns_pause:
		get_tree().paused = false


func bind(player: PlayerShip, weapon: PlayerWeapon, save_before_exit: Callable = Callable()) -> void:
	_player = player
	_weapon = weapon
	_pause_menu.save_before_exit = save_before_exit
	_ring.weapon = weapon
	_weapon.state_changed.connect(_refresh_weapon)
	player.combat.parts.part_changed.connect(_on_part_changed)
	_refresh_weapon()
	for part: ShipParts.Part in LEFT_PARTS:
		_on_part_changed(part, player.combat.parts.hp(part), player.combat.parts.condition(part))


func _process(delta: float) -> void:
	if _morale_bar == null:
		return
	_update_bottom_left_fade(delta)
	var at_floor := _morale_floor > 0.0 and _morale_ratio <= _morale_floor + 0.001
	if at_floor:
		_morale_clock = fposmod(_morale_clock + delta, TAU * 4.0)
		var pulse := 0.5 + 0.5 * sin(_morale_clock * 4.6)
		_morale_fill.bg_color = MORALE_LOCK.lightened(0.18 * pulse)
		var label_tint := MORALE_LOCK.lerp(Color("#fff3c9"), 0.55 + 0.45 * pulse)
		_morale_percent.add_theme_color_override(&"font_color", label_tint)
		if _morale_lock_tag != null:
			_morale_lock_tag.add_theme_color_override(&"font_color", label_tint)
	elif _morale_ratio < 0.30:
		_morale_clock = fposmod(_morale_clock + delta, TAU * 4.0)
		var crit := _morale_floor <= 0.0 and _morale_ratio < EnemyShip.RETREAT_MORALE_THRESHOLD
		var pulse := 0.5 + 0.5 * sin(_morale_clock * (7.5 if crit else 3.6))
		var base_tint := MORALE_CRIT if crit else MORALE_LOW
		_morale_fill.bg_color = base_tint.lightened(0.24 * pulse if crit else 0.10 * pulse)
		_morale_percent.add_theme_color_override(&"font_color",
			Color("#ff9d92").lerp(Color("#fff2c6"), pulse) if crit else Color("#f8e69a"))


func _update_bottom_left_fade(delta: float) -> void:
	if _ring == null or _mode_group == null:
		return
	var overlaps := false
	if is_instance_valid(_player) and _player.is_visible_in_tree() and not _ended and not _boarding:
		var combat := _player.combat
		if combat != null:
			var bounds := combat.hitbox_bounds()
			var ship_rect: Rect2
			if bounds.has_area():
				var canvas_xform := _player.get_canvas_transform()
				var p0 := canvas_xform * bounds.position
				var p1 := canvas_xform * bounds.end
				ship_rect = Rect2(p0, p1 - p0).abs().grow(8.0)
			else:
				var xform := combat.get_global_transform_with_canvas()
				var half := combat.size * 0.5
				var p0 := xform * (-half)
				var p1 := xform * half
				ship_rect = Rect2(p0, p1 - p0).abs().grow(8.0)
			if _ring.visible and _ring.get_global_rect().intersects(ship_rect):
				overlaps = true
			elif _mode_group.visible and _mode_group.get_global_rect().intersects(ship_rect):
				overlaps = true
	var target_alpha := 0.28 if overlaps else 1.0
	var blend := minf(1.0, delta * 12.0) if delta > 0.0 else 1.0
	_ring.modulate.a = lerpf(_ring.modulate.a, target_alpha, blend)
	_mode_group.modulate.a = lerpf(_mode_group.modulate.a, target_alpha, blend)


func is_bottom_left_faded() -> bool:
	return _ring != null and _ring.modulate.a < 0.75


func set_battle_status(
	level_name: String, resolved: int, roster: int, kills: int, light: int,
	fort_level: int, fort_ratio: float
) -> void:
	_level.text = level_name
	_enemy_count.text = "敌人 %d / %d" % [resolved, roster]
	var tier := ManagementRules.light_tier(light)
	_lamp.show_tier(tier.id)
	_lamp_value.text = "灯火 %d" % light
	_lamp_value.add_theme_color_override(&"font_color", LanternArt.TINTS[tier.id])
	_lamp_value.tooltip_text = "%s · %d / 100" % [tier.title, light]
	_lamp_tier_label.text = "· %s ·" % tier.title
	_lamp_tier_label.add_theme_color_override(&"font_color", LanternArt.TINTS[tier.id])
	_fort_bar.value = fort_ratio
	_fort_backdrop.ratio = fort_ratio
	_fort_backdrop.queue_redraw()
	_fort_fill.bg_color = Color("#78dfa3") if fort_ratio > 0.60 else (Color("#f3ba61") if fort_ratio > 0.25 else Color("#e86258"))
	_fort_level.text = LEVEL_MARKS[clampi(fort_level, 1, LEVEL_MARKS.size()) - 1]
	_fort.tooltip_text = "堡耐久  %d%%" % roundi(_fort_bar.value * 100.0)
	_pause_menu.set_progress(level_name, light, fort_ratio)
	if _last_kills == kills:
		return
	_kills.text = "沉敌数：%d" % kills
	if _last_kills >= 0:
		if _kills_tween != null:
			_kills_tween.kill()
		_kills.modulate = Color(1.4, 1.24, 0.7)
		_kills_tween = create_tween()
		_kills_tween.tween_property(_kills, "modulate", Color.WHITE, 0.36)
	_last_kills = kills


func set_enemy_morale(ratio: float, morale_floor: float = 0.0) -> void:
	if _morale_bar.value == ratio and is_equal_approx(_morale_floor, morale_floor) and not _morale_percent.text.is_empty():
		return
	_morale_ratio = ratio
	_morale_floor = maxf(0.0, morale_floor)
	var locked := _morale_floor > 0.0
	var at_floor := locked and ratio <= _morale_floor + 0.001
	_morale_bar.value = ratio
	var percent := roundi(ratio * 100.0)
	# 四舍五入不能把已经触发撤退的气焰显示成 10%。
	if not locked and ratio < EnemyShip.RETREAT_MORALE_THRESHOLD:
		percent = mini(percent, roundi(EnemyShip.RETREAT_MORALE_THRESHOLD * 100.0) - 1)
	_morale_percent.text = "%d%%" % percent
	var tint := MORALE_LOCK if at_floor else _morale_tier_color(ratio)
	_morale_fill.bg_color = tint
	_morale_percent.add_theme_color_override(&"font_color", tint.lightened(0.32))
	_morale_backdrop.ratio = ratio
	_morale_backdrop.morale_floor = _morale_floor
	_morale_backdrop.tint = tint
	_morale_backdrop.offset_bottom = -3.0 + (MORALE_LOCKED_BACKING_HEIGHT if locked else MORALE_BACKING_HEIGHT)
	_morale_backdrop.queue_redraw()
	if _morale_overlay != null:
		_morale_overlay.ratio = ratio
		_morale_overlay.morale_floor = _morale_floor
		_morale_overlay.offset_bottom = _morale_backdrop.offset_bottom
		_morale_overlay.queue_redraw()
	if _morale_lock_tag != null:
		var floor_pct := roundi(_morale_floor * 100.0)
		_morale_lock_tag.visible = locked
		if locked:
			_morale_lock_tag.text = "已锁%d%%" % floor_pct if at_floor else "锁底%d%%" % floor_pct
			_morale_lock_tag.add_theme_color_override(&"font_color", Color("#fff1bd") if at_floor else Color("#e6c478"))
	var morale := get_node("Morale") as Control
	morale.tooltip_text = ("敌军气焰 %d%% · 首领压阵锁底 %d%%（不触发 10%% 溃退）" % [percent, roundi(_morale_floor * 100.0)]
		if locked else "敌军气焰 %d%%" % percent)
	_morale_flag.tint = tint
	_morale_flag.ratio = ratio
	_morale_flag.locked_at_floor = at_floor
	_morale_flag.position.y = maxf(_morale_bar.position.y - 4.0,
		_morale_bar.position.y + _morale_bar.size.y * (1.0 - _morale_bar.value) - 6.5)
	_morale_flag.queue_redraw()


static func _morale_tier_color(ratio: float) -> Color:
	if ratio > 0.85:
		return MORALE_HIGH
	if ratio >= 0.30:
		return MORALE_MID.lerp(MORALE_HIGH, inverse_lerp(0.30, 0.85, ratio) * 0.45)
	if ratio >= EnemyShip.RETREAT_MORALE_THRESHOLD:
		return MORALE_LOW
	return MORALE_CRIT


func notify_battle(topic: StringName) -> bool:
	return _notices.notify(topic)


func advance_battle_notices(delta: float, fort_hp: float) -> void:
	_notices.advance(delta, fort_hp)


func dismiss_battle_notice(id: StringName) -> void:
	_notices.dismiss(id)


func stop_battle_notices() -> void:
	_notices.stop()


func fit_fort_clearance(edge: float) -> void:
	var left := edge + 12.0
	_pause.position.x = left - 45.0
	_ammo_group.position.x = left
	_ring.position.x = left
	_mode_group.position.x = left + 123.0


func set_boarding(active: bool) -> void:
	_boarding = active
	_hint.visible = not active
	if _boarding_tween != null:
		_boarding_tween.kill()
	_boarding_tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_boarding_tween.tween_method(_shift_boarding_controls, _boarding_shift, float(active), 0.19)


func finish() -> void:
	_ended = true
	_ammo_message.hide()
	_ring.hide()
	_mode_group.hide()
	_pause.disabled = true


func pointer_on_hud() -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return hovered != null and is_ancestor_of(hovered)


func _build_ammo_and_parts() -> void:
	_ammo_group = Control.new()
	_place(_ammo_group, self, "AmmoAndParts", Vector2.ZERO, Rect2(62, 17, 298, 108))
	var ammunition := HBoxContainer.new()
	ammunition.add_theme_constant_override(&"separation", 7)
	_place(ammunition, _ammo_group, "Ammo", Vector2.ZERO, Rect2(0, 0, 296, 32))
	for index in range(AMMO_NAMES.size()):
		var capsule := _button("Ammo%d" % (index + 1))
		capsule.toggle_mode = true
		capsule.custom_minimum_size = Vector2(94, 32)
		capsule.icon = AmmoArt.BY_TYPE[index]
		capsule.expand_icon = true
		capsule.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		capsule.add_theme_constant_override(&"icon_max_width", 24)
		capsule.tooltip_text = "%s弹 · %d" % [AMMO_NAMES[index], index + 1]
		ammunition.add_child(capsule)
		capsule.pressed.connect(_select_ammo.bind(index))
		_capsules.append(capsule)

	var parts := HBoxContainer.new()
	parts.add_theme_constant_override(&"separation", 9)
	_place(parts, _ammo_group, "Parts", Vector2.ZERO, Rect2(0, 38, 230, 36))
	for title in PART_GLYPHS:
		var meter := RingMeter.new()
		meter.custom_minimum_size = Vector2(36, 36)
		meter.title = title
		parts.add_child(meter)
		_track_pointer(meter)
		_part_meters.append(meter)
	_ammo_message = _label(_ammo_group, "EmptyMessage", Vector2.ZERO, Rect2(0, 77, 270, 24), 14, GOLD)
	_ammo_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ammo_message.text = "弹药用尽！"
	_ammo_message.hide()


func _build_battle_readouts() -> void:
	_lamp = LanternArt.new()
	_lamp.icon_left_pad = 12.0
	_lamp.plaque_body = false
	_place(_lamp, self, "Lamp", Vector2(0.5, 0), Rect2(-123, -30, 540, 168))
	_lamp_value = _label(_lamp, "Value", Vector2.ZERO, Rect2(32, 68, 200, 32), 24, GOLD)
	_lamp_value.add_theme_color_override("font_outline_color", Color("#0c1821"))
	_lamp_value.add_theme_constant_override("outline_size", 5)
	_track_pointer(_lamp_value)
	_lamp_tier_label = _label(_lamp, "Tier", Vector2.ZERO, Rect2(24, 66, 130, 18), 11, GOLD)
	_lamp_tier_label.add_theme_color_override("font_outline_color", Color("#0c1821"))
	_lamp_tier_label.add_theme_constant_override("outline_size", 3)
	_lamp_tier_label.hide()

	_kills = _label(self, "Kills", Vector2(0.5, 0), Rect2(-74, 82, 148, 25), 15, GOLD)
	_kills.add_theme_stylebox_override(&"normal", _panel(Color("#0f1d27dc"), Color(BRASS, 0.45), 11, 1))

	var right_frame := HeaderPlaque.new()
	_place(right_frame, self, "RightReadout", Vector2(1, 0), Rect2(-254, 14, 236, 78))
	_level = _label(self, "Level", Vector2(1, 0), Rect2(-246, 18, 218, 34), 24, GOLD)
	_level.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_enemy_count = _label(self, "EnemyCount", Vector2(1, 0), Rect2(-246, 56, 218, 28), 16, INK)
	_enemy_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_fort = Control.new()
	_place(_fort, self, "FortHealth", Vector2(0, 0.5), Rect2(4, -108, 34, 216))
	_track_pointer(_fort)
	_fort_backdrop = FortGaugeBackdrop.new()
	_place(_fort_backdrop, _fort, "Backdrop", Vector2.ZERO, Rect2(0, 0, 34, 216))
	_fort_level = _label(_fort, "Level", Vector2.ZERO, Rect2(0, 2, 34, 28), 17, GOLD)
	_fort_bar = _bar(_fort, "Bar", Rect2(13, 34, 8, 172), Color("#78dfa3"))
	_fort_fill = _fort_bar.get_theme_stylebox(&"fill") as StyleBoxFlat

	var morale := get_node("Morale") as Control
	var backing_rect := Rect2(-8, -3, 72, MORALE_BACKING_HEIGHT)
	var bar_local := Rect2(24, 56, 12, 154)
	var bar_in_morale := Rect2(backing_rect.position + bar_local.position, bar_local.size)
	_morale_backdrop = MoraleBackdrop.new()
	_morale_backdrop.bar_rect = bar_local
	_place(_morale_backdrop, morale, "Backing", Vector2.ZERO, backing_rect)
	_label(morale, "Title", Vector2.ZERO, Rect2(-8, 1, 72, 22), 15, GOLD).text = "气焰"
	_morale_percent = _label(morale, "Percent", Vector2.ZERO, Rect2(-8, 23, 72, 23), 16)
	_morale_bar = _bar(morale, "Bar", bar_in_morale, MORALE_MID)
	_morale_fill = _morale_bar.get_theme_stylebox(&"fill") as StyleBoxFlat
	_morale_overlay = MoraleGaugeOverlay.new()
	_morale_overlay.bar_rect = bar_local
	_place(_morale_overlay, morale, "GaugeOverlay", Vector2.ZERO, backing_rect)
	_morale_lock_tag = _label(morale, "LockTag", Vector2.ZERO, Rect2(10, 215, 48, 20), 11, MORALE_LOCK)
	_morale_lock_tag.hide()
	_morale_flag = MoralePennant.new()
	_place(_morale_flag, morale, "Flag", Vector2.ZERO, Rect2(bar_in_morale.end.x + 2.0, bar_in_morale.position.y - 4.0, 28, 18))


func _build_weapons() -> void:
	_place(_ring, self, "ReloadRing", Vector2(0, 1), Rect2(124, -128, 112, 112))
	_track_pointer(_ring)
	_ring.ammo_pressed.connect(_select_ammo)

	_mode_group = Control.new()
	_place(_mode_group, self, "Mode", Vector2(0, 1), Rect2(247, -88, 124, 34))
	for index in range(2):
		var base := Panel.new()
		base.add_theme_stylebox_override(&"panel", _panel(PANEL, EDGE.darkened(0.25), 7))
		_place(base, _mode_group, "Frame%d" % (index + 1), Vector2.ZERO, Rect2(index * 62, 0, 58, 34))
	_mode_glow = Panel.new()
	_mode_glow.add_theme_stylebox_override(&"panel", _panel(Color("#63502f"), GOLD, 7, 2, 4))
	_place(_mode_glow, _mode_group, "Selection", Vector2.ZERO, Rect2(62, 0, 58, 34))
	for index in range(2):
		var mode := int(index == 0)
		var button := _button("Salvo" if mode == 1 else "Single")
		button.text = "齐射" if mode == 1 else "单射"
		button.tooltip_text = "%s · Q" % button.text
		for state in [&"normal", &"hover", &"pressed", &"focus"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		button.add_theme_color_override(&"font_hover_color", GOLD)
		button.add_theme_color_override(&"font_pressed_color", GOLD)
		button.pressed.connect(_set_fire_mode.bind(mode))
		_place(button, _mode_group, button.name, Vector2.ZERO, Rect2(index * 62, 0, 58, 34))
		_track_pointer(button)
		_modes.append(button)

	_hint = _label(self, "Hint", Vector2(0.5, 1.0), Rect2(-280, -36, 560, 26), 15)
	_hint.text = "鼠标瞄准 · 左键开火 · 1/2/3 换弹 · Q 切换齐射 · A/D 航行 · W/S 换道"
	_hint.modulate.a = 0.68
	_track_pointer(_hint)
	_hint.mouse_entered.connect(func(): _hint.modulate.a = 1.0)
	_hint.mouse_exited.connect(func(): _hint.modulate.a = 0.68)


func _build_pause() -> void:
	_pause = _button("Pause")
	_place(_pause, self, "Pause", Vector2.ZERO, Rect2(17, 17, 34, 32))
	_track_pointer(_pause)
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause.tooltip_text = "暂停"
	_pause.pressed.connect(_toggle_pause)
	_pause_bars = Control.new()
	_place(_pause_bars, _pause, "Bars", Vector2(0.5, 0.5), Rect2(-5, -7, 10, 14))
	for x in [0.0, 6.0]:
		var bar := ColorRect.new()
		bar.color = INK
		_place(bar, _pause_bars, "Bar", Vector2.ZERO, Rect2(x, 0, 4, 14))
	_render_pause_icon(true)

	var overlay := CanvasLayer.new()
	overlay.name = "Grayscale"
	overlay.layer = 30
	add_child(overlay)
	_screen = ColorRect.new()
	_screen.name = "Screen"
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = GRAYSCALE
	_screen.material = material
	overlay.add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.hide()
	_pause_menu = BattlePauseMenu.new()
	_pause_menu.name = "PauseMenu"
	_pause_menu.toggle_pause = _toggle_pause
	overlay.add_child(_pause_menu)


func _render_pause_icon(show_bars: bool) -> void:
	_pause_bars.visible = show_bars
	_pause.text = "" if show_bars else "▶"
	_pause.add_theme_font_size_override(&"font_size", 19)
	_pause.tooltip_text = "暂停" if show_bars else "继续"


func _toggle_pause() -> bool:
	if _ended or (get_tree().paused and not _owns_pause):
		return false
	_owns_pause = not _owns_pause
	_screen.visible = _owns_pause
	_render_pause_icon(not _owns_pause)
	get_tree().paused = _owns_pause
	_pause_menu.set_open(_owns_pause)
	GameAudio.play(&"ui_pause_toggle", 0 if _owns_pause else 1)
	return true


func _select_ammo(index: int) -> void:
	if _weapon.ammo[index] <= 0 and not _ended:
		_show_empty_ammo(index)
	elif not _ended and not _boarding and not _player.controls_locked:
		_weapon.select_ammo(index)
	_refresh_weapon()


func _set_fire_mode(mode: int) -> void:
	if not _ended and not _boarding and not _player.controls_locked and _weapon.fire_mode != mode:
		_weapon.toggle_fire_mode()


func _on_part_changed(part: ShipParts.Part, hp: float, condition: ShipParts.Condition) -> void:
	var meter := _part_meters[LEFT_PARTS.find(part)]
	meter.ratio = clampf(hp / maxf(_player.combat.parts.max_hp(part), 0.001), 0.0, 1.0)
	meter.tint = PART_COLORS[condition]
	meter.tooltip_text = "%s  %d%%" % [ShipParts.PART_NAMES[part], roundi(meter.ratio * 100.0)]
	meter.queue_redraw()


func _refresh_weapon() -> void:
	for index in range(_capsules.size()):
		var button := _capsules[index]
		var count := maxi(0, _weapon.ammo[index])
		if count == 0 and _last_ammo[index] > 0:
			_ring.flash_empty(index)
		_last_ammo[index] = count
		var selected := index == _weapon.ammo_selected
		button.text = "%s  %d" % [AMMO_NAMES[index], count]
		button.set_pressed_no_signal(selected)
		var fill := Color("#233039") if count == 0 else Color("#385a6e")
		var border := Color("#ffe4a6") if selected else EDGE.darkened(0.22)
		if count == 0:
			border = Color("#a6a197") if selected else Color("#66737d")
		var style := _panel(fill, border, 15, 2 if selected else 1, 5 if selected else 0)
		button.add_theme_stylebox_override(&"normal", style)
		button.add_theme_stylebox_override(&"pressed", style)
		button.add_theme_stylebox_override(&"hover", _panel(fill.lightened(0.12), border, 15, 2 if selected else 1))
		button.add_theme_stylebox_override(&"hover_pressed", style)
		for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
			button.add_theme_color_override(state, MUTED if count == 0 else (GOLD if selected else INK))
	_ring.queue_redraw()

	var new_mode := _weapon.fire_mode
	if new_mode == _displayed_mode:
		return
	if _mode_tween != null:
		_mode_tween.kill()
	for index in range(_modes.size()):
		_modes[index].add_theme_color_override(&"font_color", GOLD if index == 1 - new_mode else INK)
	var x := float(1 - new_mode) * 62.0
	if _displayed_mode == -1:
		_mode_glow.position.x = x
	else:
		_mode_tween = create_tween().set_ignore_time_scale(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_mode_tween.tween_property(_mode_glow, "position:x", x, 0.17)
	_displayed_mode = new_mode


func _show_empty_ammo(index: int) -> void:
	if _empty_tween != null:
		_empty_tween.kill()
		for capsule in _capsules:
			capsule.modulate = Color.WHITE
	_empty_click.play()
	GameAudio.note_external(&"player_ammo_empty")
	_ammo_message.show()
	_ring.flash_empty(index)
	_empty_tween = create_tween().set_ignore_time_scale(true)
	for flash in range(2):
		_empty_tween.tween_property(_capsules[index], "modulate", Color(1.7, 0.64, 0.52), 0.08)
		_empty_tween.tween_property(_capsules[index], "modulate", Color.WHITE, 0.1)
	_empty_tween.tween_interval(0.85)
	_empty_tween.tween_callback(_ammo_message.hide)


func _shift_boarding_controls(amount: float) -> void:
	_boarding_shift = amount
	_offset_y(_ammo_group, 17.0 - 12.0 * amount)
	_offset_y(_ring, -128.0 - 105.0 * amount)
	_offset_y(_mode_group, -88.0 - 105.0 * amount)


func _offset_y(item: Control, top: float) -> void:
	var height := item.size.y
	item.offset_top = top
	item.offset_bottom = top + height


func _button(id: String) -> Button:
	var button := Button.new()
	button.name = id
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override(&"font_size", 15)
	button.add_theme_color_override(&"font_color", INK)
	button.add_theme_stylebox_override(&"normal", _panel(PANEL, EDGE, 7))
	button.add_theme_stylebox_override(&"hover", _panel(PANEL.lightened(0.12), GOLD, 7))
	button.add_theme_stylebox_override(&"pressed", _panel(PANEL, GOLD, 7, 2))
	return button


func _label(
	parent: Node, id: String, anchor: Vector2, bounds: Rect2,
	font_size: int, color := INK
) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color("#0c1b25"))
	label.add_theme_constant_override(&"outline_size", 4)
	_place(label, parent, id, anchor, bounds)
	return label


func _bar(parent: Node, id: String, bounds: Rect2, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.fill_mode = ProgressBar.FILL_BOTTOM_TO_TOP
	bar.add_theme_stylebox_override(&"background", _panel(Color("#142330ef"), Color("#334d5e"), 2))
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(2)
	bar.add_theme_stylebox_override(&"fill", fill)
	_place(bar, parent, id, Vector2.ZERO, bounds)
	return bar


func _panel(fill: Color, border: Color, radius: int, width := 1, glow := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(border, 0.48)
	style.shadow_size = glow
	return style


func _place(control: Control, parent: Node, id: String, anchor: Vector2, bounds: Rect2) -> void:
	control.name = id
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(control)
	control.anchor_left = anchor.x
	control.anchor_right = anchor.x
	control.anchor_top = anchor.y
	control.anchor_bottom = anchor.y
	control.offset_left = bounds.position.x
	control.offset_top = bounds.position.y
	control.offset_right = bounds.end.x
	control.offset_bottom = bounds.end.y


func _track_pointer(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_STOP
