import SwiftUI

/// "♥ 172" 실시간 심박 표시. 숫자는 `RunFormat.heartRate`가 만든 그대로이고, 첫 샘플 전에는 "--"입니다.
struct HeartRateBadge: View {
    /// 실시간 심박수(bpm). 아직 샘플이 없으면 nil.
    let heartRate: Double?
    /// true면 하트가 1초에 한 번 살짝 뜁니다. 실제 값이 들어오고 있을 때만 켜세요.
    var beats: Bool = false
    let layout: RunningLayout

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        HStack(spacing: layout(1)) {
            heart
            Text(RunFormat.heartRate(heartRate))
                .font(.system(size: layout(10), weight: .medium))
                .monospacedDigit()
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("심박수")
        .accessibilityValue(RunSpeech.heartRate(heartRate))
    }

    @ViewBuilder
    private var heart: some View {
        let icon = Image(systemName: "heart.fill")
            .font(.system(size: layout(7.5), weight: .semibold))
            .frame(width: layout(8), height: layout(8))

        // 값이 없거나 손목을 내린 상태(Always On)에서는 뛰지 않습니다.
        if beats, heartRate != nil, !isLuminanceReduced {
            // 커졌다가 돌아오는 두 장면뿐입니다. 사이를 보간하는 애니메이션을 쓰면 박동마다 화면 전체가
            // 60fps로 다시 그려져(초당 약 20회) 캐릭터를 15fps로 낮춘 의미가 없어집니다.
            TimelineView(HeartbeatSchedule()) { context in
                icon.scaleEffect(HeartbeatSchedule.isBeat(context.date) ? 1.3 : 1)
            }
        } else {
            icon
        }
    }
}

/// 1초에 한 번 뛰는 박동의 시간표. 매초 정각(커짐)과 0.13초 뒤(돌아옴), 딱 두 번만 깨웁니다.
/// 박자는 장식입니다. 실제 심박수는 옆의 숫자가 보여줍니다.
private struct HeartbeatSchedule: TimelineSchedule {
    /// 커진 채로 머무는 시간.
    static let beatDuration: TimeInterval = 0.13

    /// `date`가 박동 중(커진 상태)인지.
    static func isBeat(_ date: Date) -> Bool {
        let seconds = date.timeIntervalSinceReferenceDate
        return seconds - seconds.rounded(.down) < beatDuration - 0.01
    }

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(second: startDate.timeIntervalSinceReferenceDate.rounded(.down), isBeat: true)
    }

    struct Entries: Sequence, IteratorProtocol {
        var second: TimeInterval
        var isBeat: Bool

        mutating func next() -> Date? {
            defer {
                if !isBeat { second += 1 }
                isBeat.toggle()
            }
            return Date(timeIntervalSinceReferenceDate: second + (isBeat ? 0 : HeartbeatSchedule.beatDuration))
        }
    }
}

#Preview("심박") {
    let layout = RunningLayout(size: RunningLayout.designSize)
    VStack(spacing: 12) {
        HeartRateBadge(heartRate: 172, beats: true, layout: layout)
        HeartRateBadge(heartRate: 172, layout: layout)
        HeartRateBadge(heartRate: nil, beats: true, layout: layout)
    }
    .padding()
    .background(.blue)
}
