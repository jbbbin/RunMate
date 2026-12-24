# Firebase 연결 방법

> 2026-12-25에 프로젝트 `runmate-10715`(무료 요금제, 서울)를 만들어 2~7번을 마쳤습니다. 새 맥에서는 콘솔의 프로젝트 설정에서 설정 파일을 다시 받아 4번만 하면 됩니다.

설정 파일이 없어도 혼자 달리고 기록을 보는 것은 됩니다. 아래를 마치면 친구 방을 쓸 수 있고, 기록과 프로필이 서버에도 저장됩니다.

1. **Xcode에서 Team을 고릅니다.** RunMate 타깃 → Signing & Capabilities에서 내 Apple 개발자 계정을 고르고, Bundle Identifier `com.taewonjin.RunMate`에 오류가 없는지 봅니다. 이미 누가 쓰는 ID라고 나오면 Firebase에 등록하기 전에 다른 ID로 바꿉니다.
2. [Firebase 콘솔](https://console.firebase.google.com)에서 프로젝트를 만듭니다. Google 애널리틱스는 꺼도 됩니다.
3. iOS 앱을 추가하고 Bundle ID `com.taewonjin.RunMate`를 넣은 뒤 `GoogleService-Info.plist`를 받습니다.
4. 파일을 `RunMate/Resources/GoogleService-Info.plist`에 넣습니다. **깃에 올리지 않습니다.** (`.gitignore`에 등록됨)
5. 콘솔의 Authentication → 로그인 방법에서 **익명**을 켭니다. "자동 정리"는 켜지 않습니다. 켜면 30일 지난 사용자의 계정이 지워집니다.
6. Firestore Database를 만듭니다. 위치는 서울(`asia-northeast3`), 모드는 프로덕션으로 고릅니다. 위치는 나중에 바꿀 수 없습니다.
7. Firestore의 규칙 탭에 [`Firebase/firestore.rules`](../Firebase/firestore.rules) 내용을 붙여 넣고 게시합니다.
8. (선택) 프로필 사진을 서버에 올리려면 Storage를 켜고 [`Firebase/storage.rules`](../Firebase/storage.rules)를 게시합니다. 카드 등록이 필요한 Blaze 요금제여야 합니다. 켜지 않아도 사진은 기기에 저장되고 나머지 기능에는 영향이 없습니다.

코드가 바뀌어 `firestore.rules`가 달라지면 7번을 다시 해야 합니다.

확인: 앱에서 닉네임을 정한 뒤 콘솔의 Firestore에 `users/{uid}` 문서가 생기면 연결된 것입니다.
