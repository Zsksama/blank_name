extends RefCounted

enum Stage { STORY, REGULAR, REPAIR, FORGE, UPGRADE, COMPLETE, BATTLE, FINISHED, DEFEAT }

const Upgrades := preload("res://Scripts/Management/management_upgrades.gd")
const CampaignStory := preload("res://Scripts/Combat/campaign_story.gd")
const CAMPAIGN_BATTLES := 7

const STAGE_IDS := ["story", "regular", "repair", "forge", "upgrade"]
const STAGE_TITLES := ["剧情展示", "经营", "修理", "铸造", "升级"]
const AMMO_NAMES := {"round": "实心弹", "chain": "绳链弹", "grape": "爆炸弹"}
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
			"yield": {"materials": 3, "research": 2, "light": 3, "ammo": {"round": 6, "chain": 9, "grape": 3}},
			"bonus": {"light": 5},
		},
		{
			"id": "rest", "title": "平安度日", "description": "暂停加派差役，让船户修网归家，点亮街巷。",
			"yield": {"materials": 5, "research": 5, "light": 5, "ammo": {"round": 3, "chain": 5, "grape": 1}},
			"bonus": {"light": 5},
		},
		{
			"id": "trade", "title": "大力经营", "description": "重开货仓与集市，召回歇业的商贩和手工匠。",
			"yield": {"materials": 7, "research": 3, "light": 3, "ammo": {"round": 3, "chain": 5, "grape": 1}},
			"bonus": {"light": 5},
		},
	],
}

const LIGHT_TIERS := [
	{"id": "faint", "title": "渺茫", "minimum": 0, "recommendation": "mobilize",
		"income": {"materials": 4, "research": 2, "ammo": {"round": 2, "chain": 4, "grape": 1}}},
	{"id": "warm", "title": "温和", "minimum": 35, "recommendation": "rest",
		"income": {"materials": 6, "research": 3, "ammo": {"round": 3, "chain": 6, "grape": 1}}},
	{"id": "bright", "title": "明亮", "minimum": 70, "recommendation": "trade",
		"income": {"materials": 8, "research": 5, "ammo": {"round": 4, "chain": 8, "grape": 2}}},
]
const DIFFICULTIES := {
	"easy": {"light": 75, "defeats_left": 3, "fort_auto_repair": 32},
	"normal": {"light": 60, "defeats_left": 2, "fort_auto_repair": 24},
	"hard": {"light": 45, "defeats_left": 1, "fort_auto_repair": 16},
	"inferno": {"light": 45, "defeats_left": 1, "fort_auto_repair": 16},
}
const ENEMY_BOARDING_MULTIPLIERS := {"easy": 0.9, "normal": 1.0, "hard": 1.1, "inferno": 1.1}
const INFERNO_DIFFICULTY := "inferno"
const INFERNO_MIN_MULTIPLIER := 1.1
const INFERNO_MAX_MULTIPLIER := 1.3
const INFERNO_STEP := 0.1
const INFERNO_DEFAULT_MULTIPLIER := 1.1
const COST_EPS := 0.0001
const SETTINGS_PATH := "user://settings.cfg"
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


static func empty_cost_debt() -> Dictionary:
	return {"materials": 0.0, "research": 0.0}


static func empty_repair_frac() -> Dictionary:
	return {"fort": 0.0, "ship": {"hull": 0.0, "rigging": 0.0, "guns": 0.0, "rudder": 0.0, "ram": 0.0}}


static func exact_scaled_cost(state: Dictionary, base_cost: int) -> float:
	return Upgrades.exact_scale_cost(base_cost, cost_multiplier(state))


static func scaled_cost(state: Dictionary, base_cost: int) -> int:
	return floori(exact_scaled_cost(state, base_cost) + COST_EPS)


static func exact_repair_cost(state: Dictionary) -> float:
	return exact_scaled_cost(state, REPAIR_COST)


static func repair_cost(state: Dictionary) -> int:
	return scaled_cost(state, REPAIR_COST)


static func exact_forge_batch_cost(state: Dictionary, count: int) -> float:
	return exact_scaled_cost(state, maxi(0, count) * FORGE_COST)


static func forge_batch_cost(state: Dictionary, count: int) -> int:
	return scaled_cost(state, maxi(0, count) * FORGE_COST)


static func cost_debt(state: Dictionary, currency: String) -> float:
	var debt_map: Variant = state.get("cost_debt", {})
	if debt_map is not Dictionary:
		return 0.0
	return clampf(float(debt_map.get(currency, 0.0)), 0.0, 1.0 - COST_EPS)


static func exact_balance(state: Dictionary, currency: String) -> float:
	var raw := float(state.get(currency, 0)) - cost_debt(state, currency)
	return maxf(0.0, roundf(raw * 1000.0) / 1000.0)


static func can_afford(state: Dictionary, currency: String, exact_cost: float) -> bool:
	return exact_balance(state, currency) + COST_EPS >= maxf(0.0, exact_cost)


static func charge_cost(state: Dictionary, currency: String, exact_cost: float) -> int:
	if exact_cost <= 0.0:
		return 0
	if not state.has("cost_debt") or state.cost_debt is not Dictionary:
		state["cost_debt"] = empty_cost_debt()
	var total := cost_debt(state, currency) + exact_cost
	var whole := floori(total + COST_EPS)
	var remainder := total - float(whole)
	remainder = 0.0 if remainder < COST_EPS else roundf(remainder * 1000.0) / 1000.0
	state[currency] = maxi(0, int(state[currency]) - whole)
	state.cost_debt[currency] = remainder
	return whole


static func format_decimal(value: float) -> String:
	var rounded := roundf(value * 10.0) / 10.0
	if absf(rounded - roundf(rounded)) < 0.005:
		return str(roundi(rounded))
	return "%.1f" % rounded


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


static func can_repair(state: Dictionary, target: String) -> bool:
	match target:
		"ship":
			var caps := ship_caps(state.ship_level)
			for part in caps:
				if int(state.ship_hp[part]) < int(caps[part]):
					return true
			return false
		"fort":
			return int(state.fort_hp) < fort_cap(state.fort_level)
	return false


static func repair_delta(state: Dictionary, target: String) -> Dictionary:
	var rate := repair_percent(state) / 100.0
	var frac: Dictionary = state.get("repair_frac", empty_repair_frac())
	match target:
		"ship":
			var caps := ship_caps(state.ship_level)
			var ship_frac: Dictionary = frac.get("ship", {})
			var gains := {}
			for part in caps:
				var res := accumulate_repair(int(state.ship_hp[part]), int(caps[part]),
					float(caps[part]) * rate, float(ship_frac.get(part, 0.0)))
				if int(res.gain) > 0:
					gains[part] = int(res.gain)
			return {} if gains.is_empty() else {"ship_hp": gains}
		"fort":
			var cap := fort_cap(state.fort_level)
			var res := accumulate_repair(int(state.fort_hp), cap,
				float(cap) * rate, float(frac.get("fort", 0.0)))
			return {"fort_hp": int(res.gain)} if int(res.gain) > 0 else {}
	return {}


static func apply_repair(state: Dictionary, target: String) -> bool:
	if not can_repair(state, target):
		return false
	if not state.has("repair_frac") or state.repair_frac is not Dictionary:
		state["repair_frac"] = empty_repair_frac()
	var rate := repair_percent(state) / 100.0
	match target:
		"ship":
			var caps := ship_caps(state.ship_level)
			if not state.repair_frac.has("ship") or state.repair_frac.ship is not Dictionary:
				state.repair_frac["ship"] = empty_repair_frac().ship
			for part in caps:
				var res := accumulate_repair(int(state.ship_hp[part]), int(caps[part]),
					float(caps[part]) * rate, float(state.repair_frac.ship.get(part, 0.0)))
				state.ship_hp[part] = int(state.ship_hp[part]) + int(res.gain)
				state.repair_frac.ship[part] = float(res.carry)
			return true
		"fort":
			var cap := fort_cap(state.fort_level)
			var res := accumulate_repair(int(state.fort_hp), cap,
				float(cap) * rate, float(state.repair_frac.get("fort", 0.0)))
			state.fort_hp = int(state.fort_hp) + int(res.gain)
			state.repair_frac["fort"] = float(res.carry)
			return true
	return false


static func repair_percent(state: Dictionary) -> int:
	return REPAIR_PERCENT + Upgrades.rank_effects("C4", state.upgrade_ranks.get("C4", 0)).get("repair_pct", 0)


static func accumulate_repair(current: int, cap: int, exact_gain: float, carry: float = 0.0) -> Dictionary:
	var missing := maxi(0, cap - current)
	if missing == 0 or exact_gain <= 0.0:
		return {"gain": 0, "carry": 0.0}
	var total := maxf(0.0, carry) + exact_gain
	if total + COST_EPS >= float(missing):
		return {"gain": missing, "carry": 0.0}
	var whole := floori(total + COST_EPS)
	var next_carry := total - float(whole)
	next_carry = 0.0 if next_carry < COST_EPS else roundf(next_carry * 10000.0) / 10000.0
	return {"gain": whole, "carry": next_carry}


static func accumulate_field_repair(current: float, cap: float, exact_gain: float, carry: float = 0.0) -> Dictionary:
	var missing := maxf(0.0, cap - current)
	if missing <= COST_EPS or exact_gain <= 0.0:
		return {"gain": 0.0, "carry": 0.0}
	var total := maxf(0.0, carry) + exact_gain
	if total + COST_EPS >= missing:
		return {"gain": missing, "carry": 0.0}
	var whole := floorf(total + COST_EPS)
	var next_carry := total - whole
	next_carry = 0.0 if next_carry < COST_EPS else roundf(next_carry * 10000.0) / 10000.0
	return {"gain": whole, "carry": next_carry}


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
	charge_cost(state, Upgrades.currency(branch), Upgrades.exact_cost(state, branch, rank))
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
