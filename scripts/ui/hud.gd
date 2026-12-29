class_name Hud
extends CanvasLayer
## 화면 UI: 목표, 힌트, 알림, 초상화, 대화창, 능력치 창(Tab), 조작법(F1), 디버그(F10), 마일스톤.

signal dialogue_finished
signal portrait_pressed(unit_id: String, additive: bool, focus: bool)

const UI_FONT := preload("res://assets/fonts/ui_font.tres")
const TYPE_SPEED := 45.0  # 초당 글자 수
const BORDER := Color("#8a6d3b")
const BORDER_SELECTED := Color("#8cff5a")

const HELP_TEXT := """[조작법]

우클릭 — 이동 / 주민을 우클릭하면 다가가서 대화
좌클릭 — 대원 선택    Shift+좌클릭 — 선택 추가·해제
드래그 — 여러 명 선택    더블클릭 — 화면 안 대원 전원
Ctrl+A — 대원 전원 선택    X — 정지
Ctrl+1~9 — 부대 지정    1~9 — 부대 호출 (두 번: 카메라 이동)
초상화 클릭 — 선택 (더블클릭: 카메라 이동)

마우스를 화면 가장자리·귀퉁이로 — 카메라 이동
가운데 버튼 드래그 — 카메라 이동    휠 — 확대·축소
Space — 선택한 대원에게 카메라 이동
Y — 선택한 대원들 중심 따라가기 (다시 Y 또는 화면 이동 시 해제)
(커서는 게임 창 안에 고정됩니다. Alt+Tab으로 다른 창으로 전환)

Tab — 능력치    H — 힌트 켜기·끄기
F5 — 저장    F9 — 불러오기    F10 — 디버그 정보
대화 중: 클릭 / Space / Enter — 다음

(F1로 닫기)"""

var dialogue_active := false

var _root: Control
var _objective_panel: PanelContainer
var _objective_label: Label
var _hint_panel: PanelContainer
var _hint_label: Label
var _toast_label: Label
var _portrait_bar: HBoxContainer
var _portraits: Dictionary = {}
var _blocker: Control
var _dlg_panel: PanelContainer
var _dlg_name: Label
var _dlg_text: Label
var _dlg_next: Label
var _sheet: PanelContainer
var _sheet_body: VBoxContainer
var _help: PanelContainer
var _debug: Label
var _milestone: PanelContainer
var _milestone_label: Label

var _lines: Array = []
var _line_i := 0
var _chars := 0.0
var _typing := false
var _toast_tween: Tween
var _hint_tween: Tween


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font = UI_FONT
	theme.default_font_size = 16
	_root.theme = theme
	add_child(_root)

	_build_objective()
	_build_corner_help()
	_build_portraits()
	_build_hint()
	_build_toast()
	_build_dialogue()
	_build_sheet()
	_build_help()
	_build_debug()
	_build_milestone()


# ── 생성 ──────────────────────────────────────────────

func _style(bg: Color = Color(0.07, 0.06, 0.05, 0.88), border: Color = BORDER) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(10)
	return sb


func _panel(interactive: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style())
	p.mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	return p


func _label(text: String = "", size: int = 16, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _anchor(c: Control, left: float, top: float, right: float, bottom: float, ol: float, ot: float, orr: float, ob: float) -> void:
	c.anchor_left = left
	c.anchor_top = top
	c.anchor_right = right
	c.anchor_bottom = bottom
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = orr
	c.offset_bottom = ob


func _build_objective() -> void:
	_objective_panel = _panel()
	_objective_panel.position = Vector2(12, 12)
	_objective_label = _label("", 17, Color("#f3e2b3"))
	_objective_panel.add_child(_objective_label)
	_objective_panel.visible = false
	_root.add_child(_objective_panel)


func _build_corner_help() -> void:
	var l := _label("F1 조작법", 14, Color(1, 1, 1, 0.65))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_anchor(l, 1, 0, 1, 0, -220, 10, -14, 34)
	_root.add_child(l)


func _build_portraits() -> void:
	_portrait_bar = HBoxContainer.new()
	_portrait_bar.add_theme_constant_override("separation", 6)
	_portrait_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_portrait_bar, 0, 1, 0, 1, 12, -100, 700, -12)
	_root.add_child(_portrait_bar)


func _build_hint() -> void:
	_hint_panel = _panel()
	_hint_panel.add_theme_stylebox_override("panel", _style(Color(0.1, 0.12, 0.08, 0.9), Color("#a3c46a")))
	_anchor(_hint_panel, 0.5, 1, 0.5, 1, -330, -168, 330, -116)
	_hint_label = _label("", 15, Color("#e6f5c8"))
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_panel.add_child(_hint_label)
	_hint_panel.visible = false
	_root.add_child(_hint_panel)


func _build_toast() -> void:
	_toast_label = _label("", 22, Color("#ffe9a8"))
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_constant_override("outline_size", 6)
	_toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_anchor(_toast_label, 0.5, 0, 0.5, 0, -400, 64, 400, 100)
	_toast_label.modulate.a = 0.0
	_root.add_child(_toast_label)


func _build_dialogue() -> void:
	_blocker = Control.new()
	_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	_blocker.visible = false
	_blocker.gui_input.connect(_on_blocker_input)
	_root.add_child(_blocker)

	_dlg_panel = _panel()
	_anchor(_dlg_panel, 0.5, 1, 0.5, 1, -470, -200, 470, -24)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	_dlg_panel.add_child(v)
	_dlg_name = _label("", 19)
	v.add_child(_dlg_name)
	_dlg_text = _label("", 18, Color("#f2ede4"))
	_dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_dlg_text)
	_dlg_next = _label("▶ 클릭 / Space", 13, Color(1, 1, 1, 0.55))
	_dlg_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_dlg_next)
	_dlg_panel.visible = false
	_root.add_child(_dlg_panel)


func _build_sheet() -> void:
	_sheet = _panel()
	_anchor(_sheet, 0.5, 0, 0.5, 0, -330, 56, 330, 56)
	_sheet_body = VBoxContainer.new()
	_sheet_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_sheet_body)
	_sheet.visible = false
	_root.add_child(_sheet)


func _build_help() -> void:
	_help = _panel()
	_anchor(_help, 0.5, 0.5, 0.5, 0.5, -310, -260, 310, 260)
	var l := _label(HELP_TEXT, 15)
	_help.add_child(l)
	_help.visible = false
	_root.add_child(_help)


func _build_debug() -> void:
	_debug = _label("", 13, Color("#9fe0ff"))
	_debug.add_theme_constant_override("outline_size", 4)
	_debug.add_theme_color_override("font_outline_color", Color.BLACK)
	_anchor(_debug, 1, 0, 1, 0, -420, 36, -14, 400)
	_debug.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_debug.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_debug.visible = false
	_root.add_child(_debug)


func _build_milestone() -> void:
	_milestone = _panel(true)
	_anchor(_milestone, 0.5, 0.5, 0.5, 0.5, -280, -140, 280, 140)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	_milestone.add_child(v)
	_milestone_label = _label("", 18, Color("#f3e2b3"))
	_milestone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_milestone_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_milestone_label)
	var b := Button.new()
	b.text = "계속 둘러보기"
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func(): _milestone.visible = false)
	v.add_child(b)
	_milestone.visible = false
	_root.add_child(_milestone)


# ── 목표·힌트·알림 ────────────────────────────────────

func set_objective(text: String) -> void:
	_objective_label.text = "목표   " + text
	_objective_panel.visible = text != ""


func show_hint(text: String) -> void:
	_hint_label.text = text
	_hint_panel.visible = true
	_hint_panel.modulate.a = 0.0
	if _hint_tween:
		_hint_tween.kill()
	_hint_tween = create_tween()
	_hint_tween.tween_property(_hint_panel, "modulate:a", 1.0, 0.4)


func hide_hint() -> void:
	if _hint_tween:
		_hint_tween.kill()
	_hint_panel.visible = false


func show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.8)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.8)


func show_milestone(text: String) -> void:
	_milestone_label.text = text
	_milestone.visible = true


# ── 초상화 ────────────────────────────────────────────

func rebuild_portraits(units: Array, selected_ids: Array) -> void:
	for c in _portrait_bar.get_children():
		c.queue_free()
	_portraits.clear()
	for u in units:
		var id: String = u.unit_id
		var data: Dictionary = DataDB.characters.get(id, {})
		var p := _panel(true)
		p.custom_minimum_size = Vector2(80, 88)
		p.tooltip_text = "%s (%s)\n%s\n\n클릭: 선택 · Shift+클릭: 추가\n더블클릭: 카메라 이동 · Tab: 능력치" % [
			data.get("short_name", id), data.get("full_name", ""), data.get("post", "")]
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 2)
		p.add_child(v)
		var face := ColorRect.new()
		face.color = u.body_color
		face.custom_minimum_size = Vector2(58, 48)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(face)
		if u.has_character_art():
			var portrait := TextureRect.new()
			portrait.texture = u.character_portrait()
			portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
			face.add_child(portrait)
		else:
			var ini := _label(str(data.get("initials", "?")), 26)
			ini.set_anchors_preset(Control.PRESET_FULL_RECT)
			ini.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			ini.add_theme_constant_override("outline_size", 4)
			ini.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
			face.add_child(ini)
		var nm := _label(u.display_name, 13)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		p.gui_input.connect(_on_portrait_input.bind(id))
		_portrait_bar.add_child(p)
		_portraits[id] = p
	update_portrait_selection(selected_ids)


func update_portrait_selection(selected_ids: Array) -> void:
	for id in _portraits:
		var p: PanelContainer = _portraits[id]
		var on := selected_ids.has(id)
		p.add_theme_stylebox_override("panel", _style(Color(0.07, 0.06, 0.05, 0.88), BORDER_SELECTED if on else BORDER))


func _on_portrait_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			portrait_pressed.emit(id, mb.shift_pressed, mb.double_click)
			get_viewport().set_input_as_handled()


# ── 대화 ──────────────────────────────────────────────

## lines: [{name, color, text}, ...]
func show_dialogue(lines: Array) -> void:
	if lines.is_empty():
		dialogue_finished.emit()
		return
	_lines = lines
	_line_i = 0
	dialogue_active = true
	_blocker.visible = true
	_dlg_panel.visible = true
	_hint_panel.visible = false
	_show_line()


func _show_line() -> void:
	var l: Dictionary = _lines[_line_i]
	_dlg_name.text = str(l.get("name", ""))
	_dlg_name.add_theme_color_override("font_color", l.get("color", Color.WHITE))
	_dlg_text.text = str(l.get("text", ""))
	_dlg_text.visible_characters = 0
	_chars = 0.0
	_typing = true
	_dlg_next.visible = false


func advance_dialogue() -> void:
	if not dialogue_active:
		return
	if _typing:
		_finish_typing()
		return
	_line_i += 1
	if _line_i >= _lines.size():
		dialogue_active = false
		_blocker.visible = false
		_dlg_panel.visible = false
		dialogue_finished.emit()
	else:
		_show_line()


func _finish_typing() -> void:
	_typing = false
	_dlg_text.visible_characters = -1
	_dlg_next.visible = true


func _process(delta: float) -> void:
	if _typing:
		_chars += TYPE_SPEED * delta
		_dlg_text.visible_characters = int(_chars)
		if int(_chars) >= _dlg_text.get_total_character_count():
			_finish_typing()


func _on_blocker_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			advance_dialogue()


func _input(event: InputEvent) -> void:
	if not dialogue_active:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			advance_dialogue()
			get_viewport().set_input_as_handled()


# ── 능력치 창 ─────────────────────────────────────────

func is_sheet_open() -> bool:
	return _sheet.visible


func hide_sheet() -> void:
	_sheet.visible = false


func show_sheet(unit_id: String) -> void:
	var data: Dictionary = DataDB.characters.get(unit_id, {})
	if data.is_empty():
		_sheet.visible = false
		return
	for c in _sheet_body.get_children():
		c.queue_free()
	_sheet_body.add_child(_label("%s  —  %s" % [data.get("short_name", ""), data.get("full_name", "")], 19, Color(str(data.get("color", "#ffffff"))).lightened(0.3)))
	_sheet_body.add_child(_label("%s · %s세   |   적성 예시: %s (고정 클래스 아님)" % [
		data.get("post", ""), str(data.get("age", "?")), data.get("role_hint", "")], 14, Color("#d8cdb5")))
	for key in ["background", "expertise", "knowledge_limits"]:
		if data.has(key):
			var field := _label(str(data[key]), 13, Color("#d8cdb5"))
			field.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_sheet_body.add_child(field)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_body.add_child(cols)
	var stats: Dictionary = data.get("stats", {})
	for group in DataDB.stat_groups:
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(_label(str(group.get("name", "")), 15, Color("#f3e2b3")))
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 6)
		grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for key in group.get("keys", []):
			var value := int(stats.get(key, 0))
			grid.add_child(_label(str(DataDB.stat_labels.get(key, key)), 13))
			var bar := ProgressBar.new()
			bar.max_value = 100
			bar.value = value
			bar.show_percentage = false
			bar.custom_minimum_size = Vector2(64, 10)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			grid.add_child(bar)
			grid.add_child(_label(str(value), 13, Color("#cfe8ff")))
		col.add_child(grid)
		cols.add_child(col)
	_sheet_body.add_child(_label("능력치는 임시 배분 (시작 상한 50, 추후 리밸런싱)   ·   Tab으로 닫기", 12, Color(1, 1, 1, 0.5)))
	_sheet.visible = true


# ── 기타 ──────────────────────────────────────────────

func toggle_help() -> void:
	_help.visible = not _help.visible


func toggle_debug() -> bool:
	_debug.visible = not _debug.visible
	return _debug.visible


func set_debug_text(text: String) -> void:
	if _debug.visible:
		_debug.text = text
