import SwiftUI

enum JourneyFont {
    static let title = Font.custom("Pretendard-Bold", size: 28, relativeTo: .title)
    static let distance = Font.custom("Pretendard-Bold", size: 36, relativeTo: .largeTitle)
    static let body = Font.custom("Pretendard-Regular", size: 16, relativeTo: .callout)
    static let bodyBold = Font.custom("Pretendard-Bold", size: 16, relativeTo: .callout)
    static let label = Font.custom("Pretendard-Regular", size: 14, relativeTo: .subheadline)
    static let labelBold = Font.custom("Pretendard-Bold", size: 14, relativeTo: .subheadline)
    static let caption = Font.custom("Pretendard-Regular", size: 13, relativeTo: .footnote)
}

/// 도시 그림 배경.
///
/// 흰 상태 막대와 제목이 구름이나 눈처럼 밝은 그림에서도 읽히도록 위쪽에 그림자를 깝니다.
struct JourneyBackground: View {
    let imageName: String
    var dimmed = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Image("JourneyNoise").resizable()
                Image(imageName).resizable().scaledToFill()
                if dimmed {
                    Color.black.opacity(0.6)
                } else {
                    topShade
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var topShade: some View {
        LinearGradient(
            stops: [
                .init(color: .black.opacity(0.5), location: 0),
                .init(color: .black.opacity(0.38), location: 0.4),
                .init(color: .black.opacity(0.14), location: 0.75),
                .init(color: .clear, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: 240)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

struct JourneyProgressStyle: ProgressViewStyle {
    var fillImage = "JourneyProgressFill"

    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.5))
                if let fraction = configuration.fractionCompleted, fraction > 0 {
                    Image(fillImage).resizable()
                        .frame(width: geometry.size.width * min(max(fraction, 0), 1), height: 17)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 17)
    }
}

struct JourneyCheckpointCard: View {
    let room: JourneyRoom
    let onStart: () -> Void

    private var showsRoomName: Bool { room.kind == .group }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsRoomName {
                Text(room.name)
                    .font(JourneyFont.bodyBold)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .padding(.bottom, 14)
            }

            Text("다음 체크포인트, \(Text("\(room.nextCheckpointName)까지").font(JourneyFont.bodyBold).foregroundStyle(.white))")
                .font(JourneyFont.body)
                .foregroundStyle(.white)
            Text("\(room.remainingDistanceMeters.journeyKilometers)Km")
                .font(JourneyFont.distance).foregroundStyle(.white).monospacedDigit()
                .padding(.top, 8).padding(.bottom, 8)
            ProgressView(value: room.progress)
                .progressViewStyle(JourneyProgressStyle())
                .accessibilityLabel("다음 체크포인트까지의 진행률")
            Text("\(room.targetDistanceMeters.journeyKilometers)km")
                .font(JourneyFont.caption).foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 6)

            JourneyStartButton(action: onStart)
                .padding(.top, showsRoomName ? 16 : 13)
        }
        .padding(.horizontal, 20)
        .padding(.top, showsRoomName ? 29 : 32)
        .padding(.bottom, showsRoomName ? 22 : 24)
        .frame(maxWidth: .infinity, minHeight: showsRoomName ? 273 : 241, alignment: .topLeading)
        .modifier(JourneyGlassCard(shape: shape))
        .environment(\.colorScheme, .dark)
    }
}

/// 배경 그림이 비쳐 보이는 유리 카드.
///
/// `ultraThinMaterial`은 뒤를 짙게 흐려 불투명한 판처럼 보이므로 iOS 26부터는 투명한 유리를 씁니다.
/// 밝은 도시에서도 흰 글자가 읽히도록 유리를 어둡게 물들입니다.
private struct JourneyGlassCard: ViewModifier {
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.clear.tint(.black.opacity(0.55)), in: shape)
        } else {
            content
                .background { shape.fill(.ultraThinMaterial).overlay { shape.fill(.black.opacity(0.1)) } }
                .overlay { shape.strokeBorder(.white.opacity(0.25), lineWidth: 1) }
        }
    }
}

struct JourneyRunner: View {
    let room: JourneyRoom
    var currentUserID = RoomStore.selfID

    private var runningFriends: Int {
        room.members.filter { $0.id != currentUserID && $0.isRunning }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            if runningFriends > 0 {
                HStack(spacing: 10) {
                    Image("FriendRestingIcon").resizable().frame(width: 16.8, height: 17.57)
                        .accessibilityHidden(true)
                    Text("친구 \(Text("\(runningFriends)명").font(JourneyFont.labelBold))이 러닝 중")
                        .font(JourneyFont.label).foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                .frame(minWidth: 167, minHeight: 30)
                .background(.white.opacity(0.2), in: Capsule())
                .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1) }
            } else {
                Spacer().frame(height: 30)
            }

            Image("OnboardingRunnerLime").resizable()
                .frame(width: 205, height: 205 * 623 / 618)
                .accessibilityHidden(true)
        }
    }
}

struct JourneyStartButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("러닝 시작하기")
                .font(JourneyFont.bodyBold)
                .foregroundStyle(.black)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 55)
                .background(Color(red: 217.0 / 255, green: 246.0 / 255, blue: 122.0 / 255), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("running.start")
    }
}
