extends RefCounted
## 非负编号表示菜单行，负编号由绘制和输入两端共同使用。
const DEFAULT_KEYS := [KEY_W, KEY_S, KEY_A, KEY_D, KEY_Z, KEY_X]
const DEFAULT_PAD := [
	JOY_BUTTON_DPAD_UP,
	JOY_BUTTON_DPAD_DOWN,
	JOY_BUTTON_DPAD_LEFT,
	JOY_BUTTON_DPAD_RIGHT,
	JOY_BUTTON_A,
	JOY_BUTTON_B
]
const BASE_KEYS := [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_ENTER, KEY_X]

enum Hit {
	BACK = -1,
	NEXT_PAGE = -2,
	PREVIOUS_PAGE = -3,
	NEXT = -4,
	PREVIOUS = -5,
	DECREASE = -6,
	BAG_GROUP = -7,
	BAG_ENTRY = -8,
	BAG_PAGE = -9,
	MARKET_TAB = -10,
	ACCEPT = -11,
}
const TWO_COLUMNS := ["battle", "action", "spell", "consume"]
const VERTICAL := [KEY_W, KEY_S, KEY_UP, KEY_DOWN]
const HORIZONTAL := [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]
# 这些键由固定菜单、窗口功能和调试视图占用，不能分配给自定义动作。
const RESERVED_KEYS := [
	KEY_UP,
	KEY_DOWN,
	KEY_LEFT,
	KEY_RIGHT,
	KEY_ENTER,
	KEY_KP_ENTER,
	KEY_J,
	KEY_K,
	KEY_C,
	KEY_L,
	KEY_N,
	KEY_SPACE,
	KEY_TAB,
	KEY_DELETE,
	KEY_Q,
	KEY_E,
	KEY_H,
	KEY_M,
	KEY_T,
]


static func read_binding(cfg: ConfigFile, device: String, fallback: Array) -> Array:
	var saved = cfg.get_value("ui", device, [])
	if saved is Array and saved.size() == BASE_KEYS.size():
		return saved
	return fallback


static func reserved_key(code: int) -> bool:
	return code == 0 or code in RESERVED_KEYS or (code >= KEY_F1 and code <= KEY_F12)


# 游戏只接受键盘、手柄与设备的原生触点。所有入口都在交给 GUI 前过滤。
static func supported(event: InputEvent) -> bool:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return event.device != InputEvent.DEVICE_ID_EMULATION
	return event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion


static func tap(event: InputEvent) -> bool:
	return (
		event is InputEventScreenTouch
		and event.device != InputEvent.DEVICE_ID_EMULATION
		and event.pressed
		and not event.canceled
	)


# 存档在抬手时才点选。按下就打开确认框会把翻页误判为覆盖、读取或删除。
static func slot_touch(field, event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false
	var data: Dictionary = field.current.extra
	var point: Vector2 = field.get_global_transform().affine_inverse() * event.position
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		if not data.has("finger") and Rect2(112, 9, 1056, 702).has_point(point):
			field.menu_pad.stop()
			data.finger = event.index
			data.start = point
			data.dragged = false
		return true
	if data.get("finger", -1) != event.index:
		return true
	var delta: Vector2 = point - data.start
	if delta.length() > 18.:
		data.dragged = true
	if event is InputEventScreenTouch:
		data.erase("finger")
		if not event.canceled:
			if absf(delta.y) >= 48. and absf(delta.y) > absf(delta.x):
				field.turn_page(1 if delta.y < 0. else -1)
			elif not data.dragged:
				touch_at(field, event.position)
	return true


static func touch_at(field, position: Vector2) -> void:
	var point: Vector2 = field.get_global_transform().affine_inverse() * position
	for area in field.areas:
		if area[0].has_point(point):
			_activate(field, area)
			return


static func _activate(field, area: Array) -> void:
	var index: int = area[1]
	match index:
		Hit.MARKET_TAB:
			field.market_tab(area[2])
		Hit.BAG_GROUP:
			field.packs.choose_group(area[2])
		Hit.BAG_ENTRY:
			field.packs.choose_entry(area[2])
		Hit.BAG_PAGE:
			if field.current.id == "packs":
				field.packs.choose_group(field.current.pos)
			field.packs.navigate(KEY_PAGEDOWN if area[2] > 0 else KEY_PAGEUP)
		Hit.DECREASE:
			field.adjust(area[2], -1)
		Hit.NEXT_PAGE:
			field.turn_page(1)
		Hit.PREVIOUS_PAGE:
			field.turn_page(-1)
		Hit.NEXT:
			field.move_cursor(1)
		Hit.PREVIOUS:
			field.move_cursor(-1)
		Hit.ACCEPT:
			field.accept()
		_:
			if index < 0:
				field.back()
			else:
				field.current.pos = index
				field.accept()


static func keyboard(field, key: int, repeated: bool) -> void:
	var page: Dictionary = field.current
	# 三个存档逐行上下走，越过首尾行自动换页。左右不改变档位。
	if page.id == "slots" and key in HORIZONTAL:
		return
	if field.pages[0].id == "market" and page.id in ["offers", "packs", "members"] and key in HORIZONTAL:
		if not repeated:
			field.market_tab(1 - field.pages[0].pos)
		return
	if repeated and key in HORIZONTAL:
		# 两列间只切换一次，长按不能在左右列持续来回跳动。
		if page.id in TWO_COLUMNS:
			return
		if page.id in ["mapping", "confirm", "target"] or (page.id == "equip" and page.pos < 2):
			return
		if (
			page.id == "settings"
			and (
				page.rows[page.pos]
				not in [field.Options.Option.MUSIC_VOLUME, field.Options.Option.EFFECT_VOLUME]
			)
		):
			return
	if page.id in ["packs", "bag"] and field.packs.navigate(key, repeated):
		return
	var switch_side := key in [KEY_LEFT, KEY_RIGHT]
	if switch_side and page.extra.get("inspect", false):
		_inspect_side(field, int(key == KEY_RIGHT))
	elif switch_side and page.id == "target" and page.extra.units.back().get("all", false):
		var last: int = page.rows.size() - 1
		field.move_cursor(1 if page.pos == last else last - page.pos)
	elif page.id in TWO_COLUMNS and (key in VERTICAL or key in HORIZONTAL):
		_move_grid(field, key)
	elif key in VERTICAL:
		var direction := 1 if key in [KEY_S, KEY_DOWN] else -1
		if page.id == "equip":
			_move_equipment(field, direction)
		else:
			field.move_cursor(direction)
	elif page.id == "equip" and key in [KEY_PAGEUP, KEY_PAGEDOWN]:
		field.turn_page(1 if key == KEY_PAGEDOWN else -1)
	elif key in HORIZONTAL or key in [KEY_PAGEUP, KEY_PAGEDOWN]:
		_move_across(field, 1 if key in [KEY_D, KEY_RIGHT, KEY_PAGEDOWN] else -1)
	elif not repeated:
		if key in field.ui.BACK:
			field.host.sfx.play(0x1a)
			field.back()
		elif key in field.ui.ACCEPT or key == KEY_SPACE:
			field.accept()
		elif key == KEY_DELETE and page.id == "slots":
			field.confirm_delete(page.pos + 1)
		elif key == KEY_F9:
			field.host.bgm.toggle_mute()


static func _inspect_side(field, side: int) -> void:
	var page: Dictionary = field.current
	var selected: Dictionary = page.extra.units[page.pos]
	if selected.side == side:
		return
	var sides: Array = field.fight.sides
	var offset: int = sides[0].size() if side else 0
	page.pos = offset + mini(selected.slot, sides[side].size() - 1)
	field.host.sfx.play(0x1a)
	field.queue_redraw()


# 绘制、手柄、触屏共用可选格。保留原版留空的格子和单挑规则。
static func grid_enabled(field, page: Dictionary, i: int) -> bool:
	if i < 0 or i >= page.rows.size() or page.rows[i] == "":
		return false
	if page.id in ["battle", "action"] and field.fight.duel():
		return i == 0 or i == (4 if page.id == "battle" else 3)
	return true


static func _step(field, direction: int) -> void:
	var page: Dictionary = field.current
	if page.id not in TWO_COLUMNS:
		field.move_cursor(direction)
		return
	for n in range(1, page.rows.size()):
		if grid_enabled(field, page, wrapi(page.pos + n * direction, 0, page.rows.size())):
			field.move_cursor(n * direction)
			return


static func _move_grid(field, key: int) -> void:
	var page: Dictionary = field.current
	var cell: int = page.pos
	if key in HORIZONTAL:
		if grid_enabled(field, page, cell ^ 1):
			field.move_cursor((cell ^ 1) - cell)
		return
	var direction := 1 if key in [KEY_DOWN, KEY_S] else -1
	var rows: int = (page.rows.size() + 1) / 2
	for step in range(1, rows):
		var next := wrapi(cell / 2 + direction * step, 0, rows) * 2 + (cell & 1)
		# 计策的残页只有右下角有翻页键，同一行有内容时允许换列。
		if (page.id == "spell" or field.fight.duel()) and not grid_enabled(field, page, next):
			next ^= 1
		if grid_enabled(field, page, next):
			field.move_cursor(next - cell)
			return


static func _move_equipment(field, direction: int) -> void:
	var page: Dictionary = field.current
	# 两个快捷操作在同一行，纵向只经过一次。
	if page.pos < 2:
		page.extra.header = page.pos
	var row: int = wrapi(maxi(0, page.pos - 1) + direction, 0, page.rows.size() - 1)
	var next: int = page.extra.get("header", 0) if row == 0 else row + 1
	field.move_cursor(next - page.pos)


static func _move_across(field, direction: int) -> void:
	var page: Dictionary = field.current
	if page.id == "settings":
		if direction > 0 or page.rows[page.pos] != field.Options.Option.TOUCH_LAYOUT:
			field.adjust(page.pos, direction)
	elif page.id == "mapping":
		field.device = 1 - field.device
		field.queue_redraw()
	elif page.id == "enemy_book" or page.extra.has("page_size"):
		field.turn_page(direction)
	elif field.list_page_size() > 0 and page.rows.size() > field.list_page_size():
		field.turn_page(direction)
	elif page.id == "equip":
		if page.pos < 2:
			field.move_cursor(1 if page.pos == 0 else -1)
		else:
			field.switch_wearer(direction)
	else:
		_step(field, direction)


static func translate(event: InputEvent, mapping: Array, pad: Array) -> InputEvent:
	if not supported(event):
		return null
	var keyboard := event is InputEventKey
	var controller := event is InputEventJoypadButton
	var index := -1
	if keyboard:
		index = mapping.find(event.keycode)
	elif controller:
		index = pad.find(event.button_index)
	if index < 0:
		if keyboard and event.keycode in DEFAULT_KEYS:
			return null
		return event
	var translated := InputEventKey.new()
	translated.pressed = event.pressed
	translated.keycode = BASE_KEYS[index]
	translated.echo = event.is_echo()
	return translated
