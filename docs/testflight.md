# TestFlight와 App Store 준비

2026-12-27에 Apple 공식 문서로 확인한 내용입니다. 코드 상태는 `chore/testflight-prep` 브랜치 기준입니다.

## 한눈에 보기

- 팀원에게는 **내부 테스트**로 보여 줍니다. Apple 심사가 없고, 개인 개발자 계정으로도 됩니다.
- 앱 쪽 준비는 끝났습니다. 남은 것은 App Store Connect에서 앱을 만들고, 업로드하고, 팀원을 초대하는 일입니다.
- 링크만으로 받게 하려면 외부 테스트의 **공개 링크**를 씁니다. 내부 테스트 그룹을 먼저 만들어야 하고, 첫 빌드는 Apple 심사를 받습니다.
- App Store에 정식으로 낼 때 붙여 넣을 글, 스크린샷, 웹 주소는 [App Store Connect에 넣을 내용](app-store.md)에 있습니다. 더 필요한 일은 [아래 목록](#app-store-전에-필요한-것)에 있습니다.

| | 내부 테스트 | 외부 테스트 |
|---|---|---|
| 인원 | 100명 | 10,000명 |
| 대상 | App Store Connect에 초대한 사람 | 이메일이나 공개 링크를 받은 누구나 |
| Apple 심사 | 없음 | 버전마다 첫 빌드는 심사 |
| 빌드 유효 기간 | 90일 | 90일 |

## 앱에 해 둔 것

- [x] 암호화 신고 항목(`ITSAppUsesNonExemptEncryption = NO`)을 iPhone·워치 앱에 추가. 업로드할 때마다 묻지 않습니다. **한국에만 출시하는 것을 전제로 한 값입니다.** Firestore에는 Apple 것이 아닌 암호화 코드(BoringSSL)가 들어 있어서, 프랑스에도 출시하려면 프랑스 신고가 필요한지 먼저 확인해야 합니다.
- [x] 개인정보 항목 파일(`PrivacyInfo.xcprivacy`)을 iPhone·워치 앱에 추가. 앱이 UserDefaults를 쓰므로 없으면 업로드가 거절될 수 있습니다.
- [x] 워치 아이콘의 투명도 정보 제거 (그림은 그대로)
- [x] 실제 기기용 Release 아카이브 만들기 성공. 배포용 서명과 업로드는 아직 해 보지 않았습니다.

## TestFlight에 올리는 순서

1. **약관 확인.** [App Store Connect](https://appstoreconnect.apple.com)의 비즈니스(Business) 메뉴에 동의할 약관이 있으면 동의합니다. 무료 앱이면 유료 앱 계약은 필요 없습니다.
2. **앱 만들기.** 앱 → + → 신규 앱

   | 항목 | 넣을 값 |
   |---|---|
   | 플랫폼 | iOS (워치 앱은 함께 들어감) |
   | 이름 | `RunMate`. 이미 쓰는 이름이라고 나오면 `RunMate - 함께 달리는 여행`처럼 바꿉니다. 홈 화면에 보이는 이름은 그대로 RunMate입니다 |
   | 기본 언어 | 한국어 |
   | 번들 ID | `com.taewonjin.RunMate` (첫 업로드 뒤에는 바꿀 수 없음) |
   | SKU | `runmate-ios` (나만 보는 관리 번호. 바꿀 수 없음) |

3. **아카이브.** Xcode에서 Scheme `RunMate`, 기기 `Any iOS Device`를 고르고 Product → Archive. `RunMate/Resources/GoogleService-Info.plist`가 있어야 합니다. 없어도 빌드는 되지만 친구 방이 동작하지 않습니다.
4. **업로드.** 창이 열리면 Distribute App → **App Store Connect**. `TestFlight Internal Only`로 올린 빌드는 외부 테스트나 출시에 쓸 수 없으니 고르지 않습니다. 배포용 인증서를 만들지 물으면 허용합니다.
5. **처리 기다리기.** 처리가 끝나면 메일이 옵니다. 오류 메일이 오면 내용을 그대로 Claude에게 보여 주세요.
6. **팀원 초대.** 사용자 및 액세스 → +에서 Apple 계정 이메일로 초대합니다. 역할은 `마케팅`, 앱은 RunMate만 고릅니다. 초대는 3일 뒤 만료됩니다.
7. **테스트 그룹.** 앱 → TestFlight → 내부 테스트 +에서 그룹을 만들고, 초대를 수락한 팀원과 빌드를 넣습니다.

다음 빌드를 올릴 때는 빌드 번호(`CURRENT_PROJECT_VERSION`)를 iPhone과 워치 타깃 모두 같은 값으로 올립니다. 버전은 `1.0.0`이며, App Store에 나간 뒤 새 버전을 낼 때 올립니다.

## 붙여 넣을 문구

**테스트할 내용 (What to Test)**

```
RunMate 첫 테스트 버전입니다. 친구들과 달린 거리를 모아 서울에서 남극까지 600km를 여행하는 앱이에요.

확인해 주세요
1. 닉네임을 정하고 친구 방을 만들거나 초대 코드로 들어가기
2. 밖에서 달리기: 거리가 맞는지, 화면을 끄거나 일시정지해도 이어지는지
3. 같은 방 친구가 달릴 때 거리가 보이는지, 끝난 뒤 랭킹에 더해지는지
4. Apple Watch가 있다면 워치에서 시작해서 달리기

아직 안 되는 것
- 친구 입장·러닝 시작 알림
- 친구에게 내 프로필 사진 보여 주기
- 다른 기기로 기록 옮기기

이상한 점은 화면을 캡처해서 TestFlight의 "베타 피드백 보내기"로 보내 주세요.
```

**팀원에게 보낼 안내**

```
RunMate 테스트에 초대할게요. iOS 17 이상 iPhone이 필요해요.

1. App Store Connect 초대 메일에서 수락하기 (3일 안에)
2. App Store에서 TestFlight 앱 설치하기
3. 그다음 오는 TestFlight 초대 메일을 iPhone에서 열고 설치하기
4. Apple Watch(watchOS 10 이상)는 TestFlight의 RunMate 화면에서 워치 앱도 설치하기

메일에 쓸 Apple 계정 이메일을 알려 주세요.
```

## 테스트 전에 알아 둘 것

- 밖에서 실제로 달리는 확인은 아직 하지 않았습니다. 팀원에게 보내기 전에 한 번 달려 보는 것이 좋습니다.
- Firebase 무료 요금제 한도는 하루 읽기 5만, 쓰기 2만 번입니다. 달리는 중 상태를 30초마다 보내므로 10명 정도는 충분할 것으로 봅니다(계산한 값이며 재 보지는 않음).
- 프로필 사진 업로드는 유료 요금제(Blaze)와 Storage가 필요합니다. 켜지 않으면 사진은 자기 기기에만 남습니다.

## App Store 전에 필요한 것

외부 테스트도 같은 심사 지침을 따르므로 "꼭 필요" 항목은 그 전에 끝내는 것이 안전합니다. 괄호는 [심사 지침](https://developer.apple.com/app-store/review/guidelines/) 번호입니다.

**꼭 필요 (앱 개발)**

- [x] 앱 안에서 계정과 데이터 삭제: 설정 > 계정 삭제 (5.1.1(v)). Apple은 자동으로 만든 게스트 계정도 지울 수 있어야 한다고 안내합니다.
- [x] 닉네임·방 이름의 부적절한 말 거르기, 신고, 차단, 연락처 표시: 방 설정 > 신고·차단 (1.2). 6명짜리 비공개 방이라고 예외라는 안내는 찾지 못했습니다.
- [x] 알림 설정에서 동작하지 않는 "방 참여 알림", "러닝 활동 알림" 빼기 (2.1). 서버로 알림을 보내게 되면 다시 넣습니다.
- [x] 바뀐 `Firebase/firestore.rules`를 Firebase 콘솔에 게시하고 신고와 계정 삭제를 실제 서버에서 확인 (2026-12-27)
- [x] 워치(건강 데이터)로 잰 거리를 서버와 친구에게 보내는 것에 대해 동의받는 화면. HealthKit 데이터는 명시적 동의 없이 남에게 줄 수 없습니다.
- [x] 처리방침의 프로필 사진 설명을 실제 동작과 맞추기 (친구에게 보이지 않음)

**꼭 필요 (직접 정하거나 확인할 것)**

- [x] 약관의 운영자 이름, 문의 이메일, 시행일 (`ProfileDocuments.swift`). 이름과 이메일은 약관과 처리방침의 맨 아래에만 적습니다.
- [x] 개인정보 처리방침 웹 주소와 지원 주소 (5.1.1(i), 1.5): [`privacy-policy.md`](privacy-policy.md), [`support.md`](support.md). `develop`에 합치면 열립니다.
- [x] 위치기반서비스사업 신고 대상인지: 위치 좌표는 iPhone 안에서만 쓰고 서버로 보내지 않아서, 위치정보지원센터의 [신고 대상이 아닌 경우](https://www.lbsc.kr/front/content/contentViewer.do?contentId=CONTENT_0000081)에 해당합니다. 달린 거리는 친구에게 보이지만 어디에 있었는지는 알 수 없습니다. 센터의 일반 안내를 근거로 한 판단이며 공식 답변을 받은 것은 아닙니다. 확실히 해 두려면 위치정보지원센터(02-588-0185)에 물어볼 수 있습니다.

**App Store Connect에 입력할 것**

글과 스크린샷은 [App Store Connect에 넣을 내용](app-store.md)에 준비해 두었습니다. 아래는 직접 넣거나 답해야 합니다.

- [ ] 스크린샷, 설명, 키워드, 웹 주소 붙여 넣기
- [ ] 심사관이 들어가 볼 수 있는 방을 만들고 초대 코드를 심사 메모에 넣기
- [ ] 연령 등급 설문. 사용자가 쓴 내용(닉네임, 방 이름)이 있다고 답합니다.
- [ ] 한국 법 준수 정보: 전화번호와 이메일 인증. **이메일이 앱 소개 페이지에 공개됩니다.**
- [ ] EU 거래자(trader) 여부. 유럽에 출시하지 않아도 답해야 합니다.
- [ ] 앱 개인정보 보호

  | 데이터 | 계정과 연결 | 목적 |
  |---|---|---|
  | 사용자 ID (게스트 번호, 닉네임) | 예 | 앱 기능 |
  | 피트니스 (달린 거리와 시간) | 예 | 앱 기능 |
  | 사진 (프로필 사진) | 예 | 앱 기능 |
  | 기타 사용자 콘텐츠 (방 이름) | 예 | 앱 기능 |
  | 기타 진단 데이터 (Firebase가 자동 수집) | 아니요 | 분석 |

  추적에는 쓰지 않습니다. 위치 좌표와 심박수는 서버로 보내지 않으므로 넣지 않습니다. 앱이 보내는 데이터가 바뀌면 이 표, `PrivacyInfo.xcprivacy`, 처리방침을 함께 고칩니다.

## 참고한 공식 문서

- [TestFlight 개요](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/), [내부 테스터 추가](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/), [사용자 초대](https://developer.apple.com/help/app-store-connect/manage-your-team/add-and-edit-users/)
- [앱 만들기](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/), [업로드 요건](https://developer.apple.com/app-store/submitting/) (2027년 4월부터 iOS 27 SDK 필요. 지금 쓰는 Xcode 27.1이면 충족)
- [암호화 신고](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations), [개인정보 항목 파일](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)
- [계정 삭제 안내](https://developer.apple.com/support/offering-account-deletion-in-your-app/), [HealthKit 개인정보 보호](https://developer.apple.com/documentation/healthkit/protecting-user-privacy)
- [스크린샷 크기](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/), [한국 법 준수 정보](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-korea-compliance-information/)
- [Firestore 무료 한도](https://firebase.google.com/docs/firestore/quotas)
