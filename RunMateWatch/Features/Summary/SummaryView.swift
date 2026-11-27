import SwiftUI

/// "오늘의 기록": 가운데 제목, 거리·시간·평균 페이스 세 줄(왼쪽 이름, 오른쪽 값), 아래 넓은 글래스 "완료" 버튼.
///
/// 시안(42mm) 간격을 화면 크기에 비례해 쓰고, 글자를 크게 설정해 한 화면에 다 들어가지 않으면
/// 스크롤로 바꿔 "완료" 버튼이 잘리지 않게 합니다.
struct SummaryView: View {
    @Environment(RunSession.self) private var session
    let summary: RunSummary
    let onDone: () -> Void

    var body: some View {
        // 시안 위치는 화면 맨 위 기준이고 안전 영역(42mm에서 위 48pt, 아래 31pt)보다 바깥까지 씁니다.
        // 그래서 안전 영역 안에서 배치하되 여백을 (시안 위치 − 안전 영역 경계)로 주고, 음수면 그만큼 바깥으로 나갑니다.
        // 글자를 키워 그렇게도 넘치면 안전 영역 안의 스크롤로 바꿉니다.
        GeometryReader { proxy in
            let safeFrame = proxy.frame(in: .global)
            let bottomInset = WatchLayout.screenSize.height - safeFrame.maxY
            ViewThatFits(in: .vertical) {
                // 시안 배치(42mm): 제목 중심 y 48, 기록 줄 30.4pt 간격(첫 줄 중심 84.7), 버튼 166~207pt.
                content(rowsToButton: nil)
                    .padding(.top, WatchLayout.y(30) - safeFrame.minY)
                    .padding(.bottom, WatchLayout.y(15.7) - bottomInset)
                    .frame(minHeight: proxy.size.height)

                ScrollView {
                    content(rowsToButton: 8 * WatchLayout.scale)
                        .padding(.bottom, 8)
                }
            }
        }
        .foregroundStyle(.white)
        .background { JourneyBackground(checkpoint: session.position.current, style: .blurred) }
    }

    /// 각 요소를 시안 높이의 칸에 세로 가운데로 넣어, 글꼴의 줄 높이와 상관없이 시안 위치에 오게 합니다.
    /// 글자를 크게 설정하면 칸이 글자만큼 늘어납니다.
    /// - Parameter rowsToButton: 기록과 버튼 사이 간격. nil이면 남는 공간을 채워 버튼을 아래에 붙입니다.
    private func content(rowsToButton: CGFloat?) -> some View {
        let scale = WatchLayout.scale
        return VStack(spacing: 0) {
            Text("오늘의 기록")
                .watchFont(14.72, weight: .bold, hangul: true, relativeTo: .headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .legibleOnBackdrop()
                .frame(minHeight: 36 * scale)
                .padding(.bottom, 3.5 * scale)

            VStack(spacing: 0) {
                SummaryRow(
                    title: "거리",
                    value: "\(RunFormat.kilometers(fromMeters: summary.distanceMeters)) km",
                    spokenValue: RunSpeech.distance(meters: summary.distanceMeters)
                )
                SummaryRow(
                    title: "시간",
                    value: RunFormat.summaryDuration(seconds: summary.durationSeconds),
                    spokenValue: RunSpeech.duration(seconds: summary.durationSeconds)
                )
                SummaryRow(
                    title: "평균 페이스",
                    value: RunFormat.pace(secondsPerKilometer: summary.averagePaceSecondsPerKilometer),
                    spokenValue: RunSpeech.pace(secondsPerKilometer: summary.averagePaceSecondsPerKilometer)
                )
            }
            .legibleOnBackdrop()
            .padding(.horizontal, 13 * scale)

            if let rowsToButton {
                Spacer().frame(height: rowsToButton)
            } else {
                Spacer(minLength: 5.4 * scale)
            }

            Button(action: onDone) {
                Text("완료")
                    .watchFont(16, weight: .medium, hangul: true)
                    .legibleOnBackdrop()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.vertical, 6 * scale)
                    .frame(maxWidth: .infinity, minHeight: 41.3 * scale)
            }
            .buttonStyle(GlassButtonStyle(shape: .capsule))
            // 시안 Button - Pill(152pt)은 좌우 여백 9.5pt를 품고 있어, 보이는 캡슐은 133pt(x 27.5~160.5)입니다.
            .padding(.horizontal, 27.5 * scale)
        }
    }
}

/// 기록 한 줄: 왼쪽 이름, 오른쪽 굵은 기울임 값. VoiceOver는 "거리, 5.28 킬로미터"처럼 한 번에 읽습니다.
private struct SummaryRow: View {
    let title: String
    let value: String
    let spokenValue: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .watchFont(12.88, weight: .medium, hangul: true)
                .lineLimit(1)
                .layoutPriority(2)
            Spacer(minLength: 0)
            // 값이 길면(예: "123.45 km") 이름을 자르지 않고 값 글자를 줄입니다.
            Text(value)
                .watchFont(12.88, weight: .semibold, italic: true)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .layoutPriority(1)
        }
        .frame(minHeight: 30.36 * WatchLayout.scale)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue)
    }
}

#Preview("서울") {
    let session = RunSession.preview(phase: .finished, baseJourneyMeters: 3_000)
    SummaryView(summary: session.summary!, onDone: {})
        .environment(session)
}

#Preview("긴 기록 · 사하라") {
    let session = RunSession.preview(phase: .finished, baseJourneyMeters: 1_400_000, distanceMeters: 123_450)
    SummaryView(summary: session.summary!, onDone: {})
        .environment(session)
}

#Preview("큰 글자") {
    let session = RunSession.preview(phase: .finished, baseJourneyMeters: 3_000)
    SummaryView(summary: session.summary!, onDone: {})
        .environment(session)
        .dynamicTypeSize(.xxxLarge)
}
