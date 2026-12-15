class_name SelectionManager
extends Node2D
## 유닛 선택과 명령.
## 좌클릭: 선택 / Shift+좌클릭: 추가·해제 / 드래그: 박스 선택 / 더블클릭: 화면 안 전원
## 우클릭: 이동(목적지를 겹치지 않게 분산) · NPC 우클릭: 다가가서 대화
## Ctrl+숫자: 부대 지정 / 숫자: 부대 호출(두 번: 카메라 이동) / Ctrl+A: 전원 / X: 정지

signal selection_changed
signal action_performed(kind: String)
signal talk_requested(npc: NpcUnit)
signal focus_requested(pos: Vector2)

const DOUBLE_MS := 350

var main  # main.gd (get_party_units 등 제공)
var selected: Array = []
var groups: Dictionary = {}
var input_enabled := true:
	set(v):
		input_enabled = v
		if not v:
			_dragging = false
			queue_redraw()

var _dragging := false
var _drag_start := Vector2.ZERO
var _drag_now := Vector2.ZERO
var _markers: Array = []
var _last_click_unit = null
var _last_click_ms := 0
var _last_group_key := -1
var _last_group_ms := 0


func _process(delta: float) -> void:
	# 버튼을 UI 위에서 뗀 경우에도 드래그가 끝나도록
	if _dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = false
		_finish_left(Input.is_key_pressed(KEY_SHIFT))
	if _dragging:
		_drag_now = get_global_mouse_position()
	for m in _markers:
		m["t"] += delta
	_markers = _markers.filter(func(m): return m["t"] < 0.5)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_start = get_global_mouse_position()
				_drag_now = _drag_start
			elif _dragging:
				_dragging = false
				_drag_now = get_global_mouse_position()
				_finish_left(mb.shift_pressed)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			command(get_global_mouse_position())
			get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			_handle_key(k)


func _handle_key(k: InputEventKey) -> void:
	var code := k.keycode
	if k.ctrl_pressed and code == KEY_A:
		set_selection(main.get_party_units())
		get_viewport().set_input_as_handled()
		return
	if code == KEY_X and not k.ctrl_pressed:
		for u in selected:
			u.stop()
		get_viewport().set_input_as_handled()
		return
	if code >= KEY_1 and code <= KEY_9:
		var n := int(code - KEY_0)
		if k.ctrl_pressed:
			var ids: Array = []
			for u in selected:
				ids.append(u.unit_id)
			if not ids.is_empty():
				groups[n] = ids
				main.hud.show_toast("%d번 부대 지정 (%d명)" % [n, ids.size()])
				action_performed.emit("grouped")
		elif groups.has(n):
			var list: Array = []
			for id in groups[n]:
				var u = main.get_party_unit(str(id))
				if u != null:
					list.append(u)
			var now := Time.get_ticks_msec()
			if _last_group_key == n and now - _last_group_ms < DOUBLE_MS and not list.is_empty():
				focus_requested.emit(center_of(list))
			_last_group_key = n
			_last_group_ms = now
			set_selection(list)
		get_viewport().set_input_as_handled()


func _finish_left(additive: bool) -> void:
	var party: Array = main.get_party_units()
	var rect := Rect2(_drag_start, _drag_now - _drag_start).abs()
	var picked: Array = []
	if rect.size.length() < 8.0:
		var u = unit_at(_drag_now, party)
		if u == null:
			return  # 빈 땅 클릭은 선택을 유지한다.
		var now := Time.get_ticks_msec()
		if u == _last_click_unit and now - _last_click_ms < DOUBLE_MS:
			picked = _units_on_screen(party)
		else:
			picked = [u]
		_last_click_unit = u
		_last_click_ms = now
	else:
		for u in party:
			if rect.intersects(u.hit_rect()):
				picked.append(u)
		if picked.is_empty():
			return
	if additive:
		var merged: Array = selected.duplicate()
		for u in picked:
			if merged.has(u):
				if picked.size() == 1:
					merged.erase(u)
			else:
				merged.append(u)
		set_selection(merged)
	else:
		set_selection(picked)


func set_selection(list: Array) -> void:
	var prev_single = selected[0] if selected.size() == 1 else null
	for u in selected:
		if is_instance_valid(u):
			u.selected = false
	selected = []
	for u in list:
		if is_instance_valid(u) and u.is_party and not selected.has(u):
			selected.append(u)
			u.selected = true
	if selected.size() > 1:
		action_performed.emit("multi_selected")
	elif selected.size() == 1 and prev_single != null and selected[0] != prev_single:
		action_performed.emit("switched")
	selection_changed.emit()


func selected_ids() -> Array:
	var ids: Array = []
	for u in selected:
		if is_instance_valid(u):
			ids.append(u.unit_id)
	return ids


## 우클릭 명령: NPC면 다가가서 대화, 아니면 이동.
func command(pos: Vector2) -> void:
	selected = selected.filter(func(u): return is_instance_valid(u))
	if selected.is_empty():
		return
	var npc = unit_at(pos, main.get_npcs())
	if npc != null:
		move_group(npc.position)
		talk_requested.emit(npc)
		return
	move_group(pos)
	_markers.append({"pos": pos, "t": 0.0})
	action_performed.emit("moved")


## 선택된 유닛들을 목적지 주변의 서로 다른 칸으로 보낸다.
func move_group(pos: Vector2) -> void:
	var w: WorldMap = main.world
	var blocked := {}
	for u in main.get_all_units():
		if not selected.has(u):
			blocked[u.dest_cell if u.is_moving() else w.world_to_cell(u.position)] = true
	var cells := w.free_cells_near(w.world_to_cell(pos), selected.size(), blocked)
	var order: Array = selected.duplicate()
	order.sort_custom(func(a, b): return a.position.distance_squared_to(pos) < b.position.distance_squared_to(pos))
	for u in order:
		if cells.is_empty():
			u.move_to(pos)
			continue
		var best := 0
		var best_d := INF
		for i in cells.size():
			var d: float = u.position.distance_squared_to(w.cell_to_world(cells[i]))
			if d < best_d:
				best_d = d
				best = i
		u.move_to(w.cell_to_world(cells[best]))
		cells.remove_at(best)


func unit_at(pos: Vector2, list: Array):
	var best = null
	for u in list:
		if is_instance_valid(u) and u.hit_rect().has_point(pos):
			if best == null or u.position.y > best.position.y:
				best = u
	return best


func center_of(list: Array) -> Vector2:
	if list.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for u in list:
		sum += u.position
	return sum / list.size()


func _units_on_screen(list: Array) -> Array:
	var vis := get_viewport().get_canvas_transform().affine_inverse() * get_viewport_rect()
	return list.filter(func(u): return vis.has_point(u.position))


func _draw() -> void:
	if _dragging:
		var r := Rect2(_drag_start, _drag_now - _drag_start).abs()
		if r.size.length() >= 8.0:
			draw_rect(r, Color(0.55, 1.0, 0.35, 0.12))
			draw_rect(r, Color(0.55, 1.0, 0.35, 0.9), false, 1.5)
	for m in _markers:
		var t: float = m["t"] / 0.5
		draw_arc(m["pos"], lerpf(14.0, 4.0, t), 0.0, TAU, 20, Color(0.55, 1.0, 0.35, 1.0 - t), 2.0)
