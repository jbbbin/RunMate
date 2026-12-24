import Foundation

/// 러닝 중 1분마다 달린 거리를 모읍니다. 일간 그래프에서 언제 빨랐는지 보여 주는 데 씁니다.
///
/// 거리 소식은 불규칙하게 옵니다. 소식 사이는 같은 속도로 달렸다고 보고 1분 단위로 나눕니다.
struct RunSplits: Equatable {
    /// 1분, 2분, 3분 … 이 지난 순간까지의 누적 거리(m).
    private var marks: [Double] = []
    private var lastElapsed: TimeInterval = 0
    private var lastMeters: Double = 0

    /// - Parameters:
    ///   - elapsed: 일시정지를 뺀 러닝 시간(초).
    ///   - meters: 그때까지의 누적 거리(m).
    mutating func add(elapsed: TimeInterval, meters: Double) {
        guard elapsed.isFinite, meters.isFinite, elapsed >= lastElapsed else { return }
        let meters = max(meters, lastMeters)
        while Double(marks.count + 1) * 60 <= elapsed {
            let time = Double(marks.count + 1) * 60
            let ratio = elapsed > lastElapsed ? (time - lastElapsed) / (elapsed - lastElapsed) : 1
            marks.append(lastMeters + (meters - lastMeters) * min(max(ratio, 0), 1))
        }
        lastElapsed = elapsed
        lastMeters = meters
    }

    /// 1분마다 달린 거리(m). 마지막 값은 1분이 안 될 수 있습니다.
    var minuteMeters: [Double] {
        var values = zip(marks, [0] + marks).map { $0 - $1 }
        if lastElapsed > Double(marks.count) * 60 { values.append(lastMeters - (marks.last ?? 0)) }
        return values
    }
}
