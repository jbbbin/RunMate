# RunMate

친구들과 달린 거리를 모아 서울에서 남극까지 600km를 여행하는 iOS 러닝 앱입니다.

- 열 파일: `RunMate.xcodeproj` (Scheme `RunMate`, iOS 17 이상)
- 앱 시작 파일: `RunMate/App/RunMateApp.swift`
- 워치 앱: `RunMateWatch/` (Scheme `RunMateWatch`, watchOS 10 이상. `RunMate`를 빌드하면 iPhone 앱 안에 함께 들어감)
- 워치와 함께 쓰는 코드: `RunMateShared/`
- 테스트: `RunMateTests/` (Xcode에서 ⌘U)

## 문서

- [구현 체크리스트](docs/checklist.md): 된 것과 남은 것
- [데이터 구조](docs/data-model.md): 기기와 서버에 무엇을 어떻게 저장하는지
- [Firebase 연결 방법](docs/firebase-setup.md)
- [TestFlight와 App Store 준비](docs/testflight.md)
- [App Store Connect에 넣을 내용](docs/app-store.md)
- [개인정보 처리방침](docs/privacy-policy.md), [도움말과 문의](docs/support.md)

Firebase 설정 파일이 없어도 앱은 실행되고, 프로필과 러닝 기록은 기기에 저장됩니다. 실제 iPhone에서 실행하려면 Signing & Capabilities에서 Team을 선택하세요.

## 개발용 실행 인자

| 인자 | 효과 |
|---|---|
| `-RunMateDemoServer` | Firebase 대신 가짜 방 서버 사용. 코드 `394823`은 친구 5명이 있는 방, `666666`은 다 찬 방 |
| `-hasCompletedOnboarding YES` | 온보딩 건너뛰기 |
| `-RunMateDemoWorkout` | (워치) 가짜로 빠르게 달리기. 약 12초에 수원 도착 |
| `-RunMateResetJourney` | (워치) 워치에 쌓인 여정 거리 지우기 |
