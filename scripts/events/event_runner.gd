class_name EventRunner
extends Node
## 데이터 기반 이벤트 실행기. scenario_opening.json의 "events"를 읽는다.
##
## 이벤트: {"id", "require": [플래그], "forbid": [플래그], "trigger": {...}, "actions": [...]}
##   trigger 생략 → require만 만족하면 즉시 실행
##   trigger {"type": "near", "target": 유닛 id, "radius": 칸} → 파티원이 대상 근처에 오면 실행
##   trigger {"type": "area", "center": [x, y], "radius": 칸}
## 한 번 실행한 이벤트는 "event:<id>" 플래그로 기록되어 저장/불러오기 후에도 다시 실행되지 않는다.
##
## 액션(do): dialogue, set_flag, join, stand_up, objective, guide, camera_zoom, camera_focus,
##           stop_party, select, wait, toast, milestone

var main  # main.gd
var running := false
var current_id := ""


func check() -> void:
	if running:
		return
	for ev in DataDB.scenario.get("events", []):
		if _can_fire(ev):
			run(ev)
			return


func _can_fire(ev: Dictionary) -> bool:
	var id := str(ev.get("id", ""))
	if ev.get("once", true) and GameState.has_flag("event:" + id):
		return false
	if not GameState.flags_all(ev.get("require", [])):
		return false
	if GameState.flags_any(ev.get("forbid", [])):
		return false
	var trig: Dictionary = ev.get("trigger", {})
	var radius := float(trig.get("radius", 2.5)) * WorldMap.TILE
	match str(trig.get("type", "")):
		"":
			return true
		"near":
			var target = main.find_unit(str(trig.get("target", "")))
			if target == null:
				return false
			return main.party_near(target.position, radius, target)
		"area":
			var c: Array = trig.get("center", [0, 0])
			return main.party_near(main.world.cell_to_world(Vector2i(int(c[0]), int(c[1]))), radius, null)
	push_warning("알 수 없는 트리거: %s" % trig)
	return false


func run(ev: Dictionary) -> void:
	running = true
	current_id = str(ev.get("id", ""))
	GameState.set_flag("event:" + current_id)
	for action in ev.get("actions", []):
		await _do(action)
	running = false
	current_id = ""


func _do(a: Dictionary) -> void:
	match str(a.get("do", "")):
		"dialogue":
			await main.play_dialogue(str(a["id"]))
		"set_flag":
			GameState.set_flag(str(a["flag"]), bool(a.get("value", true)))
		"join":
			main.join_party(str(a["unit"]))
		"stand_up":
			main.stand_up(str(a["unit"]))
		"objective":
			main.set_objective(str(a["id"]))
		"guide":
			main.start_guide(str(a["npc"]), a.get("path", []), str(a.get("flag", "")))
		"camera_zoom":
			main.camera.target_zoom = float(a["value"])
		"camera_focus":
			main.focus_unit(str(a["unit"]), bool(a.get("instant", false)))
		"stop_party":
			main.stop_party()
		"select":
			main.select_ids(a.get("units", []))
		"wait":
			await get_tree().create_timer(float(a.get("seconds", 0.5))).timeout
		"toast":
			main.hud.show_toast(str(a["text"]))
		"milestone":
			main.hud.show_milestone(str(a["text"]))
		_:
			push_warning("알 수 없는 액션: %s" % a)
