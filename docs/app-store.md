# App Store Connect에 넣을 내용

App Store Connect의 각 칸에 그대로 붙여 넣는 글입니다. 규격은 2026-12-28에 [Apple 문서](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information)로 확인했습니다. 올리는 순서는 [TestFlight와 App Store 준비](testflight.md)에 있습니다.

## 웹 주소

이 문서들이 `develop`에 합쳐진 뒤부터 열립니다.

| 칸 | 주소 |
|---|---|
| 개인정보 처리방침 URL (필수) | `https://github.com/jbbbin/RunMate/blob/develop/docs/privacy-policy.md` |
| 지원 URL (필수) | `https://github.com/jbbbin/RunMate/blob/develop/docs/support.md` |

저장소를 비공개로 바꾸거나 이름을 바꾸거나 파일을 옮기면 링크가 끊깁니다. 그 전에 App Store Connect의 주소를 먼저 바꿔야 합니다.

## 앱 정보

| 칸 | 넣을 값 |
|---|---|
| 이름 | `RunMate` (이미 있으면 `RunMate - 함께 달리는 여행`) |
| 부제 | `친구와 달려서 떠나는 600km 여행` |
| 카테고리 | 건강 및 피트니스 |
| 저작권 | `2026 WONJIN TAE` |
| 버전 | `1.0.0` |
| 가격 | 무료 |
| 출시 국가 | 대한민국만. 다른 나라에 내려면 암호화 신고와 번역을 먼저 확인 |

**프로모션 텍스트** (170자까지)

```
오늘 달린 거리가 친구들과의 여행이 됩니다. 서울에서 출발해 부산, 사하라 사막, 우유니를 지나 남극까지 함께 달려 보세요.
```

**설명** (4,000자까지)

```
혼자 달리면 5km, 친구와 모으면 남극까지.

RunMate는 달린 거리를 모아 서울에서 남극까지 600km를 여행하는 러닝 앱이에요. 도시에 도착할 때마다 배경이 바뀌고, 캐릭터가 도착을 축하해 줘요.

■ 달린 만큼 떠나는 여행
수원, 전주, 부산, 제주를 지나 사하라 사막, 마추픽추, 우유니 사막, 아이슬란드, 남극까지. 12곳을 차례로 여행해요. 거리는 재미를 위해 정한 것으로 실제 거리와는 달라요.

■ 친구와 함께 모으는 거리
방을 만들고 6자리 초대 코드를 보내면 6명까지 함께할 수 있어요. 각자 다른 곳에서 달려도 거리가 한 방에 모여요.

■ 지금 누가 달리는지 한눈에
친구가 달리는 중인지, 얼마나 달렸는지 방에서 볼 수 있어요. 일간, 주간, 월간 랭킹으로 가볍게 겨뤄 보세요.

■ 혼자 달려도 충분해요
나만의 여정과 일간, 주간, 월간, 연간 기록을 볼 수 있어요. 거리, 시간, 평균 페이스를 정리해 드려요.

■ Apple Watch와 함께
Apple Watch에서 바로 시작하고 거리와 심박수를 확인하세요. 워치로 달린 러닝은 건강 앱에 운동 기록으로 저장돼요.

■ 가입 없이 바로 시작
회원가입 없이 닉네임만 정하면 돼요. 광고도 없어요.

[꼭 알아 두세요]
• 위치는 거리를 재는 데만 쓰고 기기 밖으로 보내지 않아요.
• Apple Watch로 달린 거리와 시간은 기록 공유에 동의한 뒤에만 친구에게 보여요. 심박수는 서버로 보내지 않아요.
• 러닝 중에는 화면이 꺼져 있어도 GPS를 사용해요. GPS를 오래 쓰면 배터리가 빨리 줄 수 있어요.
• RunMate는 의료용 앱이 아니에요. 심박수와 기록은 참고용이에요.
• 기록은 다른 기기로 옮길 수 없어요.
```

**키워드** (100바이트까지. 한글은 한 글자가 3바이트)

```
러닝,달리기,조깅,마라톤,운동,친구,기록,여행,런닝,GPS,running
```

## 스크린샷

앱에서 찍은 화면이며 닉네임과 기록은 예시입니다. 파일 이름의 번호 순서대로 올립니다. 배경은 iPhone 화면이 서울, 수원, 남극 세 곳이고 Apple Watch 화면은 서울 한 곳입니다.

| 칸 | 폴더 | 크기 |
|---|---|---|
| iPhone 큰 화면 | [`app-store/iphone-6.9`](app-store/iphone-6.9) | 1320×2868, 6장 |
| iPhone 중간 화면 (1장 이상 필수) | [`app-store/iphone-6.3`](app-store/iphone-6.3) | 1206×2622, 6장 |
| Apple Watch (필수) | [`app-store/watch`](app-store/watch) | 416×496, 4장 |

2027년 4월부터는 iPhone Duo 크기(1398×2034, 2007×2853)도 필요합니다.

## 연령 등급

화면의 설명을 읽고 답합니다. 아래에 없는 항목은 모두 "없음"입니다.

| 질문 | 답 | 이유 |
|---|---|---|
| 사용자 제작 콘텐츠 | 예 | 닉네임과 방 이름이 같은 방 친구에게 보임 |
| 건강 또는 웰니스 주제 | 예 | 러닝 기록과 심박수를 보여 줌 |
| 의료 또는 치료 정보 | 아니요 | 의료 정보를 주지 않음 |
| 메시지와 채팅 | 아니요 | 대화 기능이 없음 |
| 위치 공유 | 아니요 | 친구에게는 거리만 보이고 위치는 보내지 않음 |
| 광고, 제한 없는 웹 접근, 도박 | 아니요 | 없음 |

약관의 이용 대상이 만 14세 이상이므로, 계산된 등급이 더 낮으면 직접 `13+` 이상으로 올리는 것이 좋습니다.

## 앱 심사 정보

- 로그인 필요: **아니요** (게스트 계정이 자동으로 만들어짐)
- 연락처: 이름, 이메일, 전화번호(`+82`로 시작). 심사관만 봅니다.
- 심사용 방: 제출 전에 내 iPhone에서 방을 하나 만들고(심사관이 들어올 자리를 비워 둡니다), 아래 `______`에 초대 코드를 넣습니다. 심사가 끝날 때까지 방을 나가지 않습니다. 저장소가 공개이므로 **코드를 이 파일에 적지 마세요.**

**메모** (4,000바이트까지)

```
No sign-in is required. A guest account is created automatically. The app is in Korean.

HOW TO TRY IT
1. Open the app, tap "시작하기", and enter any nickname.
2. Tap "러닝 시작하기" (Start run). Allow location, then allow notifications. After a 3-second countdown the run starts. Distance only increases while the device moves outdoors.
3. To see a friend room: "방 목록" tab > "+" > "초대받은 방 들어가기" > enter ______ > "방 들어가기". The app asks for consent to share running records.

SAFETY FEATURES (Guideline 1.2)
- Report and block: friend room > gear icon > "신고·차단".
- Offensive nicknames and room names are filtered.
- Contact information is at the bottom of the Terms of Service in Settings.

ACCOUNT DELETION (Guideline 5.1.1(v))
Gear icon on the home screen > "계정 삭제". This deletes the guest account and its records from the device and the server.

LOCATION AND HEALTH
- Location is used only to measure distance during a run, including while the screen is off. It stops when the run ends. Coordinates are never sent to our server.
- HealthKit is used to read distance and heart rate from Apple Watch and to save the workout. Distance and time are shared with friends in the same room only after explicit consent. Heart rate is never sent to our server.
```

## 앱 개인정보 보호

[TestFlight와 App Store 준비](testflight.md#app-store-전에-필요한-것)의 표대로 답합니다.
