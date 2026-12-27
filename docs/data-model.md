# RunMate 데이터 구조 (초안)

2026-12-25 기준. 서버 부분은 실제 Firebase와 연결해 시뮬레이터 두 대로 확인했습니다.

## 원칙

1. **기기에 먼저 저장하고, 서버는 뒤따라간다.** 인터넷이 없거나 Firebase 설정 파일이 없어도 달리고 기록을 볼 수 있습니다.
2. **러닝 기록이 유일한 기준이다.** 내 방 거리, 통계, 랭킹은 기록에서 계산합니다. 합계를 따로 저장하지 않아 숫자가 어긋나지 않습니다.
3. **한 번 달리면 참여한 모든 방에 더해진다.** 러닝을 끝낸 순간에 참여 중인 방의 ID를 기록에 남깁니다. 나중에 들어간 방에는 예전 거리가 들어가지 않습니다.
4. **사람은 Firebase 사용자 ID(uid)로 구분한다.** 지금은 로그인 화면 없이 게스트(익명) 계정을 자동으로 만듭니다. 나중에 Apple 로그인을 게스트 계정에 연결하면 uid가 그대로라서 데이터를 옮길 필요가 없습니다.

## 여정 거리

[`JourneyLocation.swift`](../RunMateShared/JourneyLocation.swift) 한 곳에서 관리합니다. 방의 거리는 멤버 거리의 합입니다. 앱을 업데이트하면서 600km 뒤에 목적지를 추가할 예정입니다. 완주한 뒤에 달린 거리도 계속 쌓이므로, 이 표에 도시만 더하면 이어서 여행합니다.

| 도시 | 누적 km | 도시 | 누적 km |
|---|---|---|---|
| 서울 | 0 (출발) | 마추픽추 | 170 |
| 수원 | 10 | 파묵칼레 | 225 |
| 전주 | 25 | 핑크샌드비치 | 285 |
| 부산 | 50 | 우유니 사막 | 350 |
| 제주 | 80 | 아이슬란드 | 425 |
| 사하라 사막 | 120 | 남극 | 505 |
| | | **완주** | **600** |

## 기기에 저장하는 것 (동작 중)

| 무엇 | 어디 | 코드 |
|---|---|---|
| 닉네임, 프로필 사진, 업로드 필요 표시 | `Application Support/Profile.json` | `LocalProfile` |
| 러닝 기록 전체, 업로드 여부 | `Application Support/RunRecords.json` | `RunRecordStore` |
| 달리는 중인 러닝 (끝나면 삭제) | `Application Support/ActiveRun.json` | `RunSnapshotFile` |
| 방 목록, 고정한 방. 친구 방은 마지막으로 받은 모습 | UserDefaults `RunMate.rooms.v2` | `RoomStore` |
| (워치) 핀한 방의 여정 거리, 워치로 달린 기록, 아직 iPhone에 더해지지 않은 기록 | 워치의 UserDefaults `RunMateWatch.journeyProgress.v2` | `JourneyProgressStore` |

### 워치와 iPhone 맞추기 (서버를 거치지 않음)

- **iPhone → 워치:** 핀한 방의 ID와 거리, 참여한 방 목록, 이미 기록한 워치 러닝의 번호를 바뀔 때마다 보냅니다(`WatchJourneySync`). 워치는 받은 거리로 도시를 보여 주고, 달리는 중에 온 값은 다음 러닝부터 씁니다.
- **워치 → iPhone:** 워치로 잰 러닝을 끝낼 때마다 보냅니다. iPhone이 없으면 워치가 갖고 있다가 연결되면 전하고, iPhone이 "기록했다"고 알려 올 때까지 지우지 않습니다.
- 러닝 번호가 같으면 한 번만 기록합니다. 두 기기가 같은 시간에 따로 쟀다면 먼저 온 기록만 남깁니다.
- 나중에 도착한 러닝은 개인 여정과, 끝냈을 때 참여하고 있던 방에 더합니다. 그사이 나간 방에는 더하지 않습니다.
- 함께 달리다 연결이 끊겨 최종 값을 받지 못한 기록은 하루 동안 서버에 올리지 않고 워치의 값을 기다립니다.

## 서버: 내 데이터

```
users/{uid}
  nickname: string
  profileImageURL: string?        사진 파일은 Storage users/{uid}/profile.jpg
  createdAt: timestamp

users/{uid}/runRecords/{runID}    runID는 러닝마다 만드는 UUID. 같은 기록을 두 번 올려도 하나만 남음
  userID, distanceMeters, durationSeconds, startedAt, finishedAt
  roomIDs: [string]               이 거리를 더한 방들
```

**서버에 올리지 않는 것:** 위치(경로·좌표는 저장하지도 않음), 평균 심박수. 심박수는 건강 정보라 따로 동의를 받아야 할 수 있어 기기에만 둡니다. 앱을 다시 설치하면 거리는 돌아오지만 심박수는 돌아오지 않습니다.

개인 방 "나의 여정"은 서버에 만들지 않습니다. 기록의 `roomIDs`에 `personal`이 들어 있어 기록만으로 되살릴 수 있습니다.

## 서버: 친구 방

코드는 [`FirestoreRoomService.swift`](../RunMate/Services/FirestoreRoomService.swift), 규칙은 [`firestore.rules`](../Firebase/firestore.rules)에 있습니다. 화면은 [`RoomStore`](../RunMate/App/RoomStore.swift)만 봅니다.

```
rooms/{roomID}
  name, ownerID, inviteCode, createdAt
  memberIDs: [uid]                최대 6명. "내가 들어간 방 찾기"와 접근 권한에 사용

rooms/{roomID}/members/{uid}
  nickname
  distanceMeters: number          이 방에 더한 누적 거리
  lastRunMeters?, lastRunAt?      쉬는 중일 때 "이번 러닝"에 표시
  isRunning, runningStartedAt?, currentRunMeters?, updatedAt
  joinedAt, leftAt?               나가도 지우지 않고 leftAt만 기록. 여정이 뒤로 가지 않음

reports/{자동 ID}                 신고. 만들기만 가능하고 앱에서는 읽을 수 없음. Firebase 콘솔에서 확인
  reporterID, roomID, memberID?(없으면 방 이름 신고), name, reason, createdAt

rooms/{roomID}/records/{runID}    기록 사본. 친구들의 랭킹에 사용. 다른 방의 ID와 심박수는 뺌
  userID, distanceMeters, durationSeconds, startedAt, finishedAt

inviteCodes/{6자리 숫자}
  roomID
```

### 동작별로 쓰는 문서

| 동작 | 한 번에 묶어 쓰는 내용 |
|---|---|
| 방 만들기 | `rooms`, 내 `members`, `inviteCodes`. 코드가 이미 있으면 다른 코드로 다시 시도 |
| 초대 코드로 입장 | 코드로 roomID를 찾고 `memberIDs`에 나를 추가, 내 `members` 생성. 6명이면 거절 |
| 러닝 시작 | 모든 방의 내 `members`에 `isRunning`, `runningStartedAt` |
| 달리는 중 | 약 30초마다 `currentRunMeters`, `updatedAt`. 5분 넘게 갱신이 없으면 화면에서 "휴식 중"으로 표시 |
| 러닝 끝 | 방마다 `records` 생성과 `distanceMeters` 증가를 한 묶음으로. 모든 방이 끝나면 내 `runRecords` 저장. 도중에 끊기면 처음부터 다시 보내고, 이미 있는 기록은 건너뜀 |
| 방 이름 바꾸기 | `rooms`의 `name`. 멤버 누구나 가능 |
| 방 나가기 | 못 올린 기록을 먼저 올린 뒤 `memberIDs`에서 나를 빼고 `leftAt` 기록. 닉네임은 "나간 친구"로 바꾸고 마지막 러닝 정보는 지움. 방장이면 가장 먼저 들어온 멤버가 방장이 됨. 마지막 멤버가 나가면 방과 초대 코드 삭제 |

### 규칙에서 지킬 것

- 방, 멤버, 기록은 `memberIDs`에 있는 사람만 읽을 수 있습니다.
- `members/{uid}`와 기록은 본인 것만 쓸 수 있습니다.
- 방 `records`는 고칠 수 없고, 지우는 것은 본인 것만 됩니다(계정 삭제용). 같은 러닝을 다시 보내도 거리가 두 번 더해지지 않습니다.
- `inviteCodes`는 코드를 아는 사람만 하나씩 조회할 수 있고, 목록 조회는 막습니다. 6자리는 100만 가지뿐이라 무작위로 맞춰 볼 수 있습니다. 공개 출시 전에는 App Check를 켜거나 코드를 길게 바꾸는 것이 안전합니다.
- 거리는 각자의 앱이 보내는 값이라 서버가 조작을 완전히 막지는 못합니다. 친구끼리 쓰는 앱이라 받아들이는 것으로 정했습니다.

### 알아 둘 것

- 방을 지워도 그 안의 `members`와 `records`는 서버에 남습니다. 방이 없어서 아무도 읽을 수 없고, 나간 멤버의 닉네임은 이미 지워져 있습니다. `records`는 각자 계정을 지울 때 지워집니다.
- **계정 삭제** 순서: 모든 방에서 나가기 → 방 `records`의 내 사본 → 프로필 사진 → `users/{uid}/runRecords` → `users/{uid}` → Firebase 계정 → 기기의 기록. 도중에 실패하면 기기의 정보가 남아 있어 처음부터 다시 할 수 있습니다. 방에 더한 거리는 이름 없이 남습니다.
- **기록 공유 동의**(`SharingConsent`) 전에는 닉네임, 사진, 기록, 달리는 상태를 서버로 보내지 않습니다. 방을 만들거나 들어가려면 동의가 필요합니다.
- **차단**은 그 기기에만 저장합니다. 상대의 닉네임과 활동을 가리고 거리는 그대로 둡니다.
- 앱이 화면에 있을 때만 친구 소식을 받습니다. 달리는 내 상태는 화면이 꺼져 있어도 보냅니다.
- 화면 코드에서 나는 항상 `me`입니다. 서버의 사용자 ID는 `RoomStore`가 바꿔 넣습니다.

## 나중에 붙일 것

- Apple 로그인: 게스트 계정에 연결(link). 기기를 바꿔도 기록을 되찾으려면 필요합니다. 게스트 계정은 새 기기로 옮길 수 없습니다.
- 알림(친구 입장, 러닝 시작): 서버 코드(Cloud Functions)와 유료 요금제(Blaze)가 필요합니다.
