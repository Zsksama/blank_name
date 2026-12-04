class_name TutorialOverlay
extends Control
## 动态新手教程：使用实机美术素材绘制动态演示场景与自由标注，不进入真实战斗。
## 支持作为选难度界面弹窗（带跳过与尾页「开始游戏」）及图鉴内嵌页双入口。

signal close_requested
signal start_requested

const SKY_DAY := preload("res://Assets/Art/Environment/sky_day.png")
const FORT_ART := preload("res://Assets/Art/Environment/fort_coastal_intact.png")
const PLAYER_SAILS := preload("res://Assets/Art/Characters/player_ship_sails.png")
const ENEMY_FAST_ART := preload("res://Assets/Art/Characters/Enemy/kuaichuan.png")
const ENEMY_NORMAL_ART := preload("res://Assets/Art/Characters/Enemy/putongchuan.png")
const AmmoArt := preload("res://Scripts/ui/ammo_art.gd")
const LanternArt := preload("res://Scripts/ui/lantern_art.gd")

const PAGE_TITLES := [
	"一 · 基础操作",
	"二 · 游戏目标",
	"三 · 部位损伤",
	"四 · 弹道与火器",
]
const PAGE_SUBTITLES := [
	"行船走位、瞄准开火与切弹齐射",
	"保卫石堡灯火，击退来犯敌船",
	"我方五部三态与敌船部位要害",
	"按年景巧用高抛弹道与望楼锁定",
]

const BG_INK := Color("#0d1a24f4")
const BRASS := Color("#c6a265")
const GOLD := Color("#ffe7ac")
const IVORY := Color("#f1f5e8")
const MUTED := Color("#a5b4bc")
const SEAL := Color("#b8392c")
const GOOD := Color("#7be1a7")
const WARN := Color("#ffd070")
const CRIT := Color("#ff7675")


class TutorialCanvas extends Control:
	var page_index := 0
	var _clock := 0.0
	var _fort_tex: AtlasTexture
	var _player_frames: Array[AtlasTexture] = []
	var _enemy_fast_tex: AtlasTexture
	var _enemy_normal_tex: AtlasTexture

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fort_tex = AtlasTexture.new()
		_fort_tex.atlas = FORT_ART
		_fort_tex.region = Rect2(0, 0, 224, 720)
		_fort_tex.filter_clip = true
		for col in range(3):
			var f := AtlasTexture.new()
			f.atlas = PLAYER_SAILS
			f.region = Rect2(col * 64, 0, 64, 64)
			f.filter_clip = true
			_player_frames.append(f)
		_enemy_fast_tex = _first_enemy_frame(ENEMY_FAST_ART)
		_enemy_normal_tex = _first_enemy_frame(ENEMY_NORMAL_ART)

	static func _first_enemy_frame(sheet: Texture2D) -> AtlasTexture:
		var tex := AtlasTexture.new()
		tex.atlas = sheet
		var fw := float(sheet.get_width()) / 3.0 if sheet.get_width() >= 192 else float(sheet.get_width())
		var fh := minf(float(sheet.get_height()), fw)
		tex.region = Rect2(0.0, 0.0, fw, fh)
		tex.filter_clip = true
		return tex

	func reset_clock() -> void:
		_clock = 0.0
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_clock = fposmod(_clock + delta, 120.0)
		queue_redraw()

	func _draw() -> void:
		var v := size
		if v.x <= 8.0 or v.y <= 8.0:
			return
		_draw_sea_backdrop(v)
		match page_index:
			0: _draw_page_controls(v)
			1: _draw_page_objective(v)
			2: _draw_page_parts(v)
			_: _draw_page_ballistics(v)
		# Brass hairline frame around animated scene
		draw_rect(Rect2(Vector2.ONE, v - Vector2(2, 2)), Color(BRASS, 0.55), false, 1.8, true)

	func _draw_sea_backdrop(v: Vector2) -> void:
		var horizon := v.y * 0.30
		draw_texture_rect(SKY_DAY, Rect2(0.0, 0.0, v.x, horizon + 12.0), false, Color(0.56, 0.67, 0.76, 1.0))
		draw_rect(Rect2(0.0, horizon, v.x, v.y - horizon), Color(0.08, 0.17, 0.24, 1.0))
		for b in range(4):
			var frac := float(b) / 4.0
			var y0 := lerpf(horizon + 6.0, v.y * 0.88, frac)
			var pts := PackedVector2Array()
			for i in range(29):
				var x := v.x * float(i) / 28.0
				var y := y0 + sin(x * 0.018 - _clock * (1.1 + b * 0.28) + b * 1.3) * (2.2 + frac * 3.0)
				pts.append(Vector2(x, y))
			var poly := pts.duplicate()
			poly.append(Vector2(v.x, v.y))
			poly.append(Vector2(0.0, v.y))
			var shade := lerpf(0.16, 0.07, frac)
			draw_colored_polygon(poly, Color(shade * 0.82, shade * 1.35, shade * 1.68, 0.94))
			draw_polyline(pts, Color(0.76, 0.86, 0.88, 0.18), 1.2, true)

	# ==================== Page 1 · 基础操作 ====================
	func _draw_page_controls(v: Vector2) -> void:
		var lane_ys := [v.y * 0.46, v.y * 0.63, v.y * 0.80]
		for ly in lane_ys:
			draw_dashed_line(Vector2(v.x * 0.06, ly), Vector2(v.x * 0.94, ly), Color(0.84, 0.92, 0.94, 0.22), 1.4, 10.0)

		# Animated Hu-chuan weaving and switching lanes
		var phase := fposmod(_clock * 0.42, 1.0)
		var lane_blend := 0.5 - 0.5 * cos(clampf((phase - 0.35) / 0.25, 0.0, 1.0) * PI)
		if phase > 0.72:
			lane_blend = 0.5 + 0.5 * cos(clampf((phase - 0.72) / 0.24, 0.0, 1.0) * PI)
		var ship_x := v.x * 0.27 + sin(_clock * 1.1) * 34.0
		var ship_y := lerpf(lane_ys[1], lane_ys[0], lane_blend) + sin(_clock * 2.6) * 2.5
		var ship_pos := Vector2(ship_x, ship_y)
		draw_texture_rect(_player_frames[0], Rect2(ship_pos - Vector2(48, 52), Vector2(96, 96)), false)

		# Target reticle & animated parabolic trajectory firing 3 ammo types
		var ammo_cycle := int(floor(_clock / 2.2)) % 3
		var shot_t := fposmod(_clock, 2.2) / 1.35
		var muzzle := ship_pos + Vector2(30, -8)
		var target := Vector2(v.x * 0.74, ship_y - 4.0)
		var apex_h := 72.0 if ammo_cycle == 0 else (38.0 if ammo_cycle == 1 else 96.0)
		var ammo_cols := [GOLD, Color("#8ee3ff"), Color("#ff9268")]
		var col: Color = ammo_cols[ammo_cycle]

		# Dotted preview arc
		for s in range(18):
			var u := float(s) / 17.0
			var p := _arc_point(muzzle, target, apex_h, u)
			draw_circle(p, 2.2, Color(col, 0.32 + 0.38 * u), true, -1.0, true)
		# Pulsing landing reticle
		var r_pulse := 1.0 + 0.14 * sin(_clock * 5.0)
		draw_arc(target, 14.0 * r_pulse, 0.0, TAU, 28, col, 2.0, true)
		draw_line(target + Vector2(-20, 0), target + Vector2(-7, 0), col, 1.6, true)
		draw_line(target + Vector2(7, 0), target + Vector2(20, 0), col, 1.6, true)
		draw_line(target + Vector2(0, -20), target + Vector2(0, -7), col, 1.6, true)
		draw_line(target + Vector2(0, 7), target + Vector2(0, 20), col, 1.6, true)

		# Flying projectile (and salvo twin on every 2nd cycle)
		if shot_t <= 1.0:
			var shell_p := _arc_point(muzzle, target, apex_h, shot_t)
			draw_circle(shell_p, 6.0, Color(col, 0.35), true, -1.0, true)
			draw_circle(shell_p, 3.8, Color.WHITE, true, -1.0, true)
			if int(floor(_clock / 2.2)) % 2 == 1:
				var shell_p2 := _arc_point(muzzle + Vector2(-8, -4), target + Vector2(-14, 0), apex_h * 1.08, shot_t)
				draw_circle(shell_p2, 3.4, col, true, -1.0, true)
		elif shot_t < 1.25:
			var blast := (shot_t - 1.0) / 0.25
			draw_arc(target, lerpf(6.0, 28.0 if ammo_cycle == 2 else 16.0, blast), 0.0, TAU, 28,
				Color(col, 1.0 - blast), 2.4, true)

		# Keycap cluster for WASD
		_draw_callout(Vector2(v.x * 0.05, v.y * 0.11), "W / S 上下换道　A / D 左右航行",
			ship_pos + Vector2(-10, -26), GOLD)

		# Aim & fire callout
		_draw_callout(Vector2(v.x * 0.56, v.y * 0.11), "鼠标瞄准 · 左键开火（预瞄弧线落点）",
			target + Vector2(0, -18), col)

		# Bottom-left mini ammo switcher strip
		var ammo_bar := Rect2(v.x * 0.05, v.y * 0.84, v.x * 0.54, 42.0)
		draw_rect(ammo_bar, Color("#0c1821e6"), true)
		draw_rect(ammo_bar, Color(BRASS, 0.72), false, 1.4, true)
		var labels := [["1 实心", AmmoArt.SOLID], ["2 绳链", AmmoArt.ANTI_SAIL], ["3 爆炸", AmmoArt.EXPLOSIVE]]
		var cell_w := (ammo_bar.size.x - 110.0) / 3.0
		for i in range(3):
			var cx := ammo_bar.position.x + 8.0 + float(i) * cell_w
			var box := Rect2(cx, ammo_bar.position.y + 5.0, cell_w - 6.0, 32.0)
			var active := i == ammo_cycle
			draw_rect(box, Color("#6b4f2a") if active else Color("#1c3240"), true)
			draw_rect(box, GOLD if active else Color(BRASS, 0.45), false, 1.6 if active else 1.0, true)
			draw_texture_rect(labels[i][1], Rect2(box.position.x + 5.0, box.position.y + 4.0, 24.0, 24.0), false)
			_text(Vector2(box.position.x + 32.0, box.position.y + 22.0), labels[i][0], 13, GOLD if active else IVORY)
		var q_box := Rect2(ammo_bar.end.x - 102.0, ammo_bar.position.y + 5.0, 94.0, 32.0)
		var salvo := int(floor(_clock / 2.2)) % 2 == 1
		draw_rect(q_box, Color("#574124") if salvo else Color("#182c38"), true)
		draw_rect(q_box, GOLD if salvo else Color(BRASS, 0.55), false, 1.4, true)
		_text_center(q_box, "Q · %s" % ("齐射" if salvo else "单射"), 13, GOLD if salvo else IVORY)

		_draw_footer_note(v, "细则详见图鉴 · 战斗与弹药")

	# ==================== Page 2 · 游戏目标 ====================
	func _draw_page_objective(v: Vector2) -> void:
		# Left bastion + Fort HP bar
		var fh := v.y * 0.90
		var fw := fh * (224.0 / 720.0)
		draw_texture_rect(_fort_tex, Rect2(14.0, v.y - fh, fw, fh), false)
		var hp_box := Rect2(18.0, v.y * 0.28, 16.0, v.y * 0.46)
		draw_rect(hp_box, Color("#0b151de8"), true)
		draw_rect(hp_box, BRASS, false, 1.3, true)
		var fort_ratio := 0.72 + 0.10 * sin(_clock * 1.4)
		var fill_h := (hp_box.size.y - 4.0) * fort_ratio
		draw_rect(Rect2(hp_box.position.x + 2.0, hp_box.end.y - 2.0 - fill_h, hp_box.size.x - 4.0, fill_h), GOOD, true)

		# Top-center Lantern plaque
		var lamp_box := Rect2(v.x * 0.50 - 78.0, 12.0, 156.0, 42.0)
		draw_rect(lamp_box, Color("#0f1c26ee"), true)
		draw_rect(lamp_box, GOLD, false, 1.4, true)
		draw_texture_rect(LanternArt.frame("bright"), Rect2(lamp_box.position.x + 10.0, lamp_box.position.y + 9.0, 56.0, 21.0), false)
		_text(Vector2(lamp_box.position.x + 74.0, lamp_box.position.y + 27.0), "灯火 75", 16, GOLD)

		# Top-right Enemy counter plaque
		var cnt_box := Rect2(v.x - 166.0, 12.0, 150.0, 42.0)
		draw_rect(cnt_box, Color("#0e1c26e8"), true)
		draw_rect(cnt_box, Color(BRASS, 0.75), false, 1.3, true)
		_text_center(cnt_box, "敌人 4 / 12", 15, IVORY)

		# Far-right Morale bar with 10% retreat line
		var morale_box := Rect2(v.x - 54.0, v.y * 0.25, 38.0, v.y * 0.56)
		draw_rect(morale_box, Color("#0d1a24ee"), true)
		draw_rect(morale_box, Color(BRASS, 0.72), false, 1.3, true)
		var m_track := Rect2(morale_box.position.x + 13.0, morale_box.position.y + 26.0, 12.0, morale_box.size.y - 36.0)
		draw_rect(m_track, Color("#15242f"), true)
		var m_cycle := fposmod(_clock * 0.22, 1.0)
		var m_ratio := lerpf(0.75, 0.06, clampf(m_cycle / 0.72, 0.0, 1.0))
		var mf_h := m_track.size.y * m_ratio
		var m_col := CRIT if m_ratio < 0.10 else WARN
		draw_rect(Rect2(m_track.position.x, m_track.end.y - mf_h, m_track.size.x, mf_h), m_col, true)
		var retreat_y := m_track.end.y - m_track.size.y * 0.12
		draw_line(Vector2(m_track.position.x - 6.0, retreat_y), Vector2(m_track.end.x + 6.0, retreat_y), CRIT, 2.0, true)
		_text_center(Rect2(morale_box.position.x, morale_box.position.y + 4.0, morale_box.size.x, 18.0), "气焰", 12, GOLD)

		# Player ship & enemy ship with Watchtower lock on enemy HULL
		var p_pos := Vector2(v.x * 0.27, v.y * 0.68 + sin(_clock * 2.1) * 2.5)
		draw_texture_rect(_player_frames[0], Rect2(p_pos - Vector2(44, 48), Vector2(88, 88)), false)
		var e_pos := Vector2(v.x * 0.62 + sin(_clock * 1.2) * 16.0, v.y * 0.64 + sin(_clock * 2.3 + 1.0) * 2.5)
		draw_texture_rect(_enemy_fast_tex, Rect2(e_pos - Vector2(42, 42), Vector2(84, 84)), false)

		# Watchtower lock beam + pulsing reticle on fast ship hull
		var tower_eye := Vector2(14.0 + fw * 0.18, v.y - fh + fh * 0.08)
		var lock_pt := e_pos + Vector2(0.0, 8.0)
		draw_dashed_line(tower_eye, lock_pt, Color(GOLD, 0.45), 1.5, 8.0)
		var l_phase := fposmod(_clock * 3.5, TAU)
		var l_col := Color(1.0, 0.84, 0.23).lerp(Color(1.0, 0.27, 0.16), 0.5 - 0.5 * cos(l_phase))
		var lr := 18.0 * (1.0 + 0.14 * sin(l_phase))
		draw_arc(lock_pt, lr * 0.44, 0.0, TAU, 24, l_col, 2.0, true)
		for corner in range(4):
			var a := corner * PI * 0.5 + l_phase * 0.3
			draw_line(lock_pt + Vector2(lr * 0.55, -lr).rotated(a), lock_pt + Vector2(lr, -lr).rotated(a), l_col, 2.2, true)
			draw_line(lock_pt + Vector2(lr, -lr).rotated(a), lock_pt + Vector2(lr, -lr * 0.55).rotated(a), l_col, 2.2, true)

		# Numbered callout rings + concise labels
		_draw_numbered_callout(1, Vector2(v.x * 0.14, v.y * 0.30), "保卫石堡：耐久归零即败", hp_box.get_center(), GOOD)
		_draw_numbered_callout(2, Vector2(v.x * 0.35, v.y * 0.19), "守护灯火：影响休整补给与结局", lamp_box.get_center() + Vector2(0, 18), GOLD)
		_draw_numbered_callout(3, Vector2(v.x * 0.59, v.y * 0.19), "全歼来敌，或压崩右侧气焰", cnt_box.get_center() + Vector2(-10, 18), IVORY)
		_draw_numbered_callout(4, Vector2(v.x * 0.60, v.y * 0.80), "气焰跌破 10% 敌阵全线溃退", Vector2(m_track.position.x, retreat_y), CRIT)
		_draw_numbered_callout(5, Vector2(v.x * 0.36, v.y * 0.44), "望楼锁定：整船受击加伤，快船直锁舰体", lock_pt + Vector2(-10, -10), l_col)

		_draw_footer_note(v, "细则详见图鉴 · 城防与气焰")

	# ==================== Page 3 · 部位损伤 ====================
	func _draw_page_parts(v: Vector2) -> void:
		# Divider separating Left (Player Parts) and Right (Enemy Parts)
		draw_line(Vector2(v.x * 0.49, 16.0), Vector2(v.x * 0.49, v.y - 36.0), Color(BRASS, 0.35), 1.4, true)

		# LEFT: Player 3-state cycling ship + 5 colored rings
		var state_idx := int(floor(_clock / 1.8)) % 3
		var state_names := ["完好（>75%）", "破损（≤75%）", "破坏（≤10%）"]
		var state_cols := [GOOD, WARN, CRIT]
		var ratios := [1.0, 0.52, 0.08]
		var p_center := Vector2(v.x * 0.24, v.y * 0.54 + sin(_clock * 2.2) * 2.5)
		draw_texture_rect(_player_frames[state_idx], Rect2(p_center - Vector2(54, 58), Vector2(108, 108)), false)

		# 5 rings across top-left
		var glyphs := ["撞", "炮", "舰", "帆", "舵"]
		var hints := ["撞伤减", "慢/哑火", "归零沉", "航速降", "慢/锁道"]
		var st_col: Color = state_cols[state_idx]
		for i in range(5):
			var cx := v.x * (0.075 + float(i) * 0.082)
			var cy := v.y * 0.24
			draw_circle(Vector2(cx, cy), 19.0, Color("#0c1822f0"), true, -1.0, true)
			draw_arc(Vector2(cx, cy), 17.0, -PI * 0.5, TAU - PI * 0.5, 32, st_col.darkened(0.65), 3.0, true)
			draw_arc(Vector2(cx, cy), 17.0, -PI * 0.5, TAU * ratios[state_idx] - PI * 0.5, 32, st_col, 3.0, true)
			_text_center(Rect2(cx - 16, cy - 10, 32, 20), glyphs[i], 14, st_col.lightened(0.3))
			_text_center(Rect2(cx - 30, cy + 20, 60, 16), hints[i], 11, IVORY)

		_draw_pill(Vector2(v.x * 0.05, 14.0), "我方五部 · 当前：%s" % state_names[state_idx], st_col)
		_draw_pill(Vector2(v.x * 0.05, v.y * 0.77), "受损可升级「军中工匠」战中自动回血，或回港修补", GOOD)

		# RIGHT: Enemy ship + chain-shot piercing sail to hit hull behind
		_draw_pill(Vector2(v.x * 0.53, 14.0), "敌船要害 · 舰体归零才沉船", GOLD)
		var e_pos := Vector2(v.x * 0.75, v.y * 0.54 + sin(_clock * 2.0 + 0.8) * 2.5)
		draw_texture_rect(_enemy_normal_tex, Rect2(e_pos - Vector2(54, 54), Vector2(108, 108)), false)

		# Highlight boxes on enemy Sail (pierceable) and Hull (sink target)
		var sail_box := Rect2(e_pos.x - 24, e_pos.y - 44, 48, 34)
		var hull_box := Rect2(e_pos.x - 42, e_pos.y + 2, 84, 28)
		draw_rect(sail_box, Color("#8ee3ff", 0.16), true)
		draw_rect(sail_box, Color("#8ee3ff", 0.82), false, 1.6, true)
		draw_rect(hull_box, Color(CRIT, 0.16), true)
		draw_rect(hull_box, Color(CRIT, 0.85), false, 1.8, true)

		# Animated chain shot passing straight through sail into hull
		var u := fposmod(_clock * 0.65, 1.0)
		var s_from := Vector2(v.x * 0.53, e_pos.y - 38)
		var s_to := Vector2(e_pos.x + 16, e_pos.y + 14)
		draw_dashed_line(s_from, s_to, Color("#8ee3ff", 0.45), 1.6, 7.0)
		var sp := s_from.lerp(s_to, u)
		draw_circle(sp, 4.5, Color("#8ee3ff"), true, -1.0, true)

		_draw_callout(Vector2(v.x * 0.53, v.y * 0.22), "帆不挡弹：绳链弹撕帆减速并继续穿行", sail_box.get_center(), Color("#8ee3ff"))
		_draw_callout(Vector2(v.x * 0.53, v.y * 0.76), "舰体归零才沉没；打哑火器可交给堡炮磨血", hull_box.get_center(), CRIT)

		_draw_footer_note(v, "细则详见图鉴 · 部位损伤与敌船血量")

	# ==================== Page 4 · 弹道与火器 ====================
	func _draw_page_ballistics(v: Vector2) -> void:
		var mid_y := v.y * 0.49
		draw_line(Vector2(16.0, mid_y), Vector2(v.x - 16.0, mid_y), Color(BRASS, 0.35), 1.4, true)

		# TOP ROW: 晏年 / 常年 — bow cannon does NOT block
		_draw_pill(Vector2(20.0, 14.0), "晏年 / 常年 · 火器不挡弹", GOOD)
		var e_top := Vector2(v.x * 0.72, v.y * 0.31)
		draw_texture_rect(_enemy_normal_tex, Rect2(e_top - Vector2(44, 44), Vector2(88, 88)), false)
		var can_top := Rect2(e_top.x - 38, e_top.y - 8, 22, 20)
		draw_rect(can_top, Color(GOOD, 0.22), true)
		draw_rect(can_top, GOOD, false, 1.6, true)
		var t1 := fposmod(_clock * 0.62, 1.0)
		var p_a := Vector2(v.x * 0.22, e_top.y - 2.0)
		var p_b := Vector2(e_top.x + 12.0, e_top.y + 6.0)
		draw_dashed_line(p_a, p_b, Color(GOOD, 0.55), 1.8, 8.0)
		draw_circle(p_a.lerp(p_b, t1), 4.5, GOOD, true, -1.0, true)
		_draw_callout(Vector2(v.x * 0.22, v.y * 0.14), "平射打中火器后直接穿透，继续击伤后方舰体", can_top.get_center(), GOOD)

		# BOTTOM ROW: 警年 / 炼狱 — bow cannon blocks flat shots, high arc clears it!
		_draw_pill(Vector2(20.0, mid_y + 12.0), "警年 / 炼狱 · 未毁火器会挡弹", CRIT)
		var e_bot := Vector2(v.x * 0.72, v.y * 0.76)
		draw_texture_rect(_enemy_normal_tex, Rect2(e_bot - Vector2(44, 44), Vector2(88, 88)), false)
		var can_bot := Rect2(e_bot.x - 38, e_bot.y - 8, 22, 20)
		draw_rect(can_bot, Color(CRIT, 0.28), true)
		draw_rect(can_bot, CRIT, false, 2.0, true)

		# Flat shot blocked at bow cannon
		var flat_from := Vector2(v.x * 0.22, e_bot.y + 4.0)
		var flat_hit := Vector2(can_bot.position.x, can_bot.get_center().y)
		draw_dashed_line(flat_from, flat_hit, Color(CRIT, 0.55), 1.6, 6.0)
		var tf := fposmod(_clock * 0.62, 1.0)
		if tf < 0.7:
			draw_circle(flat_from.lerp(flat_hit, tf / 0.7), 4.0, CRIT, true, -1.0, true)
		else:
			var ex := (tf - 0.7) / 0.3
			draw_line(flat_hit + Vector2(-7, -7), flat_hit + Vector2(7, 7), Color(CRIT, 1.0 - ex), 2.5, true)
			draw_line(flat_hit + Vector2(-7, 7), flat_hit + Vector2(7, -7), Color(CRIT, 1.0 - ex), 2.5, true)

		# High arc vaulting over bow cannon onto hull!
		var arc_to := Vector2(e_bot.x + 14.0, e_bot.y + 4.0)
		for s in range(20):
			var u := float(s) / 19.0
			draw_circle(_arc_point(flat_from, arc_to, 86.0, u), 2.2, Color(GOLD, 0.30 + 0.55 * u), true, -1.0, true)
		var shell_hi := _arc_point(flat_from, arc_to, 86.0, tf)
		draw_circle(shell_hi, 4.8, GOLD, true, -1.0, true)

		_draw_callout(Vector2(v.x * 0.22, mid_y + 24.0), "解法① 拉高抛物线越过船头火器直击舰体", _arc_point(flat_from, arc_to, 86.0, 0.55), GOLD)
		_draw_callout(Vector2(v.x * 0.22, v.y * 0.83), "解法② 先拆火器再贯通，或切绳链弹扫火器", flat_hit, CRIT)

		_draw_footer_note(v, "细则详见图鉴 · 常见问答与年景说明")

	static func _arc_point(from: Vector2, to: Vector2, height: float, t: float) -> Vector2:
		var p := from.lerp(to, t)
		p.y -= 4.0 * height * t * (1.0 - t)
		return p

	func _draw_pill(pos: Vector2, text: String, accent: Color) -> void:
		var font := ThemeDB.fallback_font
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var box := Rect2(pos, Vector2(tw + 20.0, 26.0))
		draw_rect(box, Color("#0c1822eb"), true)
		draw_rect(box, Color(accent, 0.85), false, 1.4, true)
		draw_string(font, Vector2(box.position.x + 10.0, box.position.y + 18.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, accent.lightened(0.25))

	func _draw_callout(pos: Vector2, text: String, anchor: Vector2, accent: Color) -> void:
		var font := ThemeDB.fallback_font
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var box := Rect2(pos, Vector2(tw + 18.0, 26.0))
		var from_pt := Vector2(clampf(anchor.x, box.position.x + 10.0, box.end.x - 10.0),
			box.end.y if anchor.y >= box.get_center().y else box.position.y)
		draw_dashed_line(from_pt, anchor, Color(accent, 0.72), 1.5, 6.0)
		draw_circle(anchor, 4.0, accent, true, -1.0, true)
		draw_rect(box, Color("#0d1a24ee"), true)
		draw_rect(box, Color(accent, 0.82), false, 1.4, true)
		draw_string(font, Vector2(box.position.x + 9.0, box.position.y + 18.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, IVORY)

	func _draw_numbered_callout(num: int, pos: Vector2, text: String, anchor: Vector2, accent: Color) -> void:
		var font := ThemeDB.fallback_font
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var box := Rect2(pos, Vector2(tw + 38.0, 26.0))
		var from_pt := Vector2(clampf(anchor.x, box.position.x + 14.0, box.end.x - 10.0),
			box.end.y if anchor.y >= box.get_center().y else box.position.y)
		draw_dashed_line(from_pt, anchor, Color(accent, 0.72), 1.5, 6.0)
		draw_circle(anchor, 4.2, accent, true, -1.0, true)
		draw_rect(box, Color("#0d1a24f0"), true)
		draw_rect(box, Color(accent, 0.86), false, 1.4, true)
		var badge_c := Vector2(box.position.x + 13.0, box.get_center().y)
		draw_circle(badge_c, 9.0, SEAL, true, -1.0, true)
		draw_arc(badge_c, 9.0, 0.0, TAU, 18, GOLD, 1.2, true)
		draw_string(font, Vector2(badge_c.x - 7.0, badge_c.y + 4.5), str(num),
			HORIZONTAL_ALIGNMENT_CENTER, 14.0, 12, GOLD)
		draw_string(font, Vector2(box.position.x + 28.0, box.position.y + 18.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 13, IVORY)

	func _draw_footer_note(v: Vector2, text: String) -> void:
		var font := ThemeDB.fallback_font
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var box := Rect2(v.x - tw - 28.0, v.y - 30.0, tw + 18.0, 22.0)
		draw_rect(box, Color("#0a141cd8"), true)
		draw_rect(box, Color(BRASS, 0.52), false, 1.0, true)
		draw_string(font, Vector2(box.position.x + 9.0, box.position.y + 15.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, GOLD)

	func _text(pos: Vector2, text: String, sz: int, col: Color) -> void:
		draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

	func _text_center(box: Rect2, text: String, sz: int, col: Color) -> void:
		draw_string(ThemeDB.fallback_font, Vector2(box.position.x, box.get_center().y + sz * 0.36),
			text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, sz, col)


var embedded_mode := false
var _page := 0
var _canvas: TutorialCanvas
var _title_label: Label
var _subtitle_label: Label
var _page_label: Label
var _prev_btn: Button
var _next_btn: Button
var _skip_btn: Button
var _start_btn: Button


func _ready() -> void:
	_build_ui()
	set_page(0)


func configure_embedded(embedded: bool) -> void:
	embedded_mode = embedded
	if is_node_ready():
		_apply_mode()
		_refresh()


func current_page() -> int:
	return _page


func page_count() -> int:
	return PAGE_TITLES.size()


func set_page(index: int) -> void:
	_page = clampi(index, 0, PAGE_TITLES.size() - 1)
	if is_node_ready():
		_canvas.page_index = _page
		_canvas.reset_clock()
		_refresh()


func open_modal() -> void:
	configure_embedded(false)
	set_page(0)
	show()
	if _next_btn != null and not _next_btn.disabled:
		_next_btn.grab_focus()


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root_box := PanelContainer.new()
	root_box.name = "TutorialFrame"
	root_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = BG_INK
	style.border_color = BRASS
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	root_box.add_theme_stylebox_override(&"panel", style)
	add_child(root_box)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 10)
	root_box.add_child(vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 12)
	vbox.add_child(header)

	var title_stack := VBoxContainer.new()
	title_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_stack.add_theme_constant_override(&"separation", 2)
	header.add_child(title_stack)

	_title_label = Label.new()
	_title_label.name = "TutorialTitle"
	_title_label.add_theme_font_size_override(&"font_size", 24)
	_title_label.add_theme_color_override(&"font_color", GOLD)
	title_stack.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.name = "TutorialSubtitle"
	_subtitle_label.add_theme_font_size_override(&"font_size", 14)
	_subtitle_label.add_theme_color_override(&"font_color", MUTED)
	title_stack.add_child(_subtitle_label)

	_skip_btn = _make_button("TutorialSkip", "跳过", false)
	_skip_btn.custom_minimum_size = Vector2(88, 34)
	_skip_btn.pressed.connect(func():
		GameAudio.play(&"ui_button_click")
		close_requested.emit()
	)
	header.add_child(_skip_btn)

	# Live animated mockup stage
	_canvas = TutorialCanvas.new()
	_canvas.name = "TutorialStage"
	_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas.custom_minimum_size = Vector2(0, 360)
	vbox.add_child(_canvas)

	# Footer navigation bar
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 12)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(footer)

	_prev_btn = _make_button("TutorialPrev", "‹ 上一页", false)
	_prev_btn.custom_minimum_size = Vector2(118, 38)
	_prev_btn.pressed.connect(_step_page.bind(-1))
	footer.add_child(_prev_btn)

	_page_label = Label.new()
	_page_label.name = "TutorialPageLabel"
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.add_theme_font_size_override(&"font_size", 15)
	_page_label.add_theme_color_override(&"font_color", GOLD)
	footer.add_child(_page_label)

	_next_btn = _make_button("TutorialNext", "下一页 ›", false)
	_next_btn.custom_minimum_size = Vector2(118, 38)
	_next_btn.pressed.connect(_step_page.bind(1))
	footer.add_child(_next_btn)

	_start_btn = _make_button("TutorialStart", "开始游戏", true)
	_start_btn.custom_minimum_size = Vector2(138, 38)
	_start_btn.pressed.connect(func():
		GameAudio.play(&"ui_button_click")
		start_requested.emit()
	)
	footer.add_child(_start_btn)
	_apply_mode()


func _apply_mode() -> void:
	if _skip_btn != null:
		_skip_btn.visible = not embedded_mode


func _step_page(delta: int) -> void:
	var target := clampi(_page + delta, 0, PAGE_TITLES.size() - 1)
	if target != _page:
		GameAudio.play(&"ui_management_page")
		set_page(target)


func _refresh() -> void:
	var last := _page >= PAGE_TITLES.size() - 1
	_title_label.text = "新手教程 · %s" % PAGE_TITLES[_page]
	_subtitle_label.text = PAGE_SUBTITLES[_page]
	var dots := PackedStringArray()
	for i in range(PAGE_TITLES.size()):
		dots.append("◆" if i == _page else "◇")
	_page_label.text = "%s　（%d / %d）" % ["  ".join(dots), _page + 1, PAGE_TITLES.size()]
	_prev_btn.disabled = _page <= 0
	_next_btn.visible = not last or embedded_mode
	_next_btn.disabled = last
	_start_btn.visible = not embedded_mode and last


func _make_button(id: String, label: String, primary: bool) -> Button:
	var btn := Button.new()
	btn.name = id
	btn.text = label
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override(&"font_size", 16)
	btn.add_theme_color_override(&"font_color", GOLD if primary else IVORY)
	btn.add_theme_color_override(&"font_hover_color", Color.WHITE)
	btn.add_theme_color_override(&"font_disabled_color", Color(MUTED, 0.45))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#7d281f") if primary else Color("#152836")
	normal.border_color = GOLD if primary else BRASS
	normal.set_border_width_all(2 if primary else 1)
	normal.set_corner_radius_all(6)
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.16)
	hover.border_color = GOLD
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color("#101d26")
	disabled.border_color = Color(BRASS, 0.25)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", hover)
	btn.add_theme_stylebox_override(&"pressed", hover)
	btn.add_theme_stylebox_override(&"disabled", disabled)
	return btn
