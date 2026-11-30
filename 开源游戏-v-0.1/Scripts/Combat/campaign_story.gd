extends RefCounted
## Seven pre-battle briefings pending final copy. Each entry is one dialogue page.

const BRIEFINGS := [
	["头儿，海上有几艘快船。望楼替你盯着，你从水门出发。",
	 "用 A、D 走船，W、S 换道。鼠标瞄准，左键开火。中道水门要靠你照应。"],
	["那几艘青蓝船正往近处靠。它们靠近便会齐放三箭，先拉开距离。",
	 "真接上舷，连按空格顶回去，或长按 T 撤开。"],
	["看见队伍中央那艘橙红船了吗？它打得远，船身却薄。",
	 "百脚旗底下是一条长阵，先盯住阵里的火力船。"],
	["天已黑透，望楼看见一批普通船分路摸过来。",
	 "两边留神。护住堡和唬船，后头人家的灯才亮得起来。"],
	["深红的重船靠上来了。它木身结实，别让它在堡外从容开火。"],
	["几路船混在一处，后面还有两艘重船。哪条道吃紧，望楼就替你盯哪条。"],
	["暴雨里那艘紫黑双帆大船就是最后一阵的头船。",
	 "海面亮起红圈就换开航道。瞄准它的火器与弓手，打坏便能截住这一轮齐射。"],
]

const HISTORY := [
	"明嘉靖年间，温州永嘉场乡民合众力自筹筑成永昌堡，以期「彼此凭依，守望相助」，外挡倭患，内保耕读。此后屡经战火，义师与乡民倚堡坚守，屹立不破。",
	"清顺治十八年（1661），清廷颁行「迁界令」。石堡未曾破于敌手，守堡百姓却被迫内迁，庐舍尽焚，城中一度荒废。数百年岁月流转，永昌堡的南城墙与邻近洪武年间汤和所筑的宁村所城墙，也相继在历史变迁中被拆除。",
	"可展界复井之后，迁走的人又回来了。今日的永昌堡，北墙与东墙大部仍立于龙湾水乡，水门河渠依旧流淌。城墙虽残，每年七月十五宁村乡间的巡游锣鼓与这方水土的烟火，至今未断。",
]


static func briefing(battle_id: int, upgrade_ranks: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray(BRIEFINGS[clampi(battle_id - 1, 0, BRIEFINGS.size() - 1)])
	if battle_id == 5:
		if int(upgrade_ranks.get("A2", 0)) > 0:
			lines.append("水门两翼的新炮架稳了，外道有炮火照应。中道仍托付给你。")
		else:
			lines.append("水门还空着。重船要是顺中道逼近，务必抢在它前头拦住。")
	return lines


static func ending(grade: String) -> Dictionary:
	match grade:
		"vigil":
			return {"title": "守望", "pages": PackedStringArray([
				"暴雨止歇，叶阿六在望楼上喊我们回港。沿河的门一扇扇开了，街巷的灯仍亮着。",
			]) + PackedStringArray(HISTORY) + PackedStringArray([
				"石墙会老，人也曾暂离。可当年你亲手护下的那一盏灯火，顺着河渠流进了四百多年后的今天。",
			])}
		"dim":
			return {"title": "残灯", "pages": PackedStringArray([
				"雨停了，敌船也退了。你把伤痕累累的唬船摇回水门，河两岸只剩几盏灯，许多户人家已迁往山岙。",
			]) + PackedStringArray(HISTORY) + PackedStringArray([
				"石墙能挡住外海刀兵，却留不住散尽的人心。唯有等归乡之人重新点灯，那场守望才算续上。",
			])}
		_:
			return {"title": "失守", "pages": PackedStringArray([
				"水门失守，令旗落进内河。你护着最后几条民船沿西渠退进山岙。",
				"等船撑到岸边，灶上的姜茶已经凉了。叶阿六把灯笼递给你，好让后头的船还认得回路。",
			])}
