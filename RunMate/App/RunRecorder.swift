import Foundation

/// 러닝이 끝나면 기록을 저장하고, 참여한 모든 방의 내 거리에 더한 뒤 서버에 올립니다.
@MainActor
struct RunRecorder: RunRecordSyncing {
    let session: AppSession
    let rooms: RoomStore
    let records: RunRecordStore

    func runDidStart(at date: Date) {
        rooms.setSelfRunning(since: date)
    }

    func runDidUpdate(distanceMeters: Double) {
        rooms.updateSelfRun(meters: distanceMeters)
    }

    func runDidFinish(_ result: RunResult, id: UUID) {
        records.add(result, id: id, roomIDs: rooms.rooms.map(\.id))
        rooms.setSelfRunning(since: nil)
        rooms.updateSelf(nickname: session.profile?.nickname, entries: records.entries)
        Task { await session.sync() }
    }

    func runDidCancel() {
        rooms.setSelfRunning(since: nil)
    }
}
