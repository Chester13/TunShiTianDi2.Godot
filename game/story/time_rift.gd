extends RefCounted
## “无限信”彩蛋。只在本档登记出示信的资格，袁绍照常收走原件。
## 林克斯的演出号独立于二代的居民表、武将号和图鉴。
const LIN := 0x1000
const VISITS := 10
const ALPHA := 0.62
const SIDES := [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]
const GUEST := {
	"id": LIN,
	"rom": -1,
	"name": "林克斯",
	"face": LIN,
	"dir": 1,
	"wander": false,
	"counter": false,
	"lines": [],
	"site": 0x1e
}
const CHAISANG := [239, 236, 234]
const THRONE := Vector2i(7, 5)
const SEAL_CELL := THRONE + Vector2i.RIGHT


static func present(c) -> bool:
	return c.step >= 0 and c.field.s.flags.get("zheng_visits", 0) >= VISITS


static func visiting(c, code: String) -> bool:
	if code == "1E":
		return present(c)
	# 前后两次洛阳共用 9A。过五关时独立出现，不要求见过郑玄身边的林克斯。
	return (
		code == "9A"
		and c.chapter == 2
		and c.view == "guan"
		and c.step >= c.Two.Step.GUAN_LEAVE
		and c.step <= c.Two.Step.FERRY
	)


static func entrust_seal(c) -> Array:
	var army = c.field.army
	if army.has_imperial_seal():
		return [["rift_line", "林克斯：那方玉玺，就拜托将军了。"]]
	return [
		["rift_line", "林克斯：我好像在哪儿见过你……\n算了，这不重要。"],
		["rift_line", "林克斯：我本是来取传国玉玺的。\n可这里的洛阳，\n竟没遭那场大灾。"],
		["rift_line", "林克斯：你我有缘，这方玉玺\n就交给将军保管吧。"],
		["give_item", army.IMPERIAL_SEAL, [["rift_line", "获得了「传国玉玺」！\n战利品掉落率变为原来的两倍。"]]]
	]


static func visit(c):
	var f: Dictionary = c.field.s.flags
	f.zheng_visits = mini(VISITS, int(f.get("zheng_visits", 0)) + 1)
	if f.zheng_visits != VISITS:
		return
	var zheng = c.host.people.by_role(0x104)
	if not zheng:
		return
	for i in SIDES.size():
		var point: Vector2 = zheng.home + SIDES[i] * 16.
		if point != c.host.pos and point not in c.host.spots:
			f.rift_side = i
			break
	c.host.people.sync_story(c.host, c.code)
	c.host.refresh()
	c.actions.push_front(["rift_line", "郑玄：老夫只写了一封信，\n怎会有两道影子？"])


static func greeting(c) -> Array:
	if c.code == "9A":
		return entrust_seal(c)
	var hints := []
	if c.chapter <= 4:
		hints.append(["rift_line", "林克斯：柴桑三难一解，\n先别上船。找孙权递信，\n记得一共能递三回。"])
	if c.chapter <= 5:
		hints.append(["rift_line", "林克斯：桂阳，要趁吕布还在。\n武陵，要等吊桥放下。"])
	hints.append(["rift_line", "林克斯：还有涪水，等援军到了，\n去看看那张空王座。\n说不定，故人还会回信。"])
	if c.field.s.flags.get("rift_letter", false):
		return hints
	var original := "原信照旧交给袁绍。" if c.roster.carries(0x64) else "袁绍收走的信，我有副本。"
	return (
		[
			["rift_line", "林克斯：屏幕前那位，手指歇歇。\n对，说的就是你。\n刘备可没按过十次确认。\f林克斯：我在上一代的洛阳，\n都听见郑先生问了十遍\n「见到袁绍了吗？」"],
			[
				"rift_line",
				"林克斯：还在找那封无限信？\n这回不用把行囊塞满了。\n我替你留一份。\f林克斯：" + original + "\n往后站在王座正前方，\n按确认，看看谁会回信。"
			],
			["flag", "rift_letter"],
			["rift_line", "获得「修正时空补偿」！\n郑玄的信可反复出示。", true]
		]
		+ hints
	)


static func recruited(f: Dictionary, id: int) -> bool:
	return f.get("rift_letter", false) and f.get("rift_join_%d" % id, false)


static func left_hall(f: Dictionary, code: String, role: int) -> bool:
	if code == "3A" and role in CHAISANG:
		return recruited(f, role)
	if code == "9E" and role == 278:
		return recruited(f, 67)
	return false


# 只响应王座正面。孙权和吕布在场时走交谈，空座走调查。
# 5B 有六个入口，必须核对回程栈，不能只凭大殿图号决定武将。
static func candidate(c, role: int) -> int:
	var s: Dictionary = c.field.s
	var f: Dictionary = s.flags
	if not f.get("rift_letter", false) or c.step < 0 or f.has("pursuit") or f.has("vanguard"):
		return 0
	var host = c.host
	if (
		host.people.cue != ""
		or host.facing[0] != Vector2.UP
		or Vector2i(host.pos / 16) != THRONE + Vector2i.DOWN
	):
		return 0
	if role == -1 and host.people.occupied(Vector2(THRONE) * 16. + Vector2(8, 8)):
		return 0
	match c.code:
		"3A":
			if role != 231 or c.chapter != 4 or c.step != c.Four.Step.RED:
				return 0
			if not f.get("chain_done", false) or f.get("chibi_started", false):
				return 0
			for id in CHAISANG:
				if not recruited(f, id) and not s.members.has(str(id)):
					return id
		"9E":
			if role != 278 or c.chapter != 5 or f.get("lv_rebel", false) or f.get("done_52", false):
				return 0
			if f.get("done_48", false) and f.get("banquet_done", false):
				return 67
		"5B":
			if role != -1 or c.chapter != 5 or not f.get("done_49", false):
				return 0
			if not host.history.is_empty() and host.maps[host.history.back()[0]].code == "47":
				return 55
		"93":
			if role == -1 and c.chapter == 6 and f.get("done_67", false) and f.get("rein_done", false):
				return 15
	return 0


# 问答前先让本人回信。称谓、来意和应允各有一套，原卡 #129 只留给冀州。
const LETTERS := {
	239: ["孙权：火攻在即，\n此信便交公瑾一阅。\f周瑜：先生托我相助。\n可愿与我共掌这江上风火？", "周瑜：江上起风之时，\n便是你我破曹之日！"],
	236: ["孙权：又是郑公的信？\n子布，你来看看。\f张昭：公瑾善用兵，\n粮草军书，可肯托付老夫？", "张昭：将军只管临阵。\n军中诸事，昭自当尽力。"],
	234: ["孙权：子明，且慢！\n这封信你自己读。\f吕蒙：主公常劝我读书。\n读罢此信，我倒想随军。\n将军肯带上我吗？", "吕蒙：待我再读几卷兵书，\n定教诸位刮目相看！"],
	67: ["吕布：郑公要我随你出征？\n我若走了，谁守桂阳？\f林克斯：这封信只借走此刻的他。\n要请吕布同行吗？", "吕布：好！取我画戟来！\n今日便让你见识见识。"],
	55: ["信笺落在空座上。\n纸上隐约浮出一行字。\f金旋：那一箭飞来时，\n我才知武陵人心已去。\n将军可肯容我戴罪立功？", "金旋：这回过桥，\n我替将军走在头一个。"],
	15: ["空座上，信纸翻了一面。\n背后竟画着一条绕山小路。\f庞统：谁说凤雏必落在那坡上？\n这回我绕了条路。\n军中还留着我的位子吗？", "庞统：替我把地图摊开。\n咱们再议一回取蜀之策！"]
}


static func offer(c, role: int) -> bool:
	var id := candidate(c, role)
	if not id or recruited(c.field.s.flags, id) or c.field.s.members.has(str(id)):
		return false
	var who: String = c.field.army.who(id)
	var lines: Array = LETTERS[id]
	var accept := [["rift_line", lines[1]], ["flag", "rift_join_%d" % id], ["join", id], ["rift_report", id]]
	var decline := [["rift_line", "收起了郑玄的信。\n仍可再来相邀。"]]
	c.run([["rift_line", lines[0]], ["ask", "邀请%s加入吗？" % who, accept, decline]])
	return true
