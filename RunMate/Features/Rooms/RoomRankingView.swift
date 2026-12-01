import SwiftUI

enum RankingPeriod: String, CaseIterable, Identifiable {
    case daily = "일간"
    case weekly = "주간"
    case monthly = "월간"

    var id: Self { self }

    var calendarComponent: Calendar.Component {
        switch self {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        }
    }
}

private struct RankedRoomMember: Identifiable {
    let member: RoomMember
    let rank: Int
    let distanceMeters: Double
    let progress: Double

    var id: String { member.id }
}

struct RoomRankingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var session: AppSession?

    let room: JourneyRoom
    /// nil은 미연동, 빈 배열은 조회 결과가 실제로 0건인 상태입니다.
    let records: [RunRecord]?
    let previewCurrentUserID: String?
    let referenceDate: Date

    @State private var selectedPeriod: RankingPeriod
    @State private var periodOffset = 0

    init(
        room: JourneyRoom,
        records: [RunRecord]? = nil,
        previewCurrentUserID: String? = nil,
        referenceDate: Date = .now,
        initialPeriod: RankingPeriod = .weekly
    ) {
        self.room = room
        self.records = records
        self.previewCurrentUserID = previewCurrentUserID
        self.referenceDate = referenceDate
        _selectedPeriod = State(initialValue: initialPeriod)
    }

    /// 프로젝트에 주간 기준이 없어 임시로 월요일 시작, 현지 시간대를 사용합니다.
    private var rankingCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ko_KR")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 1
        return calendar
    }

    private var displayedInterval: DateInterval {
        let component = selectedPeriod.calendarComponent
        let shiftedDate = rankingCalendar.date(byAdding: component, value: periodOffset, to: referenceDate) ?? referenceDate
        return rankingCalendar.dateInterval(of: component, for: shiftedDate)
            ?? DateInterval(start: rankingCalendar.startOfDay(for: shiftedDate), duration: 86_400)
    }

    private var currentUserID: String? {
        if let previewCurrentUserID { return previewCurrentUserID }
        if let userID = session?.userID, room.members.contains(where: { $0.id == userID }) { return userID }
        // 현재 RoomStore의 방은 Firebase UID와 분리된 로컬 Preview 데이터입니다.
        return room.members.contains(where: { $0.id == RoomStore.previewUserID })
            ? RoomStore.previewUserID : nil
    }

    private var rankedMembers: [RankedRoomMember]? {
        guard let records else { return nil }
        let interval = displayedInterval
        let roomIDs = Set(room.members.map(\.id))
        var distances: [String: Double] = [:]
        for record in records where roomIDs.contains(record.userID)
            && interval.contains(record.finishedAt)
            && record.distanceMeters.isFinite && record.distanceMeters > 0 {
            distances[record.userID, default: 0] += record.distanceMeters
        }
        let sorted = room.members.enumerated().sorted { lhs, rhs in
            let left = distances[lhs.element.id, default: 0]
            let right = distances[rhs.element.id, default: 0]
            return left == right ? lhs.offset < rhs.offset : left > right
        }
        let firstDistance = sorted.first.map { distances[$0.element.id, default: 0] } ?? 0
        return sorted.enumerated().map { index, item in
            let distance = distances[item.element.id, default: 0]
            return RankedRoomMember(
                member: item.element, rank: index + 1, distanceMeters: distance,
                progress: firstDistance > 0 ? distance / firstDistance : 0
            )
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            periodSelector
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 8)
                .onChange(of: selectedPeriod) { _, _ in periodOffset = 0 }

            ScrollView {
                VStack(spacing: 0) {
                    if let rankedMembers, let leader = rankedMembers.first {
                        RankingLeader(nickname: leader.member.nickname)
                    } else {
                        ContentUnavailableView(
                            "기간별 랭킹을 불러올 수 없어요",
                            systemImage: "figure.run",
                            description: Text("방 멤버의 러닝 기록 연동이 필요해요.")
                        )
                        .foregroundStyle(.white)
                        .frame(height: 307)
                        .frame(maxWidth: .infinity)
                    }

                    periodControls
                        .padding(.top, 18)
                        .padding(.bottom, 20)

                    if let rankedMembers {
                        LazyVStack(spacing: 8) {
                            ForEach(rankedMembers) { item in
                                RankingRow(item: item, isCurrentUser: item.id == currentUserID)
                            }
                        }
                        .padding(.horizontal, 19)
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .background(Color(red: 6 / 255, green: 13 / 255, blue: 46 / 255).ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 48, height: 48)
                        .background(Color(white: 0.72), in: Circle())
                        .overlay { Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
            }
            ToolbarItem(placement: .principal) {
                Text("\(room.name) 랭킹")
                    .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
    }

    private var periodSelector: some View {
        HStack(spacing: 0) {
            ForEach(RankingPeriod.allCases) { period in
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
                                Capsule().fill(Color(red: 0, green: 45 / 255, blue: 233 / 255))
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
        let month = rankingCalendar.component(.month, from: start)
        switch selectedPeriod {
        case .daily:
            return "\(month)월 \(rankingCalendar.component(.day, from: start))일"
        case .monthly:
            return "\(month)월"
        case .weekly:
            let end = rankingCalendar.date(byAdding: .day, value: 6, to: start) ?? start
            let firstOfMonth = rankingCalendar.date(from: rankingCalendar.dateComponents([.year, .month], from: start)) ?? start
            let firstWeekday = rankingCalendar.component(.weekday, from: firstOfMonth)
            let daysToMonday = (2 - firstWeekday + 7) % 7
            let firstMonday = rankingCalendar.date(byAdding: .day, value: daysToMonday, to: firstOfMonth) ?? firstOfMonth
            let weekNumber = max(1, (rankingCalendar.dateComponents([.day], from: firstMonday, to: start).day ?? 0) / 7 + 1)
            let endMonth = rankingCalendar.component(.month, from: end)
            let endDay = rankingCalendar.component(.day, from: end)
            return "\(month)월 \(weekNumber)주차  (\(month).\(rankingCalendar.component(.day, from: start)) - \(endMonth).\(endDay))"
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
                Image("SeoulRunning")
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
            Text("\(item.rank)")
                .font(JourneyFont.bodyBold)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(.white.opacity(isCurrentUser ? 0 : 0.2), in: Circle())

            VStack(spacing: 8) {
                HStack {
                    Text(item.member.nickname)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(item.distanceMeters.journeyKilometers)km")
                        .monospacedDigit()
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
            RoomMember(id: index == count - 1 ? RoomStore.previewUserID : "preview-\(index)", nickname: names[index])
        }
        return try! JourneyRoom(
            id: "ranking-preview", name: "시시비비", kind: .group,
            ownerID: members[0].id, members: members, location: .seoul,
            nextCheckpointName: "수원", targetDistanceMeters: 39_000, completedDistanceMeters: 9_000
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
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room, currentUserFirst: true), previewCurrentUserID: RoomStore.previewUserID, referenceDate: RankingPreview.date) }
}
#Preview("현재 사용자 하위") {
    let room = RankingPreview.room(count: 6)
    NavigationStack { RoomRankingView(room: room, records: RankingPreview.records(for: room), previewCurrentUserID: RoomStore.previewUserID, referenceDate: RankingPreview.date) }
}
#Preview("모두 0km") {
    let room = RankingPreview.room(count: 6)
    NavigationStack { RoomRankingView(room: room, records: [], previewCurrentUserID: RoomStore.previewUserID, referenceDate: RankingPreview.date) }
}
