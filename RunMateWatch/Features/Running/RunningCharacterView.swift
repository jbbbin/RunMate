import SwiftUI
import UIKit

/// 달리는 캐릭터. 에셋의 PNG 22장(`character_run_Y_01`…`_22`, 원본 30fps)을 순서대로 넘겨 재생합니다.
///
/// 배터리를 위해 지킨 것들:
/// - 프레임마다 다시 그려지는 것은 이 뷰 안의 `TimelineView` 내용(이미지 한 장)뿐입니다. 배경·글자는 건드리지 않습니다.
/// - 원본과 같은 30fps로 22장을 모두 보여줍니다. 장을 건너뛰면(15fps) 동작이 뚝뚝 끊겨 보입니다.
/// - PNG는 한 번만 디코드해 메모리에 들고 있습니다(`CharacterRunFrameCache`).
/// - 손목을 내린 상태(Always On)에서는 재생하지 않고 가만히 선 한 장만 보여줍니다.
struct RunningCharacterView: View {
    /// 캐릭터 모자 색. 지금은 노랑을 쓰고, 나중에 iPhone 앱에서 고른 캐릭터로 바뀝니다.
    enum CapColor: String, CaseIterable, Sendable {
        case yellow = "Y"
        case blue = "B"
    }

    var color: CapColor = .yellow
    /// true면 달리고, false면 마지막으로 보인 프레임에서 멈춥니다(일시정지·화면 밖).
    var isRunning: Bool = true

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    /// 디코드가 끝난 프레임들. 준비되기 전에는 비어 있고, 그동안은 첫 장만 보여줍니다.
    @State private var frames: [Image] = []
    /// 지금 몇 번째 장을 보여주는지. 화면을 다시 그리게 만들 값이 아니라서 참조 타입으로 들고 있습니다.
    @State private var playhead = CharacterRunPlayhead()

    var body: some View {
        Group {
            if isLuminanceReduced || frames.isEmpty {
                // Always On이거나 아직 프레임을 읽는 중: 움직임 없이 첫 장.
                (frames.first ?? Image(CharacterRunAnimation.assetName(color: color, index: 0)))
                    .characterFrame()
            } else {
                // 멈춰 있을 때는 `paused`로 시간표 자체를 세워서, 마지막 프레임이 그대로 남습니다.
                TimelineView(.animation(minimumInterval: CharacterRunAnimation.frameInterval, paused: !isRunning)) { context in
                    frames[playhead.advance(to: context.date, frameCount: frames.count)]
                        .characterFrame()
                }
            }
        }
        .task(id: color) {
            frames = await CharacterRunFrameCache.frames(for: color)
        }
        .accessibilityHidden(true)
    }
}

/// 달리기 애니메이션의 숫자들(프레임 수·속도)과 프레임 번호 계산. 화면과 무관한 순수 계산입니다.
enum CharacterRunAnimation {
    /// 에셋에 들어 있는 한 바퀴의 프레임 수.
    static let frameCount = 22
    /// 원본 영상의 프레임 속도.
    static let sourceFramesPerSecond: Double = 30
    /// 재생 속도. 원본 그대로라 22장이 0.73초에 한 바퀴 돕니다.
    static let framesPerSecond: Double = sourceFramesPerSecond
    static var frameInterval: TimeInterval { 1 / framesPerSecond }

    static func assetName(color: RunningCharacterView.CapColor, index: Int) -> String {
        "character_run_\(color.rawValue)_" + String(format: "%02d", index + 1)
    }
}

/// 달리기 애니메이션의 재생 위치.
///
/// 절대 시각으로 프레임 번호를 구하면(`floor(시각 × 30)`) 틱이 프레임 경계 근처에 걸릴 때
/// 같은 장이 두 번 나오고 다음 장을 건너뛰어 덜컥거립니다. 그래서 첫 틱을 기준으로 삼고
/// "기준에서 몇 장 지났는지"를 반올림으로 셉니다. 틱이 조금 흔들려도 한 장씩 순서대로 넘어갑니다.
final class CharacterRunPlayhead {
    /// 틱이 이만큼 끊겼다 다시 오면(일시정지·화면 이탈) 보이던 장면에서 이어서 시작합니다.
    private static let resyncGap: TimeInterval = 0.25

    private var anchor: Date?
    private var anchorFrame = 0
    private var lastDate: Date?
    private var frame = 0

    /// `date`에 보여줄 프레임 번호(0부터). 같은 `date`로 여러 번 불러도 결과가 같습니다.
    func advance(to date: Date, frameCount: Int) -> Int {
        guard frameCount > 0 else { return 0 }
        if let anchor, let lastDate, date >= lastDate, date.timeIntervalSince(lastDate) < Self.resyncGap {
            // 실기기 워치(arm64_32)는 `Int`가 32비트라, 나머지를 구할 때까지 `Double`로 둡니다.
            let steps = (date.timeIntervalSince(anchor) * CharacterRunAnimation.framesPerSecond).rounded()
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
        resizable()
            .interpolation(.medium)
            .scaledToFit()
    }
}

/// 캐릭터 프레임을 한 번만 읽고 디코드해 두는 캐시입니다.
///
/// `Image("이름")`은 처음 그릴 때에야 PNG를 풀기 때문에, 그대로 쓰면 첫 바퀴가 버벅이고
/// 시스템이 캐시를 비울 때마다 다시 풉니다. 여기서는 백그라운드에서 미리 풀어 비트맵으로 계속 들고 있습니다.
/// 색 하나에 약 4MB(204×240px × 22장)입니다.
@MainActor
enum CharacterRunFrameCache {
    private static var loads: [RunningCharacterView.CapColor: Task<[UIImage], Never>] = [:]

    /// 해당 색의 프레임 전체. 처음 부를 때만 디코드하고, 그 뒤로는 같은 결과를 바로 돌려줍니다.
    static func frames(for color: RunningCharacterView.CapColor) async -> [Image] {
        let load = loads[color] ?? Task.detached(priority: .userInitiated) { decodeFrames(color: color) }
        loads[color] = load
        return await load.value.map { Image(uiImage: $0) }
    }

    nonisolated private static func decodeFrames(color: RunningCharacterView.CapColor) -> [UIImage] {
        (0..<CharacterRunAnimation.frameCount).compactMap { index in
            UIImage(named: CharacterRunAnimation.assetName(color: color, index: index)).map(decoded)
        }
    }

    /// PNG를 화면에 바로 올릴 수 있는 비트맵으로 미리 풉니다. (watchOS에는 `preparingForDisplay()`가 없습니다.)
    /// 실패하면 원본을 그대로 돌려주고, 그 경우에는 처음 그릴 때 풀립니다.
    nonisolated private static func decoded(_ image: UIImage) -> UIImage {
        guard let source = image.cgImage,
              let context = CGContext(
                  data: nil,
                  width: source.width,
                  height: source.height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else { return image }
        context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
        guard let bitmap = context.makeImage() else { return image }
        return UIImage(cgImage: bitmap, scale: image.scale, orientation: image.imageOrientation)
    }
}

#Preview("달리는 중") {
    HStack {
        RunningCharacterView(color: .yellow)
        RunningCharacterView(color: .blue)
    }
    .frame(height: 100)
}

#Preview("멈춤") {
    RunningCharacterView(isRunning: false)
        .frame(height: 100)
}
