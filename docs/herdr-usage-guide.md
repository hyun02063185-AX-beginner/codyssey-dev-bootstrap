# Ghostty + Herdr 사용 가이드

`./setup.sh` 설치가 끝난 교육장 Mac에서 Ghostty와 Herdr로 Claude Code·Codex를 쓰는 방법입니다.

- 기준 버전: Ghostty 1.4.0, Herdr 0.9.5, Herdr Agent Usage(`usagebar`) v0.5.26, Claude Code 2.1.335, Codex CLI 0.173.0
- 단축키와 명령은 설치된 버전의 도움말(`ghostty +list-keybinds --default`, `herdr --default-config`, `herdr --help`)과 이 저장소가 넣는 설정(`~/.config/herdr/config.toml`)을 직접 확인해 적었습니다.
- 버전이 바뀌면 같은 명령으로 다시 확인하세요. 내 설정에서 바꾼 키는 `herdr` 안에서 `Ctrl+b` → `?`(도움말)로 확인합니다.

## 목차

1. [한눈에 보기](#1-한눈에-보기)
2. [Ghostty 실행](#2-ghostty-실행)
3. [Herdr 시작과 기존 세션 연결](#3-herdr-시작과-기존-세션-연결)
4. [Claude Code와 Codex 실행](#4-claude-code와-codex-실행)
5. [pane·tab·workspace 기본 조작](#5-panetabworkspace-기본-조작)
6. [사용량 확인과 새로고침](#6-사용량-확인과-새로고침)
7. [글꼴 확대·축소와 전체 화면 (Ghostty)](#7-글꼴-확대축소와-전체-화면-ghostty)
8. [Herdr 세션 유지와 종료의 차이](#8-herdr-세션-유지와-종료의-차이)
9. [nested herdr 오류 해결](#9-nested-herdr-오류-해결)
10. [테마 변경과 복원](#10-테마-변경과-복원)
11. [교육장 PC 사용 종료 시 정리](#11-교육장-pc-사용-종료-시-정리)

## 1. 한눈에 보기

```
Finder/Spotlight에서 Ghostty 실행
  └─ herdr                 Herdr 시작(이미 실행 중이면 그 세션에 연결)
      └─ pane 안에서 claude / codex
```

| 하고 싶은 일 | 방법 |
| --- | --- |
| Ghostty 열기 | `Cmd+Space` → `Ghostty` → Enter |
| Herdr 시작·다시 연결 | Ghostty에서 `herdr` |
| 화면 나누기 | `Ctrl+b` → `v`(좌우), `Ctrl+b` → `-`(위아래) |
| 새 tab | `Ctrl+b` → `c` |
| 사용량 패널 | `Ctrl+Shift+U` |
| 사용량 새로고침 | `Ctrl+Shift+M` |
| 글꼴 크게/작게/원래대로 | `Cmd+=` / `Cmd+-` / `Cmd+0` |
| 전체 화면 | `Cmd+Enter` |
| 잠시 나가기(작업 유지) | `Ctrl+b` → `q`(detach) 또는 Ghostty 창 닫기 |
| 모두 끝내기 | `herdr server stop` |

Herdr 단축키는 **prefix 방식**입니다. `Ctrl+b`를 눌렀다 **떼고**, 이어서 다음 키를 누릅니다(예: `Ctrl+b` → `v`). Agent Usage 단축키(`Ctrl+Shift+U`·`Ctrl+Shift+M`)는 prefix 없이 바로 누릅니다.

## 2. Ghostty 실행

`setup.sh`가 Ghostty를 `~/Applications/Ghostty.app`에 설치하고 승인된 디자인(Catppuccin Mocha, D2Coding 15pt, 고대비 색, 불투명 배경, 2px 여백)을 `~/.config/ghostty/config.ghostty`에 적용합니다.

다음 중 하나로 실행합니다(**기본 방법**).

- **Spotlight:** `Cmd+Space` → `Ghostty` 입력 → Enter
- **Finder:** 홈 폴더 → `응용 프로그램`(`~/Applications`) → `Ghostty.app` 더블클릭
- **Dock:** 실행 중인 Ghostty 아이콘을 우클릭 → 옵션 → Dock에 유지. 다음부터 Dock에서 클릭합니다.

> **Herdr pane 안에서 Ghostty를 열지 마세요.** 예를 들어 pane에서 `open -a Ghostty`를 실행하면 Ghostty 앱이 그 pane의 `HERDR_*` 환경변수를 물려받습니다. 그러면 Ghostty의 모든 창에서 `herdr`가 nested 오류로 멈춥니다([9장](#9-nested-herdr-오류-해결)).

처음 실행할 때 macOS가 "인터넷에서 다운로드한 앱" 확인을 띄우면 **열기**를 누릅니다. 설치 단계에서 개발사 서명(Team ID `24VZTF6M5V`)과 Apple 공증을 이미 확인했습니다.

Ghostty 자동 업데이트는 꺼져 있습니다(`auto-update = off`). 버전은 이 저장소의 [`versions.env`](../versions.env)에서 검증한 버전으로 관리합니다.

## 3. Herdr 시작과 기존 세션 연결

Ghostty 창에서 입력합니다.

```bash
herdr
```

- Herdr 서버가 없으면 새로 시작하고, **이미 실행 중이면 그 세션에 다시 연결(attach)** 합니다. 이전에 열어 둔 workspace·tab·pane과 그 안의 Claude Code·Codex가 그대로 보입니다.
- 상태 확인: `herdr status` (`server: status: running`이면 실행 중)
- 이름 있는 세션을 따로 쓰려면 `herdr --session <이름>`으로 시작합니다. 목록은 `herdr session list`, 연결은 `herdr session attach <이름>`입니다. 특별한 이유가 없으면 기본 세션(`herdr`) 하나로 충분합니다.

`herdr: command not found`가 나오면 그 창이 `~/.zshrc`를 아직 읽지 않은 상태입니다. `source ~/.zshrc`를 실행하거나 Ghostty 창을 새로 엽니다(`Cmd+N`).

## 4. Claude Code와 Codex 실행

Herdr pane 안에서 작업 폴더로 이동한 뒤 실행합니다.

```bash
cd ~/작업폴더
claude      # Claude Code
codex       # Codex
```

- 처음 한 번은 각자 로그인해야 합니다(Claude Code: 실행 후 안내에 따라 로그인, Codex: `codex login`).
- 두 에이전트를 나란히 쓰려면 `Ctrl+b` → `v`로 pane을 나누고 각 pane에서 하나씩 실행합니다.
- Herdr 사이드바의 에이전트 이름은 Neon Contrast에서 **Claude는 주황(`#FF9838`), Codex는 파랑(`#38BDF8`)** 으로 표시됩니다.
- Herdr pane 안에서 실행한 에이전트는 Herdr 스킬을 쓸 수 있습니다. "Herdr로 옆 pane에서 테스트를 실행해 줘"처럼 Herdr를 명시해 요청합니다.

## 5. pane·tab·workspace 기본 조작

Herdr 화면은 **workspace(프로젝트) > tab(화면) > pane(분할된 터미널)** 구조입니다. 왼쪽 사이드바에 workspace와 에이전트 상태가 보입니다. 마우스로 pane·tab·사이드바 항목을 클릭해도 됩니다.

모든 키는 `Ctrl+b`를 누른 다음 입력합니다(Herdr 0.9.5 기본값).

**pane**

| 키 | 동작 |
| --- | --- |
| `v` | 좌우로 나누기 |
| `-` | 위아래로 나누기 |
| `h` `j` `k` `l` | 왼쪽·아래·위·오른쪽 pane으로 이동 |
| `Tab` / `Shift+Tab` | 다음 / 이전 pane |
| `z` | 현재 pane 확대·원래대로 |
| `r` | 크기 조절 모드(조절 키는 화면 안내 또는 `Ctrl+b` → `?`) |
| `Shift+P` | pane 이름 바꾸기 |
| `x` | pane 닫기(그 안의 프로그램도 종료) |

**tab**

| 키 | 동작 |
| --- | --- |
| `c` | 새 tab |
| `n` / `p` | 다음 / 이전 tab |
| `1`…`9` | 번호로 이동 |
| `Shift+T` | tab 이름 바꾸기 |
| `Shift+X` | tab 닫기 |

**workspace와 기타**

| 키 | 동작 |
| --- | --- |
| `Shift+N` | 새 workspace |
| `w` | workspace 목록에서 고르기 |
| `Shift+W` | workspace 이름 바꾸기 |
| `Shift+D` | workspace 닫기 |
| `b` | 사이드바 접기·펴기 |
| `?` | 단축키 도움말 |
| `s` | 설정 |
| `q` | detach: 화면에서 나가기(세션·에이전트는 계속 실행) |

## 6. 사용량 확인과 새로고침

Herdr Agent Usage(`usagebar`)가 사이드바의 에이전트 줄에 사용량과 컨텍스트를 표시합니다.

| 키 (prefix 없음) | 동작 |
| --- | --- |
| `Ctrl+Shift+U` | 사용량 한도 패널 열기 |
| `Ctrl+Shift+M` | 사이드바 사용량 새로고침 |

- 값은 **로그인한 Claude Code·Codex와 한 번 이상 대화한 뒤**에 나타납니다. 설치 직후 비어 있는 것은 정상입니다.
- Claude의 5시간·7일 한도는 Claude Code statusLine 연동이 있어야 보입니다. 연동은 사용량 패널(`Ctrl+Shift+U`)의 안내를 따릅니다. 컨텍스트 사용량은 연동 없이도 보입니다.
- 키가 반응하지 않으면 `./verify.sh`의 "Herdr Agent Usage" 항목을 확인합니다(`Key ctrl+shift+u`, `Key ctrl+shift+m`이 `[OK]`인지).

## 7. 글꼴 확대·축소와 전체 화면 (Ghostty)

Ghostty 1.4.0 기본 단축키입니다.

| 키 | 동작 |
| --- | --- |
| `Cmd+=` (또는 `Cmd++`) | 글꼴 크게 |
| `Cmd+-` | 글꼴 작게 |
| `Cmd+0` | 원래 크기(15pt) |
| `Cmd+Enter` 또는 `Cmd+Ctrl+F` | 전체 화면 켜기·끄기 |
| `Cmd+N` / `Cmd+T` | 새 창 / 새 Ghostty tab |
| `Cmd+W` | 현재 창(또는 tab) 닫기 |
| `Cmd+Q` | Ghostty 종료 |
| `Cmd+Shift+,` | Ghostty 설정 다시 읽기 |

- 글꼴 확대·축소는 그 창에만 적용되고, 설정 파일은 바뀌지 않습니다. 화면을 프로젝터에 띄울 때 `Cmd+=`를 몇 번 누르면 됩니다.
- Ghostty에도 자체 분할(`Cmd+D`)이 있지만, Herdr를 쓸 때는 **Herdr의 pane(`Ctrl+b` → `v`)** 을 쓰세요. Herdr pane만 세션이 유지되고 사이드바에 에이전트 상태가 표시됩니다.

## 8. Herdr 세션 유지와 종료의 차이

| 동작 | 화면 | pane·에이전트 | 다시 보려면 |
| --- | --- | --- | --- |
| `Ctrl+b` → `q` (detach) | Herdr 화면만 닫힘 | **계속 실행** | `herdr` |
| Ghostty 창 닫기 / `Cmd+Q` | 창이 닫힘 | **계속 실행** | Ghostty 열고 `herdr` |
| pane에서 `exit` 또는 `Ctrl+b` → `x` | 그 pane만 닫힘 | 그 pane의 프로그램만 종료 | — |
| `herdr server stop` | 모두 닫힘 | **모든 pane·에이전트 종료** | `herdr`로 새로 시작 |

- Herdr는 터미널을 닫아도 서버가 백그라운드에서 계속 돌아갑니다. 에이전트가 긴 작업을 하는 동안 창을 닫아도 작업이 이어집니다.
- 반대로, **창을 닫는 것만으로는 아무것도 종료되지 않습니다.** 공용 Mac을 떠날 때는 [11장](#11-교육장-pc-사용-종료-시-정리)처럼 직접 종료합니다.
- `herdr server stop`은 저장하지 않은 작업과 실행 중인 명령을 끝냅니다. 각 pane의 작업을 저장한 뒤 실행하세요.

## 9. nested herdr 오류 해결

**증상:** Ghostty에서 `herdr`를 입력하면 다음처럼 나오고 멈춥니다.

```
error: nested herdr is disabled by default.
see configuration if you want to enable it.
```

**원인:** Herdr는 자기 pane 안에서 Herdr를 또 실행하지 못하게 막습니다(`HERDR_ENV=1`로 판단). 이 Mac에서 처음 Ghostty를 열 때 Herdr pane 안에서 Ghostty를 실행해서, **Ghostty 앱 프로세스 자체가** 그 pane의 변수(`HERDR_ENV=1`, `HERDR_PANE_ID=w1:p1`, `HERDR_SOCKET_PATH`, …)를 갖게 됐습니다. 그 Ghostty가 여는 모든 창이 이 변수를 물려받아, 독립된 창인데도 Herdr는 pane 안이라고 판단합니다. (실행 중인 Ghostty 프로세스의 환경을 `ps -E`로 읽어 확인한 내용입니다.)

**확인:** 문제의 창에서 실행합니다.

```bash
echo "HERDR_ENV=$HERDR_ENV TERM_PROGRAM=$TERM_PROGRAM"
```

- `HERDR_ENV=1 TERM_PROGRAM=ghostty` → Herdr 밖의 Ghostty 창인데 변수가 상속된 상태입니다. 아래 해결 방법을 따릅니다.
- `HERDR_ENV=1 TERM_PROGRAM=herdr` → 실제로 Herdr pane 안입니다. 오류가 맞습니다. 이 pane을 그대로 쓰거나 `Ctrl+b` → `v`/`c`로 pane·tab을 늘립니다.

**해결 1 (기본, 권장): Ghostty를 독립적으로 다시 실행**

1. 열린 Ghostty 창의 작업을 정리하고 `Cmd+Q`로 Ghostty를 **완전히 종료**합니다(창만 닫으면 앱이 계속 실행되어 변수가 남습니다).
2. Finder 또는 Spotlight(`Cmd+Space` → `Ghostty`)로 다시 엽니다.
3. `herdr`를 입력하면 실행 중인 Herdr 서버에 그대로 연결됩니다. Herdr 세션과 에이전트는 Ghostty를 종료해도 유지되므로 잃는 작업이 없습니다.

**해결 2 (지금 열린 창에서만): 상속된 변수를 이 명령에서만 빼고 연결**

Ghostty를 지금 종료하기 어렵다면, **Herdr pane이 아닌** 그 창에서 다음을 실행합니다.

```bash
~/codyssey-dev-bootstrap/scripts/herdr-standalone.sh
```

- 이 창의 조상 프로세스에 `herdr`가 있는지 확인합니다. 실제 Herdr pane 안이면 `[STOP]`을 표시하고 아무것도 하지 않습니다.
- 아니면 상속된 `HERDR_ENV`·`HERDR_PANE_ID`·`HERDR_TAB_ID`·`HERDR_WORKSPACE_ID`·`HERDR_SOCKET_PATH`·`HERDR_CLIENT_SOCKET_PATH`·`HERDR_SESSION`·`HERDR_BIN_PATH`·`HERDR_STARTUP_CWD`를 **이 한 번의 실행에서만** 빼고 `herdr`를 실행합니다. 기본 소켓으로 기존 서버에 연결되며, 셸·다른 창·Herdr 설정은 바뀌지 않습니다. 인자는 그대로 전달됩니다(예: `… herdr-standalone.sh --session work`).
- 스크립트 없이 같은 일을 하려면(역시 Herdr pane이 **아닌** 창에서만):
  ```bash
  env -u HERDR_ENV -u HERDR_PANE_ID -u HERDR_TAB_ID -u HERDR_WORKSPACE_ID \
      -u HERDR_SOCKET_PATH -u HERDR_CLIENT_SOCKET_PATH -u HERDR_SESSION \
      -u HERDR_BIN_PATH -u HERDR_STARTUP_CWD herdr
  ```
- 이 방법은 그 창 하나에 대한 임시 조치입니다. Ghostty 앱에는 변수가 남아 있어 새 창에서도 같은 오류가 납니다. 여유가 생기면 해결 1로 Ghostty를 다시 실행합니다.

**하지 말 것**

- `config.toml`에 `[experimental] allow_nested = true`를 넣지 않습니다. 실제 pane 안에서 Herdr를 또 띄우면 세션이 자기 자신 안에 겹쳐 보여 조작이 꼬입니다.
- `~/.zshrc`에 `unset HERDR_ENV …`를 넣거나 `launchctl unsetenv`로 전역 변수를 지우지 않습니다. 진짜 Herdr pane의 변수까지 지워 에이전트의 Herdr 연동(상태 표시, 스킬)이 깨집니다.

## 10. 테마 변경과 복원

기본 디자인은 **Neon Contrast**이고, 이전 디자인 **High Contrast**도 그대로 쓸 수 있습니다. 디자인 단계는 `scripts/setup-terminal-theme.sh`가 맡으며 다른 설정(단축키, Agent Usage, 직접 고른 테마)은 바꾸지 않습니다.

| 대상 | Neon Contrast | High Contrast |
| --- | --- | --- |
| Ghostty | Catppuccin Mocha, D2Coding 15pt, 고대비 ANSI(7·8·15번), 불투명, 2px 여백 | 같음 |
| Terminal.app | 프로필 `catppuccin-mocha-hc` | 같음 |
| Herdr | catppuccin + 15색(보라 강조 `#C77DFF`, 네온 상태색), 에이전트별 이름 색 | catppuccin + 5색, 에이전트 이름 기본색 |
| Claude Code | "Codyssey Neon Contrast" | "Codyssey High Contrast" |
| Codex | 문법 강조 `dracula` | 관리하지 않음 |

```bash
cd ~/codyssey-dev-bootstrap

# High Contrast로 바꾸기
CODYSSEY_TERMINAL_THEME=high-contrast ./scripts/setup-terminal-theme.sh

# Neon Contrast로 돌아가기
CODYSSEY_TERMINAL_THEME=neon-contrast ./scripts/setup-terminal-theme.sh

# 직전 변경 되돌리기 / 특정 백업으로 되돌리기
./scripts/setup-terminal-theme.sh restore
./scripts/setup-terminal-theme.sh restore ~/.codyssey-backups/terminal-theme-<시각>
```

- 고른 디자인은 `~/.config/codyssey-dev-bootstrap/terminal-theme`에 기록됩니다. 이후 `./setup.sh`·`./verify.sh`는 그 디자인을 유지·검사합니다.
- 바뀐 뒤 반영: Herdr는 실행 중인 서버가 바로 다시 읽습니다(pane·에이전트 유지). Ghostty는 `Cmd+Shift+,` 또는 새 창, Claude Code·Codex는 새로 실행한 세션부터 적용됩니다.
- Claude Code 테마를 직접 고른 경우(예: `/theme` → light)에는 자동으로 바꾸지 않고 안내만 합니다. 직접 바꾸려면 Claude Code에서 `/theme`를 실행합니다. Codex도 직접 정한 `[tui] theme`가 있으면 그대로 둡니다.
- 바꾸기 전 설정은 `~/.codyssey-backups/terminal-theme-<시각>/`에 저장됩니다(이 Mac에만 있고 Git에 올라가지 않습니다).
- 확인: `./verify.sh`의 "Terminal Design" 항목이 모두 `[OK]`인지 봅니다.

## 11. 교육장 PC 사용 종료 시 정리

1. **작업 저장:** 각 pane의 변경을 저장하고 필요하면 `git commit`·`git push`합니다.
2. **에이전트 종료:** Claude Code·Codex 대화를 끝냅니다. 계정을 남기지 않으려면 로그아웃합니다.
   - Claude Code: 실행 중 `/logout`
   - Codex: `codex logout`
3. **Herdr 종료:** 모든 pane·에이전트를 끝냅니다(되돌릴 수 없음, [8장](#8-herdr-세션-유지와-종료의-차이)).
   ```bash
   herdr server stop
   herdr status        # server 항목이 running이 아닌지 확인
   ```
4. **GitHub CLI 로그아웃:** `gh auth logout --hostname github.com`
5. **Ghostty 종료:** `Cmd+Q`
6. **나머지 확인:** `./cleanup.sh`가 남은 로그인·설정 위치를 안내합니다(파일은 지우지 않습니다). 브라우저·VS Code·데스크톱 앱 로그인도 확인합니다.

Ghostty 창을 닫거나 detach만 하면 Herdr와 에이전트는 **계속 실행**됩니다. 공용 Mac에서는 반드시 3번까지 진행하세요.
