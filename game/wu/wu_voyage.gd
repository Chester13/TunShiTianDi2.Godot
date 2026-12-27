extends "res://game/wu/wu_stages.gd".Part
## 从渡口登船到下船都沿水格自动航行。赤壁停在黄盖座船前，战后沿原航道入港。
const Stage = preload("res://game/wu/wu_stages.gd")
const Frames = preload("res://game/world/boat_frames.gd")
const Ferry = preload("res://game/world/ferry.gd")
const SHIPS := [Vector2i(304, 180), Vector2i(300, 179), Vector2i(308, 179)]
const CAPTAINS := [228, 233, 234]
const JIANGXIA_ROUTE := 10
const JIANGXIA_PORT := 4
# 夷陵城东与孟津分属两片水域，沿用原船路的过场换水域，全程不换船。
const MENGJIN_PORT := 3
const TO_YILING := [[280, 76, 0], [209, 257, 1]]
const FROM_FAN := [[223, 206, 0], [223, 210, 0]]
const RETURN_ROUTE := [[304, 202, 0], [280, 76, 1]]
var ferry:
	get:
		return ui.campaign.ferry
var boats := []
var ferryboat: Sprite2D
var transport: Sprite2D


func reset():
	for boat in boats:
		boat.hide()
	if ferryboat:
		ferryboat.hide()
	if transport:
		transport.hide()
	ferry.setup(ui.campaign.data)


func depart():
	if not wu.save_checkpoint():
		return
	ui.change(ui.Mode.SAIL)
	var port: int = wu.road.moored_port()
	match wu.road.key:
		"mengjin":
			wu.road.guard_boat()
			var pier: Vector2i = wu.road.LEGS.yiling.start
			ferry.begin_crossing(host, port, wu.center(pier + Vector2i.RIGHT), wu.center(pier), 0, TO_YILING)
		"fan", "homeward":
			var back: bool = wu.road.key == "homeward"
			var dst := MENGJIN_PORT if back else JIANGXIA_PORT
			ferry.begin_crossing(
				host,
				port,
				ferry.center(ferry.db.berths[dst]),
				ferry.center(ferry.db.shore[dst]),
				0,
				RETURN_ROUTE if back else FROM_FAN
			)
		"chibi":
			ferry.sail(host, JIANGXIA_ROUTE, false, ferry.center(wu.chapter.entry))
	host.refresh()


func aboard(dir: Vector2):
	ferry.resume_at_sea(host, JIANGXIA_ROUTE, dir)
	if boats.is_empty():
		for general in CAPTAINS:
			boats.append(_new_ship(general))


func _new_ship(row: int) -> Sprite2D:
	var ship := Sprite2D.new()
	ship.offset = Vector2(0, -8)
	ship.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ship.set_meta("row", row)
	ship.hide()
	host.add_world(ship)
	return ship


func _place_ship(
	ship: Sprite2D, point: Vector2, offset: int, tilted: bool, origin: Vector2, ratio: float, frame := 0
):
	if not ship.has_meta("frames"):
		ship.set_meta("frames", Frames.load_frames(true, false, ship.get_meta("row")))
	ship.texture = ship.get_meta("frames")[frame + ((int(host.elapsed * 5.) + offset) & 1)]
	Ferry.place_ship(ship, host, point, tilted, origin, ratio)


func display(tilted: bool, origin: Vector2, ratio: float):
	var outside: bool = ui.campaign.code == "00" and not host.front.wipe.hide_actors
	var arriving: bool = wu.road.key == "mengjin" and ferry.sailing
	# 南边是关押渡卒的船，北边是我军的栈桥。两船从靠岸到离船保持原位。
	if outside and (arriving or wu.road.key == "yiling"):
		var point: Vector2 = wu.center(wu.road.YILING_BANK + Vector2i.RIGHT)
		if not ferryboat:
			ferryboat = _new_ship(Frames.ANCHORED)
		ferryboat.visible = Ferry.in_view(point, host.pos)
		if ferryboat.visible:
			_place_ship(ferryboat, point, 0, tilted, origin, ratio)
	elif ferryboat:
		ferryboat.hide()
	if outside and wu.road.key in ["yiling", "nanjun"]:
		var point: Vector2 = wu.center(wu.road.LEGS.yiling.start + Vector2i.RIGHT)
		if not transport:
			transport = _new_ship(0)
		transport.visible = Ferry.in_view(point, host.pos)
		if transport.visible:
			_place_ship(transport, point, 0, tilted, origin, ratio, 4)
	elif transport:
		transport.hide()
	for i in boats.size():
		var ship: Sprite2D = boats[i]
		ship.visible = (
			progress.stage == Stage.CHIBI
			and not progress.victory
			and not wu.road.active
			and not host.front.wipe.hide_actors
			and ferry.sailing
		)
		if not ship.visible:
			continue
		_place_ship(ship, wu.center(SHIPS[i]), i, tilted, origin, ratio)


func hint() -> String:
	return "向南进港" if progress.victory else "与黄盖接战"


func action():
	if progress.victory:
		sail_south()
	else:
		wu.speak(wu.chapter.intro, wu.challenge)


func sail_south():
	ferry.waiting = false
	ferry.route.assign([ferry.berth])
	ui.change(ui.Mode.SAIL)
	host.refresh()


func advance(dt: float):
	# 自动给出靠岸方向，队尾也下船之后才恢复行军输入。
	var ashore: bool = ferry.advance(host, dt, ferry.ashore)
	if wu.road.active and wu.road.key == "chibi" and ferry.waiting:
		wu.enter(Stage.CHIBI)
		if not wu.archive.disk_error:
			action()
	elif ashore and wu.road.key == "homeward":
		wu.report_home()
	elif ashore:
		wu.road.open(wu.road.leg.land if wu.road.active else "chaisang")
