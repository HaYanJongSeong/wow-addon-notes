# Craft Anything 인터넷 활용 조사

조사일: 2026-11-20. 공식 저장소의 README, 도구 목록, 도구 검증 현황을 직접 조회했다. 아래 웹 문서는 main 기준으로 바뀔 수 있으며, 설치된 0.6.1의 옵션은 실제 CLI 도움말을 우선한다. 문서 확인과 실기 검증을 구분한다.

## 출처
1. [공식 README](https://github.com/storytold/craft-anything/blob/main/README.md): 사용 흐름, CLI/MCP, Clean room/Deep, alpha 한계.
2. [도구 목록](https://github.com/storytold/craft-anything/blob/main/docs/tools.md): 도구 이름과 분류.
3. [검증 현황](https://github.com/storytold/craft-anything/blob/main/docs/tool-status.md): 실측 환경, partial/unverified, 세션 제약.

## 기본 사용법
설치된 Deck 실행 경로는 `$HOME/.local/bin/craft-anything-cli`다. 다음 예시는 Deck에서 실행한다.

```sh
$HOME/.local/bin/craft-anything-cli --version
$HOME/.local/bin/craft-anything-cli commands
$HOME/.local/bin/craft-anything-cli capabilities
$HOME/.local/bin/craft-anything-cli runtime-walkthrough-record --help
$HOME/.local/bin/craft-anything-cli runtime-captures-compare --help
```

공식 문서의 `runtime_walkthrough_record` 같은 도구 ID는 CLI에서 `runtime-walkthrough-record`처럼 하이픈으로 쓴다. 입력 필드·출력 형식은 설치본 도움말에서 확인한다.

## 이번 테스트에 사용할 기능
| 기능 | 용도 | 적용 한계 |
|---|---|---|
| `core-text-read` | 허용한 Lua·테스트·로그를 읽고 증거로 남김 | 실행·렌더 결과가 아님 |
| `runtime-walkthrough-record` | 오프라인 Lua 회귀의 터미널·종료 상태 기록 | 프로그램을 실제 시작하므로 실행 승인과 제한 시간 필요 |
| `runtime-captures-compare` | 두 실행의 terminal/exit/filesystem/events 차이 비교 | 동일 출력은 기능 동등성 증명이 아님 |
| `core-evidence-exports-compare` | 두 증거 export의 변경·추가·제거 검사 | 원본 export와 무결성 확인 필요 |
| `app-runtime-correlate` | 정적 변경과 실행 차이를 제공한 mapping으로 연결 | 자동 원인 확정 도구가 아님 |
| `report` | findings/evidence를 Markdown·HTML 보고서로 출력 | 기록되지 않은 검증을 만들어내지 않음 |

뒤의 세 기능은 공식 목록에서 존재를 확인했지만 설치본 실행·세부 인자는 아직 검증하지 않았다. 사용할 때 먼저 `<command> --help`를 확인한다.

## wowpad와 결합하는 순서
1. 코드 기준을 기록한다: Git HEAD, 후보 패치 SHA256, 설치본과의 차이, Lua 런타임.
2. 기존 직접 회귀를 먼저 실행한다. 현재 준비된 `offline-navigation.json`은 기존 Deck 저장소 대상이며 다른 후보 패치를 검사하지 않는다.
3. 실행을 Craft로 기록할 때 별도 evidence project를 지정한다. 입력 JSON은 실행 기기의 실제 경로로 제공한다. `~/wow-testing-prep/offline-navigation.json`은 저장소에 포함되지 않는다.
4. 두 실행의 evidence id를 같은 저장 프로젝트에서 비교한다. 종료 상태·assert 실패·stderr를 원문과 함께 확인한다.
5. 게임은 사용자가 직접 실행한다. 이후 명시 승인된 wowpad 입력·캡처와 실측 판정을 같은 시나리오 ID로 연결한다. 이는 운용상 연결이며 두 도구가 자동 통합됐다는 뜻은 아니다.

```sh
# 아래 JSON을 Deck의 현재 디렉터리에 제공한 다음 사용한다.
$HOME/.local/bin/craft-anything-cli --project $HOME/wow-test-evidence.cany runtime-walkthrough-record @offline-navigation.json
$HOME/.local/bin/craft-anything-cli --project $HOME/wow-test-evidence.cany runtime-captures-compare --left '<첫 evidence id>' --right '<둘째 evidence id>'
```

위 record/compare 인자 형식은 이전 설치본 도움말과 대조했다. 실제 record/compare 실행은 아직 하지 않았다. `--allow-run`으로 동의를 생략하지 않는다.

## 모드·세션에서 주의할 점
- **Clean room**은 내부 코드·파일을 읽지 않는 도구 정책이다. OS sandbox가 아니다.
- **Deep**은 코드·파일 검사를 허용하는 모드다. 허용된 애드온·자체 테스트 소스를 읽을 때 호출별 `--deep`을 사용하며 전역 설정은 바꾸지 않는다.
- README에 따르면 단순 조사에는 AI가 필요 없다. `chat`·`rebuild`는 별도 AI/실행·수정 경로이므로 이번 테스트 준비에 사용하지 않는다.
- CLI 호출마다 메모리 세션은 별개다. 공식 검증 문서도 CLI에서 `web-site-open` 다음 별도 호출 `web-site-capture`가 열린 사이트를 찾지 못하는 제약을 명시한다. 열린 타깃·세션의 자동 지속을 가정하지 않는다.
- 지속 세션이 필요한 경우 MCP나 앱 방식이 있지만, 이를 이유로 MCP 등록·setup·공유 서비스 재시작을 자동 수행하지 않는다. evidence 저장은 `--project`와 실제 저장 결과로 확인한다.

## Linux/WoW에서 제외하는 기능
- 공식 상태표의 UI tree 읽기·조작 지원은 macOS/Windows다. Linux WoW의 내부 프레임 탐색을 대신할 수 없다.
- WoW UI는 애드온 Lua·XML과 인게임 DebugTools로 확인한다. Unreal/Unity/Godot archive 도구를 WoW 전용 분석기로 취급하지 않는다.
- WoW 프로세스에 Frida/GDB/Rizin을 붙이지 않는다. 안티치트·DRM 우회, 메모리 조작, 게임 자동 시작은 범위 밖이다.
- Craft runtime 기록기는 자신이 시작한 프로세스를 제한 시간에 종료할 수 있으므로 WoW·Steam·wowpad daemon을 실행 대상으로 지정하지 않는다.

## 공식 검증 현황의 해석
공식 README는 early alpha이며 앱·게임 행동 검사의 일부가 미완성이라고 명시한다. tool-status의 최초 기능 감사는 2026-10-16 Windows 11 기준이고, Runtime·Frida에는 당시 미실행 항목이 있다. 이후 개별 추가 검증도 있으므로 표의 Verified를 Deck/WoW 실기 성공으로 확대하지 않는다. 도구 수는 README와 생성 목록 사이에도 차이가 있어 고정 기능 보장 수치로 쓰지 않는다.

## 현재 확인 수준
- 인터넷 공식 3문서 조회: 완료.
- Deck 설치본 0.6.1 도움말·텍스트 읽기: 이전 턴 실제 성공.
- 이번 턴: 문서 조사·로컬 활용법 저장만 수행.
- runtime 기록·비교, wowpad 연동, 실게임: 미실행.
