# No Man's Era — 첫 마일스톤 프로토타입

노션 기획서 「No Man's Era | 게임 기획 프로젝트」의 첫 마일스톤(숲에서 깨어남 → 마을에서 4인 합류)을
Godot 4.8 + GDScript로 구현한 프로토타입입니다. 그래픽은 워커의 64×64 스프라이트를 제외하면 기획서 QA 계획대로 **임시 사각형**이고,
이동·선택·명령·이벤트 흐름을 먼저 검증하는 단계입니다.

## 실행

1. 바탕화면의 **No Man's Era 실행** 바로가기 (편집기는 **No Man's Era 편집기**)
2. 또는 PowerShell에서:
   ```powershell
   & "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64.exe" --path .
   ```

## 조작 (게임 안에서 F1)

| 입력 | 동작 |
|---|---|
| 우클릭 | 이동 / 주민 우클릭: 다가가서 대화 |
| 좌클릭 · Shift+좌클릭 · 드래그 · 더블클릭 | 선택 · 추가/해제 · 박스 선택 · 화면 안 전원 |
| Ctrl+A / X | 전원 선택 / 정지 |
| Ctrl+1~9 / 1~9 | 부대 지정 / 호출 (두 번 누르면 카메라 이동) |
| 커서를 화면 가장자리·귀퉁이로 / 휠 / 가운데 드래그 | 카메라 이동 / 줌 / 이동 (커서는 창 안에 고정, Alt+Tab으로 전환) |
| Space / Y | 선택 대원에게 카메라 이동 / 선택 대원 중심 따라가기 (다시 Y 또는 화면 이동 시 해제) |
| Tab / H / F5 / F9 / F10 | 능력치 / 힌트 / 저장 / 불러오기 / 디버그 |

## 워커 스프라이트

- 워커만 원본 얼굴·복장 기반 64×64 스프라이트를 사용합니다. 좌우 보행 6프레임, 정면·후면 기본 지면 자세 및 임시 발걸음, 임시 쓰러짐 자세가 있습니다.
- 보행 프레임은 이동 거리를 기준으로 갱신하며, 정지 시 기본 자세로 복귀합니다. 선택 표시와 클릭 판정, 기존 길찾기·저장·이벤트는 유지합니다.
- 아틀라스 `assets/characters/walker.png`: 7열 × 5행, 셀 64×64. 행은 오른쪽/왼쪽/아래/위/쓰러짐, 열 0은 기본 자세, 열 1~6은 걸음. 쓰러짐은 첫 열만 사용합니다.
- 상하 보행과 쓰러짐 자세는 프로토타입용입니다. 이후 별도 제작한 애니메이션으로 교체할 수 있습니다.

## 브룩스와 초기 위생 복선

- 브룩스는 정형외과 전문의 출신 전직 군의관이자 PMC 의무 담당이다. 야전응급의료와 공중보건에 능하지만 약품 합성·분리 및 균주 개량은 전문 분야가 아니다.
- 첫 마을 도착 대사에서 식수와 손 씻기를 언급한다. 이후 역병과 종교 권위의 갈등으로 이어질 수 있는 초기 복선이며, 아직 역병·이단심문 이벤트나 항생제 개발은 구현하지 않았다.
- 전원 현직 군 계급 표기와 관련 호칭을 제거했다. 능력치 및 이동 공식은 기존 임시값을 유지한다.

## 구조

```
data/                       ← 내용은 전부 여기 (코드 수정 없이 고칠 수 있음)
  characters.json           8인 프로필·능력치 (노션 02·10)
  dialogue.json             대사 (노션 예시 대사 + 검토용 임시 대사)
  scenario_opening.json     배치·NPC·목표/힌트·이벤트 순서
  maps/opening.json         맵 (seed 고정 생성 숲 + 마을)
scripts/
  main.gd                   조립·저장/불러오기·힌트
  autoload/data_db.gd       JSON 로더
  autoload/game_state.gd    플래그·파티·저장 파일
  world/world_map.gd        타일·길찾기(AStarGrid2D)·임시 그래픽
  units/unit.gd, npc_unit.gd  공통 유닛 (1~15명 같은 구조), NPC 행동(배회·안내)
  control/selection_manager.gd, camera_controller.gd
  ui/hud.gd                 목표·힌트·초상화·대화창·능력치 창
  events/event_runner.gd    데이터 기반 이벤트 실행기
tests/smoke_test.gd         오프닝 자동 진행 + 저장/불러오기 검사
```

자동 테스트:
```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.8-stable_win64_console.exe" --headless --path . res://tests/smoke_test.tscn
```

## 확정이 아닌 것 (검토용 임시값)

대사 대부분, 좌표, 이동 속도 공식(순발력·지구력 기반), 힌트 문구·대기 시간, 카메라 줌 수치,
나이 등 '(제안)' 항목. 기획서 범위(첫 마을 도착·4인 합류) 이후의 스토리는 작성하지 않았습니다.
