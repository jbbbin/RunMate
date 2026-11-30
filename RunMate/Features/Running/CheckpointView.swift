import SwiftUI

/// 체크포인트에 도착했을 때 러닝 화면 위에 뜨는 축하 화면. 캐릭터 둘이 점프합니다.
///
/// 이 화면이 떠 있는 동안에도 러닝은 계속 기록됩니다.
struct CheckpointView: View {
    /// 도착한 체크포인트 이름. 예: "수원"
    let placeName: String
    let onConfirm: () -> Void

    @State private var showsConfetti = false

    var body: some View {
        // 축하 묶음은 시안의 위치 그대로, 화면 한가운데를 기준으로 놓습니다.
        ZStack {
            Image("RunConfetti")
                .resizable()
                .frame(width: 394, height: 394)
                .scaleEffect(showsConfetti ? 1 : 0.6)
                .opacity(showsConfetti ? 1 : 0)
                .offset(y: -22)
                .accessibilityHidden(true)

            jumpers
                .offset(CharacterJumpLayout.centerOffset)

            VStack(spacing: 14) {
                Text("축하해요!")
                    .font(RunFont.regular(20, relativeTo: .title3))
                Text("\(placeName) 도착!")
                    .font(RunFont.bold(36, relativeTo: .largeTitle))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .offset(y: -135)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            RunBottomBar {
                Button("확인", action: onConfirm)
                    .buttonStyle(RunButtonStyle(kind: .solid))
                    .accessibilityIdentifier("run.checkpoint.confirm")
            }
            .padding(.horizontal, 13)
        }
        .sensoryFeedback(.success, trigger: showsConfetti)
        .onAppear {
            withAnimation(.spring(duration: 0.6, bounce: 0.3)) { showsConfetti = true }
        }
        .onDisappear {
            // 점프 프레임은 이 화면에서만 쓰므로 메모리를 돌려줍니다.
            CharacterFrameCache.release(.jump(.yellow))
            CharacterFrameCache.release(.jump(.blue))
        }
    }

    /// 나란히 점프하는 두 캐릭터. 똑같이 움직이면 어색해서 파란 모자는 조금 늦게 뜁니다.
    private var jumpers: some View {
        HStack(spacing: CharacterJumpLayout.spacing) {
            CharacterAnimationView(animation: .jump(.yellow))
                .frame(width: CharacterJumpLayout.frameSize.width, height: CharacterJumpLayout.frameSize.height)
            CharacterAnimationView(animation: .jump(.blue), startFrame: CharacterJumpLayout.blueStartFrame)
                .frame(width: CharacterJumpLayout.frameSize.width, height: CharacterJumpLayout.frameSize.height)
        }
    }
}

/// 점프 프레임을 화면에 놓는 크기. 에셋(`CharacterJump`)을 다시 뽑으면 여기도 맞춰야 합니다.
///
/// 지금 프레임은 304×384px이고, 서 있는 캐릭터는 그 안에서 키 322px, 발끝이 아래에서 11px 위,
/// 몸 중심이 프레임 중심보다 10px 오른쪽(모자 챙 때문)에 있습니다.
/// 시안의 서 있는 키 168pt에 맞추려고 0.522배로 놓습니다.
enum CharacterJumpLayout {
    /// 캐릭터 한 명의 프레임이 화면에서 차지하는 크기(pt).
    static let frameSize = CGSize(width: 158.6, height: 200.4)
    /// 두 프레임 사이 간격(pt). 시안에서 두 캐릭터의 중심은 148pt 떨어져 있습니다.
    static let spacing: CGFloat = -10.6
    /// 화면 한가운데에서 두 프레임 묶음의 중심까지의 거리(pt). 서 있을 때 발이 시안의 위치에 오도록 맞춘 값입니다.
    static let centerOffset = CGSize(width: -4, height: 35.5)
    /// 파란 모자 캐릭터가 시작하는 프레임. 한 바퀴(56장)의 1/4쯤 늦게 뜁니다.
    static let blueStartFrame = 42
}

#Preview {
    CheckpointView(placeName: "사하라 사막", onConfirm: {})
        .background { RunBackdrop(imageName: "SeoulRunning", style: .blurred) }
}
