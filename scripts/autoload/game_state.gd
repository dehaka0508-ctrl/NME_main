extends Node
## 진행 상태(플래그·파티)와 저장/불러오기.
## 씬을 다시 불러와도 유지되는 오토로드다.
## 플래그 규칙: 스토리 진행은 일반 이름(woke_up 등), 이미 실행한 이벤트는 "event:<id>",
## 플레이어가 해본 조작은 "did:<종류>" (힌트를 띄울지 판단하는 데 쓴다).

signal flag_changed(flag: String)

const SAVE_PATH := "user://save_slot1.json"
const SAVE_VERSION := 1

var flags: Dictionary = {}
var party: Array = []          # 합류 순서대로 캐릭터 id
var hints_enabled := true
var _pending_load: Dictionary = {}


func reset() -> void:
	flags = {}
	party = []


func has_flag(flag: String) -> bool:
	return bool(flags.get(flag, false))


func flags_all(list: Array) -> bool:
	for f in list:
		if not has_flag(str(f)):
			return false
	return true


func flags_any(list: Array) -> bool:
	for f in list:
		if has_flag(str(f)):
			return true
	return false


func set_flag(flag: String, value: bool = true) -> void:
	if has_flag(flag) == value:
		return
	flags[flag] = value
	flag_changed.emit(flag)


func write_save(data: Dictionary) -> bool:
	data["version"] = SAVE_VERSION
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("저장 실패: %s" % FileAccess.get_open_error())
		return false
	f.store_string(JSON.stringify(data, "\t"))
	return true


func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		return parsed
	return {}


## 불러오기는 씬을 새로 시작한 뒤 적용한다(반쯤 남은 상태가 섞이지 않도록).
func queue_load(data: Dictionary) -> void:
	_pending_load = data


func take_pending_load() -> Dictionary:
	var d := _pending_load
	_pending_load = {}
	return d
