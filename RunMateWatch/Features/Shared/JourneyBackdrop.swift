import Accelerate
import SwiftUI
import UIKit

/// `JourneyBackground(style: .blurred)`가 까는, 미리 흐리게 그려 둔 배경 한 장과 그 위에 덮을 어둡기입니다.
struct JourneyBackdrop: @unchecked Sendable {
    let assetName: String
    /// 흐리게 만든 일러스트(원본의 절반 해상도). `CGImage`는 만든 뒤 바뀌지 않습니다.
    let image: CGImage
    /// 덮는 막(`dimColor`)의 불투명도. 시안 값 0.18에서 시작해, 밝은 그림일수록 흰 글자가 읽히도록 커집니다.
    let dimming: Double

    /// 시안의 어둡게 덮는 막 색(rgba 25, 25, 25).
    static let dimColor = Color(red: 25 / 255, green: 25 / 255, blue: 25 / 255)
}

/// 흐린 배경을 한 번만 만들고 최근 몇 장을 기억합니다. 같은 장소면 화면이 바뀌어도 다시 만들지 않습니다.
@MainActor
enum JourneyBackdropCache {
    /// 메모리에 둘 장 수. 한 장이 약 0.4MB(215×458px)입니다.
    private static let capacity = 3
    private static var backdrops: [String: JourneyBackdrop] = [:]
    private static var recent: [String] = []
    private static var inFlight: [String: Task<JourneyBackdrop?, Never>] = [:]

    /// 이미 만들어 둔 배경. 없으면 nil(첫 프레임부터 바로 그릴 수 있는지 확인용).
    static func cached(_ assetName: String) -> JourneyBackdrop? {
        backdrops[assetName]
    }

    /// 배경을 돌려줍니다. 처음이면 메인 스레드 밖에서 만들고, 같은 이름의 요청이 겹치면 한 번만 만듭니다.
    /// - Parameter visibleRegion: 화면에 실제로 보이는 그림 영역(0…1, 위가 0). 밝기를 여기서만 잽니다.
    static func backdrop(named assetName: String, visibleRegion: CGRect) async -> JourneyBackdrop? {
        if let cached = backdrops[assetName] {
            markRecent(assetName)
            return cached
        }
        if let running = inFlight[assetName] {
            return await running.value
        }
        let task = Task.detached(priority: .userInitiated) {
            JourneyBackdropRenderer.render(assetName: assetName, visibleRegion: visibleRegion)
        }
        inFlight[assetName] = task
        let result = await task.value
        inFlight[assetName] = nil
        if let result {
            backdrops[assetName] = result
            markRecent(assetName)
        }
        return result
    }

    private static func markRecent(_ assetName: String) {
        recent.removeAll { $0 == assetName }
        recent.append(assetName)
        while recent.count > capacity {
            backdrops[recent.removeFirst()] = nil
        }
    }
}

/// 일러스트를 흐리게 그리고, 흰 글자를 올릴 수 있도록 얼마나 어둡게 덮을지 정합니다.
enum JourneyBackdropRenderer {
    /// 블러 세기(가우시안 σ)를 그림 너비에 대한 비율로 둡니다. 시안: 너비 192pt 그림 위 4.14pt.
    static let blurSigmaPerWidth = 4.14 / 192
    /// 블러 전에 줄이는 배율. 어차피 흐려질 그림이라 티가 나지 않고, 계산과 메모리가 1/4로 줍니다.
    static let workingScale = 0.5
    /// 보이는 영역 중 밝은 쪽 20%까지가 이 상대 휘도 이하가 되게 덮습니다(흰 글자 대비 약 4:1, 글래스 버튼 위 약 3:1).
    static let legibleLuminance = 0.2
    static let brightPercentile = 0.8
    /// 시안 값(0.18)보다 옅게는 덮지 않고, 그림이 죽지 않도록 0.6에서 멈춥니다.
    static let dimmingRange = 0.18...0.6

    static func render(assetName: String, visibleRegion: CGRect) -> JourneyBackdrop? {
        guard let source = UIImage(named: assetName)?.cgImage else { return nil }
        let width = max(Int((Double(source.width) * workingScale).rounded()), 1)
        let height = max(Int((Double(source.height) * workingScale).rounded()), 1)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
              ),
              let pixels = context.data
        else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))

        let rowBytes = context.bytesPerRow
        guard let scratch = malloc(rowBytes * height) else { return nil }
        defer { free(scratch) }
        var image = vImage_Buffer(data: pixels, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)
        var temp = vImage_Buffer(data: scratch, height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: rowBytes)

        // 같은 크기 상자 블러를 세 번 겹치면 가우시안과 거의 같습니다(σ² = 3·(k² − 1) / 12).
        let sigma = blurSigmaPerWidth * Double(width)
        let kernel = boxKernelSize(sigma: sigma)
        let flags = vImage_Flags(kvImageEdgeExtend)
        guard vImageBoxConvolve_ARGB8888(&image, &temp, nil, 0, 0, kernel, kernel, nil, flags) >= 0,
              vImageBoxConvolve_ARGB8888(&temp, &image, nil, 0, 0, kernel, kernel, nil, flags) >= 0,
              vImageBoxConvolve_ARGB8888(&image, &temp, nil, 0, 0, kernel, kernel, nil, flags) >= 0
        else { return nil }
        memcpy(pixels, scratch, rowBytes * height)

        guard let blurred = context.makeImage() else { return nil }
        let bright = brightLuma(pixels: pixels.assumingMemoryBound(to: UInt8.self), width: width, height: height,
                                rowBytes: rowBytes, region: visibleRegion)
        return JourneyBackdrop(assetName: assetName, image: blurred, dimming: dimming(forBrightLuma: bright))
    }

    /// 표준편차 `sigma`(px)인 가우시안에 가까운 상자 크기(홀수).
    private static func boxKernelSize(sigma: Double) -> UInt32 {
        let size = Int((4 * sigma * sigma + 1).squareRoot().rounded())
        return UInt32(max(size | 1, 3))
    }

    /// 보이는 영역에서 밝은 쪽(`brightPercentile`) 픽셀의 루마(감마 인코딩 값, 0…1).
    private static func brightLuma(
        pixels: UnsafeMutablePointer<UInt8>,
        width: Int,
        height: Int,
        rowBytes: Int,
        region: CGRect
    ) -> Double {
        let x0 = min(max(Int(region.minX * CGFloat(width)), 0), width - 1)
        let x1 = min(max(Int(region.maxX * CGFloat(width)), x0 + 1), width)
        let y0 = min(max(Int(region.minY * CGFloat(height)), 0), height - 1)
        let y1 = min(max(Int(region.maxY * CGFloat(height)), y0 + 1), height)

        var histogram = [Int](repeating: 0, count: 256)
        var total = 0
        for y in stride(from: y0, to: y1, by: 2) {
            let row = pixels + y * rowBytes
            for x in stride(from: x0, to: x1, by: 2) {
                // 픽셀 순서 A, R, G, B
                let red = Int(row[x * 4 + 1]), green = Int(row[x * 4 + 2]), blue = Int(row[x * 4 + 3])
                histogram[(2_126 * red + 7_152 * green + 722 * blue) / 10_000] += 1
                total += 1
            }
        }
        let threshold = Int(Double(total) * brightPercentile)
        var accumulated = 0
        for (level, count) in histogram.enumerated() {
            accumulated += count
            if accumulated >= threshold { return Double(level) / 255 }
        }
        return 1
    }

    /// 막을 덮은 뒤 밝은 쪽 루마가 `legibleLuminance`(선형) 이하가 되는 최소 불투명도.
    /// 화면 합성은 감마 인코딩 값 위에서 일어나므로: 결과 = 루마 × (1 − a) + 막 색 × a.
    static func dimming(forBrightLuma luma: Double) -> Double {
        let target = encodedSRGB(legibleLuminance)
        let dim = 25.0 / 255
        guard luma > target else { return dimmingRange.lowerBound }
        let alpha = (luma - target) / (luma - dim)
        return min(max(alpha, dimmingRange.lowerBound), dimmingRange.upperBound)
    }

    private static func encodedSRGB(_ linear: Double) -> Double {
        linear <= 0.003_130_8 ? linear * 12.92 : 1.055 * pow(linear, 1 / 2.4) - 0.055
    }
}
