# Codyssey Dev Bootstrap

코디세이 교육장 공용 Mac이 초기화된 뒤에도 **sudo 없이**, 개인 사용자 홈 디렉터리 범위에서 개발 환경을 빠르게 복구하는 스크립트 모음입니다. Homebrew나 시스템 설치 영역(`/Applications`, `/usr/local`)을 변경하지 않습니다.

## 최초 사용

```bash
git clone https://github.com/hyun02063185-AX-beginner/codyssey-dev-bootstrap.git
cd codyssey-dev-bootstrap
./setup.sh
```

`./setup.sh` 하나로 아래 4단계를 순서대로 실행하고, 마지막에 전체 결과 요약을 보여 줍니다. `bootstrap.sh`, `setup-apps.sh`, `verify.sh`를 따로 실행할 필요가 없습니다.

1. **시스템 확인**: macOS, CPU(Intel/Apple Silicon), zsh/HOME, Git·curl·VS Code CLI, `hdiutil`·`codesign` 등 macOS 기본 도구, `~/Applications` 쓰기 권한, 네트워크
2. **개발환경** (`bootstrap.sh`)
3. **데스크톱 앱** (`setup-apps.sh`): Claude Desktop, Discord Desktop, Ghostty 터미널
4. **최종 검증** (`verify.sh`): 개발환경 + Claude·Discord·Ghostty는 필수, ChatGPT는 선택 항목

### 설치 후 현재 터미널에 PATH 적용 (중요)

설치가 끝나면 **`./setup.sh`를 실행한 그 터미널에서** 다음 두 명령을 실행합니다.

```bash
source ~/.zshrc
herdr --version
```

- `setup.sh`는 `~/.zshrc`의 Codyssey PATH 블록에 `~/.volta/bin`(Volta·Node·npm·Codex)과 `~/.local/bin`(Claude Code·gh·Herdr)을 등록합니다.
- 스크립트는 자기 자신의 프로세스 안에서만 PATH를 바꿀 수 있고, **스크립트를 실행한 부모 터미널의 PATH는 바꿀 수 없습니다.** 그래서 설치가 정상이어도 같은 터미널에서 바로 `herdr`를 입력하면 `command not found`가 날 수 있습니다. 설치 누락이 아니라 셸 설정을 아직 읽지 않은 상태입니다.
- `source ~/.zshrc`는 현재 터미널이 `~/.zshrc`를 다시 읽게 합니다. 터미널을 닫거나 재시작할 필요가 없고, 실행 중인 Herdr 세션·에이전트에도 영향이 없습니다. Codyssey PATH 블록은 여러 번 source해도 PATH 항목이 중복되지 않습니다.
- 새로 여는 터미널 창은 `~/.zshrc`를 자동으로 읽으므로 따로 할 일이 없습니다.

### 설치 완료 후 사용 순서

1. **Ghostty 실행:** Spotlight(`Cmd+Space` → `Ghostty`), Finder(`~/Applications/Ghostty.app`) 또는 Dock에서 엽니다. **Herdr pane 안에서 `open -a Ghostty`로 열지 않습니다**(nested herdr 오류의 원인).
2. **Herdr 시작:** Ghostty 창에서 `herdr`. 이미 실행 중인 세션이 있으면 그 세션에 다시 연결됩니다.
3. **에이전트 실행:** Herdr pane에서 `claude` 또는 `codex`. 나란히 쓰려면 `Ctrl+b` → `v`로 pane을 나눕니다.
4. **사용량:** `Ctrl+Shift+U`(한도 패널), `Ctrl+Shift+M`(새로고침). 로그인 후 한 번 대화해야 값이 생깁니다.
5. **잠시 떠날 때:** `Ctrl+b` → `q`(detach)나 창 닫기는 작업을 유지합니다. **공용 Mac을 떠날 때**는 `herdr server stop`으로 모두 종료합니다.

`herdr`가 `nested herdr is disabled by default`로 멈추면 Ghostty를 `Cmd+Q`로 완전히 종료한 뒤 Finder/Spotlight로 다시 엽니다. 지금 열린 창에서만 해결하려면 `./scripts/herdr-standalone.sh`를 씁니다.

pane·tab·workspace 조작, 글꼴 확대·전체 화면, 세션 유지와 종료, 테마 변경·복원, 교육장 PC 정리는 상세 가이드 **[docs/herdr-usage-guide.md](docs/herdr-usage-guide.md)** 에 있습니다.

한 단계가 실패해도 독립적인 나머지 단계는 계속 진행하고, 요약에 실패 항목을 모두 표시합니다. 모든 필수 항목이 정상일 때만 `Setup completed`, 하나라도 문제가 있으면 `Setup PARTIAL`로 끝납니다.

실행 권한은 Git에 포함되어 있습니다. 필요할 때만 다음처럼 복구할 수 있습니다.

```bash
chmod +x setup.sh setup-apps.sh bootstrap.sh verify.sh update.sh cleanup.sh scripts/*.sh
```

### 개발환경 (`bootstrap.sh`)

- Volta (`~/.volta`) 및 Node.js 24
- Codex CLI (`npm install -g @openai/codex`)
- Claude Code (`~/.local/bin`)
- GitHub CLI `gh` (`~/.local/share/gh`, `~/.local/bin/gh`): 공식 릴리스(github.com/cli/cli)의 macOS zip을 받아 SHA-256 체크섬과 GitHub 서명(Team ID `VEKTX9H2N7`)을 확인한 뒤 설치
- `~/.zshrc`의 Codyssey PATH 관리 블록 ([아래](#zshrc-path-관리-블록))
- zsh inline autosuggestions (`~/.zsh/zsh-autosuggestions`) 및 기본 Tab completion
- VS Code 확장 `anthropic.claude-code`, `openai.chatgpt`
- Herdr CLI (`~/.local/bin/herdr`): 공식 설치기(`https://herdr.dev/install.sh`)가 Intel/Apple Silicon 바이너리를 골라 릴리스 manifest의 SHA-256 체크섬을 확인한 뒤 설치
- Herdr 에이전트 스킬: Codex(`~/.agents/skills/herdr`)와 Claude Code(`~/.claude/skills/herdr`)에 글로벌 설치
- Herdr Agent Usage 플러그인(`usagebar` v0.5.26): 사이드바 사용량·컨텍스트 표시, 사용량 패널·새로고침 단축키 ([아래](#herdr-agent-usage-사용량-표시))
- 터미널 디자인 Neon Contrast(기본, High Contrast 선택 가능): D2Coding 글꼴, Terminal.app 프로필, Ghostty 설정, Herdr 색상·에이전트별 색, Claude Code·Codex 테마 ([아래](#터미널-디자인-neon-contrast--high-contrast))

`bootstrap.sh`는 단독으로 실행해도 됩니다. 필수 시스템 도구가 없다면 원인을 표시하고, 설치 가능한 나머지 단계는 계속 시도합니다. 새 터미널을 열면 `.zshrc` 설정이 자동으로 적용되고, 이미 열려 있는 터미널에서는 `source ~/.zshrc`를 실행해야 합니다.

#### `.zshrc` PATH 관리 블록

`scripts/setup-zsh-path.sh`가 아래 블록을 관리합니다. 마커만 보지 않고 **내용까지** 검사합니다.

```zsh
# >>> codyssey-dev-bootstrap >>>
# Managed by codyssey-dev-bootstrap. Safe to source again (no duplicate PATH entries).
export VOLTA_HOME="$HOME/.volta"
path=("$HOME/.local/bin" "$VOLTA_HOME/bin" "${(@)${(@)path:#$HOME/.local/bin}:#$VOLTA_HOME/bin}")
export PATH
# <<< codyssey-dev-bootstrap <<<
```

| 상태 | 처리 |
| --- | --- |
| 블록이 위와 같음 | `[SKIP]`, 파일을 건드리지 않음 |
| 블록 없음 | 파일 끝에 블록 추가 |
| `~/.volta/bin` 또는 `~/.local/bin` 누락 (incomplete) | 같은 자리에서 블록 교체 |
| 이전 형식 (outdated: `export PATH="...:$PATH"`, source할 때마다 중복) | 같은 자리에서 블록 교체 |
| 손상 (damaged: 끝 마커 없음, 시작 마커 없는 끝 마커, 블록 중복, 블록 안의 다른 설정) | 짝 없는 마커 제거, 블록 하나로 합침 |

- 변경이 필요할 때만, 바꾸기 전에 `~/.zshrc.codyssey-backup-<시각>`으로 백업합니다.
- 새 내용을 먼저 임시 파일에 쓰고 내용까지 확인합니다. 임시 파일을 만들거나 쓰지 못하면 백업도 만들지 않고 `~/.zshrc`를 전혀 바꾸지 않은 채 실패로 끝납니다. `~/.zshrc`에 쓰다가 실패하면 백업에서 원본을 되돌립니다.
- 블록 밖의 줄은 순서까지 그대로 둡니다. 블록 안에서 발견한 Codyssey 것이 아닌 줄은 지우지 않고 블록 바로 아래로 옮겨 보존합니다. 끝 마커가 없는 경우 시작 마커 뒤에 이어지는 Codyssey 줄까지만 블록으로 보고 그 뒤는 사용자 설정으로 둡니다.
- `~/.zshrc`가 심볼릭 링크여도 링크를 유지한 채 대상 파일 내용만 갱신합니다.
- 블록은 두 디렉터리를 PATH에서 먼저 지운 뒤 맨 앞에 다시 넣으므로, 반복 source나 다른 설정에서 같은 경로를 추가한 경우에도 Codyssey 블록 때문에 항목이 늘어나지 않습니다.

### 데스크톱 앱 (`setup-apps.sh`)

| 앱 | 처리 | 설치 위치 |
| --- | --- | --- |
| Claude Desktop | 자동 설치 (공식 DMG) | `~/Applications/Claude.app` |
| Discord Desktop | 자동 설치 (공식 DMG) | `~/Applications/Discord.app` |
| Ghostty 1.4.0 | 자동 설치 (공식 DMG, 버전·SHA-256 고정) | `~/Applications/Ghostty.app` |
| ChatGPT Desktop | 설치 여부만 확인 (직접 설치) | `~/Applications/ChatGPT.app` 권장 |

- **Ghostty:** [`versions.env`](versions.env)에 고정한 공식 릴리스 `https://release.files.ghostty.org/1.4.0/Ghostty.dmg`만 받습니다. 최종 다운로드 호스트가 `release.files.ghostty.org`인지, DMG의 SHA-256이 고정값과 같은지 확인한 뒤 앱을 검사합니다(번들 ID `com.mitchellh.ghostty`, 개발사 Team ID `24VZTF6M5V`, Apple 공증·Gatekeeper, CPU 아키텍처). 이미 정상 서명된 Ghostty가 있으면 버전과 관계없이 SKIP합니다. 자동 업데이트는 디자인 단계가 Ghostty 설정에 `auto-update = off`로 끕니다. 새 버전은 이 저장소에서 검증한 뒤 `versions.env`를 바꿔 반영합니다.

- 앱은 `~/Applications`에만 설치합니다. sudo, Homebrew를 쓰지 않고 관리자 소유인 `/Applications`는 절대 변경하지 않습니다.
- **기존 설치 SKIP**: `~/Applications` 또는 `/Applications`에 정상 앱이 있으면 그대로 두고 건너뜁니다. 이미 설치된 앱을 업데이트하지 않으며, 앱 설정·로그인 상태(`~/Library` 아래)는 건드리지 않습니다.
- **서명 검증**: 설치 전과 설치 후 모두 번들 ID, `codesign` 서명, 개발사 Team ID(Anthropic `Q6L2SF6YDW`, Discord `53Q6R32WPB`, Ghostty `24VZTF6M5V`, OpenAI `2DC432GLL2`), Gatekeeper(`spctl`) 승인, CPU 아키텍처를 확인합니다. 하나라도 맞지 않으면 설치하지 않습니다. 격리 속성(`xattr`)을 제거하거나 Gatekeeper를 우회하지 않습니다.
- 다운로드는 각 공식 다운로드 진입점만 사용하고, 임시 파일은 `~/Library/Caches/codyssey-dev-bootstrap`에 두었다가 끝나면 삭제합니다.
- `~/Applications`의 앱이 손상(서명 불일치)된 경우에만 새 앱을 먼저 검증한 뒤 교체하고, 기존 번들은 `~/Applications/.<앱>.app.codyssey-backup-<시각>`으로 보존합니다. 앱이 실행 중이면 강제 종료하지 않고 교체를 중단합니다. `/Applications`의 앱은 문제가 있어도 보고만 합니다.

#### 자동 다운로드가 막히는 경우 (Claude)

Claude 공식 다운로드 주소는 스크립트(curl) 접근을 봇 차단 페이지로 막을 수 있습니다. 이 경우 `setup.sh`는 우회하지 않고 다음처럼 진행합니다.

1. `~/Downloads`에 이미 받아 둔 `Claude*.dmg`가 있으면 서명을 검증한 뒤 그것으로 설치합니다.
2. 없으면 `[MANUAL REQUIRED]`를 표시하고 브라우저로 https://claude.com/download 를 엽니다.
3. 브라우저에서 Mac용 DMG를 `~/Downloads`에 받은 뒤(열지 않아도 됨) 터미널에서 Enter를 누르면 같은 실행 안에서 검증·설치를 이어 갑니다. `s`를 입력하면 건너뜁니다.

터미널이 아닌 환경에서 실행했거나 건너뛰었다면 DMG를 받아 둔 뒤 `./setup.sh`를 다시 실행하세요. `~/Downloads`의 DMG는 사용자의 파일이므로 스크립트가 삭제하지 않습니다. Discord도 자동 다운로드가 실패하면 같은 방식으로 처리합니다.

#### ChatGPT Desktop 직접 설치

ChatGPT는 자체 설치 프로그램(`ChatGPTInstaller.dmg` 안의 `Install ChatGPT`)을 쓰므로 이 저장소는 자동 설치하지 않고 설치 여부만 확인합니다. 없으면 `[OPTIONAL / MANUAL]`로 표시되며 전체 성공 여부에는 영향을 주지 않습니다. 이미 설치된 ChatGPT.app은 변경하거나 삭제하지 않습니다.

1. https://chatgpt.com/download/ 에서 macOS용 설치 파일을 받습니다.
2. DMG를 열고 설치 프로그램 안내를 따릅니다. 설치 위치를 고를 수 있으면 관리자 권한이 필요 없는 `~/Applications`(홈 폴더의 응용 프로그램)를 선택합니다.
3. 관리자 암호를 요구하면 설치를 취소하고 교육장 담당자에게 문의합니다.
4. `./verify.sh`로 `ChatGPT [OK]`인지 확인합니다.

### GitHub CLI 로그인

`gh`가 로그인되어 있지 않으면 `setup.sh`가 브라우저 로그인을 할지 묻습니다(`y`일 때만 실행).

```bash
gh auth login --hostname github.com --web --git-protocol https   # 직접 실행할 때
gh auth setup-git                                                # git HTTPS push에 gh 인증 사용
```

- 로그인 후 `gh auth setup-git`으로 `https://github.com`에 대해서만 git이 gh 인증을 쓰도록 설정합니다. 이미 github.com용 다른 credential helper가 있으면 바꾸지 않고, 전역 `credential.helper`도 건드리지 않습니다.
- 토큰은 gh가 macOS 키체인에 저장합니다. 이 저장소, 로그, `.zshrc`에는 토큰·비밀번호·개인키를 저장하지 않습니다.
- 로그인을 건너뛰거나 실패해도 개발환경 설치 실패로 처리하지 않습니다. `verify.sh`는 `gh` 설치(필수)와 로그인 상태(선택)를 따로 보고합니다.
- `gh`로 이슈·PR 생성 등 GitHub API 쓰기 작업을 할 때 HTTP 403이 나오면 설치 문제가 아니라, 계정이나 토큰이 해당 저장소·조직에 쓰기 권한이 없거나 조직이 앱 접근을 승인하지 않은 경우일 수 있습니다. 저장소/조직 권한을 확인하세요. 이 저장소는 권한을 변경하지 않습니다.

### Herdr (터미널 CLI + 에이전트 스킬)

[Herdr](https://herdr.dev)는 여러 코딩 에이전트를 workspace·tab·pane으로 나눠 실행하고, 터미널을 닫아도 세션을 유지하는 터미널 멀티플렉서입니다.

- **CLI와 GUI 앱의 차이**: `herdr` CLI는 지금 쓰는 터미널(Ghostty, Terminal, VS Code 터미널 등) 안에서 동작하는 단일 실행 파일입니다. `Herdr.app`은 같은 기능을 별도 데스크톱 창으로 감싼 GUI 앱입니다. 이 저장소는 **CLI만** 설치합니다.
- **Intel Mac에서 CLI를 쓰는 이유**: 현재 Intel Mac용 공식 `Herdr.app` 완성 빌드가 제공되지 않습니다. CLI는 macOS x86_64·arm64 공식 바이너리가 모두 있으므로, 교육장 Mac의 CPU와 관계없이 같은 방식으로 씁니다.
- **설치 방식**: 공식 설치 스크립트를 내려받아 `~/.local/bin`에 설치합니다. sudo·Homebrew는 쓰지 않고, PATH는 Codyssey `.zshrc` 블록(`~/.local/bin`)을 사용합니다(설치 직후 같은 터미널에서는 `source ~/.zshrc` 필요). 이미 `~/.local/bin/herdr`가 정상 실행되면 SKIP하며, Herdr 설치 단계는 설정과 세션(`~/.config/herdr`)을 건드리지 않습니다. 색상은 아래 터미널 디자인 단계가 `config.toml`의 테마 항목만 바꿉니다.
- **에이전트 스킬**: `npx --yes skills add herdrdev/herdr --skill herdr -g -a codex -a claude-code -y`로 `herdr` 스킬 하나만 추가합니다. 다른 스킬과 에이전트 설정은 바꾸지 않으며, 두 에이전트에 이미 있으면 SKIP합니다.

Codex·Claude Code와 함께 사용하기:

```bash
herdr                 # Herdr 세션 시작(이미 실행 중이면 다시 연결)
# Herdr pane 안에서 codex 또는 claude 실행
```

교육장 기본 터미널은 Ghostty입니다. 실행 순서, 단축키, 세션 유지·종료, nested herdr 오류 해결은 [docs/herdr-usage-guide.md](docs/herdr-usage-guide.md)를 봅니다.

Herdr pane 안에서 실행한 Codex·Claude Code는 `HERDR_ENV=1` 환경에서 Herdr 스킬을 쓸 수 있습니다. 에이전트에게 "Herdr로 옆 pane에서 테스트를 실행해 줘"처럼 Herdr를 명시해 요청하면 pane·tab·다른 에이전트를 제어합니다. Herdr를 언급하지 않으면 스킬을 쓰지 않습니다.

버전 확인과 업데이트:

```bash
herdr --version       # 현재 버전 (./verify.sh의 Herdr 항목에도 표시)
herdr update          # 최신 버전으로 직접 업데이트
```

`setup.sh`/`bootstrap.sh`는 이미 설치된 Herdr를 업데이트하지 않습니다. 업데이트는 필요할 때 `herdr update`로 직접 실행하세요.

### Herdr Agent Usage (사용량 표시)

[Agent Usage](https://github.com/senna-lang/herdr-agent-usage) 플러그인(id `usagebar`)은 Herdr 사이드바에 에이전트별 사용 한도(`$limit`)와 컨텍스트 사용량(`$context`)을 보여 주고, 상세 패널을 엽니다. `bootstrap.sh`가 Herdr 에이전트 스킬 다음, 터미널 디자인 전에 `scripts/install-herdr-agent-usage.sh`를 실행합니다.

**자동 설치 범위**

| 단계 | 내용 | 이미 되어 있으면 |
| --- | --- | --- |
| 플러그인 | `herdr plugin install senna-lang/herdr-agent-usage --ref v0.5.26 --yes` | SKIP (업데이트하지 않음) |
| 초기 설정 | Herdr 서버가 실행 중이면 `usagebar.setup` action 실행 → 플러그인 로그와 생성된 `~/.config/herdr/plugins/config/usagebar/config.toml`로 성공 확인 | 설정 파일이 있으면 SKIP |
| 사이드바 | `~/.config/herdr/config.toml`의 `[ui.sidebar.agents]`에 `$limit`·`$context` 추가 | 이미 있으면 SKIP |
| 단축키 | `ctrl+shift+u` 사용량 패널, `ctrl+shift+m` 새로고침 | 같은 설정이면 SKIP |

- **버전과 출처**: 검토한 정식 릴리스 `v0.5.26`(GitHub `senna-lang/herdr-agent-usage`)을 `--ref`로 고정합니다(`versions.env`). 플러그인의 공식 설치 훅이 같은 릴리스의 실행 파일을 받아 `SHA256SUMS`와 일치할 때만 설치합니다. Go가 없어도 되며 Go를 설치하지 않습니다. 다운로드나 체크섬이 실패하면 Herdr가 플러그인을 등록하지 않고, 스크립트는 FAIL로 보고합니다.
- **기존 설치 보호**: 같은 출처·버전이면 SKIP합니다. 다른 ref로 설치되어 있거나, 같은 id를 다른 출처·로컬 링크(`herdr plugin link`)가 쓰고 있거나, 꺼져 있으면 **변경하지 않고** WARN과 수동 방법을 표시합니다.
- **알림·계정**: 사용량 경고 toast(`usagebar.enable-toast`, `[ui.toast]`)는 켜지 않고, Claude Code statusLine도 바꾸지 않습니다. 토큰·API 키·사용량 데이터는 이 저장소에 저장하지 않습니다.
- **실행 중인 세션**: Herdr 서버를 시작·종료·재시작하지 않습니다. 서버가 실행 중일 때만 setup action과 `herdr server reload-config`(설정 다시 읽기, pane·에이전트 유지)를 요청합니다.

**최초 실행 시 초기화 (Herdr 서버가 없던 경우)**

Herdr가 실행되지 않은 상태에서 설치하면 플러그인·사이드바·단축키까지만 적용되고, 초기 설정은 `[MANUAL REQUIRED]`로 안내됩니다(설치 실패 아님). `herdr`를 실행한 뒤 **Herdr 안의 터미널에서**:

```bash
herdr plugin action invoke usagebar.setup        # 초기 설정 (한 번만)
herdr plugin log list --plugin usagebar --limit 5  # 결과 확인: setup status "succeeded"
herdr plugin action invoke usagebar.open-limits  # 사용량 패널 열기 (단축키 ctrl+shift+u)
```

또는 Herdr 안에서 `./setup.sh`나 `./scripts/install-herdr-agent-usage.sh`를 다시 실행해도 됩니다. 사이드바·단축키 설정은 설치 때 이미 반영되므로 `herdr server reload-config`는 config를 직접 고쳤을 때만 필요합니다.

**단독 설치와 생략**

```bash
./scripts/install-herdr-agent-usage.sh            # 플러그인 + 초기 설정 + 사이드바·단축키만 실행
CODYSSEY_SKIP_HERDR_USAGE=1 ./setup.sh            # 이 단계를 건너뛰고 나머지 설치
CODYSSEY_HERDR_USAGE_PARTS="config" ./scripts/install-herdr-agent-usage.sh   # 일부만: plugin / setup / config
```

**단축키와 사용**

| 키 | 동작 |
| --- | --- |
| `ctrl+shift+u` | 사용량 상세 패널 열기 (`usagebar.open-limits`) — 패널에서 `r` 새로고침, `q` 닫기 |
| `ctrl+shift+m` | 사이드바 사용량 새로고침 (`usagebar.refresh`) |

**설정 충돌 처리**

- 단축키가 다른 명령에 이미 쓰이고 있으면 덮어쓰지 않고 `[WARN]`과 함께 그 동작만 등록하지 않습니다. 원하는 빈 키로 `[[keys.command]]` 블록(`type = "plugin_action"`, `command = "usagebar.open-limits"`)을 직접 추가한 뒤 `herdr config check`, `herdr server reload-config`를 실행하세요. 같은 명령을 다른 키로 이미 등록했다면 그대로 둡니다.
- `[ui.sidebar.agents]`가 이미 있으면 새 표를 추가하지 않고, 기존 행·주석·색상(inline table)을 그대로 둔 채 `agent`가 있는 행에 `"$limit"`을, 그 다음 행으로 `["$context"]`를 추가합니다. `$limit_high`처럼 같은 종류의 항목이 이미 있으면 추가하지 않습니다. Claude·Codex의 `rows_by_agent`에도 같은 규칙을 적용하고, 다른 에이전트 설정은 건드리지 않습니다.
- 사이드바를 dotted key(`sidebar.agents.rows = ...`)나 inline table로 작성했거나, 현재 config가 `herdr config check`를 통과하지 못하면 config를 바꾸지 않고 안내만 합니다.
- 행 안의 색상 토큰(`{ token = "agent", bold = true, rules = [{ equals = "claude", fg = "#FF9838" }, ...] }`처럼 안에 배열·표를 가진 inline table)도 읽습니다. 이전에는 이런 행을 해석하지 못해 `./verify.sh`가 Neon Contrast 사이드바를 `[WARN] custom layout not checked`로 잘못 표시했으나, 이제 ``·``를 확인해 `[OK]`로 표시합니다.

**백업과 복구**

config를 바꿀 때만 바꾸기 전 파일을 `~/.codyssey-backups/herdr-agent-usage-<시각>/`에 보관합니다. 새 내용은 임시 파일에 먼저 쓰고 `herdr config check`가 `config: ok`일 때만 반영하며, 쓰기에 실패하면 원본을 되돌립니다.

```bash
./scripts/install-herdr-agent-usage.sh restore          # 가장 최근 변경 이전으로 config 복구
./scripts/install-herdr-agent-usage.sh restore <폴더>   # 특정 백업으로 복구
herdr plugin uninstall usagebar                          # 플러그인 자체 제거 (필요할 때만)
```

**사용량이 나타나지 않을 때**

설치 확인(`./verify.sh`의 Herdr Agent Usage 항목)과 실제 사용량 표시는 별개입니다. 수치가 비어 있어도 설치 실패가 아닙니다.

1. `./verify.sh`에서 Plugin·Binary·Setup·Sidebar·Key·Config check가 모두 OK인지 확인합니다. Setup이 `[MANUAL]`이면 위의 초기화 명령을 실행합니다.
2. Herdr pane 안에서 Codex·Claude Code에 **로그인한 상태로** 한 번 이상 대화를 끝내야 해당 pane의 사이드바에 값이 생깁니다(`herdr pane get <pane-id>`의 `tokens.context`, `tokens.limit`).
3. Claude의 5시간/7일 한도는 Claude Code statusLine 연동이 있어야 표시됩니다. 이 저장소는 statusLine을 바꾸지 않으므로, 필요하면 패널 안내(`usagebar.setup` 출력)에 따라 직접 설정합니다. 컨텍스트 사용량은 연동 없이도 표시됩니다.
4. 플러그인 실행 기록: `herdr plugin log list --plugin usagebar --limit 5`

### 터미널 디자인 (Neon Contrast / High Contrast)

교육장 Mac에서 승인한 터미널 디자인을 그대로 복원합니다. 기본은 **Neon Contrast**(2026-12-03 승인)이고, 이전 **High Contrast**(2026-12-02 승인)도 그대로 선택할 수 있습니다. `bootstrap.sh`가 Herdr Agent Usage 다음 단계로 `scripts/setup-terminal-theme.sh`를 실행합니다. 값의 원본은 실제 적용된 설정에서 복사한 [`terminal/`](terminal) 폴더 파일입니다(`neon-contrast.env`, `high-contrast.env`, `ghostty-codyssey.ghostty`, Claude 테마 JSON, Terminal 프로필).

**시각 승인 기록 (Neon Contrast):** 2026-12-03, Owner가 교육장 Mac의 Ghostty 1.4.0에서 Herdr 0.9.5를 실제로 실행한 화면(Ghostty 설정, Herdr 15색과 에이전트별 이름 색, Claude Code "Codyssey Neon Contrast", Codex `dracula`)을 확인하고 네온 디자인과 Ghostty 사용을 승인했습니다. 저장소 값은 그 화면의 설정 파일(`~/.config/ghostty/config.ghostty`, `~/.config/herdr/config.toml`, `~/.claude/themes/codyssey-neon.json`, `~/.codex/config.toml`)에서 복사했습니다. 화면 캡처는 저장소에 포함하지 않았습니다.

| 항목 | Neon Contrast (기본) | High Contrast |
| --- | --- | --- |
| 글꼴 | D2Coding 1.4.0 Regular·Bold → `~/Library/Fonts`. 네이버 공식 릴리스 zip을 받아 [`versions.env`](versions.env)의 SHA-256(zip·글꼴 파일)을 확인한 뒤 설치. 글꼴 파일은 저장소에 넣지 않음 | 같음 |
| Ghostty | `~/.config/ghostty/config.ghostty`: `theme = Catppuccin Mocha`, D2Coding 15pt, 배경 `#1E1E2E`·글씨 `#F5F5FA`·굵은 글씨 `#FFFFFF`, 고대비 ANSI(`palette` 7=`#BFC5D8`, 8=`#A6ADBB`, 15=`#FFFFFF`), 불투명(`background-opacity = 1`, `minimum-contrast = 1`), 여백 2px(`window-padding-x/y = 2`, `window-padding-color = background`), `auto-update = off` | 같음 |
| Terminal.app | 프로필 `catppuccin-mocha-hc`([`terminal/catppuccin-mocha-hc.terminal`](terminal/catppuccin-mocha-hc.terminal), Catppuccin Mocha 기반·MIT): D2Coding 15pt, Ghostty와 같은 색. 기본·시작 프로필로 지정. 기존 프로필은 지우지 않음 | 같음 |
| Herdr 색 | `[theme] name = "catppuccin"` + `[theme.custom]` 15개: `accent`·`mauve` `#C77DFF`, `active_row_bg` `#2A2440`, `selection_bg` `#3B2D5E`, `text` `#F5F5FA`, `subtext0` `#D5DAED`, `overlay1` `#BFC5D8`, `overlay0` `#A6ADBB`, `surface_dim` `#919AB5`, `green` `#50FA7B`, `yellow` `#FFE34D`, `red` `#FF5277`, `blue` `#38BDF8`, `teal` `#00F5D4`, `peach` `#FF9838` | `[theme.custom]` 5개(`text` `#F5F5FA`, `subtext0` `#BFC5D8`, `overlay1` `#A6ADBB`, `overlay0`·`surface_dim` `#919AB5`) |
| Herdr 에이전트 색 | 사이드바 `[ui.sidebar.agents] rows`의 `"agent"`를 `{ token = "agent", bold = true, rules = [claude → #FF9838, codex → #38BDF8] }`로 바꿈. Agent Usage의 `"$limit"`·`"$context"`는 그대로 | 기본 `"agent"` |
| Claude Code | 테마 파일 `~/.claude/themes/codyssey-neon.json`("Codyssey Neon Contrast") 설치 후 선택 | `codyssey-hc.json`("Codyssey High Contrast") 설치 후 선택 |
| Codex | `~/.codex/config.toml`의 `[tui] theme = "dracula"`(문법 강조) | 관리하지 않음 |

- **디자인 선택:** `CODYSSEY_TERMINAL_THEME=high-contrast ./scripts/setup-terminal-theme.sh`(또는 `neon-contrast`). 성공하면 `~/.config/codyssey-dev-bootstrap/terminal-theme`에 기록되고, 이후 `./setup.sh`와 `./verify.sh`는 기록된 디자인을 유지·검사합니다. 다른 디자인으로 바꾸면 이전 디자인만 쓰던 Herdr 키(예: Neon의 `accent`)는 **그 디자인의 값 그대로일 때만** 지우고, 직접 바꾼 값은 남깁니다.
- **사용자 설정 보존:** Ghostty는 관리 항목 15개 중 값이 다른 줄만 바꾸고 나머지 줄(단축키, 다른 색, 주석)은 그대로 둡니다. Herdr는 위 키와 에이전트 토큰만 바꾸며 Agent Usage 단축키·사이드바 항목을 유지하고, `herdr config check` 통과 후에만 저장하고, 실행 중인 서버는 `herdr server reload-config`로 반영합니다(pane·에이전트 유지). 에이전트 토큰을 직접 꾸민 경우에는 바꾸지 않고 안내만 합니다. Claude Code는 선택된 테마가 없거나 Codyssey 테마일 때만 `~/.claude/settings.json`의 `theme`를 바꿉니다(node로 다른 키와 순서 유지). `light` 등 직접 고른 테마는 유지합니다. Codex도 `[tui] theme`가 없을 때만 한 줄 추가하고, 다른 값이 있으면 유지합니다.
- **반복 실행:** 이미 맞는 항목은 `[SKIP]`, 다른 항목만 고칩니다. 바꿀 것이 없으면 백업도 만들지 않으며 같은 키가 두 번 들어가지 않습니다. Terminal 프로필이 이미 있으면 글꼴·기본/굵은 글씨·배경색은 그 자리에서 고치고, ANSI 색이 다르면(실행 중에는 안전하게 바꿀 수 없음) 프로필을 지우고 다시 실행하라고 안내합니다.
- **적용 확인:** Terminal 설정은 바꾼 뒤 환경설정에서 다시 읽어 확인합니다. Ghostty는 `ghostty +validate-config`로 검사한 뒤에만 저장하고, `ghostty +show-config`로 Ghostty가 실제로 쓰는 값(다른 설정 파일까지 반영한 결과)을 읽어 확인합니다. Ghostty.app이 아직 없으면(디자인 단계는 앱 설치보다 먼저 실행) 파일만 쓰고, 실제 값은 `verify.sh`가 확인합니다. 다시 읽은 값이 다르면 `[MANUAL REQUIRED]`와 조치를 표시하고 이 단계는 실패(rc 1)로 끝나므로 `setup.sh`도 `Setup PARTIAL`이 됩니다. 실행 중인 Ghostty 창은 `Cmd+Shift+,`로 설정을 다시 읽습니다.
- **창을 닫지 않음:** 프로필을 처음 가져올 때 Terminal이 창을 하나 엽니다. 이미 쓰고 있을 수 있으므로 스크립트가 닫지 않습니다. 필요 없으면 직접 닫으세요.
- **백업:** 바꿀 항목이 있을 때만, 첫 변경 직전에 `~/.codyssey-backups/terminal-theme-<시각>/`(권한 700)에 Terminal 설정(`defaults export`), Herdr `config.toml`, Ghostty 설정, Claude 테마 파일과 `settings.json`, Codex `config.toml`, 디자인 기록, 변경 목록(`manifest.txt`)을 저장합니다. 백업 파일 생성·복사(내용 비교 포함)나 변경 목록 기록이 하나라도 실패하면 해당 설정을 바꾸지 않고 실패로 끝냅니다. 개인 PC 로컬에만 남고 Git에는 들어가지 않습니다.
- **복원:**
  ```bash
  ./scripts/setup-terminal-theme.sh restore            # 가장 최근 백업
  ./scripts/setup-terminal-theme.sh restore <백업 폴더>
  ```
  변경 목록에 있는 것만 되돌립니다. Herdr·Ghostty·Codex 설정, Claude 테마 파일과 선택, 디자인 기록을 백업 내용으로 돌리거나 그 단계가 새로 만든 파일을 지우고, 설치한 글꼴을 지우고, Terminal 기본·시작 프로필을 이전 값으로 돌립니다(다시 읽어 확인). 하나라도 실패하면 `Restore did NOT complete`와 rc 1, 손으로 할 일이 남으면 `[MANUAL REQUIRED]`와 rc 3으로 끝나며, `Restore finished`는 모두 끝났을 때만 표시합니다. 가져온 프로필 자체는 남겨 두므로 필요하면 Terminal → 설정 → 프로필에서 삭제합니다. 프로필 색을 고쳤던 경우 완전히 되돌리려면 Terminal을 종료한 뒤 `defaults import com.apple.Terminal <백업 폴더>/com.apple.Terminal.plist`를 실행합니다.
- **시험 실행 격리:** `HOME`을 다른 폴더로 바꿔 실행하면(시험) Terminal.app 설정은 계정에 묶여 있으므로 건드리지 않고, 실행 중인 Herdr 서버에도 reload를 요청하지 않습니다. `HERDR_CONFIG_PATH`를 지정한 경우에도 서버에 요청하지 않습니다.
- **재설치·일부 실행:** 같은 명령을 다시 실행합니다. 일부만 하려면 `CODYSSEY_THEME_PARTS="ghostty herdr"`처럼 `fonts terminal ghostty herdr claude codex` 중에서 고르고, 이 단계를 건너뛰려면 `CODYSSEY_SKIP_TERMINAL_THEME=1 ./setup.sh`.
- **수동 확인:** 처음 가져올 때 macOS가 Terminal 자동화 허용을 물으면 허용하세요. 이미 열린 창은 이전 프로필을 유지하므로 새 창을 엽니다.
- **검증:** `./verify.sh`의 "Terminal Design (<디자인>)" 항목이 글꼴 해시, Terminal 프로필 글꼴·색 6개와 기본·시작 프로필, Ghostty 설정 파일·`+validate-config`·관리 값(실제 적용값)·자동 업데이트 꺼짐, Herdr 테마 값(Neon 15개)·에이전트 색·`config check`, Claude 테마 파일과 선택, Codex 테마를 실제로 읽어 확인합니다. 직접 고른 Claude·Codex 테마는 `[INFO]`로만 표시합니다.
- **테스트:** `./tests/terminal-theme.test.sh`(임시 HOME에서 Ghostty 설치·SKIP, 디자인 적용·반복·전환·복원, 사용자 설정 보존, verify, nested 해결 스크립트), `./tests/herdr-usage.test.sh`, `./tests/zsh-path.test.sh`.
- **후속 검증 (미실시):** 새로 초기화된 Mac에서 Terminal 프로필을 처음 가져오는 경로와, Ghostty를 처음 설치한 직후 GUI로 실행하는 경로(Gatekeeper 첫 실행 확인 창)는 아직 실제로 시험하지 않았습니다. 다음 Mac 초기화 때 `./setup.sh` 결과와 `verify.sh`의 Terminal Design·Desktop Apps 항목을 확인해 기록합니다.
- **update.sh / cleanup.sh와의 관계:** `update.sh`는 Codex·Claude Code만 다루며 디자인과 Ghostty를 바꾸지 않습니다. 디자인 값이 바뀌면 `git pull` 후 `./setup.sh`(또는 이 스크립트)를 다시 실행합니다. `cleanup.sh`는 안내만 하며 글꼴·프로필·설정·백업을 지우지 않습니다. 되돌리려면 위 `restore`를 씁니다.

### 로그인과 권한

다음은 자동화하지 않습니다. 설치 후 직접 로그인하세요.

- GitHub, Codex, Claude Code
- ChatGPT, Claude, Discord 데스크톱 앱

알림·접근성·화면 기록 같은 macOS 권한은 앱이 요청할 때 운영체제의 정상 승인 절차로 허용합니다. 검증 단계는 앱 번들과 서명까지만 확인하며, GUI 실행과 로그인은 자동으로 확인하지 않습니다.

### 설치 실패 시 복구

- 요약의 `[FAIL]` / `[MANUAL REQUIRED]` 항목 설명을 확인하고 원인(네트워크, 다운로드 등)을 해결한 뒤 `./setup.sh`를 다시 실행합니다. 정상 항목은 SKIP되므로 반복 실행해도 안전합니다.
- 다운로드나 검증이 실패해도 기존에 설치된 앱은 삭제되지 않습니다.
- 교체 설치 후 문제가 있으면 `~/Applications/.<앱>.app.codyssey-backup-<시각>`을 원래 이름으로 되돌릴 수 있습니다. 새 앱이 정상이면 백업은 직접 삭제해도 됩니다.

## 환경 확인

```bash
./verify.sh
```

OS/CPU, 핵심 도구와 버전, 실행 파일 경로, PATH, Herdr CLI·스킬, 터미널 디자인, 필수 VS Code 확장, 데스크톱 앱을 한눈에 보여 줍니다. 단독 실행 시 ChatGPT/Claude/Discord/Ghostty 데스크톱 앱은 선택 항목입니다. 없으면 `[OPTIONAL / MANUAL]`, 서명 검증에 실패하면 `[WARN]`으로 표시할 뿐 검증 실패로 처리하지 않습니다. `setup.sh`에서 실행할 때는 Claude·Discord·Ghostty가 필수 항목이 됩니다.

PATH는 세 가지를 구분해서 보여 줍니다.

| 구분 | 의미 | 실패로 처리 |
| --- | --- | --- |
| Executables (installer process PATH) | `scripts/common.sh`가 설치 스크립트 내부에만 추가한 PATH 기준. 도구가 설치되었는지 확인 | 예 |
| New zsh | 환경변수를 비운 새 interactive login zsh(`zsh -l -i`)를 띄워 `~/.zshrc`만으로 volta·node·npm·codex·claude·gh·herdr를 찾고 `--version`이 종료 코드 0으로 끝나며 버전을 출력하는지 확인(출력이 있어도 종료 코드가 0이 아니면 FAIL). 설치 스크립트의 PATH를 상속하지 않으므로 새 터미널과 같은 결과 | 예 |
| Current terminal | `setup.sh`/`verify.sh`를 실행한 터미널의 PATH. 스크립트가 바꿀 수 없으므로 `[ACTION]`이면 `source ~/.zshrc` 안내만 표시 | 아니요 |

`installed at ~/.local/bin/herdr but not on a new zsh PATH`처럼 표시되면 파일은 설치되었지만 셸 설정이 경로를 등록하지 못한 상태입니다. `./setup.sh`(또는 `./bootstrap.sh`)를 다시 실행하면 PATH 블록을 복구합니다.

## 반복 사용

```bash
git pull
./setup.sh
```

스크립트는 재실행해도 이미 맞는 도구와 앱을 건너뛰고, `.zshrc` 관리 블록이 정상이면 건드리지 않습니다(누락·손상 시에만 백업 후 복구). Node의 목표 major 버전은 [`versions.env`](versions.env)에서 관리합니다.

### zsh 입력 보조

새 zsh 터미널에서는 입력 중 이전 명령이나 completion 기반 제안이 회색 글씨로 보입니다.

- `→` 키로 제안을 수락합니다.
- `Tab`은 기존 zsh completion을 그대로 사용합니다.
- 플러그인은 `~/.zsh/zsh-autosuggestions`에 GitHub clone으로만 설치하며, Homebrew·sudo는 사용하지 않습니다.

`bootstrap.sh`는 설치와 복구만 담당하며 이미 설치된 Codex/Claude Code를 **업데이트하지 않습니다**. 복구 중 예상치 못한 breaking change를 피하기 위한 의도적인 정책입니다.

## 업데이트

`setup.sh`/`bootstrap.sh`는 이미 설치된 도구와 앱을 업데이트하지 않습니다. 새 버전이 필요할 때만 실행하세요. 데스크톱 앱은 각 앱의 자체 업데이트 기능을 사용합니다.

```bash
./update.sh --check   # 버전만 확인, 변경 없음
./update.sh           # Codex CLI와 Claude Code 업데이트
./update.sh codex     # 하나만 업데이트
```

업데이트가 실패하면 기존 버전을 그대로 두고 실패만 보고합니다. Claude Code는 최신 버전을 스스로 조회하므로 `--check`에서는 현재 버전만 표시합니다.

> 참고: Claude Code 네이티브 설치본은 기본적으로 자체 자동 업데이트를 수행할 수 있습니다. 이 저장소는 자동 업데이트를 제어하지 않으며, 필요하면 향후 설정 방법을 검토할 수 있습니다.

## AWS EC2 SSH 개인키 복구 및 사용

코디세이 교육장 공용 Mac에서 EC2에 SSH로 접속할 때는 개인키를 이 Git 저장소가 아닌 별도 개인 저장소에서 복구해 사용합니다. 현재 사용자는 개인 Google Drive에 SSH 키를 별도로 보관하고 있습니다.

- EC2 개인키(`.pem`, `id_rsa`, `id_ed25519` 등)는 Git 저장소에 절대 커밋하지 않습니다.
- private Git 저장소라도 개인키 보관용으로 사용하지 않습니다.
- 실제 개인키는 개인 Google Drive 등 별도 개인 저장소에 보관합니다.
- API key, SSH private key, credential 등 민감정보는 README나 Git에 기록하지 않습니다.

개인 Google Drive에서 키 파일을 내려받은 뒤, 교육장 Mac의 `~/.ssh` 아래로 옮깁니다. Google Drive나 다운로드를 거치면 Unix permission이 유지되지 않을 수 있으므로, 사용 전에 권한을 다시 설정합니다.

```bash
mkdir -p ~/.ssh
chmod 700 ~/.ssh

mv ~/Downloads/b3-1-ec2-key.pem ~/.ssh/
chmod 400 ~/.ssh/b3-1-ec2-key.pem
```

SSH 접속 예시는 다음과 같습니다. 실제 EC2 IP 주소, AWS 계정 정보, 개인키 내용은 문서에 넣지 않습니다.

```bash
ssh -i ~/.ssh/b3-1-ec2-key.pem ec2-user@<EC2_PUBLIC_IP>
```

공용 PC 사용을 마치기 전에는 개인키가 `~/.ssh`에 남아 있는지 확인합니다.

```bash
ls -la ~/.ssh
```

필요하면 로컬에 복사한 키를 삭제합니다.

```bash
rm ~/.ssh/b3-1-ec2-key.pem
```

## 정리 안내

정비하거나 공용 Mac 사용을 마치기 전에 실행합니다.

```bash
./cleanup.sh
```

공용 Mac 사용을 마칠 때는 GitHub CLI에서도 로그아웃합니다. 키체인에 저장된 gh 토큰이 삭제됩니다.

```bash
gh auth logout --hostname github.com
```

Herdr는 터미널 창을 닫아도 백그라운드 세션이 남아 에이전트와 명령이 계속 실행될 수 있습니다. 공용 Mac 사용을 마칠 때는 작업을 저장한 뒤 직접 세션을 종료합니다.

```bash
herdr server stop
```

실행 중인 pane·에이전트 작업이 모두 종료되므로 `cleanup.sh`는 이 명령을 자동 실행하지 않고 안내만 합니다.

교육장 PC를 떠날 때의 전체 순서(작업 저장 → 에이전트 로그아웃 → `herdr server stop` → gh 로그아웃 → Ghostty 종료)는 [docs/herdr-usage-guide.md의 11장](docs/herdr-usage-guide.md#11-교육장-pc-사용-종료-시-정리)에 있습니다.

v0.1의 cleanup은 의도적으로 파일을 삭제하지 않습니다. 공용 Mac에서 Git·GitHub CLI, Codex, Claude, 브라우저, VS Code의 로그인 세션을 직접 확인하도록 안내합니다. API 키·토큰·비밀번호·쿠키·인증 파일은 저장소에 커밋하지 마세요.

## 범위와 향후 계획

ChatGPT 데스크톱 앱 자동 설치, 데스크톱 앱 자동 업데이트(Ghostty도 고정 버전만 설치하고 자동 업데이트를 끔), 로그인·API 인증 자동화는 범위 밖입니다. Codex CLI 버전 고정(`CODEX_VERSION`)도 현재는 두지 않고 Node major 정책만 유지합니다.
