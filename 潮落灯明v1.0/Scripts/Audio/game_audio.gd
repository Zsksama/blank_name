class_name GameAudio
extends Node

## 全局音频调度：统一管理全部音效点位、同响上限、合并窗、变调、环境循环与 BGM 过渡。
## 使用真实时间（Time.get_ticks_msec / ignore_time_scale），不受接舷 0.03 倍速与暂停影响。

signal sfx_played(event_id: StringName)

const SFX_DIR := "res://Assets/Audio/SFX/"
const BGM_DIR := "res://Assets/Audio/BGM/"
const POOL_SIZE := 32
const MAX_HISTORY := 96
const SILENT_DB := -55.0

const EVENTS: Dictionary = {
	# ---------------- 玩家 (16) ----------------
	&"player_cannon_fire_solid": {
		"files": [SFX_DIR + "player_cannon_fire_solid.ogg"],
		"bus": &"SFX", "volume_db": -2.5, "max_voices": 2, "merge_ms": 0,
		"pitch_steps": [0.95, 1.0, 1.05], "combat_pausable": true,
	},
	&"player_cannon_fire_anti_sail": {
		"files": [SFX_DIR + "player_cannon_fire_anti_sail.ogg"],
		"bus": &"SFX", "volume_db": -2.5, "max_voices": 2, "merge_ms": 0,
		"pitch_steps": [0.95, 1.0, 1.06], "combat_pausable": true,
	},
	&"player_cannon_fire_explosive": {
		"files": [SFX_DIR + "player_cannon_fire_explosive.ogg"],
		"bus": &"SFX", "volume_db": -1.8, "max_voices": 2, "merge_ms": 0,
		"pitch_steps": [0.96, 1.04], "combat_pausable": true,
	},
	&"player_reload_work": {
		"files": [SFX_DIR + "player_reload_work_01.ogg", SFX_DIR + "player_reload_work_02.ogg"],
		"bus": &"SFX", "volume_db": -6.0, "max_voices": 1, "merge_ms": 140,
		"pitch_jitter": 0.03, "reuse": true, "combat_pausable": true,
	},
	&"player_reload_ready": {
		"files": [SFX_DIR + "player_reload_ready.ogg"],
		"bus": &"SFX", "volume_db": -5.0, "max_voices": 1, "merge_ms": 160,
		"reuse": true, "combat_pausable": true,
	},
	&"player_ammo_select": {
		"files": [SFX_DIR + "player_ammo_select.ogg"],
		"bus": &"UI", "volume_db": -4.5, "max_voices": 1, "merge_ms": 40,
		"pitch_steps": [0.97, 1.04], "reuse": true, "combat_pausable": false,
	},
	&"player_ammo_empty": {
		"files": [SFX_DIR + "player_ammo_empty.ogg"],
		"bus": &"UI", "volume_db": -5.0, "max_voices": 1, "merge_ms": 50,
		"reuse": true, "combat_pausable": false,
	},
	&"player_hit_wood": {
		"files": [
			SFX_DIR + "player_hit_wood_01.ogg",
			SFX_DIR + "player_hit_wood_02.ogg",
			SFX_DIR + "player_hit_wood_03.ogg",
		],
		"bus": &"SFX", "volume_db": -3.5, "max_voices": 2, "merge_ms": 35,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	&"player_hit_metal": {
		"files": [SFX_DIR + "player_hit_metal_01.ogg", SFX_DIR + "player_hit_metal_02.ogg"],
		"bus": &"SFX", "volume_db": -3.5, "max_voices": 2, "merge_ms": 35,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	&"player_hit_sail": {
		"files": [SFX_DIR + "player_hit_sail_01.ogg", SFX_DIR + "player_hit_sail_02.ogg"],
		"bus": &"SFX", "volume_db": -4.0, "max_voices": 2, "merge_ms": 35,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	&"player_shell_explode": {
		"files": [
			SFX_DIR + "player_shell_explode_01.ogg",
			SFX_DIR + "player_shell_explode_02.ogg",
			SFX_DIR + "player_shell_explode_03.ogg",
		],
		"bus": &"SFX", "volume_db": -1.5, "max_voices": 2, "merge_ms": 30,
		"pitch_jitter": 0.03, "combat_pausable": true,
	},
	&"player_shell_splash": {
		"files": [
			SFX_DIR + "player_shell_splash_01.ogg",
			SFX_DIR + "player_shell_splash_02.ogg",
			SFX_DIR + "player_shell_splash_03.ogg",
		],
		"bus": &"SFX", "volume_db": -5.5, "max_voices": 2, "merge_ms": 35,
		"pitch_jitter": 0.05, "combat_pausable": true,
	},
	# 复用布料(0)、木质(1)、金属(2)变体，略降音高与抬音量增强我方受击存在感。
	&"player_ship_hit": {
		"files": [
			SFX_DIR + "player_hit_sail_01.ogg",
			SFX_DIR + "player_hit_wood_02.ogg",
			SFX_DIR + "player_hit_metal_02.ogg",
		],
		"bus": &"SFX", "volume_db": -2.0, "max_voices": 2, "merge_ms": 40,
		"pitch_steps": [0.90, 0.94], "combat_pausable": true,
	},
	# 0 帆布 / 1 木件 / 2 金属
	&"player_part_destroyed": {
		"files": [
			SFX_DIR + "player_part_destroyed_sail.ogg",
			SFX_DIR + "player_part_destroyed_wood.ogg",
			SFX_DIR + "player_part_destroyed_metal.ogg",
		],
		"bus": &"SFX", "volume_db": -1.5, "max_voices": 1, "merge_ms": 180,
		"combat_pausable": true,
	},
	&"player_ship_sink": {
		"files": [SFX_DIR + "player_ship_sink.ogg"],
		"bus": &"SFX", "volume_db": -1.0, "max_voices": 1, "merge_ms": 350,
		"combat_pausable": true,
	},
	&"player_gate_launch": {
		"files": [SFX_DIR + "player_gate_launch_01.ogg", SFX_DIR + "player_gate_launch_02.ogg"],
		"bus": &"SFX", "volume_db": -4.5, "max_voices": 1, "merge_ms": 250,
		"combat_pausable": true,
	},

	# ---------------- 敌人 (8，含既有 enemy_spawn) ----------------
	&"enemy_spawn": {
		"files": [SFX_DIR + "enemy_spawn.ogg"],
		"bus": &"SFX", "volume_db": -2.0, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": true,
	},
	&"enemy_arrow_fire": {
		"files": [
			SFX_DIR + "enemy_arrow_fire_01.ogg",
			SFX_DIR + "enemy_arrow_fire_02.ogg",
			SFX_DIR + "enemy_arrow_fire_03.ogg",
		],
		"bus": &"SFX", "volume_db": -7.5, "max_voices": 3, "merge_ms": 25,
		"pitch_jitter": 0.05, "combat_pausable": true,
	},
	&"enemy_matchlock_fire": {
		"files": [SFX_DIR + "enemy_matchlock_fire.ogg"],
		"bus": &"SFX", "volume_db": -4.5, "max_voices": 3, "merge_ms": 25,
		"pitch_steps": [0.93, 1.0, 1.07], "combat_pausable": true,
	},
	&"enemy_sail_break": {
		"files": [SFX_DIR + "enemy_sail_break_01.ogg", SFX_DIR + "enemy_sail_break_02.ogg"],
		"bus": &"SFX", "volume_db": -3.0, "max_voices": 2, "merge_ms": 45,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	# 0 轻船 / 1 重船
	&"enemy_ship_sink": {
		"files": [SFX_DIR + "enemy_ship_sink_light.ogg", SFX_DIR + "enemy_ship_sink_heavy.ogg"],
		"bus": &"SFX", "volume_db": -2.5, "max_voices": 2, "merge_ms": 60,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	&"enemy_retreat_start": {
		"files": [SFX_DIR + "enemy_retreat_start.ogg"],
		"bus": &"SFX", "volume_db": -1.5, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": true,
	},
	&"enemy_retreat_exit": {
		"files": [SFX_DIR + "enemy_retreat_exit_01.ogg", SFX_DIR + "enemy_retreat_exit_02.ogg"],
		"bus": &"SFX", "volume_db": -8.5, "max_voices": 1, "merge_ms": 260,
		"combat_pausable": true,
	},
	&"enemy_morale_drop": {
		"files": [SFX_DIR + "enemy_morale_drop.ogg"],
		"bus": &"SFX", "volume_db": -5.5, "max_voices": 1, "merge_ms": 220,
		"combat_pausable": true,
	},

	# ---------------- 堡 (5) ----------------
	&"fort_cannon_fire": {
		"files": [SFX_DIR + "fort_cannon_fire.ogg"],
		"bus": &"SFX", "volume_db": -4.0, "max_voices": 3, "merge_ms": 25,
		"pitch_steps": [0.94, 1.0, 1.05], "combat_pausable": true,
	},
	&"fort_hit": {
		"files": [
			SFX_DIR + "fort_hit_01.ogg",
			SFX_DIR + "fort_hit_02.ogg",
			SFX_DIR + "fort_hit_03.ogg",
		],
		"bus": &"SFX", "volume_db": -4.5, "max_voices": 2, "merge_ms": 45,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	# 0 一档破损 / 1 二档破坏
	&"fort_damage_tier": {
		"files": [SFX_DIR + "fort_damage_tier_01.ogg", SFX_DIR + "fort_damage_tier_02.ogg"],
		"bus": &"SFX", "volume_db": -1.0, "max_voices": 1, "merge_ms": 250,
		"combat_pausable": true,
	},
	&"fort_breach": {
		"files": [SFX_DIR + "fort_breach.ogg"],
		"bus": &"SFX", "volume_db": -0.5, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": false,
	},
	&"fort_watchtower_lock": {
		"files": [SFX_DIR + "fort_watchtower_lock.ogg"],
		"bus": &"SFX", "volume_db": -7.5, "max_voices": 1, "merge_ms": 240,
		"combat_pausable": true,
	},

	# ---------------- 接舷 (8) ----------------
	# 0 轻碰 / 1 重撞
	&"boarding_crash": {
		"files": [SFX_DIR + "boarding_crash_light.ogg", SFX_DIR + "boarding_crash_heavy.ogg"],
		"bus": &"SFX", "volume_db": -1.2, "max_voices": 1, "merge_ms": 120,
		"reuse": true, "combat_pausable": true,
	},
	# 战鼓（仅保留鼓声）
	&"boarding_rally": {
		"files": [SFX_DIR + "boarding_rally_drum.ogg"],
		"bus": &"SFX", "volume_db": -2.0, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": true,
	},
	&"boarding_exchange": {
		"files": [
			SFX_DIR + "boarding_exchange_01.ogg",
			SFX_DIR + "boarding_exchange_02.ogg",
			SFX_DIR + "boarding_exchange_03.ogg",
		],
		"bus": &"SFX", "volume_db": -3.0, "max_voices": 2, "merge_ms": 20,
		"pitch_jitter": 0.05, "combat_pausable": true,
	},
	&"boarding_crew_shout": {
		"files": [
			SFX_DIR + "boarding_crew_shout_01.ogg",
			SFX_DIR + "boarding_crew_shout_02.ogg",
			SFX_DIR + "boarding_crew_shout_03.ogg",
		],
		"bus": &"SFX", "volume_db": -4.0, "max_voices": 1, "merge_ms": 1400,
		"pitch_jitter": 0.04, "combat_pausable": true,
	},
	&"boarding_qte_press": {
		"files": [SFX_DIR + "boarding_qte_press.ogg"],
		"bus": &"SFX", "volume_db": -5.0, "max_voices": 1, "merge_ms": 75,
		"pitch_jitter": 0.02, "reuse": true, "combat_pausable": true,
	},
	&"boarding_win": {
		"files": [SFX_DIR + "boarding_win.ogg"],
		"bus": &"SFX", "volume_db": -1.5, "max_voices": 1, "merge_ms": 200,
		"combat_pausable": true,
	},
	&"boarding_lose": {
		"files": [SFX_DIR + "boarding_lose.ogg"],
		"bus": &"SFX", "volume_db": -1.5, "max_voices": 1, "merge_ms": 200,
		"combat_pausable": true,
	},
	&"boarding_retreat": {
		"files": [SFX_DIR + "boarding_retreat.ogg"],
		"bus": &"SFX", "volume_db": -2.0, "max_voices": 1, "merge_ms": 200,
		"combat_pausable": true,
	},

	# ---------------- 界面 (11) ----------------
	&"ui_button_click": {
		"files": [SFX_DIR + "ui_button_click_01.ogg", SFX_DIR + "ui_button_click_02.ogg"],
		"bus": &"UI", "volume_db": -6.0, "max_voices": 1, "merge_ms": 45,
		"reuse": true, "combat_pausable": false,
	},
	# 0 暂停 / 1 恢复
	&"ui_pause_toggle": {
		"files": [SFX_DIR + "ui_pause_toggle_pause.ogg", SFX_DIR + "ui_pause_toggle_resume.ogg"],
		"bus": &"UI", "volume_db": -4.5, "max_voices": 1, "merge_ms": 60,
		"reuse": true, "combat_pausable": false,
	},
	# 0 单发 / 1 齐射
	&"ui_fire_mode": {
		"files": [SFX_DIR + "ui_fire_mode_single.ogg", SFX_DIR + "ui_fire_mode_salvo.ogg"],
		"bus": &"UI", "volume_db": -5.0, "max_voices": 1, "merge_ms": 60,
		"reuse": true, "combat_pausable": false,
	},
	# 0 帆布 / 1 木件 / 2 金属
	&"ui_part_replay_break": {
		"files": [
			SFX_DIR + "ui_part_replay_break_sail.ogg",
			SFX_DIR + "ui_part_replay_break_wood.ogg",
			SFX_DIR + "ui_part_replay_break_metal.ogg",
		],
		"bus": &"UI", "volume_db": -3.5, "max_voices": 1, "merge_ms": 120,
		"combat_pausable": true,
	},
	&"ui_battle_win": {
		"files": [SFX_DIR + "ui_battle_win.ogg"],
		"bus": &"UI", "volume_db": -1.5, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": false,
	},
	&"ui_battle_loss": {
		"files": [SFX_DIR + "ui_battle_loss.ogg"],
		"bus": &"UI", "volume_db": -1.5, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": false,
	},
	&"ui_ending": {
		"files": [SFX_DIR + "ui_ending.ogg"],
		"bus": &"UI", "volume_db": -1.0, "max_voices": 1, "merge_ms": 500,
		"combat_pausable": false,
	},
	&"ui_management_open": {
		"files": [SFX_DIR + "ui_management_open_01.ogg", SFX_DIR + "ui_management_open_02.ogg"],
		"bus": &"UI", "volume_db": -5.0, "max_voices": 1, "merge_ms": 150,
		"combat_pausable": false,
	},
	&"ui_management_page": {
		"files": [SFX_DIR + "ui_management_page_01.ogg", SFX_DIR + "ui_management_page_02.ogg"],
		"bus": &"UI", "volume_db": -5.5, "max_voices": 1, "merge_ms": 60,
		"reuse": true, "combat_pausable": false,
	},
	&"ui_management_choice": {
		"files": [SFX_DIR + "ui_management_choice.ogg"],
		"bus": &"UI", "volume_db": -4.0, "max_voices": 1, "merge_ms": 50,
		"reuse": true, "combat_pausable": false,
	},
	&"ui_management_gong": {
		"files": [SFX_DIR + "ui_management_gong.ogg"],
		"bus": &"UI", "volume_db": -1.5, "max_voices": 1, "merge_ms": 300,
		"combat_pausable": false,
	},
	&"ui_management_festival": {
		"files": [SFX_DIR + "ui_management_festival.ogg"],
		"bus": &"UI", "volume_db": -13.0, "max_voices": 1, "merge_ms": 200,
		"reuse": true, "combat_pausable": false,
	},
	&"ui_management_forge": {
		"files": [SFX_DIR + "ui_management_forge.ogg"],
		"bus": &"UI", "volume_db": -3.5, "max_voices": 1, "merge_ms": 120,
		"reuse": true, "combat_pausable": false,
	},
	&"ui_forge_ding": {
		"files": [SFX_DIR + "ui_forge_ding.ogg"],
		"bus": &"UI", "volume_db": -3.5, "max_voices": 1, "merge_ms": 40,
		"reuse": true, "combat_pausable": false,
	},
}

const AMBIENT_TRACKS: Dictionary = {
	&"ambient_sea": SFX_DIR + "ambient_sea.ogg",
	&"ambient_wind": SFX_DIR + "ambient_wind.ogg",
	&"ambient_storm_rain": SFX_DIR + "ambient_storm_rain.ogg",
}

const BGM_TRACKS: Dictionary = {
	&"bgm_battle": {"path": BGM_DIR + "bgm_battle.ogg", "volume_db": -8.5},
	&"bgm_boss": {"path": BGM_DIR + "bgm_boss.ogg", "volume_db": -7.0},
	&"bgm_management": {"path": BGM_DIR + "bgm_management.ogg", "volume_db": -7.5},
}

var event_counts: Dictionary[StringName, int] = {}
var recent_events: Array[Dictionary] = []
var current_bgm: StringName = &""

var _rng := RandomNumberGenerator.new()
var _stream_cache: Dictionary[String, AudioStream] = {}
var _pool: Array[AudioStreamPlayer] = []
var _voice_event: Array[StringName] = []
var _voice_pausable: Array[bool] = []
var _voice_started_ms: Array[int] = []
var _voice_tweens: Dictionary[int, Tween] = {}
var _last_play_ms: Dictionary[StringName, int] = {}
var _last_variant: Dictionary[StringName, int] = {}
var _last_pitch_index: Dictionary[StringName, int] = {}

var _ambient_players: Dictionary[StringName, AudioStreamPlayer] = {}
var _ambient_base_db: Dictionary[StringName, float] = {}
var _ambient_active: Dictionary[StringName, bool] = {}
var _ambient_tweens: Dictionary[StringName, Tween] = {}
var _ambient_clock := 0.0
var _rain_density := 0.75

var _bgm_players: Array[AudioStreamPlayer] = []
var _bgm_slot := 0
var _bgm_base_db := -8.0
var _bgm_duck_db := 0.0
var _bgm_fade_tween: Tween
var _bgm_duck_tween: Tween
var _was_paused := false


static func shared() -> GameAudio:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	var existing := tree.root.get_node_or_null(^"AudioSystem") as GameAudio
	if existing != null:
		return existing
	existing = tree.root.get_node_or_null(^"_GameAudioFallback") as GameAudio
	if existing != null:
		return existing
	var created := GameAudio.new()
	created.name = &"_GameAudioFallback"
	tree.root.add_child(created)
	return created


static func play(
	event_id: StringName, variant: int = -1, pitch_override: float = -1.0, volume_offset_db: float = 0.0
) -> bool:
	var audio := shared()
	return audio != null and audio.play_sfx(event_id, variant, pitch_override, volume_offset_db)


static func stop_event(event_id: StringName, fade_s: float = 0.25) -> void:
	var audio := shared()
	if audio != null:
		audio.stop_sfx(event_id, fade_s)


static func play_music(track_id: StringName, fade_s: float = 0.75) -> void:
	var audio := shared()
	if audio != null:
		audio.start_bgm(track_id, fade_s)


static func stop_music(fade_s: float = 0.45) -> void:
	var audio := shared()
	if audio != null:
		audio.stop_bgm(fade_s)


static func duck_music(extra_db: float = -10.0, hold_s: float = 2.2) -> void:
	var audio := shared()
	if audio != null:
		audio.duck_bgm(extra_db, hold_s)


static func resolve_bus(bus_name: StringName) -> StringName:
	return bus_name if AudioServer.get_bus_index(bus_name) >= 0 else &"Master"


static func bind_button(button: BaseButton, event_id: StringName = &"ui_button_click") -> void:
	if button == null:
		return
	button.pressed.connect(func(): GameAudio.play(event_id))


static func note_external(event_id: StringName) -> void:
	var audio := shared()
	if audio == null:
		return
	var now := Time.get_ticks_msec()
	audio._last_play_ms[event_id] = now
	audio.event_counts[event_id] = int(audio.event_counts.get(event_id, 0)) + 1
	audio.recent_events.append({"id": event_id, "file": "external", "pitch": 1.0, "volume_db": 0.0, "ms": now})
	if audio.recent_events.size() > MAX_HISTORY:
		audio.recent_events.pop_front()
	audio.sfx_played.emit(event_id)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()

	for i in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxVoice%d" % i
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_pool.append(player)
		_voice_event.append(&"")
		_voice_pausable.append(false)
		_voice_started_ms.append(0)

	for layer_id: StringName in AMBIENT_TRACKS:
		var amb := AudioStreamPlayer.new()
		amb.name = "Ambient_%s" % String(layer_id)
		amb.bus = resolve_bus(&"Ambient")
		amb.volume_db = SILENT_DB
		amb.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(amb)
		_ambient_players[layer_id] = amb
		_ambient_base_db[layer_id] = SILENT_DB
		_ambient_active[layer_id] = false

	for i in range(2):
		var bgm := AudioStreamPlayer.new()
		bgm.name = "BgmSlot%d" % i
		bgm.bus = resolve_bus(&"BGM")
		bgm.volume_db = SILENT_DB
		bgm.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(bgm)
		_bgm_players.append(bgm)


func _process(delta: float) -> void:
	var paused := get_tree().paused
	if paused != _was_paused:
		_was_paused = paused
		_apply_pause_state(paused)
	if paused:
		return
	var real_dt := minf(delta / maxf(Engine.time_scale, 0.001), 0.1)
	_ambient_clock += real_dt
	# 阵风疏密随时间缓慢呼吸。
	if _ambient_active.get(&"ambient_wind", false):
		var wind := _ambient_players[&"ambient_wind"]
		if wind.playing and not _has_running_tween(_ambient_tweens.get(&"ambient_wind")):
			var gust := sin(_ambient_clock * 0.43) * 1.8 + sin(_ambient_clock * 1.17) * 0.9
			wind.volume_db = _ambient_base_db[&"ambient_wind"] + gust
	if _ambient_active.get(&"ambient_storm_rain", false):
		var rain := _ambient_players[&"ambient_storm_rain"]
		if rain.playing and not _has_running_tween(_ambient_tweens.get(&"ambient_storm_rain")):
			var mod_db := lerpf(-4.0, 2.2, clampf((_rain_density - 0.42) / 0.58, 0.0, 1.0))
			rain.volume_db = _ambient_base_db[&"ambient_storm_rain"] + mod_db


func play_sfx(
	event_id: StringName, variant: int = -1, pitch_override: float = -1.0, volume_offset_db: float = 0.0
) -> bool:
	var spec: Dictionary = EVENTS.get(event_id, {})
	if spec.is_empty():
		return false
	var now := Time.get_ticks_msec()

	# 溃退号优先于同瞬间的气焰下降提示音。
	if event_id == &"enemy_morale_drop":
		var last_retreat: int = _last_play_ms.get(&"enemy_retreat_start", -999999)
		if now - last_retreat < 650:
			return false

	# 接舷喊声与开场鼓号错开。
	if event_id == &"boarding_crew_shout":
		var last_rally: int = _last_play_ms.get(&"boarding_rally", -999999)
		if now - last_rally < 1150:
			return false

	var merge_ms: int = spec.get("merge_ms", 0)
	var last_ms: int = _last_play_ms.get(event_id, -999999)
	if merge_ms > 0 and now - last_ms < merge_ms:
		return false

	var max_voices: int = spec.get("max_voices", 2)
	var reuse: bool = spec.get("reuse", false)
	var active_indices: Array[int] = []
	for i in range(_pool.size()):
		if _voice_event[i] == event_id and _pool[i].playing:
			active_indices.append(i)

	var voice_index := -1
	if active_indices.size() >= max_voices:
		if not reuse:
			return false
		voice_index = _oldest_voice(active_indices)
	else:
		voice_index = _acquire_voice()
	if voice_index < 0:
		return false

	var files: Array = spec.files
	if files.is_empty():
		return false
	var chosen_idx := _pick_variant(event_id, files.size(), variant)
	var path: String = files[chosen_idx]
	var stream := _load_stream(path, false)
	if stream == null:
		return false

	var pitch := pitch_override if pitch_override > 0.0 else _pick_pitch(event_id, spec)
	var vol_db: float = float(spec.get("volume_db", 0.0)) + volume_offset_db
	var player := _pool[voice_index]
	var prev_tween: Tween = _voice_tweens.get(voice_index)
	if prev_tween != null:
		prev_tween.kill()
		_voice_tweens.erase(voice_index)
	player.stop()
	player.stream = stream
	player.bus = resolve_bus(spec.get("bus", &"SFX"))
	player.volume_db = vol_db
	player.pitch_scale = clampf(pitch, 0.5, 2.0)
	player.stream_paused = false
	player.play()

	_voice_event[voice_index] = event_id
	_voice_pausable[voice_index] = bool(spec.get("combat_pausable", true))
	_voice_started_ms[voice_index] = now
	_last_play_ms[event_id] = now

	event_counts[event_id] = int(event_counts.get(event_id, 0)) + 1
	recent_events.append({
		"id": event_id, "file": path.get_file(), "pitch": player.pitch_scale,
		"volume_db": vol_db, "ms": now,
	})
	if recent_events.size() > MAX_HISTORY:
		recent_events.pop_front()
	sfx_played.emit(event_id)
	return true


func stop_sfx(event_id: StringName, fade_s: float = 0.25) -> void:
	for i in range(_pool.size()):
		if _voice_event[i] != event_id:
			continue
		var player := _pool[i]
		var prev_tween: Tween = _voice_tweens.get(i)
		if prev_tween != null:
			prev_tween.kill()
			_voice_tweens.erase(i)
		if not player.playing and not player.stream_paused:
			_voice_event[i] = &""
			continue
		if fade_s <= 0.01:
			player.stop()
			player.stream_paused = false
			_voice_event[i] = &""
		else:
			var tween := create_tween().set_ignore_time_scale(true)
			tween.tween_property(player, "volume_db", SILENT_DB, fade_s)
			tween.tween_callback(func():
				if _voice_event[i] == event_id:
					player.stop()
					player.stream_paused = false
					_voice_event[i] = &""
				_voice_tweens.erase(i)
			)
			_voice_tweens[i] = tween


func configure_battle_ambience(level: EnemySpawnLevel, rain_active: bool) -> void:
	var is_storm := level != null and level.weather == "storm"
	var is_night := level != null and level.time_of_day == "night"
	set_ambient_layer(&"ambient_sea", true, -10.5 if is_storm else -13.5, 0.7)
	var wind_db := -9.0 if is_storm else (-14.5 if is_night else -20.0)
	set_ambient_layer(&"ambient_wind", true, wind_db, 0.8)
	set_ambient_layer(&"ambient_storm_rain", rain_active, -10.5, 0.7)


func set_ambient_layer(layer_id: StringName, active: bool, target_db: float = -12.0, fade_s: float = 0.6) -> void:
	if not _ambient_players.has(layer_id):
		return
	var player := _ambient_players[layer_id]
	var prev_tween: Tween = _ambient_tweens.get(layer_id)
	if prev_tween != null:
		prev_tween.kill()
		_ambient_tweens.erase(layer_id)

	_ambient_active[layer_id] = active
	if active:
		_ambient_base_db[layer_id] = target_db
		if player.stream == null:
			player.stream = _load_stream(AMBIENT_TRACKS[layer_id], true)
		if player.stream == null:
			_ambient_active[layer_id] = false
			return
		player.bus = resolve_bus(&"Ambient")
		if not player.playing:
			player.volume_db = SILENT_DB
			player.stream_paused = get_tree().paused
			player.play()
		if fade_s <= 0.01:
			player.volume_db = target_db
		else:
			var tween := create_tween().set_ignore_time_scale(true)
			tween.tween_property(player, "volume_db", target_db, fade_s)
			_ambient_tweens[layer_id] = tween
		event_counts[layer_id] = int(event_counts.get(layer_id, 0)) + 1
	else:
		_ambient_base_db[layer_id] = SILENT_DB
		if not player.playing:
			return
		if fade_s <= 0.01:
			player.stop()
			player.volume_db = SILENT_DB
		else:
			var tween := create_tween().set_ignore_time_scale(true)
			tween.tween_property(player, "volume_db", SILENT_DB, fade_s)
			tween.tween_callback(player.stop)
			_ambient_tweens[layer_id] = tween


func set_rain_density(density: float) -> void:
	_rain_density = clampf(density, 0.35, 1.0)


func stop_battle_ambience(fade_s: float = 0.4) -> void:
	for layer_id: StringName in AMBIENT_TRACKS:
		set_ambient_layer(layer_id, false, SILENT_DB, fade_s)


func start_bgm(track_id: StringName, fade_s: float = 0.75) -> void:
	var spec: Dictionary = BGM_TRACKS.get(track_id, {})
	if spec.is_empty():
		return
	var current_player := _bgm_players[_bgm_slot]
	if current_bgm == track_id and current_player.playing:
		_bgm_base_db = float(spec.volume_db)
		_refresh_bgm_volume(0.25)
		return
	var stream := _load_stream(spec.path, true)
	if stream == null:
		return

	if _bgm_fade_tween != null:
		_bgm_fade_tween.kill()
	var outgoing := current_player
	_bgm_slot = 1 - _bgm_slot
	var incoming := _bgm_players[_bgm_slot]
	current_bgm = track_id
	_bgm_base_db = float(spec.volume_db)
	_bgm_duck_db = 0.0
	var target_db := _effective_bgm_db()

	incoming.stop()
	incoming.stream = stream
	incoming.bus = resolve_bus(&"BGM")
	incoming.pitch_scale = float(spec.get("pitch", 1.0))
	incoming.volume_db = SILENT_DB if fade_s > 0.01 else target_db
	incoming.play()

	if fade_s <= 0.01:
		outgoing.stop()
	else:
		_bgm_fade_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
		_bgm_fade_tween.tween_method(func(fade: float):
			incoming.volume_db = lerpf(SILENT_DB, _effective_bgm_db(), fade), 0.0, 1.0, fade_s)
		if outgoing.playing:
			_bgm_fade_tween.tween_property(outgoing, "volume_db", SILENT_DB, fade_s)
			_bgm_fade_tween.chain().tween_callback(outgoing.stop)
	event_counts[track_id] = int(event_counts.get(track_id, 0)) + 1


func stop_bgm(fade_s: float = 0.45) -> void:
	current_bgm = &""
	if _bgm_fade_tween != null:
		_bgm_fade_tween.kill()
	if fade_s <= 0.01:
		for player in _bgm_players:
			player.stop()
		return
	_bgm_fade_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	for player in _bgm_players:
		if player.playing:
			_bgm_fade_tween.tween_property(player, "volume_db", SILENT_DB, fade_s)
	_bgm_fade_tween.chain().tween_callback(func():
		for player in _bgm_players:
			player.stop()
	)


func duck_bgm(extra_db: float = -10.0, hold_s: float = 2.2) -> void:
	if current_bgm.is_empty():
		return
	if _bgm_duck_tween != null:
		_bgm_duck_tween.kill()
	_bgm_duck_db = extra_db
	_refresh_bgm_volume(0.18)
	_bgm_duck_tween = create_tween().set_ignore_time_scale(true)
	_bgm_duck_tween.tween_interval(hold_s)
	_bgm_duck_tween.tween_callback(func():
		_bgm_duck_db = 0.0
		_refresh_bgm_volume(0.65)
	)


func is_ambient_active(layer_id: StringName) -> bool:
	return bool(_ambient_active.get(layer_id, false))


func count_of(event_id: StringName) -> int:
	return int(event_counts.get(event_id, 0))


func reset_stats() -> void:
	event_counts.clear()
	recent_events.clear()
	_last_play_ms.clear()


func stop_all() -> void:
	for tween in _voice_tweens.values():
		if tween != null:
			tween.kill()
	_voice_tweens.clear()
	for tween in _ambient_tweens.values():
		if tween != null:
			tween.kill()
	_ambient_tweens.clear()
	if _bgm_fade_tween != null:
		_bgm_fade_tween.kill()
	if _bgm_duck_tween != null:
		_bgm_duck_tween.kill()
	for i in range(_pool.size()):
		_pool[i].stop()
		_pool[i].stream = null
		_voice_event[i] = &""
	for layer_id: StringName in _ambient_players:
		_ambient_players[layer_id].stop()
		_ambient_players[layer_id].stream = null
		_ambient_active[layer_id] = false
	for bgm in _bgm_players:
		bgm.stop()
		bgm.stream = null
	current_bgm = &""
	_stream_cache.clear()


func _apply_pause_state(paused: bool) -> void:
	for i in range(_pool.size()):
		if _voice_pausable[i] and (_pool[i].playing or _pool[i].stream_paused):
			_pool[i].stream_paused = paused
	for layer_id: StringName in _ambient_players:
		var amb := _ambient_players[layer_id]
		if _ambient_active.get(layer_id, false):
			amb.stream_paused = paused
	_refresh_bgm_volume(0.18)


func _effective_bgm_db() -> float:
	return _bgm_base_db + _bgm_duck_db + (-7.0 if _was_paused else 0.0)


func _refresh_bgm_volume(fade_s: float) -> void:
	if current_bgm.is_empty() or _has_running_tween(_bgm_fade_tween):
		return
	var active_bgm := _bgm_players[_bgm_slot]
	if not active_bgm.playing:
		return
	var target := _effective_bgm_db()
	if fade_s <= 0.01:
		active_bgm.volume_db = target
	else:
		var tween := create_tween().set_ignore_time_scale(true)
		tween.tween_property(active_bgm, "volume_db", target, fade_s)


func _acquire_voice() -> int:
	for i in range(_pool.size()):
		if not _pool[i].playing and not _pool[i].stream_paused:
			return i
	var oldest_idx := 0
	var oldest_time := _voice_started_ms[0]
	for i in range(1, _pool.size()):
		if _voice_started_ms[i] < oldest_time:
			oldest_time = _voice_started_ms[i]
			oldest_idx = i
	return oldest_idx


func _oldest_voice(indices: Array[int]) -> int:
	var best := indices[0]
	var best_time := _voice_started_ms[best]
	for idx in indices:
		if _voice_started_ms[idx] < best_time:
			best_time = _voice_started_ms[idx]
			best = idx
	return best


func _pick_variant(event_id: StringName, count: int, explicit: int) -> int:
	if explicit >= 0:
		return clampi(explicit, 0, count - 1)
	if count <= 1:
		return 0
	var prev: int = _last_variant.get(event_id, -1)
	var chosen := _rng.randi_range(0, count - 1)
	if chosen == prev:
		chosen = (chosen + _rng.randi_range(1, count - 1)) % count
	_last_variant[event_id] = chosen
	return chosen


func _pick_pitch(event_id: StringName, spec: Dictionary) -> float:
	var steps: Array = spec.get("pitch_steps", [])
	if not steps.is_empty():
		var prev: int = _last_pitch_index.get(event_id, -1)
		var idx := _rng.randi_range(0, steps.size() - 1)
		if steps.size() > 1 and idx == prev:
			idx = (idx + 1) % steps.size()
		_last_pitch_index[event_id] = idx
		return float(steps[idx])
	var jitter := float(spec.get("pitch_jitter", 0.0))
	if jitter > 0.0:
		return 1.0 + _rng.randf_range(-jitter, jitter)
	return 1.0


func _load_stream(path: String, looping: bool) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	if not ResourceLoader.exists(path, "AudioStream"):
		return null
	var stream := load(path) as AudioStream
	if stream == null:
		return null
	if looping and stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_stream_cache[path] = stream
	return stream


func _has_running_tween(tween: Variant) -> bool:
	return tween is Tween and (tween as Tween).is_running()


func _exit_tree() -> void:
	stop_all()
