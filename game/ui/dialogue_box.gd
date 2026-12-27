extends Control
## 正文框宽高固定。头像和选项独立排在框外。
const Metrics = preload("res://game/ui/dialogue_metrics.gd")
const MarkedText = preload("res://game/ui/marked_text.gd")
const BODY_ROW := 36.
const BOTTOM := 9.
const SIDE_GAP := 18.
const CHOICE_WIDTH := 159.
const INN_CHOICE_WIDTH := 174.
var board := NinePatchRect.new()
var portrait := TextureRect.new()
var portrait_frame := NinePatchRect.new()
var words := Label.new()
var arrow := TextureRect.new()
var field
var _skin
var blink := 0.
var right_side := false
var body := Control.new()
# 逻辑进度只以分页后的原文为准。Label 只负责当前语言的显示。
var source_line := ""
var printed := 0
var complete: bool:
	get:
		return printed >= source_line.length()
var _speaker := ""
var _item_id := 0
var _page: MarkedText


func setup(commands):
	field = commands
	setup_skin(commands.paint)


# 启动菜单未接入场景时，也用同一套字号、框线、字距和翻页箭头。
func setup_skin(skin):
	_skin = skin
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var icons: Dictionary = _skin.icons
	for node in [board, portrait, portrait_frame, body, arrow]:
		add_child(node)
	body.add_child(words)
	words.draw.connect(_draw_words)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	words.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	board.texture = icons.Board
	board.scale = Vector2.ONE * 18. / 11.
	portrait_frame.texture = icons.get("PortraitBoard")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		board.set_patch_margin(side, 11)
		portrait_frame.set_patch_margin(side, 10)
	portrait_frame.scale = Vector2.ONE * 1.5
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.flip_h = true
	arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	arrow.texture = icons.Cursor
	arrow.size = Vector2(24, 12)
	words.add_theme_color_override("font_color", _skin.WHITE)
	hide()


func panel_rect() -> Rect2:
	var screen: Control = get_parent()
	var ratio := screen.scale.x
	var panel := Metrics.snap(Metrics.SIZE, ratio)
	var bottom := roundf((get_viewport_rect().size.y - screen.position.y) / ratio) - BOTTOM
	var origin := Vector2((screen.size.x - panel.x) * .5, bottom - panel.y)
	return Rect2(Metrics.snap(origin, ratio), panel)


func layout():
	var ratio: float = get_parent().scale.x
	var rows := _page.labels if _page else words.text.split("\n")
	var measure := _page.measure if _page else rows
	if _skin.ui.pixel:
		var run = _skin.chinese.pixel_run(measure, Metrics.CONTENT_WIDTH, ratio)
		words.add_theme_font_override("font", run.font)
		words.add_theme_font_size_override("font_size", run.points)
		words.scale = Vector2.ONE * run.scale
	else:
		# 缩小窗口时系统字体按实际像素栅格化，避免最近邻缩小时漏掉细笔画。
		var density := minf(ratio, 1.)
		words.remove_theme_font_override("font")
		words.add_theme_font_size_override("font_size", maxi(1, roundi(28 * density)))
		words.scale = Vector2.ONE / density
	var font: Font = words.get_theme_font("font")
	var points := words.get_theme_font_size("font_size")
	if not _skin.ui.pixel and _page and _page.marked:
		for label in measure:
			var width := font.get_string_size(label, 0, -1, points).x
			if width * words.scale.x > Metrics.CONTENT_WIDTH:
				words.scale = Vector2.ONE * Metrics.CONTENT_WIDTH / width
	var row := maxi(1, roundi(BODY_ROW / words.scale.y))
	words.add_theme_constant_override("line_spacing", row - roundi(font.get_height(points)))
	var ink := Metrics.bounds(
		font, points, words.scale.y, row * words.scale.y, rows, ratio, _page and _page.marked
	)
	var panel := panel_rect()
	position = panel.position
	size = panel.size
	board.size = panel.size / board.scale
	var gap := roundf(SIDE_GAP * ratio) / ratio
	var card_x := panel.size.x + gap if right_side else -panel.size.y - gap
	portrait.flip_h = Metrics.flip_face(portrait.texture, right_side)
	portrait.size = Vector2.ONE * panel.size.y
	portrait.position = Vector2(card_x, 0.)
	portrait_frame.position = portrait.position
	portrait_frame.size = portrait.size / portrait_frame.scale
	clip_contents = field != null and field.inn.active
	body.clip_contents = clip_contents
	var area := Metrics.content(ratio)
	body.position = area.position
	body.size = area.size
	words.position = Metrics.text_origin(ink, ratio) - body.position
	words.size = area.size / words.scale
	arrow.position = Metrics.snap(Vector2((size.x - arrow.size.x) * .5, size.y - 18.), ratio)


func unfold(amount: float):
	# 只有客栈开合动画改变裁剪高度，底框尺寸不变。
	size.y = board.size.y * board.scale.y * amount


func text_rect() -> Rect2:
	return Rect2(position + board.position, board.size * board.scale)


# Label 仍持有原文、可见字数和无障碍文本。只有含词名的页面才分色绘制。
func _draw_words():
	if not _page or not _page.marked:
		return
	var font := words.get_theme_font("font")
	var points := words.get_theme_font_size("font_size")
	var step := maxi(1, roundi(BODY_ROW / words.scale.y))
	_page.draw(words, font, points, step, _skin.WHITE, words.visible_characters)


func present(line: String, speaker: String, face: Texture2D, item_id := 0):
	_item_id = item_id
	portrait.texture = face
	portrait.visible = face != null
	portrait_frame.visible = portrait.visible
	source_line = line
	_speaker = speaker
	printed = 0
	arrow.hide()
	refresh_language()


func refresh_language():
	portrait.accessibility_name = _skin.chinese.display(_speaker)
	words.text = _skin.chinese.display(source_line)
	_page = (
		field.paint.terms.page(words.text.split("\n"), _item_id)
		if field
		else MarkedText.new(words.text.split("\n"), [])
	)
	words.add_theme_color_override("font_color", Color.TRANSPARENT if _page.marked else _skin.WHITE)
	_sync_reveal()
	words.queue_redraw()
	layout()


func _sync_reveal():
	words.visible_characters = words.text.length() if complete else mini(printed, words.text.length())


func print_to(count: int, sfx = null):
	var before := printed
	printed = clampi(count, 0, source_line.length())
	_sync_reveal()
	if sfx:
		preload("res://game/ui/text_speed.gd").type_sound(sfx, source_line, before, printed)


func reveal():
	print_to(source_line.length())
	blink = 0.
	arrow.show()


func tick(dt: float):
	blink = fmod(blink + dt, 1.)
	arrow.visible = blink < .5


func offer_choice():
	print_to(source_line.length())
	arrow.hide()
	show()


func choice_bounds() -> Rect2:
	var panel := text_rect()
	var width := INN_CHOICE_WIDTH if field.inn.active else CHOICE_WIDTH
	var bounds := Rect2(panel.end.x + SIDE_GAP, panel.position.y, width, panel.size.y)
	if bounds.end.x > get_parent().size.x - 20.:
		bounds.position = Vector2(panel.end.x - width, panel.position.y - panel.size.y - 12.)
	return bounds


func cash_offset() -> float:
	return 96. if field.inn.active else 78.
