import Foundation
import Testing
@testable import RunMate

struct RunStatisticsTests {
    private let calendar: Calendar = {
        var calendar = Calendar.running
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func run(_ meters: Double, from start: Date, to end: Date, heartRate: Double? = nil, minutes: [Double]? = nil) -> RunRecord {
        RunRecord(
            id: UUID().uuidString, userID: "me", distanceMeters: meters,
            durationSeconds: Int(end.timeIntervalSince(start)), startedAt: start, finishedAt: end,
            averageHeartRate: heartRate, minuteMeters: minutes
        )
    }

    private func statistics(_ records: [RunRecord], _ period: RunPeriod, _ date: Date) -> RunStatistics {
        RunStatistics(records: records, period: period, date: date, calendar: calendar)
    }

    @Test func 자정을_넘긴_러닝은_끝난_날에_한_번만_들어간다() {
        let records = [run(6_000, from: date(12, 23, 23, 30), to: date(12, 24, 0, 30))]
        #expect(statistics(records, .daily, date(12, 23, 12)).distanceMeters == 0)

        let finishDay = statistics(records, .daily, date(12, 24, 12))
        #expect(finishDay.distanceMeters == 6_000)
    }

    @Test func 자정에_딱_끝난_러닝은_새_날에만_들어간다() {
        let records = [run(1_000, from: date(12, 23, 23, 50), to: date(12, 24))]
        #expect(statistics(records, .daily, date(12, 23, 12)).distanceMeters == 0)
        #expect(statistics(records, .daily, date(12, 24, 12)).distanceMeters == 1_000)
    }

    @Test(arguments: RunPeriod.allCases) func 막대를_모두_더하면_총거리와_같다(period: RunPeriod) {
        let records = [
            run(5_200, from: date(12, 24, 7, 40), to: date(12, 24, 8, 10)),
            run(3_000, from: date(12, 21, 20), to: date(12, 21, 20, 20)),
            run(9_000, from: date(12, 1, 6), to: date(12, 1, 7)),
            run(2_500, from: date(3, 2, 6), to: date(3, 2, 6, 15))
        ]
        let result = statistics(records, period, date(12, 24, 12))
        let bars = result.buckets.reduce(0) { $0 + $1.distanceMeters }
        #expect(abs(bars - result.distanceMeters) < 0.01)
        let expected: [RunPeriod: Double] = [.daily: 5_200, .weekly: 8_200, .monthly: 17_200, .yearly: 19_700]
        #expect(result.distanceMeters == expected[period])
    }

    @Test func 일간_그래프는_달린_시간을_이어_붙여_나눈다() {
        // 49분 36초: 디자인과 같이 10분씩 다섯 칸, 맨 끝에는 총 시간.
        let first = run(3_000, from: date(12, 24, 7), to: date(12, 24, 7, 20))
        let secondStart = date(12, 24, 20)
        let second = run(2_960, from: secondStart, to: secondStart.addingTimeInterval(29 * 60 + 36))
        let result = statistics([second, first], .daily, date(12, 24, 12))
        #expect(result.axisLabels == ["0", "10", "20", "30", "40", "49:36"])
        #expect(result.buckets.map { Int($0.distanceMeters.rounded()) } == [1_500, 1_500, 1_000, 1_000, 960])
    }

    @Test func 일분_기록이_있으면_빨랐던_때가_그래프에_보인다() {
        let start = date(12, 24, 7)
        let record = run(600, from: start, to: start.addingTimeInterval(150), minutes: [100, 400, 100])
        let result = statistics([record], .daily, start)
        #expect(result.axisLabels == ["0", "1", "2", "2:30"])
        #expect(result.buckets.map(\.distanceMeters) == [100, 400, 100])
    }

    @Test func 한_시간이_넘으면_간격을_넓힌다() {
        let start = date(12, 24, 7)
        let result = statistics([run(12_000, from: start, to: start.addingTimeInterval(7_500))], .daily, start)
        #expect(result.axisLabels == ["0", "30", "60", "90", "120", "2:05:00"])
    }

    @Test func 러닝_중_거리를_일분씩_나눠_모은다() {
        var splits = RunSplits()
        splits.add(elapsed: 30, meters: 100)
        splits.add(elapsed: 90, meters: 300)
        // 소식이 한참 끊겨도 그 사이를 고르게 나눕니다.
        splits.add(elapsed: 210, meters: 700)
        #expect(splits.minuteMeters.map { Int($0.rounded()) } == [200, 200, 200, 100])
        #expect(RunSplits().minuteMeters.isEmpty)
    }

    @Test func 평균_심박수는_달린_시간만큼_반영하고_없으면_비운다() {
        let start = date(12, 24, 7)
        let short = run(1_000, from: start, to: start.addingTimeInterval(600), heartRate: 120)
        let long = run(5_000, from: start, to: start.addingTimeInterval(1_800), heartRate: 160)
        let unknown = run(5_000, from: start, to: start.addingTimeInterval(1_800))
        #expect(statistics([short, long, unknown], .daily, start).averageHeartRate == 150)
        #expect(statistics([unknown], .daily, start).averageHeartRate == nil)
        #expect(statistics([], .daily, start).paceSecondsPerKilometer == nil)
    }

    @Test func 두_달에_걸친_주는_월요일이_있는_달로_부른다() {
        #expect(calendar.weekOfMonth(for: date(8, 1)) == (2026, 7, 4))
        #expect(calendar.weekOfMonth(for: date(8, 3)) == (2026, 8, 1))
    }
}
