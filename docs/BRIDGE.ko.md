# 실시간 포인터

[English setup and safety guide](#live-pointer)

**실제 iPhone의 AssistiveTouch 포인터를 움직이려면 호환 ESP32가 필요합니다.** Smartuse가 Bluetooth 명령을 보내면 보드가 마우스 역할을 합니다. iPhone이나 보드에서 직접 검증하지 않은 실험 기능입니다. 실수로 눌러도 문제가 없는 연습 화면에서 먼저 시험하세요.

| 사용 방법 | 준비물과 범위 |
| --- | --- |
| **바로 움직여 보기** | 별도 장치 없이 앱 안에서 움직이고 누르는 연습 |
| **트랙패드 시작** | ESP32를 연결하고 현재 Smartuse 화면에서 손가락으로 실제 마우스 이동 및 직접 클릭. 화면 공유 불필요 |
| **실시간 공유 시작** | 다른 앱을 보면서 단축어로 여러 번 이동하고 글자를 찾습니다. 보드 없이도 글자의 위치를 음성으로 들을 수 있습니다. |
| **직접 클릭 허용** | 기본값은 꺼짐입니다. 패드에서는 직접 탭하고, 다른 앱에서는 문구를 찾아 단축어로 확인한 뒤 클릭합니다. |

## 보드 준비와 트랙패드

1. iOS 27 이상의 iPhone과 실시간 기능이 포함된 빌드, [호환 펌웨어](https://github.com/notef-neighbor/musedive-iphone/tree/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Firmware/musedive-hid)를 설치한 ESP32를 준비하세요. 펌웨어는 별도 프로젝트입니다. 교체하면 보드에 저장된 프로그램이 지워질 수 있습니다.
2. **설정 → 손쉬운 사용 → 터치 → AssistiveTouch**를 켭니다. 자동 클릭과 모서리 동작은 끄고 다른 마우스는 분리하세요. iOS 설정에 따라 이동만으로 탭이나 모서리 동작이 발생할 수 있습니다. Smartuse는 이 설정을 직접 확인할 수 없습니다.
3. Smartuse에서 **실시간 포인터 → 보드 연결**을 누르세요. 이미 연결된 호환 보드가 하나면 해당 보드에 연결합니다. 그 외에는 목록에서 본인이 관리하는 기기만 선택하세요. iOS 페어링 요청과 보드의 이름을 확인합니다.
4. 자동 동작을 껐다고 표시한 뒤 **트랙패드 시작**을 누르세요. 한 손가락으로 밀면 포인터가 움직입니다. 이동 거리가 너무 크면 **포인터 이동 보정** 값을 높이세요. BLE 수치는 보드가 이동 요청에 응답하는 데 걸린 시간입니다.
5. 클릭이 필요하면 시작 전에 **직접 클릭 허용**을 켜세요. 포인터가 정확한 위치에 도착하면 마지막 이동 응답 후 5초 안에 패드를 직접 한 번 탭하세요. 탭 즉시 클릭합니다. 매번 새로 움직여야 합니다.
6. **중지**나 **닫기**로 종료합니다. 패드는 앱이 활성 상태를 잃거나 5분이 지나면 연결을 끊습니다.

## 다른 앱에서 반복해서 이동하기

1. 단축어 앱에서 **텍스트 받아쓰기 → 실시간 포인터 이동** 순서로 단축어를 만들고, 받아쓴 텍스트를 **이동 명령**으로 전달하세요. 짧게 움직이려면 받아쓰기 대신 `왼쪽 24` 같은 명령을 고정해도 됩니다. 지원 기기의 [동작 버튼](https://support.apple.com/ko-kr/guide/iphone/iphe89d61d66/27/ios/27)에 이 단축어를 지정할 수 있습니다.
2. Smartuse에서 **실시간 공유 시작 → 계속**을 누르고 시스템 창에서 **전체 화면 공유**를 선택합니다. 처음 찾을 글자를 미리 입력하거나 말할 수 있습니다. 공유가 시작되면 대상 앱으로 전환하세요.
3. 대상 앱에서 위 단축어를 직접 호출하세요. Smartuse는 최대 5분간 공유를 유지합니다. 공유 중 Smartuse로 돌아와 새 명령을 입력하고 **다음 앱 전환 시 실행**을 눌러도 됩니다. 그다음 전환할 앱을 직접 확인하세요. 앱으로 돌아오는 것만으로 공유가 끝나지는 않습니다.
4. **실시간 포인터 중지** 단축어, 시스템의 공유 표시, 앱의 **중지** 또는 **닫기**로 종료할 수 있습니다. 화면을 잠그거나 보드 연결이 끊기면 중단합니다. 공유 표시가 사라졌는지 확인하세요.

| 입력 | 동작 |
| --- | --- |
| `위`, `아래`, `왼쪽 24`, `오른쪽 80` | OCR을 기다리지 않고 상대 이동. 기본 36, 범위 1~240 마우스 단위 |
| `배터리`, `배터리 찾아줘`, `찾기 배터리` | 고유한 한 줄을 기기에서 찾아 위치를 말하고 보드가 있으면 가리킵니다. |
| `중지`, `멈춰` | 공유 종료 |

Smartuse가 계속 마이크를 켜 두지는 않습니다. 단축어의 받아쓰기는 사용자의 iOS 설정을 따릅니다. 앱의 음성 입력과 위치 안내는 한국어와 영어를 지원하고 글자 인식과 민감 문구 검사는 두 언어를 함께 사용합니다.

## 다른 앱에서 사용자 확인 후 클릭하기

시작 전에 **직접 클릭 허용**을 켜고 **가리킨 위치 한 번 클릭** 동작만 포함한 별도 단축어를 만드세요. 자동화에 연결하지 마세요. 먼저 다른 앱에서 문구를 찾아 정확한 위치에 포인터가 보이는지 확인하세요. 보드의 이동 응답부터 8초 안에 클릭 단축어를 실행하고 시스템 요청을 승인한 뒤 화면 재검사까지 마쳐야 합니다. 위치가 틀리거나 보이지 않으면 취소하세요. 클릭한 뒤에도 공유는 유지됩니다.

각 클릭에는 새로 찾은 문구가 필요합니다. 방향 이동, 새 검색 또는 Smartuse 복귀는 이전 승인을 무효화합니다. 같은 프로세스의 활성 세션에서만 일회성 승인을 사용합니다. 승인 뒤 최대 2초간 새 프레임을 기다리고, 0.35초 이상 정지한 화면에서 같은 위치에 문구가 한 번만 나타나는지 확인합니다. 인식이 불확실하거나 새 화면이 오지 않거나 민감한 표현이 감지되면 클릭하지 않습니다. 보드에는 클릭을 한 번만 전송하며 응답이 불확실해도 재시도하지 않습니다.

**앱은 글자 위치를 검사합니다.** 포인터의 실제 위치, 전면 앱의 신원, 어떤 방식으로 단축어를 호출했는지까지 판별할 수 없습니다. 검사 후 화면이 바뀔 수도 있습니다. 직접 확인하세요. 보드에 전달된 동작은 되돌릴 수 없습니다. 비밀번호, 개인 대화, 계좌, 결제, 의료 정보가 보이는 화면에서는 공유를 중지하세요.

## 빌드와 구현

Xcode 27과 iOS 27 SDK에서 팀과 고유 번들 ID를 설정하세요. 실시간 기능에는 `SMARTUSE_BRIDGE=YES`를 사용합니다. 시뮬레이터나 `NO` 빌드에서는 앱 안의 연습과 스크린샷을 지원합니다.

```sh
xcodebuild -project Smartuse.xcodeproj -scheme Smartuse -configuration Debug \
  -destination 'generic/platform=iOS' \
  DEVELOPMENT_TEAM=YOUR_TEAM_ID SMARTUSE_BUNDLE=your.unique.smartuse \
  SMARTUSE_BRIDGE=YES build
```

[Apple의 화면 공유 선택창](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios)을 사용하고 백그라운드 모드 `screen-capture`, `audio`, `bluetooth-central`을 설정합니다. 가이드는 화면을 저장하거나 서버로 보내지 않습니다. 요청이 있을 때만 [Vision](https://developer.apple.com/documentation/vision/recognizing-text-in-images)으로 글자를 읽습니다.

[공개 BLE 프로토콜](https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/docs/BOARD-PROTOCOL.md)에 맞게 독립 구현했습니다. 보드에 화면이나 문구는 보내지 않습니다. 트랙패드는 보드 응답을 기다리는 동안 손가락 이동을 하나의 벡터로 합칩니다. 150ms가 넘은 미전송 이동은 버립니다. 글자를 찾아 이동할 때는 가까운 위 또는 아래 모서리에서 시작합니다. 기기별 포인터 가속에 따라 오차가 생깁니다. [정책 테스트](../Tests/GuidePolicyTests.swift)는 이동 범위, 오래된 입력, 중복 문구, 민감 문구, 일회성 승인과 시간 제한을 검증합니다.

## Live Pointer

**A compatible ESP32 is required for the real AssistiveTouch mouse.** Select **Try the pointer** for immediate in-app practice without a board. On physical hardware, Smartuse sends Bluetooth commands and the board acts as a mouse. These paths are experimental and have not been verified with an actual iPhone or board.

### Connect and move

1. Use a physical iPhone running iOS 27 or later and a live-enabled build. In Xcode 27, select your signing team, choose a unique bundle ID, and set `SMARTUSE_BRIDGE=YES`. The simulator and builds without this setting support in-app practice and screenshots.
2. Prepare a trusted ESP32 with [compatible HID firmware](https://github.com/notef-neighbor/musedive-iphone/tree/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Firmware/musedive-hid). Flashing can erase existing firmware. Enable AssistiveTouch under Settings → Accessibility → Touch. **Turn off Dwell Control and Hot Corners.** Moving alone can trigger actions if these are enabled. Disconnect other pointing devices.
3. Choose **Live Pointer → Connect board**. If exactly one compatible board is already connected, Smartuse uses it. Otherwise, select a trusted board and check the pairing prompt. Verify its identity before enabling control.
4. Confirm the safety settings and select **Start trackpad**. Slide one finger to move the physical pointer on the Smartuse screen. Increase the calibration value if it overshoots. The BLE readout measures acknowledgement time. The pad combines pending motion behind one packet and drops unsent motion older than 150 ms.
5. **Allow manual clicks** is off by default. If enabled, a direct finger tap within five seconds of an acknowledged movement clicks immediately. Each click needs a new movement. Check the pointer first. The foreground pad does not need screen sharing and disconnects on Stop, when the app loses focus, or after five minutes.

### Use other apps

1. In Shortcuts, pass **Dictate Text** to **Move Live Pointer** as its **Movement command**. You can also assign a fixed command such as `left 24` to a shortcut. Assign a shortcut to the [Action button](https://support.apple.com/guide/shortcuts/run-shortcuts-with-the-action-button-apdfea15680b/ios) if available.
2. Optionally enter a first label. Select **Start live sharing → Continue → Share Entire Screen**. Wait for sharing to start, then switch to the target app. The session lasts up to five minutes.
3. Invoke your shortcut for each command. Try `up`, `down 80`, `left 24`, or `right` to move without OCR. Use 1–240 mouse units, default 36. Say `find Battery` to locate a unique line, hear its position, and point at it. Without a board, spoken guidance still works. English and Korean labels and sensitive terms are checked together.
4. You can also return to Smartuse, type a new command and choose **Run on next app switch**. Returning clears the previous click approval but keeps sharing active. End with **Stop Live Pointer**, a `stop` command, the system sharing indicator, **Stop**, or **Close**. Verify the sharing indicator disappears.

### Confirm an external click

Enable **Allow manual clicks** before sharing. Create a separate shortcut with only **Click Once at the Pointer**. Keep it out of automations. Find a label, visually verify the pointer, invoke the shortcut, and confirm the system prompt. You have eight seconds from the board’s move acknowledgement through the screen recheck. Directional motion and new searches invalidate earlier approvals. A click leaves the live session running but requires a new search before another click.

Smartuse requires a fresh stable frame after approval. It verifies the same unique label in the same place and rejects stale frames, duplicate requests, and recognized sensitive terms. It sends at most one click and never retries automatically. If the response is uncertain, check the screen. Already transmitted commands cannot be undone.

Smartuse cannot verify the actual pointer position, the foreground app’s identity, or how a shortcut was invoked. A screen can change before the click. Practice on harmless screens and stop before passwords, payments, private messages or medical information. Screen frames stay in memory and are never uploaded by the guide. The board receives no screen text. Smartuse does not run a continuous microphone. Dictate Text follows your system settings.
