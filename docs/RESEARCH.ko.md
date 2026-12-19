# Smartuse 설계 조사

2026년 12월 19일 기준으로 [Skydive 대안 여섯 개를 소개한 글](https://x.com/goatlal/status/2132948054240100388), [MuseDive iPhone 출시 글](https://x.com/notf/status/2134140703123083566), [MuseDive Android 출시 글](https://x.com/notf/status/2133752345016291637)에서 출발해 공개 저장소 8개의 핵심 실행 경로를 추적했다. 코드 링크는 검토한 커밋과 줄 번호에 고정했다. 타사 앱의 바이너리를 분석하거나 실행하지 않았고 시연 속도도 직접 측정하지 않았다.

[OpenAI의 Skydive 소개](https://openai.com/index/meet-skydive/)에서 비교 기준으로 삼은 기능은 음성·텍스트 명령, 화면을 보며 하는 조작, 대상 표시, 작업 도중 사용자의 개입이다. 스마트폰에서는 **화면을 읽는 경로와 입력을 보내는 경로를 구분**해야 한다.

## “배터리 눌러 줘”라는 명령을 처리하는 두 가지 방법

### MuseDive for iPhone · [Apache-2.0][1]

1. 사용자가 [전체 화면 공유를 승인하면][2] ScreenCaptureKit이 화면을 가져온다. [Vision 문자 인식][3]은 영어와 일본어를 지정하고 자동 언어 감지를 켠다.
2. [대상 선택 코드][4]는 완전히 일치하는 글자를 먼저 찾고, 없으면 부분 일치를 허용한다. 같은 이름이 여럿이면 지정한 순번을 쓰며 기본값은 첫 번째다. 인식한 영역의 중심을 화면 좌표로 바꾼다.
3. 앱이 [보정한 포인터를 이동하고 클릭을 요청하면][5] [ESP32 펌웨어][6]가 마우스 버튼 입력을 보낸다. 화면 공유와 Bluetooth 입력은 별도로 동작한다.

[App Store 설명](https://apps.apple.com/jp/app/musedive/id6848588987)과 [준비물][7]에는 iOS 27 이상, ESP32, Muse 계정 및 초기 설정용 Mac이 나온다. [AssistiveTouch 설정][8]도 필요하다. [시뮬레이터 구현][9]은 실시간 화면을 반환하지 않는다. [개인정보 안내][10]에 따르면 인식한 글자와 음성, 요청 시 이미지가 Muse로 전송될 수 있다. 음성 통화를 끝낸 뒤에도 조작 세션은 유지될 수 있다.

### MuseDive for Android · [Apache-2.0][11]

1. [접근성 서비스][12]가 창을 위에서부터 읽는다. [요소 필터][13]는 비밀번호 값을 가리고, 중심점이 다른 창에 가려진 요소를 제외한다.
2. [탭 처리기][14]는 해당 요소 또는 상위 요소의 클릭 동작을 먼저 시도한다. 실패하면 화면 좌표에 제스처를 보낸다. 전환 중인 화면에서 이 두 방법이 같은 대상을 가리키는지 주의해야 한다.
3. [화면 위 아바타][15]는 동의·연결·잠금·일시 정지 상태를 반영한다. [명령 처리기][16]는 요청을 순서대로 처리하고, 중지 시 실행 중인 작업과 대기열을 함께 취소한다.

ESP32는 필요 없다. [설치 안내][17]에 따르면 같은 스마트폰에서 Muse와 최초 연결할 때는 Mac과 USB가 필요하다. 화면 내용과 음성이 Muse 서버로 전송될 수 있다. [지원 버전][18]도 기능마다 다르다. 앱은 Android 8부터, 화면 캡처는 11부터, 별도 키보드에 의존하지 않는 입력은 13부터 지원한다고 명시한다.

## 나머지 여섯 프로젝트에서 참고할 점

| 프로젝트 · 라이선스 | 코드에서 확인한 동작 | 모바일 설계에 주는 교훈 |
| --- | --- | --- |
| [Freefall][40] · [MIT][19]<br>macOS, Windows·Linux 미리보기 | [축소한 흑백 화면의 변화량과 경과 시간][20]으로 처리할 프레임을 고른다. 양쪽이 동시에 말할 수 있는 모드에서는 [사용자가 말하기 시작하면][21] 진행 중인 도구 호출을 취소한다. | 화면이 정지했을 때 반복 연산을 줄이고, 중지 지시는 화면 분석이 끝나기 전에도 처리한다. |
| [Opensky][41] · [MIT][22]<br>macOS·Windows·Linux | [사용자 승인 직후][23] 활성 앱을 다시 확인한다. [입력 직전 검사][24]에서는 대상과 주변 화면이 바뀌면 멈춘다. | 승인은 해당 화면의 해당 대상에 한해 한 번만 사용한다. 전환 후 같은 위치에 있는 다른 버튼에는 적용하지 않는다. |
| [Altitude][42] · [Apache-2.0][25]<br>macOS | [응답 전체를 검사한 뒤][26] 동작을 실행한다. [화면을 바꾼 단계에서는 완료 판정을 미루고][27] 진행이 없는 단계가 세 번 이어지면 중단한다. | 탭 요청이 접수된 상태와 목표 화면에 도달한 상태를 따로 표시한다. |
| [localdive][43] · [Apache-2.0][28]<br>macOS·Windows·Linux | [간단한 명령을 먼저 해석하고][29] 필요한 경우만 모델에 분류를 맡긴다. [승인 이후에는 대상을 새로 확인한다][30]. | “아래로 스크롤”처럼 뜻이 분명한 명령은 기기에서 처리한다. 모호한 요청은 먼저 되묻는다. |
| [Opendive][44] · [MIT][31]<br>Linux, macOS·Windows 실험판, Android | [데스크톱의 네 가지 모드][32]와 별도로 [Android 모듈][33]은 Gemini Live와 OpenAI Realtime을 지원한다. Android는 [화면 변화와 발화 여부][34]에 따라 전송 주기를 조절하고 새 발화에 반응해 입력을 중단한다. | 전송하는 화면 수와 전송 내용의 민감도는 별도로 점검한다. 화면을 적게 보내도 내용은 그대로 노출될 수 있다. |
| [OpenSkydive][45] · [MIT][35]<br>macOS | [안내 모드][36]에서는 입력 명령을 표시용 동작으로 바꾼다. [연습용 메모장][37]은 실제 데스크톱과 분리된 상태를 쓴다. | 안내와 실행의 차이를 코드에서 강제하고, 권한 요청 전에 안전하게 연습할 공간을 둔다. |

## 영상에서 확인할 수 있는 범위

- [iPhone 출시 영상](https://x.com/notf/status/2134140703123083566)의 15초 부근 채팅 장면에는 모의 화면 표시가 있다. [성능 기록](https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/docs/PERFORMANCE.md#L5-L35)에서 음성 요청 준비에 걸린 시간과 화면 탐색부터 실제 클릭까지 걸린 시간은 별도 측정 항목이다. 이 수치를 Smartuse의 응답 속도로 사용할 수 없다.
- 두 출시 글이 인용한 [실제 연결 방식 소개 영상](https://x.com/notf/status/2133346607924179141)의 40초 부근에는 iPhone과 ESP32가 Bluetooth로 연결되며 마우스와 키보드 신호를 보드가 전달하는 과정이 나온다. [보드 통신 규격](https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/docs/BOARD-PROTOCOL.md#L12-L35)에는 이동과 클릭이 별개 명령으로 정의되어 있다.
- [Android 출시 글](https://x.com/notf/status/2133752345016291637)의 이미지는 화면 위 캐릭터의 모습이다. 실제로 다른 앱이 클릭을 받았는지 확인하려면 대상 앱의 결과를 검사해야 한다.
- [Apple 개발자 기술지원 답변](https://developer.apple.com/forums/thread/858265)에 따르면 iOS 앱은 HID over GATT 서비스를 게시할 수 없다. 외부 보드가 없는 iPhone에서 시스템 포인터로 움직이고 클릭하는 한 가지 방법은 [머리 추적](https://support.apple.com/ko-kr/guide/iphone/iph9c3dc17cf/27/ios/27)이다.

## Smartuse 실기기 검증 제안

다음은 실기기에서 확인할 시나리오와 기대하는 동작이다. 실제 측정 결과는 포함하지 않았다.

| 상황 | 확인할 결과 |
| --- | --- |
| “저장” 버튼이 두 개이거나 한국어와 영어가 섞인 화면 | 후보를 구분할 단서가 없으면 선택을 요청한다. 첫 번째 항목을 임의로 누르지 않는다. |
| 미리보기 후 앱 전환, 화면 회전, 알림 팝업 | 이전 화면에 대한 실행 요청을 폐기한다. |
| 음성 인식 대기 중 중지, 이어서 늦은 응답 도착 | 늦은 응답을 무시한다. 새로 시작한 세션에도 이월하지 않는다. |
| 비밀번호 필드, 잠금 화면, 권한 요청 창 | 민감한 입력의 수집·전송과 자동 승인을 차단한다. |
| 네트워크가 끊기거나 탭 결과를 확인할 수 없는 상황 | 성공을 단정하거나 입력을 반복하지 않는다. 사용자가 직접 확인하게 한다. |

## 배포 시 참고 사항

[Google Play 접근성 API 정책](https://support.google.com/googleplay/android-developer/answer/10964491?hl=ko)은 일반 도우미의 자율적인 계획·실행을 제한하고, 사용자가 정의한 고정 규칙에 따른 자동화와 구분한다. GitHub에 소스를 공개한 뒤 Google Play에도 배포하려면 별도의 정책 검토가 필요하다.

표와 제목에 적은 라이선스는 각 저장소 최상위 파일 기준이다. 하위 모듈이나 리소스를 재사용할 때는 별도 고지도 확인해야 한다. 예를 들어 MuseDive의 [iPhone 고지][38]와 [Android 고지][39]는 각각 다른 원본 구성요소를 명시한다.

[1]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/LICENSE#L1-L4
[2]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Sources/Device/ScreenFeed.swift#L36-L79
[3]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Sources/Device/ScreenFeed.swift#L748-L766
[4]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Sources/App/PhoneController+Tap.swift#L13-L51
[5]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Sources/App/PhoneController+Tap.swift#L58-L86
[6]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Firmware/musedive-hid/components/advp_core/advp_cmd.c#L188-L215
[7]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/README.md#L30-L39
[8]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/README.md#L63-L63
[9]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/Sources/App/SimulatorScreenFeed.swift#L1-L19
[10]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/PRIVACY.md#L5-L13
[11]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/LICENSE#L1-L4
[12]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/app/src/main/kotlin/gg/neighbor/musedive/a11y/ScreenTreeReader.kt#L21-L46
[13]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/app/src/main/kotlin/gg/neighbor/musedive/a11y/ScreenTreeReader.kt#L61-L93
[14]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/app/src/main/kotlin/gg/neighbor/musedive/a11y/GestureDriver.kt#L22-L48
[15]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/app/src/main/kotlin/gg/neighbor/musedive/a11y/MuseCompanion.kt#L29-L59
[16]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/core/src/main/kotlin/gg/neighbor/musedive/core/command/PhoneDispatcher.kt#L51-L94
[17]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/README.md#L9-L13
[18]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/README.md#L33-L34
[19]: https://github.com/walidboulanouar/freefall/blob/67d375713405aab12cea4bc5eadab121d822af71/LICENSE#L1-L4
[20]: https://github.com/walidboulanouar/freefall/blob/67d375713405aab12cea4bc5eadab121d822af71/src/freefall/capture/gate.py#L36-L67
[21]: https://github.com/walidboulanouar/freefall/blob/67d375713405aab12cea4bc5eadab121d822af71/src/freefall/live/agent.py#L504-L545
[22]: https://github.com/saadkamal/opensky/blob/4c1b65e199a25457c8016cfb10d27100ceb5aba6/LICENSE#L1-L4
[23]: https://github.com/saadkamal/opensky/blob/4c1b65e199a25457c8016cfb10d27100ceb5aba6/app/controls/guard.js#L406-L431
[24]: https://github.com/saadkamal/opensky/blob/4c1b65e199a25457c8016cfb10d27100ceb5aba6/app/controls/guard.js#L514-L531
[25]: https://github.com/carbongotfound/altitude/blob/2bc7d2fad6f7316f2bdc336d62c91a6e3daef21b/LICENSE#L1-L4
[26]: https://github.com/carbongotfound/altitude/blob/2bc7d2fad6f7316f2bdc336d62c91a6e3daef21b/Sources/AltitudeCore/Agent.swift#L268-L298
[27]: https://github.com/carbongotfound/altitude/blob/2bc7d2fad6f7316f2bdc336d62c91a6e3daef21b/Sources/AltitudeCore/Agent.swift#L302-L318
[28]: https://github.com/EschatiaLabs/localdive/blob/42b0031e1748b231ecd0404be941b3d2362b2dfa/LICENSE#L1-L4
[29]: https://github.com/EschatiaLabs/localdive/blob/42b0031e1748b231ecd0404be941b3d2362b2dfa/src/localdive/agent/route.py#L7-L29
[30]: https://github.com/EschatiaLabs/localdive/blob/42b0031e1748b231ecd0404be941b3d2362b2dfa/src/localdive/agent/executor.py#L271-L297
[31]: https://github.com/BOT-HARI-01/opendive/blob/aa4e38590e474a5f6d4f527cb26d705d4e9f529b/LICENSE#L1-L4
[32]: https://github.com/BOT-HARI-01/opendive/blob/aa4e38590e474a5f6d4f527cb26d705d4e9f529b/src/core/controlMode.ts#L82-L117
[33]: https://github.com/BOT-HARI-01/opendive/blob/aa4e38590e474a5f6d4f527cb26d705d4e9f529b/mobile/README.md#L1-L14
[34]: https://github.com/BOT-HARI-01/opendive/blob/aa4e38590e474a5f6d4f527cb26d705d4e9f529b/mobile/androidApp/src/main/kotlin/inc/fun/opendive/LiveSession.kt#L128-L192
[35]: https://github.com/nafisfaysal/OpenSkydive/blob/cbc92f4fd0fa374b2f54f3bee4c431bd94816120/LICENSE#L1-L4
[36]: https://github.com/nafisfaysal/OpenSkydive/blob/cbc92f4fd0fa374b2f54f3bee4c431bd94816120/Sources/OpenSkydive/Safety.swift#L61-L81
[37]: https://github.com/nafisfaysal/OpenSkydive/blob/cbc92f4fd0fa374b2f54f3bee4c431bd94816120/Sources/OpenSkydive/Practice.swift#L3-L23
[38]: https://github.com/notef-neighbor/musedive-iphone/blob/4a17b75b01df24ec6d26a24dd0692dae7cb1669f/NOTICE#L1-L16
[39]: https://github.com/notef-neighbor/musedive-android/blob/a70be9f77a2882d65197cf0b5537d06f2075cc16/NOTICE#L1-L10
[40]: https://github.com/walidboulanouar/freefall/blob/67d375713405aab12cea4bc5eadab121d822af71/README.md#L23-L27
[41]: https://github.com/saadkamal/opensky/blob/4c1b65e199a25457c8016cfb10d27100ceb5aba6/README.md#L5-L9
[42]: https://github.com/carbongotfound/altitude/blob/2bc7d2fad6f7316f2bdc336d62c91a6e3daef21b/README.md#L7-L10
[43]: https://github.com/EschatiaLabs/localdive/blob/42b0031e1748b231ecd0404be941b3d2362b2dfa/README.md#L11-L13
[44]: https://github.com/BOT-HARI-01/opendive/blob/aa4e38590e474a5f6d4f527cb26d705d4e9f529b/README.md#L8-L10
[45]: https://github.com/nafisfaysal/OpenSkydive/blob/cbc92f4fd0fa374b2f54f3bee4c431bd94816120/README.md#L8-L11
