extends Node2D
## 게임 루트. 월드·유닛·카메라·선택·UI·이벤트를 조립하고 서로 연결한다.
## 내용(대사·좌표·순서)은 data/ JSON에 있고, 여기에는 규칙만 있다.

var world: WorldMap
var units_root: Node2D
var camera: CameraController
var selection: SelectionManager
var hud: Hud
var events: EventRunner

var scenario: Dictionary
var squad: Dictionary = {}   # id -> Unit (분대원: 합류 전/후 모두)
var npcs: Dictionary = {}    # id -> NpcUnit
var objective_id := ""

var _pending_talk = null
var _hint_time := 0.0
var _hint_shown := false


func _ready() -> void:
	scenario = DataDB.scenario
	world = WorldMap.new()
	world.name = "World"
	add_child(world)
	world.build(DataDB.maps.get(str(scenario.get("map", "opening")), {}))

	units_root = Node2D.new()
	units_root.name = "Units"
	units_root.y_sort_enabled = true
	add_child(units_root)

	selection = SelectionManager.new()
	selection.name = "Selection"
	selection.main = self
	add_child(selection)

	camera = CameraController.new()
	camera.name = "Camera"
	add_child(camera)
	camera.set_map_size(world.pixel_size())
	camera.make_current()

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)

	events = EventRunner.new()
	events.name = "Events"
	events.main = self
	add_child(events)

	selection.selection_changed.connect(_on_selection_changed)
	selection.action_performed.connect(_on_action)
	selection.talk_requested.connect(func(npc): _pending_talk = npc)
	selection.focus_requested.connect(func(pos): camera.focus_on(pos))
	hud.portrait_pressed.connect(_on_portrait_pressed)
	GameState.flag_changed.connect(func(_f): refresh_spawns())

	var save := GameState.take_pending_load()
	if save.is_empty():
		_new_game()
	else:
		_apply_save(save)


func _new_game() -> void:
	GameState.reset()
	GameState.party = ["walker"]
	refresh_spawns()
	hud.rebuild_portraits(get_party_units(), [])
	var start: Dictionary = scenario.get("start", {})
	camera.set_zoom_now(float(start.get("zoom", 1.6)))
	if squad.has("walker"):
		camera.focus_on(squad["walker"].position, true)


func _process(delta: float) -> void:
	if not events.running and not hud.dialogue_active:
		events.check()
	if not events.running and not hud.dialogue_active:
		_check_pending_talk()
	_update_hint(delta)
	if Engine.get_frames_drawn() % 10 == 0:
		_update_debug()


# ── 유닛 생성·조회 ────────────────────────────────────

## 플래그에 따라 등장해야 할 분대원·NPC를 만들거나 없앤다.
func refresh_spawns() -> void:
	var placements: Dictionary = scenario.get("placements", {})
	for id in placements:
		var p: Dictionary = placements[id]
		if squad.has(id):
			continue
		if GameState.party.has(id) or GameState.flags_all(p.get("appear", [])):
			var c: Array = p.get("cell", [0, 0])
			_spawn_squad(id, world.cell_to_world(Vector2i(int(c[0]), int(c[1]))), bool(p.get("downed", false)))
	for n in scenario.get("npcs", []):
		var id := str(n.get("id", ""))
		var visible_now: bool = GameState.flags_all(n.get("appear", [])) and not GameState.flags_any(n.get("hide", []))
		if visible_now and not npcs.has(id):
			_spawn_npc(n, {})
		elif not visible_now and npcs.has(id):
			npcs[id].queue_free()
			npcs.erase(id)


func _spawn_squad(id: String, pos: Vector2, downed: bool) -> Unit:
	var data: Dictionary = DataDB.characters.get(id, {})
	var stats: Dictionary = data.get("stats", {})
	# 이동 속도: 순발력·지구력 기반 임시 공식(미확정)
	var spd := 70.0 + float(stats.get("quickness", 35)) * 0.6 + float(stats.get("stamina", 35)) * 0.2
	var u := Unit.new()
	u.name = "Squad_" + id
	u.setup(id, str(data.get("short_name", id)), str(data.get("initials", "")), Color(str(data.get("color", "#ffffff"))), spd, world)
	u.position = pos
	u.downed = downed
	u.is_party = GameState.party.has(id)
	u.dest_cell = world.world_to_cell(pos)
	units_root.add_child(u)
	squad[id] = u
	return u


func _spawn_npc(def: Dictionary, saved: Dictionary) -> NpcUnit:
	var id := str(def.get("id", ""))
	var sp: Dictionary = DataDB.speaker_info(str(def.get("speaker", "")))
	var n := NpcUnit.new()
	n.name = "Npc_" + id
	n.setup(id, str(sp["name"]), str(def.get("label", "")), Color(str(def.get("color", "#aaaaaa"))), float(def.get("speed", 85.0)), world)
	n.body_scale = float(def.get("size", 1.0))
	n.speaker = str(def.get("speaker", ""))
	n.talk_options = def.get("talk", [])
	n.behavior = str(def.get("behavior", "idle"))
	n.wander_radius = int(def.get("wander_radius", 3))
	var c: Array = def.get("cell", [0, 0])
	n.home_cell = Vector2i(int(c[0]), int(c[1]))
	n.position = world.cell_to_world(n.home_cell)
	n.party_provider = get_party_units
	n.guide_finished.connect(_on_guide_finished)
	if not saved.is_empty():
		var sp_pos: Array = saved.get("pos", [n.position.x, n.position.y])
		n.position = Vector2(float(sp_pos[0]), float(sp_pos[1]))
		n.behavior = str(saved.get("behavior", n.behavior))
		if n.behavior == "guide":
			n.start_guide(saved.get("guide_cells", []), str(saved.get("guide_flag", "")), int(saved.get("guide_index", 0)))
	n.dest_cell = world.world_to_cell(n.position)
	units_root.add_child(n)
	npcs[id] = n
	return n


func get_party_units() -> Array:
	var list: Array = []
	for id in GameState.party:
		if squad.has(id):
			list.append(squad[id])
	return list


func get_party_unit(id: String):
	if GameState.party.has(id) and squad.has(id):
		return squad[id]
	return null


func get_npcs() -> Array:
	return npcs.values()


func get_all_units() -> Array:
	return squad.values() + npcs.values()


func find_unit(id: String):
	if squad.has(id):
		return squad[id]
	if npcs.has(id):
		return npcs[id]
	return null


func party_near(pos: Vector2, dist: float, exclude) -> bool:
	for u in get_party_units():
		if u != exclude and u.position.distance_to(pos) <= dist:
			return true
	return false


# ── 이벤트 액션에서 쓰는 기능 ─────────────────────────

func play_dialogue(id: String) -> void:
	var raw: Array = DataDB.dialogues.get(id, [])
	if raw.is_empty():
		push_warning("대사 없음: %s" % id)
		return
	var lines: Array = []
	for l in raw:
		var info := DataDB.speaker_info(str(l.get("speaker", "")))
		lines.append({"name": info["name"], "color": info["color"], "text": str(l.get("text", ""))})
	_set_world_input(false)
	hud.show_dialogue(lines)
	await hud.dialogue_finished
	_set_world_input(true)


func join_party(id: String) -> void:
	if not squad.has(id) or GameState.party.has(id):
		return
	GameState.party.append(id)
	var u: Unit = squad[id]
	u.is_party = true
	u.downed = false
	hud.rebuild_portraits(get_party_units(), selection.selected_ids())
	hud.show_toast("%s 합류  (%d / 8)" % [u.display_name, GameState.party.size()])


func stand_up(id: String) -> void:
	var u = find_unit(id)
	if u != null:
		u.downed = false


func stop_party() -> void:
	for u in get_party_units():
		u.stop()


func select_ids(ids: Array) -> void:
	var list: Array = []
	for id in ids:
		var u = get_party_unit(str(id))
		if u != null:
			list.append(u)
	selection.set_selection(list)


func focus_unit(id: String, instant: bool = false) -> void:
	var u = find_unit(id)
	if u != null:
		camera.focus_on(u.position, instant)


func start_guide(npc_id: String, path: Array, flag: String) -> void:
	if npcs.has(npc_id):
		npcs[npc_id].start_guide(path, flag)


func set_objective(id: String) -> void:
	objective_id = id
	var o: Dictionary = scenario.get("objectives", {}).get(id, {})
	hud.set_objective(str(o.get("text", "")))
	_hint_time = 0.0
	_hint_shown = false
	hud.hide_hint()


# ── 입력·상호작용 ─────────────────────────────────────

func _set_world_input(enabled: bool) -> void:
	selection.input_enabled = enabled
	camera.input_enabled = enabled


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo or hud.dialogue_active:
		return
	match k.keycode:
		KEY_F1:
			hud.toggle_help()
		KEY_TAB:
			_toggle_sheet()
		KEY_F5:
			save_game()
		KEY_F9:
			load_game()
		KEY_F10:
			if hud.toggle_debug():
				_update_debug()
		KEY_H:
			GameState.hints_enabled = not GameState.hints_enabled
			hud.show_toast("힌트 " + ("켜짐" if GameState.hints_enabled else "꺼짐"))
			if not GameState.hints_enabled:
				hud.hide_hint()
		KEY_SPACE:
			if not selection.selected.is_empty():
				camera.focus_on(selection.center_of(selection.selected))
		KEY_Y:
			_toggle_follow()
		_:
			return
	get_viewport().set_input_as_handled()


## Y: 지금 선택한 대원들의 중심을 화면이 따라간다. 다시 누르거나 화면을 직접 움직이면 해제.
func _toggle_follow() -> void:
	if camera.is_following():
		camera.stop_follow()
		hud.show_toast("화면 따라가기 해제")
		return
	if selection.selected.is_empty():
		hud.show_toast("따라갈 대원을 선택하세요")
		return
	camera.follow(selection.selected)
	hud.show_toast("화면 따라가기 (%d명)  ·  Y: 해제" % selection.selected.size())


func _toggle_sheet() -> void:
	if hud.is_sheet_open():
		hud.hide_sheet()
		return
	var ids := selection.selected_ids()
	if ids.is_empty():
		hud.show_toast("능력치를 볼 대원을 선택하세요")
		return
	hud.show_sheet(str(ids[0]))


func _on_selection_changed() -> void:
	var ids := selection.selected_ids()
	hud.update_portrait_selection(ids)
	if hud.is_sheet_open():
		if ids.is_empty():
			hud.hide_sheet()
		else:
			hud.show_sheet(str(ids[0]))


func _on_portrait_pressed(id: String, additive: bool, focus: bool) -> void:
	var u = get_party_unit(id)
	if u == null:
		return
	if focus:
		camera.focus_on(u.position)
	if additive:
		var list: Array = selection.selected.duplicate()
		if list.has(u):
			list.erase(u)
		else:
			list.append(u)
		selection.set_selection(list)
	else:
		selection.set_selection([u])


func _on_action(kind: String) -> void:
	GameState.set_flag("did:" + kind)
	var o: Dictionary = scenario.get("objectives", {}).get(objective_id, {})
	if str(o.get("hint_unless", "")) == kind:
		hud.hide_hint()


func _check_pending_talk() -> void:
	if _pending_talk == null:
		return
	if not is_instance_valid(_pending_talk):
		_pending_talk = null
		return
	if not party_near(_pending_talk.position, WorldMap.TILE * 1.8, _pending_talk):
		return
	var npc: NpcUnit = _pending_talk
	_pending_talk = null
	var dlg := npc.current_talk()
	if dlg == "":
		return
	GameState.set_flag("did:talked")
	var o: Dictionary = scenario.get("objectives", {}).get(objective_id, {})
	if str(o.get("hint_unless", "")) == "talked":
		hud.hide_hint()
	play_dialogue(dlg)


func _on_guide_finished(npc: NpcUnit) -> void:
	if npc.guide_flag != "":
		GameState.set_flag(npc.guide_flag)


## 막혔을 때만 짧은 힌트: 목표가 바뀐 뒤 일정 시간 안에 해당 조작을 안 했으면 표시.
func _update_hint(delta: float) -> void:
	if objective_id == "" or _hint_shown or not GameState.hints_enabled or hud.dialogue_active:
		return
	var o: Dictionary = scenario.get("objectives", {}).get(objective_id, {})
	var hint := str(o.get("hint", ""))
	if hint == "":
		return
	var unless := str(o.get("hint_unless", ""))
	if unless != "" and GameState.has_flag("did:" + unless):
		return
	_hint_time += delta
	if _hint_time >= float(o.get("hint_delay", 15)):
		hud.show_hint(hint)
		_hint_shown = true


# ── 저장 / 불러오기 ───────────────────────────────────

func save_game() -> void:
	if events.running or hud.dialogue_active:
		hud.show_toast("지금은 저장할 수 없습니다")
		return
	var data := {
		"flags": GameState.flags,
		"party": GameState.party,
		"objective": objective_id,
		"camera": [camera.position.x, camera.position.y, camera.target_zoom],
		"groups": selection.groups,
		"selected": selection.selected_ids(),
		"squad": {},
		"npcs": {},
	}
	for id in squad:
		var u: Unit = squad[id]
		data["squad"][id] = {"pos": [u.position.x, u.position.y], "downed": u.downed}
	for id in npcs:
		var n: NpcUnit = npcs[id]
		var cells: Array = []
		for c in n.guide_cells:
			cells.append([c.x, c.y])
		data["npcs"][id] = {"pos": [n.position.x, n.position.y], "behavior": n.behavior,
			"guide_cells": cells, "guide_index": n.guide_index, "guide_flag": n.guide_flag}
	if GameState.write_save(data):
		hud.show_toast("저장했습니다 (F9로 불러오기)")
	else:
		hud.show_toast("저장 실패")


func load_game() -> void:
	var data := GameState.read_save()
	if data.is_empty():
		hud.show_toast("저장 파일이 없습니다")
		return
	GameState.queue_load(data)
	get_tree().reload_current_scene()


func _apply_save(d: Dictionary) -> void:
	GameState.flags = d.get("flags", {})
	GameState.party = d.get("party", ["walker"])
	var saved_squad: Dictionary = d.get("squad", {})
	for id in saved_squad:
		var e: Dictionary = saved_squad[id]
		var p: Array = e.get("pos", [0, 0])
		_spawn_squad(id, Vector2(float(p[0]), float(p[1])), bool(e.get("downed", false)))
	var saved_npcs: Dictionary = d.get("npcs", {})
	for def in scenario.get("npcs", []):
		var nid := str(def.get("id", ""))
		if saved_npcs.has(nid):
			_spawn_npc(def, saved_npcs[nid])
	refresh_spawns()
	var groups: Dictionary = d.get("groups", {})
	for k in groups:
		selection.groups[int(k)] = groups[k]
	hud.rebuild_portraits(get_party_units(), [])
	select_ids(d.get("selected", []))
	set_objective(str(d.get("objective", "")))
	var cam: Array = d.get("camera", [0, 0, 1.6])
	camera.set_zoom_now(float(cam[2]))
	camera.focus_on(Vector2(float(cam[0]), float(cam[1])), true)
	hud.show_toast("불러왔습니다")


# ── 디버그 ────────────────────────────────────────────

func _update_debug() -> void:
	var cell := world.world_to_cell(get_global_mouse_position())
	var flag_list: Array = []
	for f in GameState.flags:
		if GameState.flags[f] and not str(f).begins_with("did:"):
			flag_list.append(f)
	hud.set_debug_text("FPS %d   마우스 칸 (%d, %d)   줌 %.2f\n목표: %s   이벤트: %s\n플래그: %s" % [
		Engine.get_frames_per_second(), cell.x, cell.y, camera.zoom.x, objective_id,
		events.current_id if events.running else "-", ", ".join(PackedStringArray(flag_list))])
