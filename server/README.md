# Smartuse 선택형 AI 서버

로컬 명령과 연습 화면에는 서버가 필요 없습니다. 이 서버는 영어·한국어 자유 문장과 사용자가 검토한 화면 항목을 [OpenAI Responses API](https://developers.openai.com/api/docs/guides/structured-outputs/)에 보내 **다음 동작 한 개**를 제안받습니다. 기기를 직접 조작하는 권한은 없습니다. 본인만 사용하는 개발 환경을 전제로 합니다.

## 시작하기

Node.js 22 이상에서 저장소 루트 기준으로 실행합니다. 별도 npm 패키지는 필요 없습니다.

```sh
node --test server/server.test.mjs
export SMARTUSE_TOKEN="$(openssl rand -hex 24)"
# 아래 명령은 bash에서 입력을 화면에 남기지 않습니다.
read -rs -p 'OpenAI API key > ' OPENAI_API_KEY
export OPENAI_API_KEY
printf '\nSmartuse session token  %s\n' "$SMARTUSE_TOKEN"
node server/server.mjs
```

zsh라면 `read -rs -p ...` 대신 `read -rs 'OPENAI_API_KEY?OpenAI API key > '`를 사용합니다. 연결 후 터미널의 토큰 표시를 지우세요. 공개 화면, 녹화, 이슈, 로그에 토큰을 남기지 마세요. 앱에는 **Smartuse 세션 토큰만** 입력합니다. OpenAI 키를 입력하면 안 됩니다.

- 기본 바인딩은 `127.0.0.1:8787`입니다. 앱에는 경로를 제외한 기본 주소를 넣습니다. 포트는 `PORT`, 모델은 `OPENAI_MODEL`로 설정합니다. 기본값은 `gpt-5.4-mini`입니다. Structured Outputs와 Responses API가 지원되는 모델을 사용하세요.
- iPhone 시뮬레이터에서는 `http://127.0.0.1:8787`을 사용합니다. Android에서는 개발용 기기에서 `adb reverse tcp:8787 tcp:8787` 후 같은 주소를 사용하고, 종료 후 `adb reverse --remove tcp:8787`로 정리합니다.
- 실기기에서 다른 컴퓨터에 접속할 때는 신뢰할 수 있는 HTTPS 프록시와 유효한 인증서를 사용하세요. 프록시의 요청 본문과 Authorization 헤더 기록을 끄고 접근 대상과 비용 한도를 제한하세요. 인터넷에 공개하는 다중 사용자 서비스가 아닙니다.
- 서버를 중지한 뒤 셸에서도 `unset OPENAI_API_KEY SMARTUSE_TOKEN`으로 지우세요. 세션 토큰은 실행할 때마다 새로 만드세요.

## 데이터와 비용

승인한 명령·항목 이름·편집 가능 여부·최근 단계 요약을 보냅니다. 화면 픽셀과 마이크 음성은 이 API에 포함되지 않습니다. **항목 이름에도 개인정보가 포함될 수 있습니다.** 비밀 정보가 있는 화면은 전송하지 마세요. 서버는 요청 본문을 파일에 쓰지 않고 `store: false`를 사용합니다. 공급자 측 보관은 [OpenAI 데이터 안내](https://developers.openai.com/api/docs/guides/your-data/)를 확인하세요. ChatGPT 구독과 별도로 API 요금이 발생할 수 있습니다.

## 프로토콜

`POST /v1/plan` · `Content-Type: application/json` · `Authorization: Bearer <SMARTUSE_TOKEN>`

```json
{"platform":"iphone","goal":"강릉 위치 표시","elements":[{"id":1,"label":"강릉","editable":false}],"history":[]}
```

```json
{"action":"find","id":1,"text":"","message":"강릉 위치를 표시할게요."}
```

- platform은 iphone 또는 android입니다. 목표는 500자, 항목은 60개까지, 각 이름은 120자까지, 진행 내역은 각 160자까지 최대 6개입니다. 문자 수는 UTF-16 코드 단위로 계산합니다.
- tap, find, type은 요청에 있던 항목 번호가 필요합니다. type은 편집 가능한 대상에만 적용됩니다. scrollDown, scrollUp, back, done, ask에는 null을 사용합니다.
- 형식 오류는 400, 인증 실패는 401, 용량 초과는 413, 동시 2건 또는 분당 20건을 초과하면 429, 공급자가 거절하거나 응답을 검증할 수 없으면 502를 반환합니다.
- 앱은 응답을 신뢰하지 않고 기기에서 다시 판단합니다. 민감한 작업의 탐지는 완전하지 않으므로 대상과 내용을 직접 확인하세요.
