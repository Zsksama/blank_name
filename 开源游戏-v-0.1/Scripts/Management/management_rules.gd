extends RefCounted

enum Stage { STORY, REGULAR, REPAIR, FORGE, UPGRADE, COMPLETE, BATTLE, FINISHED }

const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")
const CampaignStory := preload("res://Scripts/Combat/campaign_story.gd")
const CAMPAIGN_BATTLES := 7

const STAGE_IDS := ["story", "regular", "repair", "forge", "upgrade"]
const STAGE_TITLES := ["剧情展示", "经营", "修理", "铸造", "升级"]
const AMMO_NAMES := {"round": "实心弹", "chain": "破帆弹", "grape": "爆炸弹"}
const PART_NAMES := {"hull": "舰体", "rigging": "帆索", "guns": "火炮", "rudder": "舵", "ram": "撞角"}
const PART_SHORT_NAMES := {"hull": "舰", "rigging": "帆", "guns": "炮", "rudder": "舵", "ram": "撞"}

# 策划占位数值，供后续统一调参。
const INITIAL_AMMO := {"round": 20, "chain": 30, "grape": 10}
const INITIAL_STOCK := {"materials": 4, "research": 1, "ammo": INITIAL_AMMO}
const REPAIR_COST := 1
const REPAIR_PERCENT := 5
const FORGE_COST := 1
const FORGE_BATCH_LIMIT := 1
const FORGE_BASE_AMMO := {"round": 8, "chain": 12, "grape": 4}
const CHAIN_FORGE_YIELD_PERCENT := 70
const GRAPE_FORGE_YIELD_PERCENT := 50
const FORGE_ONE_WAY_SECONDS := 0.6
const FORGE_GREEN_WIDTH := 0.12
const FORGE_YELLOW_WIDTH := 0.12 # 单侧
const FORGE_GREEN_BONUS := 50
const FORGE_YELLOW_BONUS := 25

const SEASON_REWARDS := [
	{"materials": 2},
	{"light": 5},
	{"ammo": {"chain": 3}},
	{"materials": 2},
	{"light": 5},
	{"ammo": {"round": 3}},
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
}

const LIGHT_TIERS := [
	{"id": "faint", "title": "渺茫", "minimum": 0, "recommendation": "mobilize",
		"income": {"materials": 4, "research": 2, "ammo": {"round": 1, "chain": 1}}},
	{"id": "warm", "title": "温和", "minimum": 35, "recommendation": "rest",
		"income": {"materials": 7, "research": 3, "ammo": {"round": 2, "chain": 1, "grape": 1}}},
	{"id": "bright", "title": "明亮", "minimum": 70, "recommendation": "trade",
		"income": {"materials": 10, "research": 4, "ammo": {"round": 3, "chain": 2, "grape": 1}}},
]
const DIFFICULTIES := {
	"easy": {"light": 75, "defeats_left": 3, "fort_auto_repair": 32},
	"normal": {"light": 60, "defeats_left": 2, "fort_auto_repair": 24},
	"hard": {"light": 45, "defeats_left": 1, "fort_auto_repair": 16},
	"inferno": {"light": 45, "defeats_left": 1, "fort_auto_repair": 16},
}
const INFERNO_DIFFICULTY := "inferno"
const INFERNO_MIN_MULTIPLIER := 1.1
const INFERNO_MAX_MULTIPLIER := 2.0
const INFERNO_STEP := 0.1
const INFERNO_DEFAULT_MULTIPLIER := 1.1
const SETTINGS_PATH := "user://settings.cfg"
const INFERNO_UNLOCK_SECTION := "progress"
const INFERNO_UNLOCK_KEY := "inferno_unlocked"
const SHIP_BASE_HP := {"hull": 100, "rigging": 60, "guns": 60, "rudder": 40, "ram": 40}
const FORT_BASE_HP := 200
const FORT_AUTO_REPAIR_BY_BATTLE: Dictionary[int, int] = {}
const BALANCES := ["materials", "research"]
const CHANGING_SCALARS := [
	"materials", "research", "light", "ship_level", "fort_level", "fort_hp", "defeats_left",
]


static func resolve_inferno_multiplier(difficulty: String, value: float) -> float:
	if difficulty != INFERNO_DIFFICULTY:
		return 1.0
	var clamped := clampf(value, INFERNO_MIN_MULTIPLIER, INFERNO_MAX_MULTIPLIER)
	return roundf(clamped * 10.0) / 10.0


static func cost_multiplier(state: Dictionary) -> float:
	return resolve_inferno_multiplier(str(state.get("difficulty", "")), float(state.get("cost_multiplier", 1.0)))


static func enemy_hull_multiplier(state: Dictionary) -> float:
	return resolve_inferno_multiplier(str(state.get("difficulty", "")), float(state.get("enemy_hull_multiplier", 1.0)))


static func scaled_cost(state: Dictionary, base_cost: int) -> int:
	return Upgrades.scale_cost(base_cost, cost_multiplier(state))


static func repair_cost(state: Dictionary) -> int:
	return scaled_cost(state, REPAIR_COST)


static func forge_batch_cost(state: Dictionary, count: int) -> int:
	return scaled_cost(state, maxi(0, count) * FORGE_COST)


static func is_inferno_unlocked(path: String = SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	return bool(cfg.get_value(INFERNO_UNLOCK_SECTION, INFERNO_UNLOCK_KEY, false))


static func unlock_inferno(path: String = SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	if bool(cfg.get_value(INFERNO_UNLOCK_SECTION, INFERNO_UNLOCK_KEY, false)):
		return
	cfg.set_value(INFERNO_UNLOCK_SECTION, INFERNO_UNLOCK_KEY, true)
	cfg.save(path)


static func light_tier(light: int) -> Dictionary:
	for index in range(LIGHT_TIERS.size() - 1, 0, -1):
		if light >= LIGHT_TIERS[index].minimum:
			return LIGHT_TIERS[index]
	return LIGHT_TIERS[0]


static func season_for(battle_id: int) -> Dictionary:
	var index := clampi(battle_id - 1, 0, SEASON_REWARDS.size() - 1)
	var story := CampaignStory.seasonal_card(index + 1)
	return {"date": story.date, "title": story.title, "story": story.text, "reward": SEASON_REWARDS[index]}


static func ship_caps(level: int) -> Dictionary:
	var caps := SHIP_BASE_HP.duplicate()
	var added: int = Upgrades.rank_effects("B1", level - 1).get("ship_hp", 0)
	for part in SHIP_BASE_HP:
		caps[part] += added
	return caps


static func fort_cap(level: int) -> int:
	return FORT_BASE_HP + Upgrades.rank_effects("A1", level - 1).get("fort_hp", 0)


static func auto_fort_repair(state: Dictionary, battle_id: int) -> int:
	var default_amount: int = DIFFICULTIES[state.difficulty].fort_auto_repair
	var amount: int = FORT_AUTO_REPAIR_BY_BATTLE.get(battle_id, default_amount)
	return mini(amount, fort_cap(state.fort_level) - state.fort_hp)


static func option(event: String, choice: String) -> Dictionary:
	for candidate in OPTIONS.get(event, []):
		if candidate.id == choice:
			return candidate
	return {}


static func port_income(state: Dictionary) -> Dictionary:
	var income: Dictionary = light_tier(state.light).income.duplicate()
	var market := Upgrades.rank_effects("C1", state.upgrade_ranks.get("C1", 0))
	income.materials += market.get("entry_materials", 0)
	income.light = market.get("entry_light", 0)
	return income


static func apply_regular(state: Dictionary, selected: Dictionary) -> Dictionary:
	var is_recommended: bool = selected.id == light_tier(state.light).recommendation
	add_resources(state, selected.yield)
	if not is_recommended:
		return {}
	var before_bonus := state.duplicate(true)
	add_resources(state, selected.bonus)
	return changes_between(before_bonus, state)


static func repair_delta(state: Dictionary, target: String) -> Dictionary:
	var rate := repair_percent(state) / 100.0
	match target:
		"ship":
			var caps := ship_caps(state.ship_level)
			var gains := {}
			for part in caps:
				var healed := _repair_amount(state.ship_hp[part], caps[part], rate)
				if healed > 0:
					gains[part] = healed
			return {} if gains.is_empty() else {"ship_hp": gains}
		"fort":
			var healed := _repair_amount(state.fort_hp, fort_cap(state.fort_level), rate)
			return {"fort_hp": healed} if healed > 0 else {}
	return {}


static func repair_percent(state: Dictionary) -> int:
	return REPAIR_PERCENT + Upgrades.rank_effects("C4", state.upgrade_ranks.get("C4", 0)).get("repair_pct", 0)


static func _repair_amount(current: int, cap: int, rate: float) -> int:
	return mini(cap - current, roundi(cap * rate))


static func forge_limit(state: Dictionary) -> int:
	return FORGE_BATCH_LIMIT + Upgrades.rank_effects("C3", state.upgrade_ranks.get("C3", 0)).get("forge_batches", 0)


static func forge_yield(state: Dictionary, kind: String, bonus_percent: int = 0) -> int:
	var output: int = Upgrades.rank_effects("C3", state.upgrade_ranks.get("C3", 0)).get("forge_yield_pct", 0)
	var ammo_percent := 100
	if kind == "chain":
		ammo_percent = CHAIN_FORGE_YIELD_PERCENT
	elif kind == "grape":
		ammo_percent = GRAPE_FORGE_YIELD_PERCENT
	@warning_ignore("integer_division")
	return int(FORGE_BASE_AMMO[kind]) * (100 + output) * (100 + bonus_percent) * ammo_percent / 1_000_000


static func forge_bonus_percent(position: float) -> int:
	var green_start := (1.0 - FORGE_GREEN_WIDTH) * 0.5
	if position >= green_start and position <= 1.0 - green_start:
		return FORGE_GREEN_BONUS
	var yellow_start := green_start - FORGE_YELLOW_WIDTH
	if position >= yellow_start and position <= 1.0 - yellow_start:
		return FORGE_YELLOW_BONUS
	return 0


static func apply_upgrade(state: Dictionary, branch: String, rank: int, upgrade: Dictionary) -> void:
	state[Upgrades.currency(branch)] -= Upgrades.cost(state, branch, rank)
	state.research += upgrade.get("research", 0)
	state.upgrade_ranks[branch] = rank
	var effects: Dictionary = upgrade.get("effects", {})
	state.defeats_left += effects.get("defeats_left", 0)
	if branch == "A1":
		state.fort_level = rank + 1
		state.fort_hp += effects.fort_hp
	elif branch == "B1":
		state.ship_level = rank + 1
		for part in state.ship_hp:
			state.ship_hp[part] += effects.ship_hp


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
