# Smartuse for iPhone

한국어 · [English](README.en.md) · [Smartuse for Android](https://github.com/SongJunX/smartuse-android)

**“강릉 찾아줘.”** 웹페이지에서 강릉 버튼에 테두리가 생깁니다. **“강릉 눌러줘.”** 대상을 확인하고 한 번 실행하면 산책 코스가 열립니다.

한국어와 영어 음성 또는 텍스트로 화면에서 항목을 찾고 한 단계씩 조작하는 iPhone 앱입니다. 기본 기능은 계정, API 키, 별도 장비 없이 시작할 수 있습니다. iOS 17 이상에서 실행됩니다.

<p align="center">
  <img src="docs/home.png" width="32%" alt="마이크와 명령창이 있는 Smartuse 홈">
  <img src="docs/find.png" width="32%" alt="웹 작업실에서 강릉 버튼을 표시한 화면">
  <img src="docs/scan.png" width="32%" alt="스크린샷에서 배터리 위치를 찾은 화면">
</p>

[공개 프로젝트 8개 비교](docs/RESEARCH.ko.md) · [실시간 화면 가이드](docs/BRIDGE.ko.md) · [데이터 처리와 한계](SECURITY.md) · [AI 서버](server/README.md) · [검증 기록](docs/TESTING.md)

## 언어 선택

홈 오른쪽 위의 [**설정 → 앱 언어**](docs/language.png)에서 **자동**, **한국어**, **English**를 선택할 수 있습니다. 선택은 앱을 닫아도 유지됩니다. 화면 문구, 연습 페이지, 음성 인식과 위치 안내에 함께 적용됩니다. 시스템 권한 창과 단축어 목록은 iPhone 언어 설정을 따릅니다.

텍스트 명령은 두 언어를 모두 인식합니다. 영어 연습 페이지에서는 **Find Gangneung → Tap Gangneung → Run once**를 눌러 보세요. 외부 웹페이지에서는 화면에 적힌 이름을 그대로 사용하세요.

## 먼저 써 보기

1. **웹 작업실**을 엽니다. 내장된 주말 여행 페이지는 네트워크 없이 동작합니다.
2. **강릉 찾아줘**를 누르거나 말해 보세요. 버튼이 강조됩니다. 이어서 **강릉 눌러줘 → 한 번 실행**을 선택하세요. [확인 화면](docs/confirm.png)과 [결과](docs/trip.png)를 비교해 보세요.
3. **목록 눌러줘**로 돌아온 뒤 **제주 입력해 줘**를 실행해 보세요. 여행지 검색란에 제주가 입력됩니다.
4. 다른 사이트를 쓰려면 위쪽 연습 페이지 표시를 누르고 HTTPS 주소를 입력하세요. 화면에 보이는 버튼 이름으로 요청할 수 있습니다.
5. 홈의 **화면에서 찾기 → 예시 화면으로 연습**에서 ‘배터리’의 위치를 확인하세요. 선택한 글자를 누르면 확대됩니다. 스피커 버튼은 위치를 읽어 줍니다.

시뮬레이터와 음성 인식을 지원하지 않는 기기에서는 입력창이나 예시 버튼을 사용하세요. 마이크를 누르면 한 번 듣고 종료합니다.

## 어디까지 할 수 있나요?

| 환경 | 기능 |
| --- | --- |
| iOS 17 이상 | 앱 안의 웹페이지에서 찾기, 탭, 검색·텍스트 입력, 스크롤, 뒤로 가기. 선택한 사진에서 한국어·영어 글자와 위치 찾기. 지도 검색과 단축어 실행 요청. |
| iOS 26 이상, 선택한 언어의 Apple Intelligence 모델이 준비된 기기 | 웹 작업실에서 [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels)를 이용해 다음 동작 한 개를 기기에서 제안합니다. |
| 직접 운영하는 선택형 서버 | 검토한 웹 항목 이름과 요청을 전송해 다음 동작을 제안받습니다. OpenAI API 키는 서버에만 둡니다. |
| iOS 27 이상 실기기와 `SMARTUSE_BRIDGE=YES` 빌드 | [화면 가이드](docs/BRIDGE.ko.md)에서 전체 화면 공유 동의 후 다른 앱의 글자 위치를 한 번 읽어 줍니다. 실험 기능입니다. |
| 실시간 가이드와 호환 ESP32, AssistiveTouch | 외부 포인터로 위치를 가리킵니다. 별도로 허용하고 단축어에서 확인한 경우에만 같은 위치를 다시 검사해 한 번 클릭을 요청합니다. |

**기본 빌드는 다른 앱에 임의로 터치나 키 입력을 보내지 않습니다.** 실시간 가이드에서 포인터의 실제 위치나 앞에 열린 앱의 신원까지 확인할 수는 없습니다. 보드와 실기기로 검증하기 전에는 민감한 화면에 사용하지 마세요.

## 빌드

Xcode에서 `Smartuse.xcodeproj`를 열고 **Smartuse** 스킴과 iPhone 시뮬레이터를 고른 뒤 실행하세요. 외부 Swift 패키지는 없습니다. 빌드와 시뮬레이터 테스트에는 Xcode 27.2를 사용했습니다. 실기기 설치에는 Signing & Capabilities에서 본인의 개발 팀과 고유한 번들 ID를 지정하세요. 기본 번들 ID는 예시입니다.

```sh
xcodebuild -project Smartuse.xcodeproj -scheme Smartuse \
  -destination 'generic/platform=iOS Simulator' build
Scripts/test.sh
node --test server/server.test.mjs
```

`Scripts/test.sh`는 설치된 iPhone 시뮬레이터를 하나 선택합니다. 특정 시뮬레이터에서 실행하려면 환경 변수 `SIMULATOR_ID`를 설정하세요. Xcode 프로젝트가 포함되어 있으므로 XcodeGen은 필요하지 않습니다. 파일 구성을 바꿀 때 `project.yml`을 수정하고 XcodeGen 2.49.1로 `xcodegen generate`를 실행하면 다시 생성할 수 있습니다.

## 명령 예시

| 위치 | 예시 | 동작 |
| --- | --- | --- |
| 홈 | `지도에서 서울숲 찾아줘` | 확인 후 Apple 지도에 검색어 전달 |
| 홈 | `단축어 출근 준비 실행` | 기기에 저장한 같은 이름의 단축어를 확인 후 실행 |
| 홈 | `스크린샷에서 배터리 찾아줘` | 선택한 이미지의 일치 항목을 표시 |
| 홈 | `웹에서 한강 자전거길 검색해 줘` | 웹 작업실에서 Google 검색 |
| 웹 작업실 | `강릉 찾아줘`, `강릉 눌러줘` | 이름으로 위치 표시, 정확한 이름의 버튼은 확인 후 누르기 |
| 웹 작업실 | `제주 입력해 줘` | 보이는 일반 입력란이 한 개일 때 기존 값을 교체 |
| 웹 작업실 | `아래로`, `위로`, `뒤로` | 한 단계 이동 |

웹 작업실의 **기기** 메뉴에서 기본 명령, Apple Intelligence 또는 연결한 AI 서버를 고릅니다. 지원하지 않는 기기에서는 기기 내 AI가 비활성화됩니다. 외부 서버는 홈 설정에서 주소와 세션 토큰을 먼저 입력하세요. AI 작업은 사용자가 요청할 때마다 한 단계씩 제안합니다. 이미 실행된 동작은 중지해도 되돌릴 수 없습니다.

## 구현

- [명령 해석](Smartuse/Core/Commands.swift)과 [웹 실행](Smartuse/Web/Browser.swift)을 분리했습니다. [WebKit 스크립트](Smartuse/Web/Controls.js)는 별도 실행 환경에서 보이는 요소에 짧은 번호를 부여합니다. 모델이 JavaScript나 임의의 좌표를 실행할 수 없습니다.
- 승인 직전 표시한 화면과 실행 시점의 요소를 비교합니다. 본문이 캔버스나 iframe에 있거나 페이지가 계속 움직이면 인식이 제한됩니다.
- 기기 내 AI와 [선택형 서버](server/README.md)는 모두 다음 동작만 제안합니다. 브라우저가 실행 여부를 결정합니다. 서버에 스크린샷이나 마이크 음성을 보내지 않습니다.

[OpenAI Skydive](https://openai.com/index/meet-skydive/)와 공개 프로젝트의 설계에서 영감을 받아 독립적으로 만들었습니다. OpenAI, Apple, Meta의 공식 제품이 아닙니다. [MIT 라이선스](LICENSE)로 공개할 수 있는 소스이며, 호환 보드의 펌웨어는 포함하지 않습니다.
