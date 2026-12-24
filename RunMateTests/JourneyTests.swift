import Foundation
import Testing
@testable import RunMate

struct JourneyPositionTests {
    @Test func 서울에서_출발한다() {
        let start = JourneyPosition(totalMeters: 0)
        #expect(start.current == .seoul)
        #expect(start.nextName == "수원")
        #expect(start.segmentMeters == 10_000)
        #expect(start.completedMeters == 0)
    }

    @Test func 기준_거리에_닿는_순간_도착한다() {
        #expect(JourneyPosition(totalMeters: 9_999.9).current == .seoul)
        let suwon = JourneyPosition(totalMeters: 10_000)
        #expect(suwon.current == .suwon)
        #expect(suwon.nextName == "전주")
        #expect(suwon.segmentMeters == 15_000)
        #expect(suwon.completedMeters == 0)
    }

    @Test func 남극_다음은_600km_완주다() {
        let antarctica = JourneyPosition(totalMeters: 550_000)
        #expect(antarctica.current == .antarctica)
        #expect(antarctica.nextName == "완주")
        #expect(antarctica.segmentMeters == 95_000)
        #expect(!antarctica.isFinished)

        let finished = JourneyPosition(totalMeters: 700_000)
        #expect(finished.isFinished)
        #expect(finished.completedMeters == finished.segmentMeters)
    }

    @Test func 이상한_거리는_출발점으로_본다() {
        #expect(JourneyPosition(totalMeters: -5).current == .seoul)
        #expect(JourneyPosition(totalMeters: .nan).current == .seoul)
    }

    @Test func 도시는_12곳이고_거리는_계속_늘어난다() {
        let distances = JourneyLocation.allCases.map(\.cumulativeMeters)
        #expect(distances.count == 12)
        #expect(zip(distances, distances.dropFirst()).allSatisfy(<))
        #expect(distances.last! < JourneyLocation.finishMeters)
    }
}
