import Foundation

/// 통계와 랭킹에서 고르는 기간.
enum RunPeriod: String, CaseIterable, Identifiable {
    case daily = "일간"
    case weekly = "주간"
    case monthly = "월간"
    case yearly = "연간"

    var id: Self { self }

    var component: Calendar.Component {
        switch self {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        case .yearly: .year
        }
    }

    /// `date`가 들어 있는 하루, 한 주, 한 달, 한 해.
    func interval(containing date: Date, calendar: Calendar = .running) -> DateInterval {
        calendar.dateInterval(of: component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 86_400)
    }
}

extension Calendar {
    /// 통계와 랭킹이 함께 쓰는 달력. 현지 시간이고 한 주는 월요일에 시작합니다.
    static var running: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ko_KR")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    /// `date`가 든 주를 "몇 년 몇 월 몇 주차"로 부를 때의 숫자.
    /// 두 달에 걸친 주는 월요일이 있는 달로 셉니다. 그래야 서로 다른 두 주가 같은 이름을 갖지 않습니다.
    func weekOfMonth(for date: Date) -> (year: Int, month: Int, week: Int) {
        let monday = dateInterval(of: .weekOfYear, for: date)?.start ?? date
        let parts = dateComponents([.year, .month, .day], from: monday)
        return (parts.year ?? 0, parts.month ?? 1, ((parts.day ?? 1) - 1) / 7 + 1)
    }
}

extension [RunRecord] {
    /// 이 기간에 끝난 기록. 자정에 딱 맞춰 끝난 러닝은 새 날에만 넣습니다.
    func finished(in interval: DateInterval) -> [RunRecord] {
        filter { $0.finishedAt >= interval.start && $0.finishedAt < interval.end }
    }

    var totalMeters: Double { reduce(0) { $0 + $1.validMeters } }
}

private extension RunRecord {
    /// 잘못 저장된 거리가 합계를 망치지 않게 합니다.
    var validMeters: Double { distanceMeters.isFinite ? Swift.max(distanceMeters, 0) : 0 }

    /// 달린 시간(초) 구간마다의 거리. 1분 기록이 없으면 처음부터 끝까지 같은 속도로 달렸다고 봅니다.
    /// 다 더하면 `validMeters`와 같습니다.
    var parts: [(start: Double, end: Double, meters: Double)] {
        let duration = Double(Swift.max(durationSeconds, 0))
        let minutes = (minuteMeters ?? []).map { $0.isFinite ? Swift.max($0, 0) : 0 }
        let sum = minutes.reduce(0, +)
        guard sum > 0 else { return [(0, duration, validMeters)] }
        return minutes.enumerated().map { index, meters in
            let end = index == minutes.count - 1 ? duration : Double(index + 1) * 60
            return (Double(index) * 60, end, validMeters * meters / sum)
        }
    }
}

/// 한 기간의 러닝 통계. 화면과 상관없이 계산만 합니다.
///
/// 러닝은 끝난 날의 기록입니다. 자정을 넘긴 러닝도 거리와 시간을 나누지 않고 모두 끝난 날에 더합니다.
/// 랭킹도 같은 기준이라 두 화면의 숫자가 어긋나지 않습니다.
struct RunStatistics {
    /// 차트의 막대 하나.
    struct Bucket: Identifiable, Equatable {
        let label: String
        let distanceMeters: Double
        var id: String { label }
    }

    let period: RunPeriod
    let interval: DateInterval
    /// 이 기간에 끝난 기록.
    let records: [RunRecord]
    /// 막대를 모두 더하면 항상 `distanceMeters`와 같습니다.
    let buckets: [Bucket]
    /// 일간 그래프의 가로축. 막대 사이 경계마다 달린 시간(분)을 적고, 맨 끝에는 총 러닝 시간을 적습니다.
    /// 일간이 아니면 비어 있고 막대 이름을 그대로 씁니다.
    let axisLabels: [String]

    init(records: [RunRecord], period: RunPeriod, date: Date, calendar: Calendar = .running) {
        let interval = period.interval(containing: date, calendar: calendar)
        let records = records.finished(in: interval)
        self.period = period
        self.interval = interval
        self.records = records
        if period == .daily {
            (buckets, axisLabels) = Self.elapsedBuckets(records)
        } else {
            buckets = Self.dateBuckets(records, period: period, interval: interval, calendar: calendar)
            axisLabels = []
        }
    }

    var distanceMeters: Double { records.totalMeters }

    var durationSeconds: Int { records.reduce(0) { $0 + max($1.durationSeconds, 0) } }

    /// 1km를 달리는 데 걸린 평균 시간(초). 거리나 시간이 없는 기록은 뺍니다.
    var paceSecondsPerKilometer: Double? {
        let valid = records.filter { $0.validMeters > 0 && $0.durationSeconds > 0 }
        guard !valid.isEmpty else { return nil }
        return Double(valid.reduce(0) { $0 + $1.durationSeconds }) / (valid.totalMeters / 1_000)
    }

    /// 분당 평균 심박수. 오래 달린 기록일수록 크게 반영하고, 심박수가 없는 기록은 뺍니다.
    var averageHeartRate: Double? {
        var beats = 0.0
        var seconds = 0.0
        for record in records where record.durationSeconds > 0 {
            guard let rate = record.averageHeartRate, rate.isFinite, rate > 0 else { continue }
            beats += rate * Double(record.durationSeconds)
            seconds += Double(record.durationSeconds)
        }
        return seconds > 0 ? beats / seconds : nil
    }

    /// 그날 달린 시간을 처음부터 이어 붙여 같은 길이로 나눕니다. 여러 번 달렸으면 먼저 달린 것부터 이어집니다.
    /// 쉬거나 달리지 않은 시간은 들어가지 않습니다.
    private static func elapsedBuckets(_ records: [RunRecord]) -> (buckets: [Bucket], axisLabels: [String]) {
        let records = records.sorted { $0.startedAt < $1.startedAt }
        let total = records.reduce(0) { $0 + max($1.durationSeconds, 0) }
        guard !records.isEmpty else { return ([], []) }
        // 막대가 6개를 넘지 않는 가장 짧은 간격(분).
        let step = [1, 2, 5, 10, 20, 30, 60, 120, 240].first { $0 * 60 * 6 >= total } ?? 480
        let stepSeconds = Double(step * 60)
        let count = max(Int((Double(total) / stepSeconds).rounded(.up)), 1)
        var meters = Array(repeating: 0.0, count: count)

        var offset = 0.0
        for record in records {
            let duration = Double(max(record.durationSeconds, 0))
            for part in record.parts {
                let start = offset + min(part.start, duration)
                let end = offset + min(part.end, duration)
                for index in min(Int(start / stepSeconds), count - 1)..<count {
                    let from = max(start, Double(index) * stepSeconds)
                    let to = min(end, Double(index + 1) * stepSeconds)
                    if end <= start {
                        meters[index] += part.meters
                        break
                    }
                    guard to > from else { break }
                    meters[index] += part.meters * (to - from) / (end - start)
                }
            }
            offset += duration
        }
        let buckets = meters.enumerated().map {
            Bucket(label: "\($0.offset * step)~\(($0.offset + 1) * step)분", distanceMeters: $0.element)
        }
        let end = total >= 3_600
            ? String(format: "%d:%02d:%02d", total / 3_600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
        return (buckets, (0..<count).map { "\($0 * step)" } + [end])
    }

    /// 주간은 요일, 월간은 주, 연간은 달로 나눕니다. 월간의 첫 주와 마지막 주에는 그 달의 날짜만 들어갑니다.
    private static func dateBuckets(
        _ records: [RunRecord], period: RunPeriod, interval: DateInterval, calendar: Calendar
    ) -> [Bucket] {
        let unit: Calendar.Component = switch period {
        case .daily, .weekly: .day
        case .monthly: .weekOfYear
        case .yearly: .month
        }
        var buckets: [Bucket] = []
        var start = interval.start
        while start < interval.end {
            let end = calendar.dateInterval(of: unit, for: start)?.end ?? interval.end
            let number = buckets.count + 1
            let label = switch period {
            case .daily, .weekly: ["월", "화", "수", "목", "금", "토", "일"][min(buckets.count, 6)]
            case .monthly: "\(number)주"
            case .yearly: "\(number)"
            }
            let bucket = DateInterval(start: start, end: min(end, interval.end))
            buckets.append(Bucket(label: label, distanceMeters: records.finished(in: bucket).totalMeters))
            start = bucket.end
        }
        return buckets
    }
}
