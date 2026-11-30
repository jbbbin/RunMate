import SwiftUI
import UIKit

/// 캐릭터 모자 색.
enum CharacterColor: String, CaseIterable, Sendable {
    case yellow = "Y"
    case blue = "B"
}

/// 캐릭터 동작. 동작마다 에셋에 PNG가 순서대로 들어 있습니다(예: `character_run_Y_01`, `_02`, …).
enum CharacterAnimation: Hashable, Sendable {
    /// 달리기. 러닝 화면에서 계속 반복합니다.
    case run(CharacterColor)
    /// 제자리 점프. 체크포인트 도착 화면에서 씁니다.
    case jump(CharacterColor)

    /// 원본 애니메이션의 프레임 속도. 장을 건너뛰면 동작이 끊겨 보여서 그대로 재생합니다.
    static let framesPerSecond: Double = 30

    func assetName(frame index: Int) -> String {
        let prefix: String
        switch self {
        case .run(let color): prefix = "character_run_\(color.rawValue)_"
        case .jump(let color): prefix = "character_jump_\(color.rawValue)_"
        }
        return prefix + String(format: "%02d", index + 1)
    }
}

/// 캐릭터 동작을 반복 재생합니다.
///
/// 프레임마다 다시 그려지는 것은 이 뷰 안의 이미지 한 장뿐이고, 배경·글자는 건드리지 않습니다.
/// PNG는 백그라운드에서 미리 풀어 두어(`CharacterFrameCache`) 재생 중에 버벅이지 않습니다.
struct CharacterAnimationView: View {
    let animation: CharacterAnimation
    /// `false`면 마지막으로 보인 장면에서 멈춥니다(일시정지).
    var isPlaying = true
    /// 몇 번째 장부터 시작할지. 여러 캐릭터가 똑같이 움직이지 않게 어긋나게 할 때 씁니다.
    var startFrame = 0

    @Environment(\.scenePhase) private var scenePhase
    /// 다 풀린 프레임들. 준비되기 전에는 비어 있고, 그동안은 첫 장만 보여 줍니다.
    @State private var frames: [Image] = []
    /// 지금 몇 번째 장인지. 화면을 다시 그리게 만들 값이 아니라서 참조 타입으로 들고 있습니다.
    @State private var playhead = FramePlayhead()

    var body: some View {
        Group {
            if frames.isEmpty {
                Image(animation.assetName(frame: startFrame)).characterFrame()
            } else {
                // 멈출 때는 `paused`로 시간표 자체를 세워서 마지막 장면이 그대로 남습니다. 앱이 가려진 동안에도 쉽니다.
                TimelineView(.animation(
                    minimumInterval: 1 / CharacterAnimation.framesPerSecond,
                    paused: !isPlaying || scenePhase != .active
                )) { context in
                    let frame = playhead.advance(to: context.date, frameCount: frames.count)
                    frames[(frame + startFrame) % frames.count].characterFrame()
                }
            }
        }
        .task(id: animation) {
            frames = await CharacterFrameCache.frames(for: animation)
        }
        .accessibilityHidden(true)
    }
}

/// 애니메이션의 재생 위치.
///
/// 절대 시각으로 프레임 번호를 구하면(`floor(시각 × 30)`) 화면 갱신이 프레임 경계 근처에 걸릴 때
/// 같은 장이 두 번 나오고 다음 장을 건너뛰어 덜컥거립니다. 그래서 첫 갱신을 기준으로 삼고
/// "기준에서 몇 장 지났는지"를 반올림으로 셉니다. 갱신 시각이 조금 흔들려도 한 장씩 순서대로 넘어갑니다.
final class FramePlayhead {
    /// 갱신이 이만큼 끊겼다 다시 오면(일시정지·화면 이탈) 보이던 장면에서 이어서 시작합니다.
    private static let resyncGap: TimeInterval = 0.25

    private var anchor: Date?
    private var anchorFrame = 0
    private var lastDate: Date?
    private var frame = 0

    /// `date`에 보여 줄 프레임 번호(0부터). 같은 `date`로 여러 번 불러도 결과가 같습니다.
    func advance(to date: Date, frameCount: Int) -> Int {
        guard frameCount > 0 else { return 0 }
        if let anchor, let lastDate, date >= lastDate, date.timeIntervalSince(lastDate) < Self.resyncGap {
            let steps = (date.timeIntervalSince(anchor) * CharacterAnimation.framesPerSecond).rounded()
            frame = Int((Double(anchorFrame) + steps).truncatingRemainder(dividingBy: Double(frameCount)))
        } else {
            anchor = date
            anchorFrame = frame
        }
        lastDate = date
        return min(frame, frameCount - 1)
    }
}

private extension Image {
    /// 캐릭터 한 장을 주어진 틀 안에 비율대로 맞춥니다.
    func characterFrame() -> some View {
        resizable().interpolation(.medium).scaledToFit()
    }
}

/// 캐릭터 프레임을 한 번만 읽고 풀어 두는 캐시입니다.
///
/// `Image("이름")`은 처음 그릴 때에야 PNG를 풀기 때문에, 그대로 쓰면 첫 바퀴가 버벅입니다.
/// 여기서는 백그라운드에서 미리 풀어 비트맵으로 들고 있습니다.
/// 달리기는 러닝 내내 쓰므로 계속 들고 있고, 잠깐 쓰는 동작은 `release`로 메모리를 돌려줍니다.
@MainActor
enum CharacterFrameCache {
    /// 한 동작에 들어갈 수 있는 프레임 수의 상한. 에셋에서 번호가 끊길 때까지 읽되 이 수는 넘지 않습니다.
    nonisolated private static let maximumFrames = 240

    private static var loads: [CharacterAnimation: Task<[UIImage], Never>] = [:]

    /// 해당 동작의 프레임 전체. 처음 부를 때만 풀고, 그 뒤로는 같은 결과를 바로 돌려줍니다.
    static func frames(for animation: CharacterAnimation) async -> [Image] {
        let load = loads[animation] ?? Task.detached(priority: .userInitiated) { decodeFrames(of: animation) }
        loads[animation] = load
        return await load.value.map { Image(uiImage: $0) }
    }

    /// 더 쓰지 않는 동작의 프레임을 버립니다.
    static func release(_ animation: CharacterAnimation) {
        loads[animation]?.cancel()
        loads[animation] = nil
    }

    nonisolated private static func decodeFrames(of animation: CharacterAnimation) -> [UIImage] {
        var frames: [UIImage] = []
        for index in 0..<maximumFrames {
            guard !Task.isCancelled, let image = UIImage(named: animation.assetName(frame: index)) else { break }
            // 화면에 바로 올릴 수 있는 비트맵으로 미리 풉니다. 실패하면 원본을 쓰고, 그 경우 처음 그릴 때 풀립니다.
            frames.append(image.preparingForDisplay() ?? image)
        }
        return frames
    }
}

#Preview("달리기") {
    HStack {
        CharacterAnimationView(animation: .run(.yellow))
        CharacterAnimationView(animation: .run(.blue))
    }
    .frame(height: 200)
    .background(.gray)
}

#Preview("점프") {
    HStack {
        CharacterAnimationView(animation: .jump(.yellow))
        CharacterAnimationView(animation: .jump(.blue), startFrame: 10)
    }
    .frame(height: 240)
    .background(.gray)
}
