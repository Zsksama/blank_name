extends RefCounted
## 升级价格及每档增量来自 56 号策划案，供数值联调。

enum Status { AVAILABLE, LOCKED, PURCHASED, UNAFFORDABLE }

const FORT_BASE_RANGE := 454.0
const FORT_REDUCTION_CAPS := [0.0, 0.05, 0.10, 0.20]
const FORT_REDUCTION_RANGES := [Vector2i.ZERO, Vector2i(1, 3), Vector2i(2, 5), Vector2i(3, 7)]
const FIELD_REPAIR_INTERVALS := [0.0, 20.0, 16.0, 12.0]
const FIELD_REPAIR_RATES := [0.0, 0.01, 0.015, 0.02]

const LINES := {
	"碉堡": ["A1", "A2", "A3", "A4", "A5"],
	"唬船": ["B1", "B2", "B3", "B4", "B5"],
	"经营": ["C1", "C2", "C3", "C4"],
}

const BRANCHES := {
	"A1": {"title": "堡体", "icon": "堡", "tiers": [
		{"cost": 2, "effects": {"fort_hp": 40}},
		{"cost": 4, "effects": {"fort_hp": 40}},
		{"cost": 4, "effects": {"fort_hp": 40}},
	]},
	"A2": {"title": "炮位", "icon": "砲", "tiers": [
		{"cost": 2, "effects": {"outer_cannons": 1}},
		{"cost": 3, "effects": {"water_gate_cannon": 1, "slot_cooldown_pct": 15}},
	]},
	"A3": {"title": "火炮", "icon": "火", "tiers": [
		{"cost": 2, "effects": {"fort_damage_pct": 10}},
		{"cost": 2, "effects": {"fort_damage_pct": 5, "fort_range_pct": 5}},
		{"cost": 3, "effects": {"fort_damage_pct": 5, "fort_range_pct": 5}},
	]},
	"A4": {"title": "望楼·目力", "icon": "目", "tiers": [
		{"cost": 2, "effects": {"watchtower_targets": 1}},
		{"cost": 2, "effects": {"watchtower_targets": 1}},
		{"cost": 3, "effects": {"watchtower_targets": 1}},
	]},
	"A5": {"title": "望楼·分析", "icon": "望", "tiers": [
		{"cost": 2, "effects": {"watchtower_damage_pct": 10}},
		{"cost": 2, "effects": {"watchtower_damage_pct": 15}},
		{"cost": 3, "effects": {"watchtower_damage_pct": 25}},
	]},
	"B1": {"title": "船体", "icon": "舟", "tiers": [
		{"cost": 1, "effects": {"ship_hp": 10}},
		{"cost": 2, "effects": {"ship_hp": 10}},
		{"cost": 2, "effects": {"ship_hp": 10}},
	]},
	"B2": {"title": "机动", "icon": "帆", "tiers": [
		{"cost": 2, "effects": {"ship_speed": 2, "lane_switch_ms": 100}},
		{"cost": 2, "effects": {"ship_speed": 2, "lane_switch_ms": 100}},
	]},
	"B3": {"title": "乡兵训练", "icon": "兵", "tiers": [
		{"cost": 2, "effects": {"boarding_power": 10}},
		{"cost": 2, "effects": {"boarding_power": 10}},
		{"cost": 3, "effects": {"boarding_power": 20, "defeats_left": 1}},
	]},
	"B4": {"title": "船炮", "icon": "炮", "tiers": [
		{"cost": 3, "effects": {"player_damage_pct": 10}},
		{"cost": 5, "effects": {"player_damage_pct": 15}},
	]},
	"B5": {"title": "军中工匠", "icon": "工", "tiers": [
		{"cost": 2, "effects": {"field_repair_rank": 1}},
		{"cost": 2, "effects": {"field_repair_rank": 1}},
		{"cost": 2, "effects": {"field_repair_rank": 1}},
	]},
	"C1": {"title": "市集", "icon": "市", "tiers": [
		{"cost": 1, "effects": {"entry_materials": 2}},
		{"cost": 2, "effects": {"entry_materials": 2}},
		{"cost": 2, "effects": {"entry_materials": 1, "entry_light": 2}},
	]},
	"C2": {"title": "招募匠户", "icon": "匠", "currency": "materials", "tiers": [
		{"cost": 2, "research": 1}, {"cost": 4, "research": 2}, {"cost": 9, "research": 3},
		{"cost": 12, "research": 4}, {"cost": 15, "research": 5},
	]},
	"C3": {"title": "铸坊", "icon": "铸", "tiers": [
		{"cost": 2, "effects": {"forge_yield_pct": 10}},
		{"cost": 2, "effects": {"forge_yield_pct": 10}},
		{"cost": 3, "effects": {"forge_yield_pct": 10, "forge_batches": 1}},
	]},
	"C4": {"title": "修理", "icon": "修", "tiers": [
		{"cost": 1, "effects": {"repair_pct": 2}},
		{"cost": 2, "effects": {"repair_pct": 2}},
	]},
}


static func tier(id: String, rank: int) -> Dictionary:
	var tiers: Array = BRANCHES.get(id, {}).get("tiers", [])
	return tiers[rank - 1] if rank > 0 and rank <= tiers.size() else {}


static func rank_effects(id: String, rank: int) -> Dictionary:
	var totals := {}
	for current in range(1, rank + 1):
		var effects: Dictionary = tier(id, current).get("effects", {})
		for stat in effects:
			totals[stat] = totals.get(stat, 0) + effects[stat]
	return totals


static func battle_effects(ranks: Dictionary) -> Dictionary:
	var effects := {}
	for id in ranks:
		effects.merge(rank_effects(id, ranks[id]))
	return effects


static func fort_reduction_range(rank: int) -> Vector2i:
	return FORT_REDUCTION_RANGES[clampi(rank, 0, FORT_REDUCTION_RANGES.size() - 1)]


static func fort_reduction_cap(rank: int) -> float:
	return FORT_REDUCTION_CAPS[clampi(rank, 0, FORT_REDUCTION_CAPS.size() - 1)]


static func field_repair_interval(rank: int) -> float:
	return FIELD_REPAIR_INTERVALS[clampi(rank, 0, FIELD_REPAIR_INTERVALS.size() - 1)]


static func field_repair_rate(rank: int) -> float:
	return FIELD_REPAIR_RATES[clampi(rank, 0, FIELD_REPAIR_RATES.size() - 1)]


static func currency(id: String) -> String:
	return BRANCHES[id].get("currency", "research")


static func exact_scale_cost(base_cost: int, multiplier: float) -> float:
	if base_cost <= 0 or multiplier <= 1.0:
		return float(base_cost)
	return roundf(float(base_cost) * multiplier * 1000.0) / 1000.0


static func scale_cost(base_cost: int, multiplier: float) -> int:
	return floori(exact_scale_cost(base_cost, multiplier) + 0.0001)


static func exact_cost(state: Dictionary, id: String, rank: int) -> float:
	var level := tier(id, rank)
	if level.is_empty():
		return 0.0
	var multiplier: float = float(state.get("cost_multiplier", 1.0)) if state.get("difficulty", "") == "inferno" else 1.0
	return exact_scale_cost(int(level.cost), multiplier)


static func cost(state: Dictionary, id: String, rank: int) -> int:
	return floori(exact_cost(state, id, rank) + 0.0001)


static func status(state: Dictionary, id: String, rank: int) -> Status:
	var level := tier(id, rank)
	if level.is_empty():
		return Status.LOCKED
	var bought: int = state.upgrade_ranks.get(id, 0)
	if rank <= bought:
		return Status.PURCHASED
	if rank != bought + 1:
		return Status.LOCKED
	var curr := currency(id)
	var debt_map: Variant = state.get("cost_debt", {})
	var debt := float(debt_map.get(curr, 0.0)) if debt_map is Dictionary else 0.0
	var balance := maxf(0.0, float(state[curr]) - debt)
	return Status.AVAILABLE if balance + 0.0001 >= exact_cost(state, id, rank) else Status.UNAFFORDABLE


static func caption(id: String, rank: int) -> String:
	var effects: Dictionary = tier(id, rank).get("effects", {})
	match id:
		"A1": return "耐久 +%d" % effects.fort_hp
		"A2": return "增加炮位"
		"A3": return ["增伤", "增伤扩程", "火炮强化"][rank - 1]
		"A4": return "锁定 +%d" % effects.watchtower_targets
		"A5": return "加伤 +%d%%" % effects.watchtower_damage_pct
		"B1": return "各部位 +%d" % effects.ship_hp
		"B2": return "提速快换道"
		"B3": return "战力 +%d" % effects.boarding_power
		"B4": return "炮伤 +%d%%" % effects.player_damage_pct
		"B5": return ["20秒修1%", "16秒修1.5%", "12秒修2%"][rank - 1]
		"C1": return "材料 +%d" % effects.entry_materials
		"C2": return "研 +%d" % tier(id, rank).research
		"C3": return "多铸一批" if effects.has("forge_batches") else "产量 +%d%%" % effects.forge_yield_pct
		"C4": return "修复加成"
	return ""
