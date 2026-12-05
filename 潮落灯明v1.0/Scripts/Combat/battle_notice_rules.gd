extends RefCounted
## 71 · 战斗语音文本表 v1，按调试轮播顺序排列。

const TEXT := {
	&"A1": "贼船出没",
	&"A2": "贼人攻城",
	&"A3": "百姓莫怕，城有咱守",
	&"A4": "台已半圮",
	&"A5": "城陷矣",
	&"A6": "谢天，贼兵大败",
	&"B1-1": "贼帆打烂了",
	&"B1-2": "贼船吃不上风了",
	&"B2-1": "贼火器打废了",
	&"B2-2": "它还不了手，快打",
	&"B2-3": "好准，这船没牙了",
	&"B3-1": "沉了一只贼船",
	&"B3-2": "水进船翻，沉得好",
	&"B3-3": "军声大振，莫停手",
	&"C1-1": "头儿，咱帆破了",
	&"C1-2": "帆漏风了，快摇橹",
	&"C1-3": "护住桅杆，帆裂了",
	&"C2-1": "头儿，咱炮坏了",
	&"C2-2": "放不出炮了，快避",
	&"D1-1": "望楼盯紧这只了",
	&"D1-2": "看我指处，专打这只",
	&"D2-2": "贼怯了，掉头退了",
	&"D3-1": "炮弹空了，快换弹",
	&"D3-2": "炮子光了，先靠堡炮",
	&"D4-1": "贼摸到墙根了，拦住",
	&"D4-2": "各守信地，贼靠墙了",
	&"D5-1": "打短了，往高里抬",
	&"D5-2": "飞高了，压低再放",
	&"D6-1": "开水门，义兵来集",
	&"D6-2": "新船出闸，再来杀贼",
	&"E1": "贼首大船来了，盯紧",
	&"E2-1": "头儿快躲，贼首要放炮",
	&"E3-1": "好，贼首那炮没响",
	&"E3-2": "贼首炮废，趁势死打",
	&"I1": "长蛇阵！贼船连成一串",
	&"I2": "蝴蝶阵！贼分几路来了",
	&"I3": "船沉了！回水门换船",
	&"F1": "这贼船没见过，留神",
	&"G1-1": "城头义兵都在，放心",
	&"G1-2": "炮正热着，接着放",
	&"G1-3": "潮退了，贼船待不住",
	&"G2-1": "贼近了就打，莫等",
	&"G2-3": "稳住，各守信地",
	&"G3-1": "看身后，灯还亮着",
	&"G3-2": "人在垛口，城就立着",
	&"G3-3": "再撑一阵，贼快退了",
	&"boarding_approach": "贴近贼船，便能接舷",
}

const IMPORTANT := [&"A1", &"A2", &"A4", &"A5", &"I1", &"I2"]
const BATTLE_ONCE := [&"A1", &"A2", &"A6", &"D2-2", &"E1", &"I1", &"I2", &"boarding_approach"]
const EVENT_VARIANTS := {
	&"B1": [&"B1-1", &"B1-2"],
	&"B2": [&"B2-1", &"B2-2", &"B2-3"],
	&"B3": [&"B3-1", &"B3-2", &"B3-3"],
	&"C1": [&"C1-1", &"C1-2", &"C1-3"],
	&"C2": [&"C2-1", &"C2-2"],
	&"D1": [&"D1-1", &"D1-2"],
	&"D3": [&"D3-1", &"D3-2"],
	&"D4": [&"D4-1", &"D4-2"],
	&"D6": [&"D6-1", &"D6-2"],
	&"E3": [&"E3-1", &"E3-2"],
}
const GROUP_COOLDOWNS := {&"B3": 15.0, &"D1": 15.0, &"D3": 30.0, &"D4": 20.0, &"D5": 20.0}
const IDLE_HEALTHY := [&"G1-1", &"G1-2", &"G1-3"]
const IDLE_DAMAGED := [&"G2-1", &"G2-3"]
const IDLE_CRITICAL := [&"G3-1", &"G3-2", &"G3-3"]
const MIN_SPACING := 1.5
const LINE_COOLDOWN := 20.0

var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _next_idle_at := 0.0
var _stopped := false
var _shown_times: Array[float] = []
var _last_line_at: Dictionary[StringName, float] = {}
var _last_group_at: Dictionary[StringName, float] = {}
var _seen_once: Dictionary[StringName, bool] = {}


func _init() -> void:
	_rng.randomize()
	_reset_idle()


func request(topic: StringName) -> StringName:
	if _stopped or topic == &"D5-2" or String(topic).begins_with("G"):
		return &""
	if not TEXT.has(topic) and not EVENT_VARIANTS.has(topic):
		return &""
	if _seen_once.has(topic):
		return &""

	var candidates: Array = EVENT_VARIANTS.get(topic, [topic])
	var group := StringName(String(topic).get_slice("-", 0))
	var id := _select(candidates, group)
	if id != &"":
		if BATTLE_ONCE.has(id):
			_seen_once[id] = true
		_reset_idle()
	return id


func advance(delta: float, fort_hp: int) -> StringName:
	if _stopped:
		return &""
	_clock += delta
	if _clock < _next_idle_at:
		return &""
	# A suppressed idle draw is discarded, so it still begins a new interval.
	_reset_idle()
	if fort_hp <= 50:
		return _select(IDLE_CRITICAL)
	if fort_hp <= 120:
		return _select(IDLE_DAMAGED)
	return _select(IDLE_HEALTHY)


func stop() -> void:
	_stopped = true


func _reset_idle() -> void:
	_next_idle_at = _clock + _rng.randf_range(6.0, 12.0)


func _select(candidates: Array, group: StringName = &"") -> StringName:
	while not _shown_times.is_empty() and _clock >= _shown_times[0] + 30.0:
		_shown_times.pop_front()
	if _shown_times.size() >= 4:
		return &""
	if _shown_times.size() >= 2 and _clock < _shown_times[-2] + 10.0:
		return &""
	if not _shown_times.is_empty() and _clock < _shown_times[-1] + MIN_SPACING:
		return &""
	var group_cooldown: float = GROUP_COOLDOWNS.get(group, 0.0)
	if _clock < _last_group_at.get(group, -INF) + group_cooldown:
		return &""

	var available: Array[StringName] = []
	for id: StringName in candidates:
		if _clock >= _last_line_at.get(id, -INF) + LINE_COOLDOWN:
			available.append(id)
	if available.is_empty():
		return &""
	var id := available[_rng.randi_range(0, available.size() - 1)]
	_shown_times.append(_clock)
	_last_line_at[id] = _clock
	if group_cooldown > 0.0:
		_last_group_at[group] = _clock
	return id
