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

    private func run(_ meters: Double, from start: Date, to end: Date, heartRate: Double? = nil) -> RunRecord {
        RunRecord(
            id: UUID().uuidString, userID: "me", distanceMeters: meters,
            durationSeconds: Int(end.timeIntervalSince(start)), startedAt: start, finishedAt: end,
            averageHeartRate: heartRate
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
        #expect(finishDay.buckets.count == 24)
        #expect(abs(finishDay.buckets[23].distanceMeters - 3_000) < 0.01)
        #expect(abs(finishDay.buckets[0].distanceMeters - 3_000) < 0.01)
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
