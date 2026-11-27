import SwiftUI

/// 체크포인트 도착 축하. 지금 보이는 화면 전체를 덮습니다.
///
/// 탭하면 닫히고, 달리는 중에 손대지 않아도 되도록 켜진 화면에서 5초 보인 뒤 스스로 닫힙니다.
/// 손목을 내리고 있으면(Always On) 기다렸다가 손목을 들 때 5초를 세고, 15초가 지나도록 들지 않으면 그냥 닫습니다.
/// 어느 쪽이든 `onDismiss`는 체크포인트 하나에 정확히 한 번만 부릅니다.
/// 도착이 여러 개 밀려 있으면 `checkpoint`만 바뀌어 들어오고, 그때마다 등장 연출과 타이머가 처음부터 다시 돕니다.
struct CheckpointArrivalView: View {
    let checkpoint: JourneyCheckpoint
    let onDismiss: () -> Void

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    /// 등장 연출이 끝난(시작된) 상태인지. false면 꽃가루·캐릭터·글자가 등장 전 위치에 있습니다.
    @State private var hasEntered = false
    /// 탭으로 닫을 수 있는지. 뜨자마자 다른 버튼을 누르려던 손가락에 닫히지 않도록 잠깐 막아 둡니다.
    @State private var acceptsTap = false
    /// 이미 닫기를 알린 체크포인트. 탭과 타이머가 겹치거나 사라지는 중에 또 눌려도 두 번 알리지 않습니다.
    @State private var dismissedID: JourneyCheckpoint.ID?

    /// 켜진 화면에 뜬 뒤 스스로 닫히기까지의 시간.
    /// 도착 햅틱을 느끼고 손목을 들어(약 1초) 한 줄을 읽기에 넉넉하고, 달리는 화면을 오래 가리지는 않는 길이입니다.
    static let autoDismissDelay: Duration = .seconds(5)
    /// 손목을 내린 채(Always On) 한 번도 보지 않았을 때 닫히기까지의 시간.
    static let dimmedDismissDelay: Duration = .seconds(15)
    /// 뜬 직후 탭을 받지 않는 시간.
    static let tapGuardDelay: Duration = .milliseconds(600)

    var body: some View {
        RunningLayoutReader { layout in
            ZStack(alignment: .top) {
                confetti(layout)
                    .padding(.top, layout.y(20))

                Text("축하해요!")
                    .font(.system(size: layout(12.5), weight: .regular))
                    .frame(height: layout(15))
                    .padding(.top, layout.y(32))
                    .modifier(Entrance(isShown: hasEntered, rise: layout(6), reduceMotion: reduceMotion))

                Text(checkpoint.arrivalTitle)
                    .font(.system(size: layout(25), weight: .bold))
                    // "핑크샌드비치 도착!"처럼 긴 이름도 한 줄에.
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, layout(8))
                    .frame(height: layout(30))
                    .padding(.top, layout.y(52.3))
                    .modifier(Entrance(isShown: hasEntered, rise: layout(6), reduceMotion: reduceMotion))

                Image("ArrivalCharacters")
                    .resizable()
                    .scaledToFit()
                    .frame(width: layout(180))
                    .padding(.top, layout.y(76))
                    .scaleEffect(hasEntered || reduceMotion ? 1 : 0.86, anchor: .bottom)
                    .opacity(hasEntered ? 1 : 0)
            }
            .foregroundStyle(.white)
            .legibilityShadow(layout)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { CrossfadingJourneyBackground(checkpoint: checkpoint, style: .blurred) }
        }
        .contentShape(Rectangle())
        .onTapGesture { if acceptsTap { dismiss() } }
        .task(id: Presentation(checkpointID: checkpoint.id, isDimmed: isLuminanceReduced)) {
            await present()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("축하해요! \(checkpoint.arrivalTitle)")
        .accessibilityHint("탭하면 닫힙니다")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { dismiss() }
    }

    // MARK: 꽃가루

    /// 디자인의 꽃가루는 정지 이미지입니다. 위에서 살짝 내려앉으며 나타난 뒤 그대로 머뭅니다(입자 시뮬레이션 없음).
    private func confetti(_ layout: RunningLayout) -> some View {
        Image("Confetti")
            .resizable()
            .scaledToFit()
            .frame(width: layout(184), height: layout(184))
            .offset(y: hasEntered || reduceMotion ? 0 : -layout(34))
            .opacity(hasEntered ? 1 : 0)
            // 글자·캐릭터보다 느긋하게, 1.4초에 걸쳐 내려앉습니다.
            .animation(.easeOut(duration: 1.4), value: hasEntered)
            .accessibilityHidden(true)
    }

    // MARK: 등장과 닫기

    /// 등장 연출을 처음부터 재생하고, 시간이 되면 닫습니다. 체크포인트가 바뀌거나 화면 밝기 상태가 바뀌면 다시 불립니다.
    private func present() async {
        guard !isLuminanceReduced else {
            // 손목을 내린 상태(Always On): 움직임 없이 완성된 모습만 보여주고, 손목을 들면 처음부터 다시 보여줍니다.
            hasEntered = true
            acceptsTap = false
            // 끝내 손목을 들지 않더라도 어두운 화면의 거리·심박을 계속 가리지는 않습니다.
            try? await Task.sleep(for: Self.dimmedDismissDelay)
            if !Task.isCancelled { dismiss() }
            return
        }

        var instantly = Transaction()
        instantly.disablesAnimations = true
        withTransaction(instantly) { hasEntered = false }
        acceptsTap = false

        do {
            // 등장 전 모습이 한 번 그려진 뒤에 움직이기 시작합니다.
            try await Task.sleep(for: .milliseconds(60))
            withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) { hasEntered = true }

            try await Task.sleep(for: Self.tapGuardDelay)
            acceptsTap = true

            // VoiceOver로 듣는 중에는 읽는 도중 사라지지 않도록 직접 닫을 때까지 둡니다.
            guard !isVoiceOverOn else { return }
            try await Task.sleep(for: Self.autoDismissDelay - Self.tapGuardDelay)
            dismiss()
        } catch {
            // 취소됨: 탭으로 먼저 닫혔거나, 다음 도착으로 넘어갔거나, 화면이 꺼졌습니다.
        }
    }

    private func dismiss() {
        guard dismissedID != checkpoint.id else { return }
        dismissedID = checkpoint.id
        onDismiss()
    }

    /// 등장 연출을 다시 시작해야 하는 조건 묶음.
    private struct Presentation: Hashable {
        let checkpointID: JourneyCheckpoint.ID
        let isDimmed: Bool
    }

    /// 글자의 등장: 아래에서 살짝 올라오며 나타납니다.
    private struct Entrance: ViewModifier {
        let isShown: Bool
        let rise: CGFloat
        let reduceMotion: Bool

        func body(content: Content) -> some View {
            content
                .offset(y: isShown || reduceMotion ? 0 : rise)
                .opacity(isShown ? 1 : 0)
        }
    }
}

#Preview("수원 도착") {
    CheckpointArrivalView(checkpoint: JourneyRoute.checkpoints[1], onDismiss: {})
}

#Preview("사하라 사막 도착") {
    CheckpointArrivalView(checkpoint: JourneyRoute.checkpoints[5], onDismiss: {})
}

#Preview("긴 이름") {
    CheckpointArrivalView(checkpoint: JourneyRoute.checkpoints[8], onDismiss: {})
}

#Preview("러닝 화면 위") {
    let session = RunSession.preview(phase: .running, baseJourneyMeters: 28_000, distanceMeters: 5_280)
    ZStack {
        RunningView()
        if let arrival = session.pendingArrival {
            CheckpointArrivalView(checkpoint: arrival, onDismiss: session.acknowledgeArrival)
        }
    }
    .environment(session)
}
