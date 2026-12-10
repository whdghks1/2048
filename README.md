# 2048 for macOS

Swift / AppKit으로 만든 작은 데스크톱 2048 게임입니다. 외부 라이브러리, 서버, 네트워크 연결 없이 실행됩니다.

## 실행

macOS 12 이상 및 Xcode Command Line Tools가 필요합니다. 이미 설치했다면 첫 명령은 생략하세요.

```bash
xcode-select --install
git clone https://github.com/whdghks1/2048.git
cd 2048
./build.sh
open dist/2048.app
```

빌드한 앱은 Applications 폴더로 옮겨 사용할 수 있습니다. 빌드는 로컬 ad-hoc 서명을 사용하며, 별도 공증된 배포 파일은 제공하지 않습니다.

## 조작

| 조작 | 기능 |
| --- | --- |
| 방향키 / WASD | 숫자 타일 이동 (창에 포커스가 있을 때) |
| Command + 2 | 전역 창 숨기기 / 표시 |
| 창 닫기 | 종료하지 않고 창 숨기기 |
| 불투명도 슬라이더 | 15~100% (기본 65%) |
| 새 게임 | 보드 초기화, 최고 점수 유지 |
| 메뉴 막대 2048 | 창 표시/숨기기, 항상 위, 불투명도 복구, 종료 |

숨겨도 게임이 유지됩니다. 현재 보드, 점수, 최고 점수, 불투명도와 항상 위 설정은 로컬 UserDefaults에 저장됩니다. 2048 달성 후에도 계속 플레이할 수 있습니다.

전역 단축키는 Carbon RegisterEventHotKey를 이용하며 일반 키보드 입력을 감시하지 않습니다. 다른 앱이 이미 같은 전역 단축키를 등록했다면 등록에 실패할 수 있습니다. 이 경우 메뉴 막대에서 창을 복구할 수 있습니다. 단축키가 등록된 동안에는 다른 앱의 Command+2 동작과 충돌할 수 있으므로 필요한 경우 앱을 종료하세요.

## 테스트

```bash
./test.sh
```

게임 엔진의 이동, 합치기, 점수, 새 타일, 게임 종료, 2048 달성 및 저장 복원을 확인합니다. UI와 전역 단축키는 실제 macOS 환경에서 별도 확인이 필요합니다.

## 구조

- Sources/Game.swift: 게임 엔진
- Sources/main.swift: AppKit UI와 Carbon 단축키
- Tests/main.swift: 엔진 회귀 테스트
- build.sh: macOS 앱 번들 빌드
- test.sh: 엔진 테스트 실행
