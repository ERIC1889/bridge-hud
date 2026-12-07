# Bridge HUD

맥북 바탕화면에 바로 떠 있는 개인용 HUD입니다. 카드나 창 없이 글자와 선만 배경화면 위에 놓이고, 일정, 다음 할 일, Claude Code의 작업 상태, 캡처, 작업 기록을 한 화면에서 봅니다.

- 화면은 HTML/CSS/SVG로 그리고, 얇은 Swift 맥 앱이 그것을 바탕화면 높이의 투명한 창에 띄웁니다.
- 버튼과 글자만 클릭을 받고, 나머지 자리는 클릭이 바탕화면으로 그대로 통과합니다.
- HUD 창은 키보드를 받지 않습니다. 쓰던 앱의 입력이 끊기지 않습니다.
- 다른 창에 가려져 있으면 그리기와 타이머를 멈춥니다.
- 외부 의존성이 없습니다. Swift 패키지 하나와, 번들러 없이 쓰는 ES 모듈뿐입니다.

![Bridge HUD의 전체 화면](assets/hud.png)

> 이 문서의 그림은 예시 데이터로 그린 것입니다. 실제로는 배경이 없고, 글자와 선이 쓰고 있는 배경화면 위에 바로 놓입니다. 메뉴 막대와 Dock 자리는 비워 둡니다.

## 목차

1. [무엇을 하나](#무엇을-하나)
2. [필요한 것](#필요한-것)
3. [빠른 설치](#빠른-설치)
4. [AI에게 설치와 설정 맡기기](#ai에게-설치와-설정-맡기기)
5. [직접 설치하기](#직접-설치하기)
6. [설정 파일](#설정-파일)
7. [연동 설정](#연동-설정)
8. [사용법](#사용법)
9. [파일 위치](#파일-위치)
10. [이 맥 밖으로 나가는 것](#이-맥-밖으로-나가는-것)
11. [문제 해결](#문제-해결)
12. [지우기](#지우기)
13. [개발](#개발)
14. [알려진 한계](#알려진-한계)

## 무엇을 하나

| 위젯 | 하는 일 |
|---|---|
| **Briefing** | 화면이 켜질 때 한 줄을 타이핑합니다. 기본은 일정 수와 할 일 수로 만든 정해진 문장이고, Codex CLI가 있으면 하루에 한 번 Codex가 씁니다. |
| **Today** | 24시간 링에 오늘 일정을 호로 그리고, 남은 일정 세 줄을 보여줍니다. `작업 시작`, `빠른 메모` 버튼과 최근 메모 세 줄이 있습니다. |
| **Carry on** ('이어서') | 프로젝트마다 "다음 할 일" 한 줄, 브랜치 도식, 변경 파일 수를 보여주고 Cursor로 엽니다. |
| **Captures** | 버튼 하나로 화면을 찍고, 찍어 둔 그림을 복사하고, 끌어다 쓰고, 보관하고, 오래된 것은 휴지통으로 보냅니다. |
| **Next fixture** | 경기 일정(ICS)에서 다음 경기와 남은 시간을 보여줍니다. |
| **Claude** (AI 코어) | Claude Code가 작업 중인지, 확인을 기다리는지, 끝났는지를 보여주고 오늘 쓴 토큰을 고리로 그립니다. 오래 걸린 작업이 끝나면 다른 창 위로 조용히 알립니다. |
| **Log** | 프로젝트를 하면서 적은 문제, 결정, 해결을 최근 네 줄 보여줍니다. |
| **Debrief** | 쌓인 기록과 커밋 제목을 Codex에게 넘겨 포트폴리오용 글이나 회고로 정리합니다. |

<p>
  <img src="assets/left.png" alt="왼쪽 줄: Briefing, Today, Carry on, Captures" width="56%">
  <img src="assets/right.png" alt="오른쪽 줄: Next fixture, Claude, Log, Debrief" width="37%">
</p>

그 밖에:

- **단축키 입력창**: 어느 앱에서든 ⌃⌥L을 누르면 화면 위쪽에 입력창이 떠서 메모나 기록 한 줄을 적습니다.
- **메뉴 막대 목록**: HUD가 창에 가려져 있어도 메뉴 막대 아이콘에서 캡처 목록과 기록 칸을 꺼냅니다.
- **접기와 옮기기**: 위젯 제목을 누르면 접히고, 누른 채 끌면 자리를 옮깁니다.
- **테마와 위젯**: 테마 14가지([테마 모음](#테마-모음)) 중에서 고르고, 위젯마다 켜고 끄고, 크기를 60~150 %로 바꿉니다.

## 필요한 것

| 항목 | 내용 |
|---|---|
| 맥 | **내장 화면이 있는 맥북**, macOS 15 이상. HUD는 한 화면에 뜹니다: 기본은 내장 화면, 메뉴(위젯 → 외부 모니터에 두기)에서 외부 모니터로 옮길 수 있습니다. |
| 빌드 도구 | Swift 6 이상 (Xcode 16 이상을 권합니다. `swift --version`으로 확인) |
| Node.js | 18 이상. Claude Code 훅 설치 스크립트와 웹 테스트에만 씁니다. 앱을 쓰는 데는 필요 없습니다. |

아래는 쓰는 기능에만 필요합니다. 없어도 나머지는 동작합니다.

| 선택 항목 | 쓰는 곳 |
|---|---|
| [Claude Code](https://claude.com/claude-code) | AI 코어의 상태와 토큰 |
| Codex CLI (로그인된 상태) | Debrief의 정리, Codex가 쓰는 브리핑 |
| Notion 통합(API 키) | 빠른 메모를 Notion 페이지에 저장 |
| Cursor | 'Cursor에서 열기', '작업 시작' |
| iTerm2 | '작업 시작'이 프로젝트 폴더에서 새 창을 엶 (없으면 Cursor만 엶) |
| 맥 캘린더에 연결된 계정 | 일정 링과 목록. Google 캘린더는 시스템 설정 → 인터넷 계정에 추가해야 보입니다. |
| Apple Development 인증서 | 다시 설치해도 권한이 풀리지 않게 함 ([서명과 권한](#서명과-권한)) |

## 빠른 설치

```bash
git clone https://github.com/ERIC1889/bridge-hud.git
cd bridge-hud
scripts/install.sh
```

`scripts/install.sh`가 릴리스로 빌드해서 `~/Applications/BridgeHUD.app`에 설치하고 바로 띄웁니다. 메뉴 막대에 아이콘이 생기고 바탕화면에 HUD가 나타납니다.

그다음 할 일:

1. `~/.config/bridge-hud/config.json`에 프로젝트를 등록합니다. → [설정 파일](#설정-파일)
2. Claude Code를 쓰면 훅을 설치합니다. → [Claude Code 훅](#claude-code-훅)
3. Today의 "캘린더 접근 허용"을 눌러 일정을 켭니다. → [캘린더](#캘린더)
4. 필요하면 Notion, Codex, 스크린샷 저장 위치를 설정합니다. → [연동 설정](#연동-설정)

## AI에게 설치와 설정 맡기기

저장소 폴더에서 AI 코딩 도구(Claude Code, Codex, Cursor 등)를 열고 아래 프롬프트를 그대로 붙여 넣으면, AI가 소스를 읽고 설치부터 설정까지 진행합니다. 값이 필요한 곳에서는 AI가 하나씩 묻습니다.

프롬프트에는 비밀 값이 들어가지 않습니다. Notion 키는 AI에게 주지 말고, AI가 알려 주는 명령을 터미널에서 직접 실행하세요.

````text
당신은 지금 Bridge HUD 저장소 폴더에서 일하고 있습니다. 이 맥에 Bridge HUD를 설치하고 설정까지
끝내 주세요. 근거는 이 저장소의 README.md와 소스 코드입니다. 추측하지 말고, 모르는 것은 저에게
물어보세요.

[먼저 읽을 것]
- README.md (설치, 설정 파일, 연동 설정, 문제 해결)
- scripts/install.sh, scripts/bundle.sh, scripts/install-hooks.mjs
- Sources/HUDCore/Config.swift (설정 키, 기본값, 허용 범위)
- Sources/HUDCore/Paths.swift (파일 위치)

[지켜야 할 것]
1. sudo를 쓰지 않습니다. 소스 코드를 고치지 않습니다. git commit과 push를 하지 않습니다.
2. ~/.config/bridge-hud/ 안의 파일은 제 데이터입니다. config.json 말고는 열지도, 고치지도,
   지우지도 않습니다. config.json이 이미 있으면 먼저 읽고, 제가 바꾸자고 한 키만 바꾸고 나머지
   줄은 그대로 둡니다. 저장하기 전에 바뀔 내용을 보여 주고 제 확인을 받습니다.
3. Notion 통합 키는 묻지도, 받지도, 읽지도, 출력하지도 않습니다. 키를 키체인에 넣는 명령은 제가
   터미널에서 직접 실행합니다. 키체인을 읽는 명령(security find-generic-password 등)을 실행하지
   않습니다.
4. 이 앱 밖의 설정을 바꾸는 일(Claude Code의 settings.json에 훅 넣기, 맥의 스크린샷 저장 위치
   바꾸기)은 바뀔 내용과 되돌리는 방법을 먼저 보여 주고, 제가 좋다고 한 뒤에만 합니다.
5. 권한 창(캘린더, 화면 기록, 폴더 접근)은 제가 직접 허용합니다. 어디서 무엇을 누르면 되는지만
   알려 주세요. 제 화면이나 키보드, 마우스를 조작하지 않습니다.
6. 제 기록, 일정, 메모로 Codex를 실행하지 않습니다.
7. 질문은 한 번에 하나씩 합니다. 각 질문에 기본값과 추천을 함께 적어 주세요.

[순서]
1단계. 환경 확인
  - sw_vers (macOS 15 이상), swift --version (Swift 6 이상), node --version (18 이상)
  - 모자란 것이 있으면 무엇을 설치해야 하는지 알려 주고 멈춥니다.

2단계. 테스트 (실패하면 설치하지 말고 결과를 알려 주세요)
  - swift test
  - node --test web/tests/*.test.js
  - node --test scripts/*.test.mjs

3단계. 설치
  - scripts/install.sh 를 실행합니다.
  - ~/Library/Logs/BridgeHUD/hud.log 의 마지막 줄들에 "start pid="와 "web ready"가 있는지 봅니다.
  - 출력에 ad-hoc 서명 경고가 있으면 README의 "서명과 권한" 절을 세 줄로 요약해 알려 주세요.

4단계. 설정값 묻기 (하나씩, 기본값을 쓰겠다고 하면 그 키는 파일에 적지 않습니다)
  a. 프로젝트: 이름, 폴더 경로, 그리고 git을 읽을 폴더가 다르면 그 경로. 여러 개 가능(최대 12개).
     폴더가 실제로 있는지 확인합니다.
  b. desktopIcons: 바탕화면 오른쪽 끝에 세로로 놓인 아이콘 수 (0~5, 기본 3)
  c. scale: HUD 크기 (0.7~1.0, 기본 0.75)
  d. hotkey: 입력창 단축키 (기본 "ctrl+alt+l")
  e. notionPage: 빠른 메모를 보낼 Notion 페이지 주소 (안 쓰면 건너뜀)
  f. fixtureFeed: 다음 경기 일정의 ICS 주소 (기본값을 쓰면 건너뜀)
  g. captureKeepDays (1~365, 기본 7), captureCopy (기본 true)
  h. launchAtLogin (기본 true)

5단계. ~/.config/bridge-hud/config.json 저장
  - 유효한 JSON인지 확인한 뒤 저장합니다. 앱은 파일이 바뀌면 스스로 다시 읽습니다.
  - 로그에 "config reload"가 찍혔고 "config problem"이 없는지 확인합니다.

6단계. Notion (4단계 e에서 주소를 받았을 때만)
  - README의 "Notion" 절 순서대로 안내합니다. 통합 만들기, 페이지에 연결하기, 키체인 명령.
  - 키체인 명령은 제가 실행하고, 끝났다고 하면 다음으로 넘어갑니다.

7단계. Claude Code 훅 (제가 Claude Code를 쓴다고 할 때만)
  - node scripts/install-hooks.mjs --dry-run 의 출력을 보여 줍니다.
  - 제가 좋다고 하면 node scripts/install-hooks.mjs --apply 를 실행하고 출력과 백업 파일 이름을
    알려 줍니다.

8단계. Codex (선택)
  - codex 가 설치돼 있는지와 codex login status 만 확인합니다.
  - README의 "Codex" 절에서, 무엇이 언제 Codex로 나가는지 요약해 알려 주세요.

9단계. 스크린샷 저장 위치 (선택)
  - ⌘⇧3·4·5로 찍은 것도 Captures에 보이게 할지 묻습니다.
  - 좋다고 하면 지금 값을 먼저 읽어 알려 주고, README의 "스크린샷 저장 위치" 절의 명령을 실행합니다.

10단계. 마무리
  - 제가 직접 해야 하는 일을 알려 줍니다: Today의 "캘린더 접근 허용" 누르기, 첫 캡처 때 화면 기록
    허용하기, 폴더 접근 허용하기.
  - 한 일, 바꾼 파일, 남은 일을 짧게 정리합니다.
````

## 직접 설치하기

### 1. 빌드와 설치

```bash
scripts/install.sh
```

이 스크립트가 하는 일:

1. `scripts/bundle.sh`를 실행합니다. `swift build -c release`로 빌드하고 `build/BridgeHUD.app`을 만든 뒤 서명합니다.
   - 앱 안에는 실행 파일 `BridgeHUD`, 훅 전달 도구 `bridge-hud-hook`, 화면 파일(`Resources/web`)이 들어갑니다.
   - 이 맥에 Apple Development 인증서가 있으면 그것으로, 없으면 ad-hoc으로 서명합니다.
2. 돌고 있는 Bridge HUD를 끝냅니다.
3. `~/Applications/BridgeHUD.app`을 새 것으로 바꿉니다.
4. 설정 파일이 없으면 `~/.config/bridge-hud/config.json`을 만듭니다. 이미 있으면 건드리지 않습니다.
   - ad-hoc 서명일 때는 `{}` (앱에 들어 있는 화면 파일을 씀)
   - 인증서로 서명했을 때는 `{"webRoot": "<저장소>/web"}` (저장소의 화면 파일을 바로 씀. [개발](#개발) 참고)
5. 앱을 띄웁니다.

설치만 하지 않고 앱 묶음만 만들려면 `scripts/bundle.sh`를 씁니다.

> 인증서로 서명한 첫 설치는 `webRoot`가 저장소 폴더를 가리킵니다. 저장소를 옮기거나 지우면 HUD가 비어 보입니다. 그때는 설정 파일에서 `webRoot` 줄을 지우세요. 앱에 들어 있는 화면 파일을 씁니다.

### 2. 확인

```bash
tail -n 20 ~/Library/Logs/BridgeHUD/hud.log
```

`start pid=…`와 `web ready`가 보이면 떠 있는 것입니다. 메뉴 막대에 아이콘이 있고, 내장 화면(옮겼으면 그 모니터)의 바탕화면에 HUD가 보입니다.

### 서명과 권한

인증서 없이(ad-hoc) 서명한 앱은 **다시 설치할 때마다 맥에게 새 앱**입니다. 그래서 캘린더와 화면 기록 권한이 설치할 때마다 풀립니다. 설정에는 켜진 채로 남아 있는데 통하지 않는 상태가 됩니다.

- 근본 해결: Xcode → Settings → Accounts → Manage Certificates → `+` → **Apple Development**. 무료 Apple 계정으로 만들 수 있습니다. 한 번 만들면 `scripts/bundle.sh`가 그 인증서로 서명하고, 다시 설치해도 권한이 그대로입니다.
- 그 전까지: 설치 스크립트가 ad-hoc일 때 통하지 않게 된 화면 기록 항목을 지워서(`tccutil reset ScreenCapture local.bridgehud.app`), 다음 캡처 때 맥이 처음부터 다시 묻게 합니다. 캘린더는 Today의 버튼을 다시 누르면 됩니다.

앱이 쓰는 권한은 아래가 전부입니다. 앱이 먼저 묻는 것은 없고, 해당 기능을 처음 쓸 때 맥이 묻습니다.

| 권한 | 언제 묻나 | 없으면 |
|---|---|---|
| 캘린더 | Today의 "캘린더 접근 허용"을 눌렀을 때 | 링은 시계로만 동작 |
| 화면 및 시스템 오디오 녹음 | HUD의 캡처 버튼을 처음 눌렀을 때 | 캡처가 저장되지 않음 |
| 바탕화면·문서·다운로드 폴더 | 등록한 프로젝트 폴더가 그 아래에 있을 때 | "폴더에 접근할 수 없습니다" |
| 로그인 항목 | 묻지 않음. 시스템 설정 → 일반 → 로그인 항목에 나타남 | 로그인할 때 자동으로 뜨지 않음 |

### 업데이트

```bash
git pull
scripts/install.sh
```

설정 파일과 데이터(`~/.config/bridge-hud/`)는 그대로 남습니다.

## 설정 파일

위치는 `~/.config/bridge-hud/config.json`입니다. 설정 창은 없고 이 파일로만 설정합니다. 메뉴 막대 목록의 **설정 폴더 열기**로 폴더를 엽니다.

- 저장하면 앱이 바로 다시 읽습니다. 앱을 다시 켤 필요가 없습니다.
- 파일이 없거나 `{}`이면 전부 기본값입니다.
- 앱이 돌고 있을 때 저장한 파일의 JSON 문법이 틀리면, 쓰던 설정을 그대로 두고 로그에 `config problem`을 남깁니다.
- 앱을 켤 때 파일이 틀려 있으면 전부 기본값으로 돌고, 메뉴 막대 아이콘을 오른쪽 클릭한 메뉴 맨 위에 "설정 파일을 읽을 수 없습니다"가 나옵니다.

### 예시

```json
{
  "projects": [
    { "name": "내 프로젝트", "path": "~/dev/my-project" },
    { "name": "모노레포 / 서버", "path": "~/dev/monorepo", "git": "server" }
  ],
  "desktopIcons": 3,
  "scale": 0.75,
  "hotkey": "ctrl+alt+l",
  "notionPage": "https://www.notion.so/Quick-memo-0123456789abcdef0123456789abcdef",
  "captureKeepDays": 7,
  "captureCopy": true,
  "launchAtLogin": true
}
```

### 키

| 키 | 종류 | 기본값 | 뜻 |
|---|---|---|---|
| `projects` | 목록 | `[]` | '이어서', Log, Debrief, 입력창에 쓰는 프로젝트. 아래 참고 |
| `scale` | 숫자 | `0.75` | HUD 전체 크기. 화면에 꽉 맞춘 크기에 대한 비율이고 `0.7`~`1.0` 밖의 값은 끝값으로 맞춥니다. |
| `desktopIcons` | 정수 | `3` | 바탕화면 오른쪽 끝에 세로로 놓인 아이콘 수(`0`~`5`). 오른쪽 줄이 그 아래에서 시작합니다. 아이콘이 없으면 `0`. |
| `hotkey` | 글자 | `"ctrl+alt+l"` | 입력창 단축키. 아래 참고 |
| `notionPage` | 글자 | 없음 | 빠른 메모를 보낼 Notion 페이지의 주소나 id. 없으면 메모는 이 맥에만 남습니다. |
| `fixtureFeed` | 글자 | `https://ics.fixtur.es/v2/chelsea.ics` | 다음 경기 일정의 ICS 주소. `https://`나 `webcal://`만 받습니다. |
| `captureKeepDays` | 정수 | `7` | 캡처를 휴지통으로 보내기까지의 날 수(`1`~`365`). 범위 밖이면 기본값. |
| `captureCopy` | 참/거짓 | `true` | HUD의 캡처 버튼으로 찍을 때 클립보드에도 복사할지. |
| `tokenRingMax` | 정수 | 없음 | 토큰 고리가 가득 차는 기준. 없으면 최근 7일 중 가장 많이 쓴 날이 기준입니다. |
| `launchAtLogin` | 참/거짓 | `true` | 로그인할 때 자동으로 띄울지. `~/Applications`에 설치된 앱만 등록됩니다. |
| `webRoot` | 글자 | 없음 | 화면 파일을 읽을 폴더(개발용). 없으면 앱에 들어 있는 파일을 씁니다. |

`scale`, `launchAtLogin`, `tokenRingMax`, `webRoot`는 종류가 틀리면(예: `scale`에 글자) 파일 전체를 읽지 못한 것으로 봅니다. 나머지 키는 종류가 틀리면 그 키만 기본값이 됩니다.

### `projects`

```json
{ "name": "이름", "path": "~/dev/project", "git": "server" }
```

- `name`: HUD에 보이는 이름. 40자까지. 기록 파일 이름이 됩니다(`/`와 `:`는 `-`로 바뀜).
- `path`: 'Cursor에서 열기'와 '작업 시작'이 여는 폴더. `~`로 시작해도 됩니다.
- `git` (선택): git 정보를 읽는 폴더가 `path`와 다를 때 적습니다. 전체 경로, `~/…`, 또는 `path` 안의 폴더 이름.
- 최대 12개입니다. 이름이 같거나 같은 기록 파일로 가는 이름(`A/B`와 `A:B`, 대소문자만 다른 이름)은 먼저 적은 것만 씁니다.
- '이어서'의 한 줄과 기록은 프로젝트 **이름**에 붙습니다. 이름을 바꾸면 옛 이름 아래에 남습니다.

### `hotkey`

`"ctrl+alt+l"`처럼 `+`로 이어 적습니다. 순서와 대소문자는 상관없습니다.

- 보조 키: `ctrl`(`control`), `alt`(`option`, `opt`), `cmd`(`command`), `shift`
- 키: 영문자 `a`~`z`, 숫자 `0`~`9`, `space` 중 하나
- `ctrl`, `alt`, `cmd` 중 하나는 꼭 들어가야 합니다. 읽을 수 없으면 기본값(⌃⌥L)을 씁니다.
- 맥이 제공하는 전역 단축키 기능을 쓰므로 권한을 묻지 않습니다.

### 크기와 자리 맞추기

- 배치는 내장 화면, 아래쪽에 항상 보이는 Dock, 오른쪽 위부터 쌓이는 바탕화면 아이콘을 기준으로 잡혀 있습니다.
- 오른쪽 줄이 바탕화면 아이콘과 겹치면 `desktopIcons`를 실제 개수로 바꿉니다. 아이콘 자리는 Finder의 기본 격자에 맞춘 값이라, Finder에서 아이콘 크기나 간격을 바꿨으면 어긋날 수 있습니다.
- `scale`을 키워도 오른쪽 줄이 아이콘과 Dock 사이에 들어가는 크기까지만 커집니다.
- 위젯 하나하나의 자리는 끌어서 옮깁니다. → [접기와 옮기기](#접기와-옮기기)

## 연동 설정

### Claude Code 훅

AI 코어는 Claude Code의 훅으로 작업 상태를 받습니다. 훅을 넣지 않으면 코어는 늘 '대기'이고, 토큰 수만 보입니다.

```bash
node scripts/install-hooks.mjs --dry-run   # 무엇이 바뀔지만 보여 줌 (아무것도 안 바꿈)
node scripts/install-hooks.mjs --apply     # ~/.claude/settings.json에 넣음
node scripts/install-hooks.mjs --remove    # 넣은 것만 빼기
```

- 넣는 이벤트는 열 개입니다: `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PermissionRequest`, `Notification`, `PreToolUse`(`AskUserQuestion`만), `PostToolUse`, `PostToolUseFailure`, `Stop`, `StopFailure`.
- 넣는 명령은 `"<홈 폴더>/Applications/BridgeHUD.app/Contents/MacOS/bridge-hud-hook" 2>/dev/null || true`입니다. 비동기로 돌고, 제한 시간은 5초이고, 언제나 성공으로 끝나서 Claude Code를 막거나 느리게 하지 않습니다.
- 이미 있는 다른 훅은 건드리지 않습니다. 바꾸기 전에 `settings.json.bridge-hud-backup-<날짜-시각>` 백업을 만듭니다.
- 다른 settings 파일에 넣으려면 `--settings <경로>`를 붙입니다.
- 훅은 이 맥 안의 소켓(`~/Library/Application Support/BridgeHUD/hook.sock`)으로 작은 신호 하나만 보냅니다. 요청 내용이나 도구 입력은 기록하지 않습니다.
- 넣은 뒤에 시작한 Claude Code 세션부터 반영됩니다.

토큰 수는 훅과 상관없이 `~/.claude/projects` 아래의 세션 기록을 읽기 전용으로 읽어서 셉니다. 입력, 출력, 캐시 쓰기를 더하고 캐시 읽기는 뺍니다.

### 캘린더

1. Today의 목록 자리에 있는 **캘린더 접근 허용**을 누릅니다.
2. 맥이 묻는 창에서 허용합니다.
3. 거절했다면 같은 자리의 버튼이 시스템 설정의 캘린더 항목을 엽니다.

일정은 맥 캘린더 앱에 보이는 계정에서 읽습니다. Google 캘린더는 시스템 설정 → 인터넷 계정에 Google 계정을 추가해야 합니다.

### Notion

빠른 메모를 Notion 페이지에 체크박스 한 줄로 덧붙입니다. 설정하지 않으면 메모는 HUD와 이 맥에만 남습니다.

1. <https://www.notion.so/profile/integrations>에서 내부 통합(internal integration)을 만듭니다. 기능에서 **콘텐츠 읽기, 콘텐츠 입력, 콘텐츠 업데이트**를 켭니다. '콘텐츠 업데이트'가 없으면 HUD에서 고치거나 지운 메모가 Notion에 반영되지 않습니다.
2. 메모를 받을 페이지를 열고 `⋯` → **연결**에서 만든 통합을 추가합니다.
3. 통합의 키를 맥의 키체인에 넣습니다. 터미널에서 직접 실행하고, 묻는 자리에 키를 붙여 넣습니다. 두 번 묻고, 붙여 넣은 글자는 화면에 보이지 않습니다.

   ```bash
   security add-generic-password -s local.bridgehud.notion -a token -w
   ```

   이미 넣은 키를 바꾸려면 `-U`를 넣어 실행합니다: `security add-generic-password -U -s local.bridgehud.notion -a token -w`
4. 설정 파일의 `notionPage`에 그 페이지의 주소(또는 id)를 적습니다.

키는 설정 파일에도, 로그에도 남지 않습니다. 키체인 항목은 서비스 `local.bridgehud.notion`, 계정 `token`입니다.

### Codex

Debrief의 정리와 Codex가 쓰는 브리핑에 씁니다. 따로 키를 만들지 않고, 이 맥에 설치돼 있고 로그인된 Codex CLI를 화면 없이 실행합니다.

```bash
codex login status   # 로그인돼 있는지 확인
```

- 앱은 `codex`를 다음 자리에서 찾습니다: `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`, `~/.codex/bin`, `~/.npm-global/bin`, `~/bin`.
- 읽기 전용으로, 빈 임시 폴더에서, 사용자의 Codex 설정을 무시하고, 명령 실행·웹 검색·연결된 앱 같은 기능을 끄고 실행합니다. Codex 자체의 설정 파일은 바꾸지 않습니다.
- Codex가 글쓰기 말고 다른 일(명령, 검색, 파일 읽기)을 한 흔적이 있으면 그 글은 버립니다.
- 제한 시간은 정리 3분, 브리핑 90초입니다.
- Codex CLI 0.171.0에서 확인했습니다. 옵션 이름이 바뀐 버전에서는 "Codex를 쓸 수 없습니다"나 "정리하지 못했습니다"가 나올 수 있습니다.
- 무엇이 언제 Codex로 나가는지는 [이 맥 밖으로 나가는 것](#이-맥-밖으로-나가는-것)에 적었습니다.

### 스크린샷 저장 위치

Captures 위젯은 `~/Pictures/Captures` 폴더를 봅니다. HUD의 캡처 버튼으로 찍은 것은 처음부터 그 폴더에 저장됩니다. 맥의 ⌘⇧3·4·5로 찍은 것도 위젯에 보이게 하려면 맥의 스크린샷 저장 위치를 그 폴더로 바꿉니다. 맥 설정을 바꾸는 일이라 앱이 대신 하지 않습니다.

```bash
defaults read com.apple.screencapture location    # 지금 값. 오류가 나면 기본값(바탕화면)
mkdir -p ~/Pictures/Captures
defaults write com.apple.screencapture location ~/Pictures/Captures
killall SystemUIServer
```

되돌리기:

```bash
defaults delete com.apple.screencapture location
killall SystemUIServer
```

### Cursor와 iTerm

따로 설정할 것은 없습니다. 설치돼 있으면 씁니다. 폴더를 "열기"로 넘기는 방식이라 자동화 권한을 묻지 않습니다. Cursor가 없으면 "Cursor를 찾을 수 없습니다"가 잠깐 나옵니다.

## 사용법

### 접기와 옮기기

- **접기**: 위젯의 제목(`Today`, `Carry on` 같은 작은 글자)을 누릅니다. 제목 줄만 남고, 같은 줄의 아래 위젯이 올라와 빈자리를 채웁니다. 다시 누르면 펴집니다.
- **옮기기**: 제목을 누른 채 끕니다. 놓은 자리에 그대로 있습니다. 제목은 화면 밖으로 나가지 않습니다.
- **처음 자리로**: 메뉴 막대 목록의 **위젯을 처음 자리로**를 누릅니다.
- 접은 상태와 옮긴 자리는 `~/.config/bridge-hud/state.json`에 기억합니다.

<img src="assets/folded.png" alt="Today와 Captures를 접은 모습" width="56%">

Today와 Captures를 접은 모습입니다. 제목 옆에 `›`가 붙고, Today는 버튼만 남습니다.

### 테마와 위젯

- **테마 고르기**: 메뉴 막대 목록의 **테마와 위젯**에서 누릅니다. 아이콘을 오른쪽 클릭한 메뉴의 **테마**에서도 고릅니다.
  처음 HUD는 **Bridge Original**이고, 그 밖에 Ísland Dusk, Arsenal Matchday, Glass, Minimal, Daybook, Clarity, Soft Tile,
  Edge Rail, Flip Clock, Editorial, Stamford Night, Graphite, Jarvis Amber가 있습니다. 판이 있는 테마는 macOS 창처럼
  모서리가 20pt 둥급니다.
- **위젯 켜고 끄기**: **테마와 위젯**의 스위치나, 오른쪽 클릭 메뉴의 **위젯**에서 바꿉니다. Edge Rail 테마는 화면 왼쪽
  레일의 버튼으로도 켜고 끕니다. 꺼진 위젯은 자리를 비우고, 그 위젯에만 필요한 일(Briefing의 Codex 질문, Next fixture의
  일정 받아오기, Captures·Carry on·Log·Debrief 읽기)도 멈춥니다.
- **크기**: 위젯 위에 포인터를 올리면 바깥쪽 아래 모서리에 손잡이가 보입니다. 끌면 60~150 % 사이에서 커지고 작아지며,
  다른 위젯은 비켜 줍니다. 손잡이를 두 번 누르면 원래 크기로 돌아갑니다. **테마와 위젯**의 막대로도 바꾸고,
  **크기를 모두 처음으로**로 한꺼번에 되돌립니다.
- 위젯 자리는 어느 테마에서나 처음 HUD와 같습니다. 왼쪽 줄은 화면 세로 가운데쯤에서, 오른쪽 줄은 바탕화면 아이콘
  아래에서 시작합니다. Bridge Original은 테마를 만들기 전과 똑같습니다.
- 두 줄이 화면에 다 들어가지 않으면 글자 크기가 그만큼(가장 작게는 절반까지) 작아지고, 그래도 넘치면 줄이 하나 더
  생깁니다.
- 고른 테마, 꺼진 위젯, 바꾼 크기는 `state.json`에 기억합니다.
- **내 테마**: `{ "테마 이름": { "look": "glass", … } }` 모양의 JSON을 `~/.config/bridge-hud/themes.json`에 저장하면
  목록에 더해집니다. 값의 이름과 뜻은 `web/js/themes.js`의 기본 테마들과 같습니다. 저장하면 바로 읽습니다. 기본 테마와
  같은 이름이면 그 테마를 바꿉니다.
- 바탕화면 위의 투명한 창은 뒤를 흐리게 할 수 없어서, Glass와 Edge Rail의 판은 반투명하게만 보입니다.
- Stamford Night와 Arsenal Matchday의 엠블럼 그림은 저장소에 없습니다. `web/img/chelsea.svg`, `web/img/arsenal.svg`에
  직접 넣으면 보이고, 없으면 그 자리가 비어 있습니다.

#### 테마 모음

예시 데이터로 그린 그림입니다. 엠블럼 그림이 들어가는 자리(Stamford Night의 브리핑 왼쪽 등)는 비어 있습니다.

| | |
|---|---|
| <img src="assets/themes/bridge-original.jpg" alt="Bridge Original 테마"><br><b>Bridge Original</b><br>처음의 HUD. 월페이퍼 위에 푸른 빛의 선, 민트 신호, 원형 계기판. | <img src="assets/themes/island-dusk.jpg" alt="Ísland Dusk 테마"><br><b>Ísland Dusk</b><br>현무암 능선과 극광. 브리핑이 오로라 아래 서고, 등고선과 기울인 세리프로 읽습니다. |
| <img src="assets/themes/arsenal-matchday.jpg" alt="Arsenal Matchday 테마"><br><b>Arsenal Matchday</b><br>매치데이 프로그램. 붉은 표지의 대진, 남색 판, 기울인 대문자. | <img src="assets/themes/glass.jpg" alt="Glass 테마"><br><b>Glass</b><br>월페이퍼가 비치는 반투명 패널. 시스템 글꼴과 둥근 버튼. |
| <img src="assets/themes/minimal.jpg" alt="Minimal 테마"><br><b>Minimal</b><br>판 없이 가는 선 하나와 여백. 가벼운 글씨, 버튼 대신 밑줄. | <img src="assets/themes/daybook.jpg" alt="Daybook 테마"><br><b>Daybook</b><br>줄 그어진 수첩 한 장. 날짜는 낱장 달력으로, 일정은 시간순 줄 위에. |
| <img src="assets/themes/clarity.jpg" alt="Clarity 테마"><br><b>Clarity</b><br>검은 판과 또렷한 테두리, 크고 굵은 글씨. 멀리서도 읽힙니다. | <img src="assets/themes/soft-tile.jpg" alt="Soft Tile 테마"><br><b>Soft Tile</b><br>위젯마다 다른 파스텔 타일. 짙은 글씨와 둥근 모서리. |
| <img src="assets/themes/edge-rail.jpg" alt="Edge Rail 테마"><br><b>Edge Rail</b><br>화면 가장자리의 레일에서 위젯을 켜고 끕니다. 판 왼쪽에 강조색 띠. | <img src="assets/themes/flip-clock.jpg" alt="Flip Clock 테마"><br><b>Flip Clock</b><br>넘어가는 숫자판으로 시각과 토큰을, 필름으로 캡처를 봅니다. |
| <img src="assets/themes/editorial.jpg" alt="Editorial 테마"><br><b>Editorial</b><br>인쇄된 지면처럼. 브리핑이 머리기사가 되고, 가는 선과 세리프로 읽습니다. | <img src="assets/themes/stamford-night.jpg" alt="Stamford Night 테마"><br><b>Stamford Night</b><br>첼시 매치 센터. 다음 경기가 포스터가 되고, 로열 블루 판에 굵은 고딕. |
| <img src="assets/themes/graphite.jpg" alt="Graphite 테마"><br><b>Graphite</b><br>차분한 흑연색 판. 하던 작업에 띠를 두르고, 값은 고정폭으로. | <img src="assets/themes/jarvis-amber.jpg" alt="Jarvis Amber 테마"><br><b>Jarvis Amber</b><br>호박색으로 켠 계기판. 모서리를 깎은 틀 안에서 코어가 돕니다. |

### Briefing

- 화면이 켜지거나 잠금이 풀리면 한 줄이 타이핑됩니다. 예: "좋은 오후입니다. 오늘 일정은 두 건, 이어서 할 일은 한 건입니다."
- Codex CLI가 있으면 하루 첫 화면에서 한 번 Codex가 일정, 최근 메모, 오늘 기록을 보고 두 문장으로 씁니다. 제목 옆에 `Codex 09:12`처럼 쓴 시각이 붙습니다.
- 브리핑 글을 누르면 Codex가 다시 씁니다.
- 하루는 05:00에 시작합니다.

### Today

- 링은 24시간 다이얼입니다. 오늘 일정이 호로 그려지고 민트 바늘이 지금 시각을 가리킵니다.
- 목록에는 오늘 남은 일정이 세 줄까지 나옵니다. 자리가 남으면 내일 첫 일정이 흐리게 붙습니다.
- **작업 시작**: 지금 '이어서'에 보이는 프로젝트를 Cursor로 열고, iTerm 새 창을 그 폴더에서 엽니다.
- **빠른 메모**: '메모'가 골라진 입력창이 뜹니다. 적은 메모는 버튼 아래에 최근 세 줄이 보이고, Notion을 설정했으면 Notion에도 갑니다.
  - 아직 Notion에 가지 못한 메모에는 "대기"가, 버튼 옆에는 "2건 대기"처럼 개수가 나옵니다. 보내지 못한 메모는 버리지 않고 다시 보냅니다.
  - **메모 줄을 누르면** 그 메모가 담긴 입력창이 떠서 고치거나 지울 수 있습니다. → [고치기와 지우기](#고치기와-지우기)

### Carry on ('이어서')

- 큰 글씨 한 줄이 그 프로젝트의 다음 할 일입니다. **누르면 그 자리에서 고칩니다.** ⏎로 저장, esc로 취소. 다른 곳을 눌러도 저장됩니다.
- 도식은 기본 브랜치에서 현재 브랜치가 갈라져 나온 모습이고, 점은 앞선 커밋입니다. 아래 줄에 브랜치 이름, 변경 파일 수, 한 줄을 마지막으로 고친 시각이 나옵니다.
- **프로젝트 이름을 누르면** 다음 프로젝트로 넘어갑니다. Log와 Debrief도 같이 바뀝니다.
- **Cursor에서 열기**: 그 프로젝트 폴더를 Cursor로 엽니다.
- git 정보는 HUD가 보이는 동안에만 30초마다 다시 읽습니다.

### Captures

| 하려는 일 | 방법 |
|---|---|
| 찍기 | 줄 왼쪽 끝의 캡처 버튼. 영역을 끌어서 고르고, 스페이스를 누르면 창 하나를 고릅니다. esc는 취소. |
| 복사 | 그림을 누릅니다. "복사했습니다"가 잠깐 나옵니다. |
| 다른 앱에 넣기 | 그림을 끌어서 그 앱 창에 놓습니다. |
| 열기 | 그림을 두 번 누릅니다. |
| 지우기 | 그림 위의 **지우기**. 휴지통으로 갑니다. |
| 보관 | 그림 위의 **보관**. 이름을 붙이고(선택) tab으로 프로젝트를 고릅니다(선택). ⏎로 보관. |
| 보관 해제 | 보관한 그림 위의 **보관 해제**. |
| 폴더 열기 | 오른쪽 위의 "최근 7일 12장". |

- 찍은 지 `captureKeepDays`일(기본 7일)이 지난 캡처는 자동으로 **휴지통**으로 갑니다. 완전히 삭제하는 동작은 없습니다.
- 보관한 캡처는 `~/Pictures/Captures/Keep/`(프로젝트를 고르면 `Keep/<프로젝트>/`)로 옮겨지고 자동 정리에서 빠집니다.
- 자동 정리는 폴더 맨 위의 이미지 파일만 대상으로 합니다. 하위 폴더, 다른 종류의 파일, 화면 녹화(`.mov`)는 건드리지 않습니다.

### Next fixture

- 다음 경기의 팀 약어, 한국 시간 기준 요일과 시각, 남은 시간을 보여줍니다.
- 앱을 켤 때와 하루 한 번 받아옵니다. 받아오지 못하면 마지막으로 받은 내용을 흐리게 보여줍니다.
- 다른 팀이나 대회를 보려면 `fixtureFeed`에 그 일정의 ICS 주소를 적습니다. 제목이 "홈 - 원정", "홈 v 원정", "홈 vs 원정" 꼴인 일정만 읽습니다.

### Claude (AI 코어)

| 상태 | 모습 | 언제 |
|---|---|---|
| 대기 | 느리게 밝아졌다 어두워짐 | 작업 중인 세션이 없을 때 |
| 작업 중 | 고리가 돌고 경과 시간과 폴더 이름이 나옴 | 요청을 보냈거나 도구를 쓰는 중 |
| 확인 필요 | 민트색으로 깜빡이고 "확인이 필요합니다" | 승인을 기다릴 때 |
| 끝남 | 한 번 번쩍이고 "작업이 끝났습니다" | 응답이 끝났을 때. 누르면 대기로 돌아감 |
| 멈춤 | "작업이 멈췄습니다" | 오류로 끝났을 때 |

| 작업 중 | 확인 필요 | 끝남 |
|---|---|---|
| ![작업 중](assets/core-working.png) | ![확인 필요](assets/core-attention.png) | ![끝남](assets/core-finished.png) |

- **다른 창 위 알림**: 30초 넘게 걸린 작업이 끝났는데 그 터미널이나 에디터를 보고 있지 않으면, 작은 코어가 화면 오른쪽 아래에 6초 동안 뜹니다. 확인이 필요할 때는 걸린 시간과 상관없이 바로 뜹니다. 소리는 없고 포커스를 뺏지 않습니다. 누르면 사라집니다.
- 바깥 고리는 오늘 쓴 토큰입니다.

### Log

- '이어서'에 보이는 프로젝트의 최근 기록 네 줄이 나옵니다. 종류는 모양으로 구분합니다: 문제는 세모, 결정은 마름모, 해결은 원 안의 체크.
- **기록하기**를 누르거나 단축키를 누르면 입력창이 뜹니다.
- **기록 건수를 누르면** 그 프로젝트의 기록 파일(Markdown)이 열립니다. 파일에서 직접 고쳐도 됩니다.
- **기록 줄을 누르면** 그 기록을 고치거나 지울 수 있습니다. → [고치기와 지우기](#고치기와-지우기)

### Debrief

- **포트폴리오용**: 문제, 결정, 결과 순서의 서술형 글. **회고용**: 잘된 것, 아쉬운 것, 다음에 할 것의 항목형 글.
- 버튼을 누를 때만 Codex가 돕니다. 끝나면 글이 위젯에 나오고, 파일로 저장되고, 클립보드에 복사되고, 화면 가운데에 읽기 창이 열립니다.
- **전체 보기**나 글을 누르면 읽기 창이 다시 열립니다. 읽기 창의 **파일 열기**는 저장된 글을 엽니다.
- 정리한 글은 `~/.config/bridge-hud/debrief/<프로젝트>/`에 덮어쓰지 않고 쌓입니다.
- 기록이 한 건도 없으면 버튼을 누를 수 없습니다.

![정리한 글의 읽기 창](assets/reader.png)

### 단축키 입력창

어느 앱에서든 **⌃⌥L**(설정의 `hotkey`)을 누르면 포인터가 있는 화면의 위쪽 가운데에 뜹니다.

| 키 | 동작 |
|---|---|
| `tab` | 종류 넘기기: 메모, 문제, 결정, 해결 |
| `⌥tab` | 프로젝트 넘기기 (둘 이상일 때) |
| `⏎` | 저장하고 닫기. 포커스는 쓰던 앱으로 돌아갑니다. |
| `esc` | 쓰던 글을 버리고 닫기 |
| 단축키 다시, 또는 다른 곳 누르기 | 닫기. 쓰던 글은 다음에 열 때 그대로 있습니다. |

- **메모**는 빠른 메모(Today, Notion)로, **문제·결정·해결**은 그 프로젝트의 기록 파일로 갑니다.
- 한 줄은 500자까지입니다.

### 고치기와 지우기

Log의 기록 줄이나 Today의 메모 줄을 누르면, 그 글이 담긴 입력창이 뜹니다.

| 키 | 동작 |
|---|---|
| `⏎` | 고친 글로 저장 |
| `tab` | (기록만) 종류 바꾸기 |
| `⌘⌫` | "이 줄을 지울까요?"라고 묻기. 이것만으로는 지워지지 않습니다. |
| `⌘⌫` 다음 `⏎` | 지우기 |
| `esc`, 다른 곳 누르기 | 그대로 두기 |

- 기록은 기록 파일에서 그 한 줄만 바뀌거나 없어집니다. 되돌릴 수 없습니다.
- Notion에 간 메모는 Notion의 그 줄도 같이 바뀝니다. 고치면 글만 바뀌고(체크 여부는 그대로), 지우면 Notion의 휴지통으로 갑니다.
- 위젯에 보이는 줄만 누를 수 있습니다. 더 오래된 기록은 파일에서 고칩니다.

### 메뉴 막대 목록

메뉴 막대의 HUD 아이콘을 누르면 내려옵니다. HUD가 창에 가려져 있을 때 씁니다.

- 캡처 버튼과 최근 캡처 다섯 장 (동작은 바탕화면의 것과 같음)
- 기록 한 줄을 적는 칸
- **테마와 위젯**: 테마, 위젯 켜고 끄기, 크기 → [테마와 위젯](#테마와-위젯)
- **HUD 다시 불러오기**, **위젯을 처음 자리로**, **설정 폴더 열기**, **종료**
- esc, 바깥 누르기, 아이콘 다시 누르기로 닫습니다.
- 아이콘을 오른쪽 클릭(또는 ⌥ 클릭)하면 단순한 메뉴가 나옵니다. 화면 파일에 문제가 생겨도 테마, 위젯, 종료, 설정 폴더 열기를 쓸 수 있습니다.

<img src="assets/shelf.png" alt="메뉴 막대 목록" width="44%">

## 파일 위치

| 위치 | 내용 |
|---|---|
| `~/Applications/BridgeHUD.app` | 앱 |
| `~/.config/bridge-hud/config.json` | 설정 |
| `~/.config/bridge-hud/state.json` | 접은 위젯, 옮긴 자리, 고른 테마, 꺼진 위젯, 위젯 크기 |
| `~/.config/bridge-hud/themes.json` | 내 테마 (있으면) |
| `~/.config/bridge-hud/carryon.json` | '이어서'의 한 줄들 |
| `~/.config/bridge-hud/journal/<프로젝트>.md` | 기록. 한 줄에 한 건: `- 2026-12-07 14:32 [문제] …` |
| `~/.config/bridge-hud/debrief/<프로젝트>/` | 정리한 글 |
| `~/.config/bridge-hud/recent-memos.json` | HUD에 보이는 최근 메모 (50건) |
| `~/.config/bridge-hud/unsent-memos.json` | 아직 Notion에 보내지 못한 메모와 변경 |
| `~/.config/bridge-hud/briefing.json` | 그날 Codex가 쓴 브리핑 |
| `~/Pictures/Captures/` | 캡처. 보관한 것은 `Keep/` 아래 |
| `~/Library/Logs/BridgeHUD/hud.log` | 로그. 2MB를 넘으면 앱을 켤 때 앞부분을 잘라 냅니다. |
| `~/Library/Caches/BridgeHUD/fixtures.ics` | 받아 둔 경기 일정 |
| `~/Library/Application Support/BridgeHUD/hook.sock` | Claude Code 훅이 신호를 보내는 소켓 |
| 키체인 `local.bridgehud.notion` / `token` | Notion 통합 키 |

기록 파일은 손으로 고쳐도 됩니다. HUD는 `- 날짜 시각 [종류] 글` 모양의 줄만 읽고 나머지 줄은 건너뜁니다.

## 이 맥 밖으로 나가는 것

외부 통신은 아래 네 가지뿐입니다. 분석 도구나 사용 통계는 없습니다.

| 통신 | 언제 | 나가는 것 |
|---|---|---|
| 경기 일정 받기 | 앱을 켤 때, 하루 한 번 | `fixtureFeed` 주소로 가는 요청 하나. 쿠키나 사용자 정보는 없습니다. |
| Notion | 빠른 메모를 적거나, 고치거나, 지울 때 (`notionPage`와 키가 있을 때만) | 그 메모 한 줄 |
| Codex 정리 | Debrief의 버튼을 눌렀을 때만 | 그 프로젝트의 기록 전체, 그 저장소의 커밋 제목과 날짜(최대 300개). 코드는 나가지 않습니다. |
| Codex 브리핑 | 하루 첫 화면에서 한 번 저절로, 그리고 브리핑을 눌렀을 때 | 오늘 남은 일정의 제목과 시각(12줄까지), 최근 3일의 빠른 메모(5개까지), 오늘 적은 기록(20개까지), 지금 날짜와 시각 |

**Codex 브리핑은 Codex CLI가 설치돼 있고 로그인돼 있으면 묻지 않고 하루에 한 번 돕니다.** 지금은 이것만 끄는 설정이 없습니다. 일정 제목이나 메모가 Codex로 가는 것을 원하지 않으면 Codex CLI에서 로그아웃해 두세요. 그러면 정해진 문장의 브리핑만 나옵니다.

나가지 않는 것: '이어서'의 한 줄, 토큰 수, 캡처 이미지, 소스 코드, Claude Code에 보낸 요청과 도구 입력.

로그에는 정해진 낱말과 숫자만 남습니다. 메모와 기록의 글, 일정 제목, 브리핑 글, 프로젝트 이름, 경로, 브랜치 이름, 파일 이름, Notion 키와 페이지 id는 로그에 적지 않습니다.

## 문제 해결

먼저 로그를 봅니다.

```bash
tail -n 50 ~/Library/Logs/BridgeHUD/hud.log
```

| 증상 | 확인할 것 |
|---|---|
| HUD가 안 보임 | HUD는 한 화면에만 뜹니다. 메뉴의 위젯 → 외부 모니터에 두기를 골랐으면 그 모니터에, 아니면 내장 화면에 뜹니다(덮개를 닫으면 외부 모니터로 갑니다). 로그에 `start pid=`와 `web ready`가 있는지 봅니다. 메뉴 막대 목록의 **HUD 다시 불러오기**를 눌러 봅니다. |
| HUD가 비어 있음 | 설정의 `webRoot`가 없는 폴더를 가리키는지 봅니다. 그 줄을 지우면 앱에 들어 있는 화면을 씁니다. |
| 설정을 고쳤는데 그대로임 | JSON 문법을 확인합니다(`python3 -m json.tool ~/.config/bridge-hud/config.json`). 로그에 `config problem`이 있으면 파일을 읽지 못해 쓰던 설정을 그대로 둔 것입니다. 고쳐서 저장하면 `config reload`가 찍힙니다. |
| 다시 설치할 때마다 권한을 물음 | ad-hoc 서명 때문입니다. → [서명과 권한](#서명과-권한) |
| 캡처 버튼을 눌러도 저장되지 않음 | 로그에 `capture shoot access=0`이 있으면 화면 기록 권한이 없는 것입니다. 시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 녹음에서 Bridge HUD를 켭니다. |
| 일정이 안 나옴 | Today의 "캘린더 접근 허용"을 누릅니다. 로그의 `calendar access=` 줄을 봅니다. 맥 캘린더 앱에 그 계정이 보이는지 확인합니다. |
| AI 코어가 늘 '대기' | 훅이 들어 있는지 봅니다(`node scripts/install-hooks.mjs --dry-run`이 "추가할 항목이 없습니다"라고 하면 들어 있는 것). 훅을 넣은 뒤에 시작한 Claude Code 세션인지 확인합니다. |
| 메모에 계속 "대기" | `notionPage`가 맞는지, 키체인에 키가 있는지, 그 페이지에 통합을 연결했는지, 통합에 '콘텐츠 입력'과 '콘텐츠 업데이트' 기능이 있는지 봅니다. 앱은 10분마다 다시 해 봅니다. |
| "Codex를 쓸 수 없습니다" | `codex`가 위의 자리 중 하나에 있는지, `codex login status`가 성공하는지 봅니다. |
| "정리하지 못했습니다" | 3분을 넘겼거나 Codex가 도구를 쓴 흔적이 있어 글을 버린 것입니다. 로그의 `debrief failed reason=…`을 봅니다. |
| "저장소를 찾을 수 없습니다" | 프로젝트의 `path`(또는 `git`)가 git 저장소인지 확인합니다. |
| "폴더에 접근할 수 없습니다" | 시스템 설정 → 개인정보 보호 및 보안 → 파일 및 폴더에서 Bridge HUD의 해당 폴더를 켭니다. |
| 단축키가 안 먹음 | 다른 앱의 단축키와 겹치는지 봅니다. 로그에 `hotkey same as a system shortcut`이 있으면 맥 자체의 단축키와 같은 것입니다. `hotkey`를 바꿉니다. |
| 오른쪽 줄이 바탕화면 아이콘과 겹침 | `desktopIcons`를 실제 아이콘 수로 맞춥니다. |
| 위젯이 엉뚱한 곳에 있음 | 메뉴 막대 목록의 **위젯을 처음 자리로**. |

## 지우기

```bash
# 1. 로그인 항목 해제: 설정 파일에 "launchAtLogin": false 를 적고 저장한 뒤 앱을 끝냅니다 (메뉴 막대 목록 → 종료)

# 2. Claude Code 훅 빼기
node scripts/install-hooks.mjs --remove

# 3. 앱, 로그, 캐시
rm -rf ~/Applications/BridgeHUD.app ~/Library/Logs/BridgeHUD ~/Library/Caches/BridgeHUD
rm -rf ~/Library/Application\ Support/BridgeHUD

# 4. 키체인의 Notion 키 (넣었을 때만)
security delete-generic-password -s local.bridgehud.notion -a token

# 5. 스크린샷 저장 위치 (바꿨을 때만)
defaults delete com.apple.screencapture location && killall SystemUIServer
```

`~/.config/bridge-hud/`에는 설정과 함께 **기록, 정리한 글, 메모**가 들어 있습니다. 필요한 것을 옮겨 둔 뒤에 직접 지우세요. `~/Pictures/Captures/`의 캡처도 그대로 남습니다.

## 개발

### 구조

```
Package.swift
Sources/
  HUDCore/      순수 로직 (AppKit 없음, 테스트 대상): 설정, 일정, 기록, 메모, Notion 요청, 캡처 규칙 …
  BridgeHUD/    맥 앱 (AppKit, WebKit, EventKit): 창, 클릭 통과, 훅 수신, 캡처, Codex 실행 …
  HookRelay/    bridge-hud-hook: Claude Code 훅의 입력을 앱의 소켓으로 전달
Tests/HUDCoreTests/   Swift Testing
web/
  index.html    바탕화면 HUD        shelf.html  메뉴 막대 목록        alert.html  다른 창 위 알림
  js/           위젯과 배치 (js/widgets/*.js), 의존성 없는 ES 모듈
  tests/        node:test
scripts/
  install.sh  bundle.sh  install-hooks.mjs  measure-cpu.sh
Resources/Info.plist
assets/         이 문서의 그림
```

- 앱은 화면 파일을 `hud://app/…` 주소로 웹 뷰에 넘깁니다. 앱 → 화면은 `window.hud.update({…})`, 화면 → 앱은 메시지 핸들러(`post({type, …})`)로 주고받습니다.
- 화면이 `[data-hit]` 요소들의 자리를 앱에 알려 주고, 앱은 포인터가 그 위에 있을 때만 창이 마우스를 받게 합니다. 그래서 나머지 자리는 클릭이 통과합니다.

### 빌드와 테스트

```bash
swift build                          # 경고 0개가 기준
swift test                           # HUDCore
node --test web/tests/*.test.js      # 화면 로직
node --test scripts/*.test.mjs       # 훅 설치 스크립트
```

### 화면을 고치면서 보기

설정 파일에 `"webRoot": "<저장소>/web"`을 적으면 앱이 그 폴더의 파일을 쓰고, 파일이 바뀔 때마다 HUD를 다시 불러옵니다. 브라우저에서 예시 데이터로 보려면:

```bash
python3 -m http.server 8765 --bind 127.0.0.1 --directory web
# http://127.0.0.1:8765/ 을 엽니다
```

### CPU 재기

```bash
scripts/measure-cpu.sh 60    # 60초 동안 앱과 웹 프로세스의 평균 CPU
```

## 알려진 한계

- 내장 화면이 있는 맥북, 아래쪽 Dock, Finder 기본 아이콘 격자를 기준으로 만든 개인용 도구입니다. 다른 구성에서는 `scale`, `desktopIcons`, 위젯 옮기기로 맞춰야 합니다.
- 화면의 글은 한국어뿐입니다.
- AI 코어는 Claude Code만 봅니다. Codex와 Cursor의 작업 상태는 보지 않습니다.
- 'Cursor에서 열기'와 '작업 시작'이 여는 앱(Cursor, iTerm2)은 바꿀 수 없습니다.
- 설정 창이 없습니다. 설정은 파일로 합니다.
- Codex 브리핑만 끄는 설정이 없습니다.
- 캡처에 화살표나 글자를 그려 넣는 기능, 화면 녹화 관리는 없습니다.
- 배포용 서명과 공증(notarization)을 하지 않습니다. 소스에서 직접 빌드해 쓰는 것을 전제로 합니다.
