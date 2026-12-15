extends Node
## 자동 스모크 테스트: 오프닝을 처음부터 4인 합류까지 자동 진행하고, 저장/불러오기를 확인한다.
## 실행: Godot_console.exe --headless --path . res://tests/smoke_test.tscn
## 대사는 자동으로 넘기고, 대원은 다음 목표 지점으로 순간이동시킨다(길찾기는 별도로 검사).

const STEPS := [
	{"flag": "woke_up", "goto": ""},
	{"flag": "valverde_joined", "goto": "valverde"},
	{"flag": "brooks_joined", "goto": "brooks"},
	{"flag": "child_met", "goto": "child"},
	{"flag": "child_guide_done", "goto": "follow_child"},
	{"flag": "village_arrived", "goto": "child"},
	{"flag": "moretti_joined", "goto": "moretti"},
]

var main
var step := 0
var frames := 0
var phase := "play"
var failures: Array = []


func _ready() -> void:
	GameState.reset()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_check_paths()


func _check_paths() -> void:
	var w: WorldMap = main.world
	var placements: Dictionary = DataDB.scenario["placements"]
	var start := w.cell_to_world(Vector2i(8, 25))
	var targets := {"valverde": [28, 14], "brooks": [42, 34], "child": [57, 24], "village": [73, 25], "moretti": [84, 28]}
	for k in targets:
		var c: Array = targets[k]
		var p := w.find_path(start, w.cell_to_world(Vector2i(c[0], c[1])))
		var end_ok := p.size() > 0 and p[p.size() - 1].distance_to(w.cell_to_world(Vector2i(c[0], c[1]))) < 40.0
		print("[경로] 시작 → %s: %d칸 %s" % [k, p.size(), "OK" if end_ok else "도달 불가!"])
		if not end_ok:
			failures.append("경로 없음: " + k)
	for id in placements:
		var c: Array = placements[id]["cell"]
		if not w.is_walkable(Vector2i(c[0], c[1])):
			failures.append("배치 칸이 막힘: " + id)


func _process(_delta: float) -> void:
	frames += 1
	if frames > 20000:
		failures.append("시간 초과 (단계 %d)" % step)
		_finish()
		return
	if main.hud.dialogue_active:
		main.hud.advance_dialogue()
		return
	if phase == "play":
		_play()
	elif phase == "loaded":
		_after_load()


func _play() -> void:
	if step >= STEPS.size():
		if not main.events.running:  # 이벤트 중에는 저장이 막혀 있으므로 끝날 때까지 기다린다
			_test_save_load()
		return
	var s: Dictionary = STEPS[step]
	if GameState.has_flag(s["flag"]):
		print("[진행] %s  파티=%s  목표=%s" % [s["flag"], GameState.party, main.objective_id])
		step += 1
		return
	if main.events.running:
		return
	match str(s["goto"]):
		"":
			pass
		"follow_child":
			# 실제 이동으로 아이를 따라간다(안내·대기 로직 검사)
			var child = main.npcs.get("child")
			if child and frames % 30 == 0:
				for u in main.get_party_units():
					if not u.is_moving():
						u.move_to(child.position + Vector2(-48, 0))
		_:
			var target = main.find_unit(str(s["goto"]))
			if target:
				var i := 0
				for u in main.get_party_units():
					u.stop()
					u.position = target.position + Vector2(-40 - i * 20, 20)
					i += 1


func _test_save_load() -> void:
	if GameState.party.size() != 4:
		failures.append("파티 인원 %d (기대 4)" % GameState.party.size())
	main.selection.set_selection(main.get_party_units())
	main.selection.move_group(main.squad["moretti"].position + Vector2(64, 0))
	var dests := {}
	for u in main.get_party_units():
		dests[u.dest_cell] = true
	if dests.size() != 4:
		failures.append("집단 이동 목적지가 겹침: %s" % dests.keys())
	main.save_game()
	var data := GameState.read_save()
	if data.is_empty():
		failures.append("저장 파일 없음")
		_finish()
		return
	# 불러오기: 메인 씬을 새로 만들어 저장 데이터를 적용
	main.queue_free()
	GameState.reset()
	GameState.queue_load(data)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	phase = "loaded"
	frames = 0


func _after_load() -> void:
	if frames < 30:
		return
	if GameState.party.size() != 4:
		failures.append("불러온 뒤 파티 %s" % GameState.party)
	if main.npcs.size() < 4:
		failures.append("불러온 뒤 NPC 수 %d" % main.npcs.size())
	if main.events.running:
		failures.append("불러온 뒤 이벤트가 다시 실행됨: " + main.events.current_id)
	if main.objective_id != "milestone_done":
		failures.append("불러온 뒤 목표 %s" % main.objective_id)
	print("[불러오기] 파티=%s 목표=%s NPC=%d" % [GameState.party, main.objective_id, main.npcs.size()])
	# Y 따라가기: 선택 → 따라가기 켜짐 → 다시 Y로 해제
	main.select_ids(["walker", "valverde"])
	main._toggle_follow()
	if not main.camera.is_following():
		failures.append("Y 따라가기가 켜지지 않음")
	main._toggle_follow()
	if main.camera.is_following():
		failures.append("Y 따라가기가 해제되지 않음")
	main._toggle_follow()
	main.camera.focus_on(Vector2(100, 100))
	if main.camera.is_following():
		failures.append("화면 이동 후에도 따라가기 유지됨")
	_finish()


func _finish() -> void:
	if failures.is_empty():
		print("SMOKE TEST PASSED")
	else:
		print("SMOKE TEST FAILED:")
		for f in failures:
			print("  - ", f)
	get_tree().quit(0 if failures.is_empty() else 1)
