extends RefCounted

enum Stage { STORY, REGULAR, REPAIR, FORGE, UPGRADE, COMPLETE, BATTLE }

const STAGE_IDS := ["story", "regular", "repair", "forge", "upgrade"]
const STAGE_TITLES := ["剧情展示", "经营", "修理", "铸造", "升级"]
const AMMO_NAMES := {"round": "实心弹", "chain": "破帆弹", "grape": "爆炸弹"}
const PART_NAMES := {"hull": "舰体", "rigging": "帆索", "guns": "火炮"}

# 策划占位数值，供后续统一调参。
const INITIAL_AMMO := {"round": 20, "chain": 30, "grape": 10}
const INITIAL_STOCK := {"materials": 4, "research": 1, "ammo": INITIAL_AMMO}
const REPAIR_COST := 1
const REPAIR_FRACTION := 0.05
const FORGE_COST := 1
## 每铸造一次后，下一批的单种材料成本乘以此倍数（本轮内累计，进入下一轮重置）。
const FORGE_COST_GROWTH := 2
const FORGE_BASE_AMMO := {"round": 8, "chain": 12, "grape": 4}
const FORGE_ONE_WAY_SECONDS := 0.6
const FORGE_GREEN_WIDTH := 0.12
const FORGE_YELLOW_WIDTH := 0.12 # 单侧
const FORGE_GREEN_BONUS := 50
const FORGE_YELLOW_BONUS := 25

# 正式文案由文化考据组提供。
const SEASON_CARDS := [
	{
		"date": "正月初一至初二", "title": "抬关老爷",
		"story": "鼓声响过街口，乡人抬着关老爷巡街。",
		"reward": {"materials": 2},
	},
	{
		"date": "立春", "title": "煨春",
		"story": "乡人烧起樟叶，煮好春茶，迎接新岁。",
		"reward": {"light": 5},
	},
	{
		"date": "三月初八", "title": "东瓯王庙官祭",
		"story": "乡人聚在东瓯王庙前，等候礼官行祭。",
		"reward": {"ammo": {"round": 3}},
	},
	{
		"date": "五月初五", "title": "端午竞渡",
		"story": "龙舟循着鼓声出发，两岸聚满看竞渡的乡亲。",
		"reward": {"materials": 2},
	},
	{
		"date": "冬至", "title": "盐场迎神祭",
		"story": "冬至海风紧，盐场灶户聚在一处迎神。",
		"reward": {"light": 5},
	},
]

const OPTIONS := {
	"regular": [
		{
			"id": "mobilize", "title": "积极备战", "description": "调集人手往炮台运弹，清点火药与备件。",
			"yield": {"materials": 4, "research": 2, "ammo": {"round": 6, "chain": 9, "grape": 3}},
			"bonus": {"ammo": {"round": 2}},
		},
		{
			"id": "rest", "title": "平安度日", "description": "暂停加派差役，让船户修网归家，点亮街巷。",
			"yield": {"materials": 5, "research": 5, "light": 10, "ammo": {"round": 3, "chain": 5, "grape": 1}},
			"bonus": {"research": 1},
		},
		{
			"id": "trade", "title": "大力经营", "description": "重开货仓与集市，召回歇业的商贩和手工匠。",
			"yield": {"materials": 13, "research": 3, "ammo": {"round": 3, "chain": 5, "grape": 1}},
			"bonus": {"materials": 2},
		},
	],
	"upgrade": [
		{
			"id": "upgrade_ship", "title": "升级战船", "description": "加固肋骨与帆桁，提高各部位耐久上限。",
			"asset": "ship", "costs": {"research": 4},
		},
		{
			"id": "upgrade_fort", "title": "升级碉堡", "description": "增设炮位，重砌外墙，提高碉堡耐久上限。",
			"asset": "fort", "costs": {"research": 5},
		},
		{"id": "skip", "title": "暂缓升级", "description": "留存研究点，继续使用现有图样。"},
	],
}

const LIGHT_TIERS := [
	{"id": "faint", "title": "渺茫", "minimum": 0, "recommendation": "mobilize"},
	{"id": "warm", "title": "温和", "minimum": 35, "recommendation": "rest"},
	{"id": "bright", "title": "明亮", "minimum": 70, "recommendation": "trade"},
]
const DIFFICULTIES := {
	"easy": {"light": 75, "defeats_left": 3, "fort_auto_repair": 16},
	"normal": {"light": 60, "defeats_left": 2, "fort_auto_repair": 12},
	"hard": {"light": 45, "defeats_left": 1, "fort_auto_repair": 8},
}
const SHIP_BASE_HP := {"hull": 100, "rigging": 80, "guns": 60}
const SHIP_HP_PER_LEVEL := 10
const FORT_BASE_HP := 100
const FORT_HP_PER_LEVEL := 20
const MAX_LEVEL := 3
const FORT_AUTO_REPAIR_BY_BATTLE: Dictionary[int, int] = {}
const BALANCES := ["materials", "research"]
const CHANGING_SCALARS := [
	"materials", "research", "light", "ship_level", "fort_level", "fort_hp", "defeats_left",
]


static func light_tier(light: int) -> Dictionary:
	for index in range(LIGHT_TIERS.size() - 1, 0, -1):
		if light >= LIGHT_TIERS[index].minimum:
			return LIGHT_TIERS[index]
	return LIGHT_TIERS[0]


static func season_for(battle_id: int) -> Dictionary:
	return SEASON_CARDS[clampi(battle_id - 1, 0, SEASON_CARDS.size() - 1)]


static func ship_caps(level: int) -> Dictionary:
	var caps := {}
	for part in SHIP_BASE_HP:
		caps[part] = SHIP_BASE_HP[part] + (level - 1) * SHIP_HP_PER_LEVEL
	return caps


static func fort_cap(level: int) -> int:
	return FORT_BASE_HP + (level - 1) * FORT_HP_PER_LEVEL


static func auto_fort_repair(state: Dictionary, battle_id: int) -> int:
	var default_amount: int = DIFFICULTIES[state.difficulty].fort_auto_repair
	var amount: int = FORT_AUTO_REPAIR_BY_BATTLE.get(battle_id, default_amount)
	return mini(amount, fort_cap(state.fort_level) - state.fort_hp)


static func option(event: String, choice: String) -> Dictionary:
	for candidate in OPTIONS.get(event, []):
		if candidate.id == choice:
			return candidate
	return {}


static func option_available(event: String, choice: String, state: Dictionary) -> bool:
	var selected := option(event, choice)
	if selected.is_empty():
		return false
	if event == "upgrade" and choice != "skip":
		return state[selected.asset + "_level"] < MAX_LEVEL and state.research >= selected.costs.research
	return true


static func apply_regular(state: Dictionary, selected: Dictionary) -> Dictionary:
	var is_recommended: bool = selected.id == light_tier(state.light).recommendation
	add_resources(state, selected.yield)
	if not is_recommended:
		return {}
	var before_bonus := state.duplicate(true)
	add_resources(state, selected.bonus)
	return changes_between(before_bonus, state)


static func repair_delta(state: Dictionary, target: String) -> Dictionary:
	match target:
		"ship":
			var caps := ship_caps(state.ship_level)
			var gains := {}
			for part in caps:
				var healed := _repair_amount(state.ship_hp[part], caps[part])
				if healed > 0:
					gains[part] = healed
			return {} if gains.is_empty() else {"ship_hp": gains}
		"fort":
			var healed := _repair_amount(state.fort_hp, fort_cap(state.fort_level))
			return {"fort_hp": healed} if healed > 0 else {}
	return {}


static func _repair_amount(current: int, cap: int) -> int:
	return mini(cap - current, roundi(cap * REPAIR_FRACTION))


static func forge_bonus_percent(position: float) -> int:
	var green_start := (1.0 - FORGE_GREEN_WIDTH) * 0.5
	if position >= green_start and position <= 1.0 - green_start:
		return FORGE_GREEN_BONUS
	var yellow_start := green_start - FORGE_YELLOW_WIDTH
	if position >= yellow_start and position <= 1.0 - yellow_start:
		return FORGE_YELLOW_BONUS
	return 0


static func apply_upgrade(state: Dictionary, selected: Dictionary) -> void:
	if selected.id == "skip":
		return
	state.research -= selected.costs.research
	if selected.asset == "fort":
		state.fort_level += 1
		state.fort_hp += FORT_HP_PER_LEVEL
	else:
		state.ship_level += 1
		for part in state.ship_hp:
			state.ship_hp[part] += SHIP_HP_PER_LEVEL


static func add_resources(state: Dictionary, gains: Dictionary) -> void:
	for key in BALANCES:
		state[key] += gains.get(key, 0)
	state.light = clampi(state.light + gains.get("light", 0), 0, 100)
	var ammo: Dictionary = gains.get("ammo", {})
	for kind in ammo:
		state.ammo[kind] += ammo[kind]


static func changes_between(before: Dictionary, after: Dictionary) -> Dictionary:
	var changes := {}
	for key in CHANGING_SCALARS:
		var change: int = after[key] - before[key]
		if change != 0:
			changes[key] = change
	for group in ["ammo", "ship_hp"]:
		var group_changes := {}
		for key in before[group]:
			var change: int = after[group][key] - before[group][key]
			if change != 0:
				group_changes[key] = change
		if not group_changes.is_empty():
			changes[group] = group_changes
	return changes