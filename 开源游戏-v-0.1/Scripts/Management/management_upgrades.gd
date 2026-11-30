extends RefCounted
## 升级价格及每档增量来自 56 号策划案，供数值联调。

enum Status { AVAILABLE, LOCKED, PURCHASED, UNAFFORDABLE }

const LINES := {
	"碉堡": ["A1", "A2", "A3", "A4", "A5"],
	"唬船": ["B1", "B2", "B3"],
	"经营": ["C1", "C2", "C3", "C4"],
}

const BRANCHES := {
	"A1": {"title": "堡体", "icon": "堡", "tiers": [
		{"cost": 3, "effects": {"fort_hp": 40}},
		{"cost": 4, "effects": {"fort_hp": 40}},
		{"cost": 5, "effects": {"fort_hp": 40}},
	]},
	"A2": {"title": "炮位", "icon": "砲", "tiers": [
		{"cost": 5, "effects": {"outer_cannons": 1}},
		{"cost": 7, "effects": {"slot_cooldown_pct": 30}},
	]},
	"A3": {"title": "火炮", "icon": "火", "tiers": [
		{"cost": 4, "effects": {"fort_damage_pct": 10}},
		{"cost": 6, "effects": {"fort_damage_pct": 10, "fort_range_pct": 10}},
		{"cost": 8, "effects": {"fort_damage_pct": 10, "fort_range_pct": 10, "fort_cooldown_pct": 10}},
	]},
	"A4": {"title": "望楼·目力", "icon": "目", "tiers": [
		{"cost": 4, "effects": {"watchtower_targets": 1}},
		{"cost": 6, "effects": {"watchtower_targets": 1}},
		{"cost": 8, "effects": {"watchtower_targets": 1}},
	]},
	"A5": {"title": "望楼·分析", "icon": "望", "tiers": [
		{"cost": 4, "effects": {"watchtower_damage_pct": 10}},
		{"cost": 6, "effects": {"watchtower_damage_pct": 15}},
		{"cost": 8, "effects": {"watchtower_damage_pct": 25}},
	]},
	"B1": {"title": "船体", "icon": "舟", "tiers": [
		{"cost": 3, "effects": {"ship_hp": 10}},
		{"cost": 4, "effects": {"ship_hp": 10}},
		{"cost": 5, "effects": {"ship_hp": 10}},
	]},
	"B2": {"title": "机动", "icon": "帆", "tiers": [
		{"cost": 4, "effects": {"ship_speed": 2, "lane_switch_ms": 100}},
		{"cost": 6, "effects": {"ship_speed": 2, "lane_switch_ms": 100}},
	]},
	"B3": {"title": "乡兵训练", "icon": "兵", "tiers": [
		{"cost": 4, "effects": {"boarding_power": 10}},
		{"cost": 6, "effects": {"boarding_power": 10}},
		{"cost": 8, "effects": {"boarding_power": 20, "defeats_left": 1}},
	]},
	"C1": {"title": "市集", "icon": "市", "tiers": [
		{"cost": 3, "effects": {"entry_materials": 2}},
		{"cost": 4, "effects": {"entry_materials": 3, "entry_light": 1}},
		{"cost": 5, "effects": {"entry_materials": 4, "entry_light": 1}},
	]},
	"C2": {"title": "招募匠户", "icon": "匠", "currency": "materials", "tiers": [
		{"cost": 2, "research": 1}, {"cost": 4, "research": 2}, {"cost": 6, "research": 3},
		{"cost": 7, "research": 4}, {"cost": 8, "research": 5},
	]},
	"C3": {"title": "铸坊", "icon": "铸", "tiers": [
		{"cost": 4, "effects": {"forge_yield_pct": 10}},
		{"cost": 5, "effects": {"forge_yield_pct": 10}},
		{"cost": 7, "effects": {"forge_yield_pct": 10, "forge_batches": 1}},
	]},
	"C4": {"title": "修理", "icon": "修", "tiers": [
		{"cost": 3, "effects": {"repair_pct": 2}},
		{"cost": 5, "effects": {"repair_pct": 2}},
	]},
}

const EFFECT_TEXT := {
	"fort_hp": "堡体耐久上限 +%d", "fort_damage_pct": "堡炮伤害 +%d%%",
	"fort_range_pct": "堡炮射程 +%d%%", "fort_cooldown_pct": "堡炮冷却 −%d%%",
	"watchtower_targets": "望楼可锁定船只 +%d", "watchtower_damage_pct": "标记船只全船受伤 +%d%%",
	"ship_hp": "战船各部位耐久上限 +%d", "ship_speed": "航速 +%d",
	"boarding_power": "乡兵战力 +%d", "defeats_left": "败场兜底 +%d 次",
	"entry_materials": "入港材料 +%d", "entry_light": "入港灯火 +%d",
	"forge_yield_pct": "铸造产量 +%d%%", "forge_batches": "每轮铸造次数 +%d",
	"repair_pct": "每次恢复 +%d 个百分点",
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


static func currency(id: String) -> String:
	return BRANCHES[id].get("currency", "research")


static func status(state: Dictionary, id: String, rank: int) -> Status:
	var level := tier(id, rank)
	if level.is_empty():
		return Status.LOCKED
	var bought: int = state.upgrade_ranks.get(id, 0)
	if rank <= bought:
		return Status.PURCHASED
	if rank != bought + 1:
		return Status.LOCKED
	return Status.AVAILABLE if state[currency(id)] >= level.cost else Status.UNAFFORDABLE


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
		"C1": return "材料 +%d" % effects.entry_materials
		"C2": return "研 +%d" % tier(id, rank).research
		"C3": return "多铸一批" if effects.has("forge_batches") else "产量 +%d%%" % effects.forge_yield_pct
		"C4": return "修复加成"
	return ""


static func description(id: String, rank: int) -> String:
	match id:
		"A2":
			return ("最上与最下航道各增加一门炮\n炮位合计 6 门" if rank == 1
				else "增加炮位\n火力约等效 9 门炮")
		"C2":
			var level := tier(id, rank)
			return "消耗 %d 材料，获得 %d 研究点\n每档全战役限购一次" % [level.cost, level.research]
	var increments := _effect_text(tier(id, rank).effects)
	if rank > 1:
		return "本档  %s\n累计  %s" % [increments, _effect_text(rank_effects(id, rank))]
	return increments


static func _effect_text(effects: Dictionary) -> String:
	var lines := PackedStringArray()
	for stat in effects:
		if stat == "lane_switch_ms":
			lines.append("换道 −%.1f 秒" % (effects[stat] / 1000.0))
		else:
			lines.append(EFFECT_TEXT[stat] % effects[stat])
	return " · ".join(lines)
