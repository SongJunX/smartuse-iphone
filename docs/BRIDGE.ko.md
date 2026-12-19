# 화면 가이드

[English setup and safety guide](#screen-guide)

**다른 앱에서 글자가 어디 있는지 한 번 안내합니다.** 예를 들어 날씨 화면에서 ‘습도’를 찾으면 “화면 왼쪽 아래, 위에서 75퍼센트 지점에 있어요”처럼 위치만 읽어 줍니다. 화면을 연 채로 직접 확인하고 원하는 항목을 누르세요.

| 사용 환경 | 가능한 일 |
| --- | --- |
| 기본 빌드, 시뮬레이터, iOS 17 이상 | 직접 고른 스크린샷이나 예시 화면에서 글자 찾기 |
| 실시간 빌드, iOS 27 이상 실제 iPhone | 세로 화면을 공유하고 찾을 글자의 위치를 음성으로 듣기 |
| 실시간 빌드와 페어링한 호환 ESP32 | 위치를 듣고 AssistiveTouch 포인터로 대략적인 지점 확인하기 |
| 위 환경에서 클릭을 별도 허용하고 단축어 연결 | 사용자가 포인터를 확인한 뒤 단축어로 한 번 클릭 요청하기 |

실시간 기능은 실험 단계입니다. **실제 iPhone의 백그라운드 공유, 음성 출력, 보드 이동과 단축어 클릭은 검증하지 않았습니다.** 외부 앱에서 자동 탭, 키 입력, 스크롤, 원격 제어를 하지 않습니다. 앱 안의 웹 작업과는 별개로 동작합니다.

## 먼저 보드 없이 써 보기

1. iOS 27 이상의 iPhone에서 민감한 정보가 없는 화면을 미리 열어 두세요. 화면 가운데에 큰 글자로 ‘연습 화면’ 한 줄만 있는 문서가 좋습니다. 키보드는 닫아 주세요.
2. 실시간 빌드에서 **화면 가이드**를 열고 **찾을 글자**에 `연습 화면`을 입력하세요. 마이크를 눌러 글자만 말해도 됩니다. 음성 입력은 앱 언어에 맞는 기기 내 음성 인식이 필요합니다. 지원하지 않는 기기에서는 글자를 입력하세요.
3. **한 번 안내받기 → 계속**을 누른 뒤 iOS 시스템 창에서 **전체 화면 공유**를 선택합니다. 공유 준비가 끝났다는 안내를 기다립니다.
4. 20초 안에 앞서 열어 둔 앱으로 전환하고 움직이지 마세요. Smartuse가 백그라운드로 들어간 뒤 최대 12초 동안 찾습니다. 위치를 안내하거나 중단하면 공유가 끝납니다.
5. 곧바로 멈추려면 시스템의 화면 공유 표시에서 공유를 종료하거나 Smartuse로 돌아오세요. 공유 전에는 **안내 중단**이나 **닫기**를 사용하세요. 이미 보드에 전달된 이동과 클릭은 되돌릴 수 없습니다.

기본 빌드에서는 **화면 가이드 → 스크린샷 열기**를 누르세요. 실시간 공유가 필요 없습니다.

## 실시간 기능을 포함해 빌드하기

Xcode 27 이상과 iOS 27 SDK, 실제 기기용 서명이 필요합니다. Apple의 [iOS 화면 캡처 예제](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios)와 [ScreenCaptureKit 문서](https://developer.apple.com/documentation/screencapturekit)를 참고하세요.

Xcode에서 Smartuse 앱 타깃의 Signing & Capabilities에 본인의 팀과 고유한 번들 ID를 설정합니다. Build Settings의 사용자 정의 설정 `SMARTUSE_BRIDGE`를 `YES`로 바꾸고 실제 기기에서 실행하세요. 명령행으로 빌드할 때는 저장소 루트에서 다음과 같이 실행합니다. 팀과 번들 ID는 본인의 값으로 바꾸세요.

```sh
xcodebuild -project Smartuse.xcodeproj -scheme Smartuse -configuration Debug \
  -destination 'generic/platform=iOS' \
  DEVELOPMENT_TEAM=YOUR_TEAM_ID SMARTUSE_BUNDLE=your.unique.smartuse \
  SMARTUSE_BRIDGE=YES build
```

이 설정은 화면 캡처 및 Bluetooth 사용 설명, 백그라운드 모드(`screen-capture`, `audio`, `bluetooth-central`)와 실시간 Swift 코드를 활성화합니다. Smartuse는 `SCContentSharingPicker`로 시스템 창을 열어 매번 사용자의 승인을 받습니다. 실시간 공유를 사용할 수 없는 환경에서는 `SMARTUSE_BRIDGE=NO` 빌드의 스크린샷 기능을 이용하세요.

## 선택 사항인 ESP32 포인터

신뢰할 수 있는 보드에 설치된 [MuseDive HID 호환 펌웨어](https://github.com/notef-neighbor/musedive-iphone/tree/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Firmware/musedive-hid)가 필요합니다. 해당 펌웨어는 이 저장소에 포함하지 않습니다. 펌웨어 교체 시 보드의 기존 프로그램이 지워질 수 있습니다. 보드는 마우스와 키보드로 동작할 수 있으므로 본인이 관리하는 장치만 페어링하세요.

1. iPhone 설정에서 보드를 Bluetooth로 페어링하고 AssistiveTouch를 켭니다. **자동 클릭과 모서리 동작은 반드시 끄세요.** iOS의 자동 동작이 켜져 있으면 포인터 이동만으로 탭이나 다른 동작이 발생할 수 있습니다. Smartuse는 이 설정을 직접 확인할 수 없습니다.
2. **ESP32 포인터로 가리키기 → 연결된 보드 확인**을 선택하세요. 앱은 이미 연결된 호환 보드가 한 대일 때만 진행합니다. 표시된 보드 이름과 식별자 일부를 확인하고 자동 동작을 껐다고 표시합니다.
3. 위의 연습 문서에서 먼저 시험하세요. **포인터 이동 보정**의 기본값은 한 단위당 0.78pt입니다. 지나치게 멀리 움직이면 값을 높이세요. 기기, 포인터 속도, 디스플레이 확대 설정에 따라 오차가 크므로 직접 위치를 확인하세요.

통신은 [공개된 보드 프로토콜](https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/docs/BOARD-PROTOCOL.md)을 기준으로 독립 구현했습니다. 연결 시 `hid` 상태가 `ok`인지 확인하고, 포인터 이동에는 `reset`, `home`, `move DX DY 9`를 순서대로 전송합니다. 여기서 `home`은 포인터를 왼쪽 위로 옮깁니다. 각 명령의 번호가 일치하는 성공 응답을 최대 2초간 기다립니다. 실패하거나 응답이 없으면 재시도 없이 중단합니다. 보드가 성공을 알려도 실제 포인터 위치까지 확인한 것은 아닙니다.

## 동작 버튼으로 한 번 클릭하기

**기본값은 꺼짐입니다.** 포인터가 가리킨 위치를 직접 볼 수 있고, 잘못 눌러도 문제가 없는 연습 화면에서만 시험하세요. 자동 클릭, 모서리 동작, 다른 마우스는 꺼 주세요.

1. 실시간 빌드를 설치한 뒤 단축어 앱에서 새 단축어를 만듭니다. Smartuse의 **가리킨 위치 한 번 클릭** 동작 하나만 추가하고 저장합니다. 단축어 앱의 언어에 따라 동작 이름은 **Click Once at the Pointer**로 표시될 수 있습니다. 자동화에는 연결하지 마세요.
2. 지원 기기의 **설정 → 동작 버튼 → 단축어**에서 방금 만든 단축어를 선택하세요. [Apple 동작 버튼 안내](https://support.apple.com/ko-kr/guide/iphone/iphe89d61d66/27/ios/27)를 참고하세요.
3. Smartuse에서 보드를 연결한 후 **단축어로 한 번 클릭 허용**을 켜고 공유를 시작합니다. 이 설정은 매번 다시 켜야 합니다.
4. 포인터가 멈추면 원하는 위치에 정확히 올라갔는지 눈으로 확인합니다. 위치가 맞으면 동작 버튼을 길게 누르고 [시스템 확인 창](https://developer.apple.com/documentation/appintents/appintent/requestconfirmation(conditions:actionname:dialog:))에서 승인하세요. 위치가 틀리거나 포인터가 보이지 않거나 화면이 바뀌면 취소하세요.
5. 포인터 이동 응답부터 **8초 안에** 단축어 실행, 확인, 화면 재검사까지 마쳐야 합니다. 아무것도 누르지 않으면 클릭 없이 공유가 끝납니다. 보드 응답이 불확실하다면 다시 실행하기 전에 결과를 눈으로 확인하세요.

단축어는 [백그라운드 실행](https://developer.apple.com/documentation/appintents/intentmodes/background)으로 설정되어 있습니다. 잠금 해제된 기기의 같은 Smartuse 프로세스에 대기 중인 요청이 있어야 합니다. 세션 정보와 일회용 승인 상태는 메모리에만 있습니다. 앱이 종료되거나, 다른 프로세스에서 호출되거나, Smartuse가 앞으로 나오거나, 공유가 끊기거나, 두 번째 요청이 들어오면 해당 요청을 거부합니다. Shortcuts에서 실행한 방식이 실제 동작 버튼인지 앱이 구별할 수는 없습니다. 시스템 확인과 현재 세션 검사를 함께 사용합니다.

승인 뒤 최대 2초간 새 프레임을 기다립니다. 0.35초 이상 정지한 화면에서 처음과 같은 문구가 같은 위치에 한 번만 보이고 민감한 문구가 감지되지 않아야 합니다. 화면이 다시 움직이거나 프레임이 1.5초보다 오래됐으면 중단합니다. 모든 검사가 끝나면 보드에 `click`을 한 번만 보냅니다. iOS가 확인 창 이후 새 프레임을 제공하지 않거나 포인터가 글자를 가려도 중단될 수 있습니다.

이 검사는 글자의 위치를 비교합니다. 실제 포인터 위치나 앱의 신원까지 검증할 수 없고 검사와 클릭 사이에 화면이 바뀔 수 있습니다. 보드의 성공 응답도 원하는 항목을 눌렀다는 보장은 아닙니다.

## 데이터 처리와 한계

- 공유가 시작되면 화면 전체가 앱에 전달됩니다. 다른 앱으로 전환한 뒤 최신 화면을 메모리에서 [Vision](https://developer.apple.com/documentation/vision/recognizing-text-in-images)으로 읽습니다. 실시간 안내는 화면, 인식한 글자, 음성을 파일로 저장하거나 AI 서버로 보내지 않습니다. 보드에는 화면이나 찾을 문구가 전달되지 않습니다.
- 한국어와 영어를 지원합니다. 앱 언어에 맞춰 안내 문구, 음성 입력과 위치 안내가 바뀝니다. 화면 인식은 앱 언어를 우선하되 두 언어를 모두 검사합니다. 민감한 문구도 두 언어로 차단합니다. 문구 전체가 한 줄에 한 번만 나타나고 인식 신뢰도가 충분해야 안내합니다. 글자가 잘렸거나, 같은 글자가 여러 번 나오거나, 화면이 계속 움직이면 실패할 수 있습니다.
- 민감한 문구와 시스템 영역을 일부 차단합니다. OCR과 키워드 검사는 중요한 정보를 놓칠 수 있으며 어떤 앱이 앞에 있는지도 판별하지 못합니다. 로그인, 인증, 결제, 금융, 의료, 개인 대화 화면에서는 공유하지 마세요. 알림 미리보기도 주의하세요.
- 취소, 화면 잠금, 권한 철회, 안내 또는 수동 클릭 완료, 시간 초과 시 공유를 종료하도록 설계했습니다. 기기에서 테스트할 때는 상태 표시줄의 공유 표시가 사라졌는지 확인하세요. 운영체제가 앱 실행을 일시 중지하면 시간 제한이 지연될 수 있습니다.
- [단위 테스트](../Tests/GuidePolicyTests.swift)는 중복·모호한 문구, 민감한 화면, 화면 경계, 좌표 변환, 일회성 승인, 제한 시간 및 재검사 실패를 다룹니다. 실제 기기에서는 공유 거절, 앱 복귀, 회전, 보드 분리, 응답 지연까지 확인해야 합니다.

## Screen Guide

Screen Guide finds one visible label in another app and speaks its position. For example, searching for **Humidity** might produce “Lower left, 75 percent from the top.” Screen Guide speaks English or Korean according to the app language. Text recognition checks both languages and gives the app language priority.

**Live guidance is experimental.** Background capture, speech, pointer movement, and shortcut clicks have not been verified on a physical device. Try it on a harmless practice screen first. Keep passwords, private messages, financial information, and sensitive notification previews off the screen. The app cannot verify which app is in front or detect every sensitive label.

### Start without a board

For an iPhone running iOS 17 or later, the screenshot workflow works without live sharing. Open **Screen Guide → Open screenshot** when live guidance is unavailable.

For live guidance, use a physical iPhone running iOS 27 or later. In Xcode 27 or later, select your signing team and a unique bundle ID, set `SMARTUSE_BRIDGE=YES` on the Smartuse app target, and run it on your device. The build enables the `screen-capture`, `audio`, and `bluetooth-central` background modes. The [system sharing picker](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios) requests permission for each session.

1. Open a page with a single large label such as **Practice screen**. Hide the keyboard.
2. In **Screen Guide**, type the label or use the microphone. Speech input requires on-device recognition in the app language.
3. Choose **Find once → Continue** and then **Share Entire Screen** in the system prompt. Wait until Smartuse says to switch apps.
4. Switch to the practice page within 20 seconds and keep it still. Smartuse searches for up to 12 seconds. It requires one clear, complete line matching the label.
5. Return to Smartuse or use the system sharing indicator to stop. Check that the indicator turns off. The app processes frames in memory without saving or uploading them. Voice guidance reads the location only.

### Optional ESP32 pointer

Use a trusted board running [compatible HID firmware](https://github.com/notef-neighbor/musedive-iphone/tree/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Firmware/musedive-hid). Flashing a board can erase its existing firmware. The board can act as a keyboard and mouse, so pair only hardware you control.

1. Pair one compatible board in Bluetooth settings and enable AssistiveTouch. **Turn off Dwell Control and Hot Corners.** Those iOS settings can activate an item just by moving the pointer. Smartuse cannot check them for you.
2. Select **Point with an ESP32 → Check connected board** and verify the board identity. Confirm that you disabled Dwell Control and Hot Corners.
3. Test the pointer movement before enabling clicks. Under **Calibrate pointer movement**, increase the value from the default of 0.78 points per unit if the pointer overshoots. Disconnect other pointing devices during testing.

### Optional single click

Clicking is off by default. The [board protocol](https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/docs/BOARD-PROTOCOL.md) receives movement commands and, after explicit confirmation, one click. It receives no screen images or search terms.

1. In Shortcuts, create a shortcut containing only the **Click Once at the Pointer** action. Assign it to the [Action button](https://support.apple.com/guide/shortcuts/run-shortcuts-with-the-action-button-apdfea15680b/ios) on a supported iPhone. The action may appear as **가리킨 위치 한 번 클릭** if Shortcuts uses Korean. Avoid automations.
2. Connect your board and turn on **Allow one click via Shortcuts** for this session before sharing.
3. **Visually check the pointer.** If it is on the correct item, press and hold the Action button and confirm the system prompt. If the pointer disappears, the screen changes, or you are unsure, cancel.
4. You have eight seconds from the board’s movement acknowledgement to invoke the shortcut, confirm, and complete the screen check. If the time runs out before authorization, no click is sent. A command already sent to the board cannot be undone. Check the screen before trying again if the result is uncertain.

The shortcut uses a one-time ticket held in memory by the active background process. A new process, a duplicate request, or a stopped session cannot reuse it. The app cannot tell whether the Action button triggered the shortcut. It asks for system confirmation and waits up to two seconds for a fresh frame. The screen must be stable for at least 0.35 seconds. The same label must be unique and remain in the same place. The check rejects stale frames and sensitive terms.

This verifies the **label’s location**. The app cannot verify the actual pointer position or guarantee the screen will stay unchanged before the click. A successful board response does not establish that the intended item was activated.
