import SwiftUI

private struct RankedRoomMember: Identifiable {
    let member: RoomMember
    let rank: Int
    /// 이 기간에 달린 거리(m). 기록을 아직 받아올 수 없는 멤버는 `nil`입니다.
    let distanceMeters: Double?
    let progress: Double

    var id: String { member.id }
}

struct RoomRankingView: View {
    @Environment(RunRecordStore.self) private var recordStore: RunRecordStore?
    @Environment(RoomStore.self) private var rooms: RoomStore?

    private let initialRoom: JourneyRoom
    private let injectedRecords: [RunRecord]?
    private let injectedDate: Date?
    private let calendar = Calendar.running

    @State private var selectedPeriod: RunPeriod
    @State private var periodOffset = 0
    @State private var friendRecords: FriendRecords?
    @State private var didFailToLoad = false
    @State private var retryCount = 0

    /// 서버에서 받은 친구들의 기록과 그 기간. 기간을 바꾼 직후에 예전 기간의 숫자를 보여 주지 않게 함께 기억합니다.
    private struct FriendRecords {
        let interval: DateInterval
        let records: [RunRecord]
    }

    /// 이 값이 바뀌면 친구 기록을 다시 받습니다. 친구가 러닝을 끝내 거리가 늘었을 때도 바뀝니다.
    private struct LoadKey: Equatable {
        let interval: DateInterval
        let friendMeters: Double
        let retryCount: Int
    }

    /// `records`에는 모든 멤버의 기록을 넣습니다. 넣지 않으면 내 기록은 기기에서, 친구 기록은 서버에서 가져옵니다.
    init(
        room: JourneyRoom,
        records: [RunRecord]? = nil,
        referenceDate: Date? = nil,
        initialPeriod: RunPeriod = .weekly
    ) {
        initialRoom = room
        injectedRecords = records
        injectedDate = referenceDate
        _selectedPeriod = State(initialValue: initialPeriod)
        Self.styleSegmentedControl
    }

    private var room: JourneyRoom {
        rooms?.rooms.first { $0.id == initialRoom.id } ?? initialRoom
    }

    private var loadKey: LoadKey {
        LoadKey(
            interval: displayedInterval,
            friendMeters: room.members.reduce(0) { $0 + ($1.id == RoomStore.selfID ? 0 : $1.distanceMeters ?? 0) },
            retryCount: retryCount
        )
    }

    private var displayedInterval: DateInterval {
        let today = injectedDate ?? .now
        let date = calendar.date(byAdding: selectedPeriod.component, value: periodOffset, to: today) ?? today
        return selectedPeriod.interval(containing: date, calendar: calendar)
    }

    /// 친구들의 기록을 아직 받지 못했으면 0km로 단정하지 않고 거리를 비워 둡니다.
    private var rankedMembers: [RankedRoomMember] {
        let friends = friendRecords.flatMap { $0.interval == displayedInterval ? $0.records : nil }
        let records = (injectedRecords ?? (recordStore?.records(inRoom: room.id) ?? []) + (friends ?? []))
            .finished(in: displayedInterval)
        let members = room.members.map { member -> (member: RoomMember, meters: Double?) in
            let isKnown = injectedRecords != nil || friends != nil || member.id == RoomStore.selfID
            return (member, isKnown ? records.filter { $0.userID == member.id }.totalMeters : nil)
        }
        let sorted = members.enumerated().sorted { lhs, rhs in
            let left = lhs.element.meters ?? -1
            let right = rhs.element.meters ?? -1
            return left == right ? lhs.offset < rhs.offset : left > right
        }.map(\.element)
        let longest = sorted.first?.meters ?? 0
        return sorted.enumerated().map { index, item in
            RankedRoomMember(
                member: item.member, rank: index + 1, distanceMeters: item.meters,
                progress: longest > 0 ? (item.meters ?? 0) / longest : 0
            )
        }
    }

    var body: some View {
        let rankedMembers = rankedMembers
        return VStack(spacing: 0) {
            periodSelector
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 8)
                .onChange(of: selectedPeriod) { _, _ in periodOffset = 0 }

            ScrollView {
                VStack(spacing: 0) {
                    if let leader = rankedMembers.first {
                        RankingLeader(nickname: leader.member.nickname)
                    }

                    periodControls
                        .padding(.top, 18)
                        .padding(.bottom, 20)

                    LazyVStack(spacing: 8) {
                        ForEach(rankedMembers) { item in
                            RankingRow(item: item, isCurrentUser: item.id == RoomStore.selfID)
                        }
                    }
                    .padding(.horizontal, 19)

                    if didFailToLoad {
                        Button("친구 기록을 불러오지 못했어요. 다시 시도") { retryCount += 1 }
                            .font(JourneyFont.caption)
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(minHeight: 44)
                            .padding(.top, 12)
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .task(id: loadKey) { await loadFriendRecords(during: displayedInterval) }
        .background(Color(red: 6 / 255, green: 13 / 255, blue: 46 / 255).ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("\(room.name) 랭킹")
                    .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
        .tint(.white)
    }

    private func loadFriendRecords(during interval: DateInterval) async {
        guard injectedRecords == nil, let rooms else { return }
        didFailToLoad = false
        do {
            let records = try await rooms.friendRecords(inRoom: initialRoom.id, during: interval)
            guard !Task.isCancelled else { return }
            friendRecords = FriendRecords(interval: interval, records: records)
        } catch {
            guard !Task.isCancelled else { return }
            didFailToLoad = true
        }
    }

    private static let periods: [RunPeriod] = [.daily, .weekly, .monthly]
    private static let selectedPeriodColor = Color(red: 0, green: 45 / 255, blue: 233 / 255)

    /// 기본 선택 막대의 색과 글꼴은 SwiftUI로 바꿀 수 없어서 UIKit 쪽에서 한 번만 정합니다. 앱에서 이 막대는 여기에만 씁니다.
    private static let styleSegmentedControl: Void = {
        let control = UISegmentedControl.appearance()
        let font = UIFont(name: "Pretendard-SemiBold", size: 14) ?? .systemFont(ofSize: 14, weight: .semibold)
        control.selectedSegmentTintColor = UIColor(selectedPeriodColor)
        for state in [UIControl.State.normal, .selected] {
            control.setTitleTextAttributes([.font: font, .foregroundColor: UIColor.white], for: state)
        }
    }()

    /// iOS 26부터는 손가락을 따라 움직이는 유리 표시가 있는 기본 선택 막대를 씁니다.
    @ViewBuilder private var periodSelector: some View {
        if #available(iOS 26, *) {
            Picker("랭킹 기간", selection: $selectedPeriod) {
                ForEach(Self.periods) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
        } else {
            drawnPeriodSelector
        }
    }

    private var drawnPeriodSelector: some View {
        HStack(spacing: 0) {
            ForEach(Self.periods) { period in
                Button {
                    selectedPeriod = period
                } label: {
                    Text(period.rawValue)
                        .font(.custom("Pretendard-SemiBold", size: 14, relativeTo: .subheadline))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background {
                            if selectedPeriod == period {
                                Capsule().fill(Self.selectedPeriodColor)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedPeriod == period ? .isSelected : [])
            }
        }
        .padding(2)
        .frame(height: 32)
        .background(Color(red: 20 / 255, green: 27 / 255, blue: 60 / 255), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("랭킹 기간")
    }

    private var periodControls: some View {
        HStack {
            Button {
                periodOffset -= 1
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 40)
            }
            .accessibilityLabel("이전 기간")

            Spacer(minLength: 0)
            Text(periodLabel)
                .font(JourneyFont.bodyBold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)

            Button {
                periodOffset = min(periodOffset + 1, 0)
            } label: {
                Image(systemName: "chevron.right")
                    .frame(width: 44, height: 40)
            }
            .disabled(periodOffset == 0)
            .opacity(periodOffset == 0 ? 0.4 : 1)
            .accessibilityLabel("다음 기간")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 19)
    }

    private var periodLabel: String {
        let start = displayedInterval.start
        let month = calendar.component(.month, from: start)
        switch selectedPeriod {
        case .daily:
            return "\(month)월 \(calendar.component(.day, from: start))일"
        case .monthly, .yearly:
            return "\(month)월"
        case .weekly:
            let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
            let week = calendar.weekOfMonth(for: start).week
            let endMonth = calendar.component(.month, from: end)
            let endDay = calendar.component(.day, from: end)
            return "\(month)월 \(week)주차  (\(month).\(calendar.component(.day, from: start)) - \(endMonth).\(endDay))"
        }
    }
}

private struct RankingLeader: View {
    let nickname: String

    private enum Layout {
        static let height: CGFloat = 307
        static let characterTop: CGFloat = 61
        static let characterSlot = CGSize(width: 196, height: 191)
        // 투명 여백을 포함한 RankingWinner 캔버스 너비입니다. 키우면 캐릭터가 커집니다.
        static let characterWidth: CGFloat = 422
        // 왕관만 조정합니다. offset을 줄이면 모자 위에서 더 높이 올라갑니다.
        static let crownWidth: CGFloat = 43
        static let crownFontSize: CGFloat = 34
        static let crownOffsetY: CGFloat = -10
        static let nicknameTopSpacing: CGFloat = 11
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                Image("RankingWinner")
                    .resizable()
                    .scaledToFit()
                    .frame(width: Layout.characterWidth,
                           height: Layout.characterWidth * 1080 / 1920)
                    .frame(width: Layout.characterSlot.width, height: Layout.characterSlot.height)
                    .clipped()
                    .overlay(alignment: .top) {
                        Text("👑")
                            .font(.system(size: Layout.crownFontSize))
                            .frame(width: Layout.crownWidth, height: 44)
                            .offset(y: Layout.crownOffsetY)
                            .accessibilityHidden(true)
                    }
                    .padding(.top, Layout.characterTop)

                Text(nickname)
                    .font(.custom("Pretendard-SemiBold", size: 20, relativeTo: .title3))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, Layout.nicknameTopSpacing)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Layout.height, alignment: .top)
            .background {
                Image("SEOUL")
                    .resizable()
                    .frame(width: geometry.size.width,
                           height: geometry.size.width * 3200 / 1500)
                    .offset(y: -geometry.size.width * 359 / 402)
                    .frame(width: geometry.size.width, height: Layout.height, alignment: .top)
                    .clipped()
                    .overlay {
                        Color.black.opacity(0.2)
                        LinearGradient(
                            stops: [
                                .init(color: Color(red: 6 / 255, green: 13 / 255, blue: 46 / 255), location: 0),
                                .init(color: .clear, location: 0.3125),
                                .init(color: .clear, location: 0.71635),
                                .init(color: Color(red: 6 / 255, green: 13 / 255, blue: 46 / 255), location: 1)
                            ],
                            startPoint: .top, endPoint: .bottom
                        )
                    }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("1위 \(nickname)")
        }
        .frame(height: Layout.height)
    }
}

private struct RankingRow: View {
    let item: RankedRoomMember
    let isCurrentUser: Bool

    var body: some View {
        HStack(spacing: 22) {
            Text(item.distanceMeters == nil ? "—" : "\(item.rank)")
                .font(JourneyFont.bodyBold)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(.white.opacity(isCurrentUser ? 0 : 0.2), in: Circle())

            VStack(spacing: 8) {
                HStack {
                    Text(item.member.nickname)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(item.distanceMeters.map { "\($0.journeyKilometers)km" } ?? "—")
                        .monospacedDigit()
                        .accessibilityLabel(item.distanceMeters.map { "\($0.journeyKilometers)킬로미터" } ?? "기록을 아직 볼 수 없음")
                }
                .font(JourneyFont.bodyBold)
                .foregroundStyle(.white)

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white)
                        Capsule()
                            .fill(Color(red: 0, green: 45 / 255, blue: 233 / 255))
                            .frame(width: geometry.size.width * item.progress)
                    }
                }
                .frame(height: 8)
                .accessibilityLabel("1위 거리 대비 \(Int(item.progress * 100))퍼센트")
                .accessibilityHidden(item.distanceMeters == nil)
            }
        }
        .frame(height: 64)
        .padding(.trailing, 16)
        .background {
            if isCurrentUser {
                RoundedRectangle(cornerRadius: 18)
                    .fill(Color(red: 175 / 255, green: 191 / 255, blue: 1).opacity(0.35))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18)
                            .strokeBorder(.white.opacity(0.45), lineWidth: 1)
                    }
                    .shadow(color: Color(red: 111 / 255, green: 139 / 255, blue: 1), radius: 13)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private enum RankingPreview {
    static let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2024, month: 10, day: 16, hour: 12))!

    static func room(count: Int) -> JourneyRoom {
        let names = ["빈", "젠", "클레어", "하르딘", "루크", "나"]
        let members = (0..<count).map { index in
            RoomMember(id: index == count - 1 ? RoomStore.selfID : "preview-\(index)", nickname: names[index])
        }
        return try! JourneyRoom(
            id: "ranking-preview", name: "시시비비", kind: .group,
            ownerID: members[0].id, members: members
        )
    }

    static func records(for room: JourneyRoom, currentUserFirst: Bool = false) -> [RunRecord] {
        let distances: [Double] = currentUserFirst ? [13_400, 11_800, 7_900, 4_500, 3_000, 36_800]
                                                   : [36_800, 13_400, 11_800, 7_900, 4_500, 3_000]
        return room.members.enumerated().flatMap { index, member in
            let base = distances[index]
            return [(0, base * 0.5), (-1, base * 0.35), (-11, base * 0.15)].map { dayOffset, distance in
                let finished = Calendar.current.date(byAdding: .day, value: dayOffset, to: date)!
                return RunRecord(
                    id: nil, userID: member.id, distanceMeters: distance,
                    durationSeconds: 3_600, startedAt: finished.addingTimeInterval(-3_600), finishedAt: finished
                )
            }
        }
    }
}

#Preview("2명 · 주간") {
    let room = RankingPreview.room(count: 2)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), referenceDate: RankingPreview.date) }
}
#Preview("3명 · 일간") {
    let room = RankingPreview.room(count: 3)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), referenceDate: RankingPreview.date, initialPeriod: .daily) }
}
#Preview("4명 · 주간") {
    let room = RankingPreview.room(count: 4)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), referenceDate: RankingPreview.date) }
}
#Preview("5명 · 주간") {
    let room = RankingPreview.room(count: 5)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), referenceDate: RankingPreview.date) }
}
#Preview("6명 · 월간") {
    let room = RankingPreview.room(count: 6)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), referenceDate: RankingPreview.date, initialPeriod: .monthly) }
}
#Preview("현재 사용자 1위") {
    let room = RankingPreview.room(count: 6)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room, currentUserFirst: true), referenceDate: RankingPreview.date) }
}
#Preview("현재 사용자 하위") {
    let room = RankingPreview.room(count: 6)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), referenceDate: RankingPreview.date) }
}
#Preview("모두 0km") {
    let room = RankingPreview.room(count: 6)
    NavigationStack { RoomRankingView(room: room, records: [], referenceDate: RankingPreview.date) }
}
#Preview("친구 기록을 받기 전") {
    NavigationStack { RoomRankingView(room: RankingPreview.room(count: 6)) }
}
