import SwiftUI
import Charts

/// 실제 서비스는 방 ID로 조회한 기록만 `.loaded`로 전달해야 합니다.
/// nil이나 사용자 전체 기록을 빈 방 기록으로 간주하지 않습니다.
enum SingleRoomRecordState {
    case unlinked
    case loading
    case failed
    case loaded(roomID: String, records: [RunRecord])
}

enum SingleRoomPeriod: String, CaseIterable, Identifiable {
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
    var chartTitle: String {
        switch self {
        case .daily: "시간별 러닝 거리"
        case .weekly: "요일별 기록"
        case .monthly: "주간별 기록"
        case .yearly: "월간별 기록"
        }
    }
    var pickerTitle: String { "\(rawValue) 선택" }
}

/// 일간 차트의 시간 구간 데이터는 RunRecord에 없으므로 별도로 전달받습니다.
struct SingleRoomHourlyDistance: Identifiable {
    let hourLabel: String
    let distanceMeters: Double
    var id: String { hourLabel }
}

struct SingleRoomView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RoomStore.self) private var rooms: RoomStore?

    private let initialRoom: JourneyRoom
    let recordState: SingleRoomRecordState
    let hourlyDistances: [SingleRoomHourlyDistance]?
    let hourlyDate: Date?

    @State private var selectedPeriod: SingleRoomPeriod
    @State private var selectedDate: Date
    @State private var draftDate: Date
    @State private var showsDatePicker = false

    private enum Layout {
        static let horizontalInset: CGFloat = 16
        static let periodSpacing: CGFloat = 17
        static let statisticsCornerRadius: CGFloat = 19
        static let chartHeight: CGFloat = 178
    }

    init(
        room: JourneyRoom,
        recordState: SingleRoomRecordState = .unlinked,
        hourlyDistances: [SingleRoomHourlyDistance]? = nil,
        hourlyDate: Date? = nil,
        initialPeriod: SingleRoomPeriod = .daily,
        initialDate: Date = .now
    ) {
        initialRoom = room
        self.recordState = recordState
        self.hourlyDistances = hourlyDistances
        self.hourlyDate = hourlyDate
        _selectedPeriod = State(initialValue: initialPeriod)
        _selectedDate = State(initialValue: initialDate)
        _draftDate = State(initialValue: initialDate)
    }

    private var room: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == initialRoom.id }) ?? initialRoom
    }

    /// RoomRankingView와 동일한 임시 주간 기준: 현지 시간, 월요일 시작.
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "ko_KR")
        value.timeZone = .current
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 1
        return value
    }

    private var interval: DateInterval {
        calendar.dateInterval(of: selectedPeriod.component, for: selectedDate)
            ?? DateInterval(start: calendar.startOfDay(for: selectedDate), duration: 86_400)
    }

    private var periodRecords: [RunRecord]? {
        guard case let .loaded(roomID, records) = recordState, roomID == room.id else { return nil }
        return records.filter {
            interval.contains($0.finishedAt) && $0.userID == room.ownerID
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                RoomCheckpointProgressCard(room: room)
                    .padding(.bottom, 20)

                periodPicker
                    .padding(.bottom, 8)

                statisticsCard
            }
            .padding(.horizontal, Layout.horizontalInset)
            .padding(.top, 36)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background {
            JourneyBackground(imageName: room.location.runningImage)
                .overlay { Color.black.opacity(0.5).ignoresSafeArea() }
        }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
                .accessibilityLabel("뒤로")
            }
            ToolbarItem(placement: .principal) {
                Text(room.name)
                    .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { RoomRouteView(room: room) } label: {
                    Image(systemName: "point.bottomleft.forward.to.point.topright.scurvepath")
                        .font(.system(size: 22))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
                .accessibilityLabel("여정 루트")
                .accessibilityIdentifier("singleRoom.route")
            }
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    RoomSettingsView(room: room, inviteCode: nil,
                                     showsInviteCode: false, showsLeaveButton: false)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 22))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
                .accessibilityLabel("방 설정")
                .accessibilityIdentifier("singleRoom.settings")
            }
        }
        .tint(.white)
        .sheet(isPresented: $showsDatePicker) {
            SingleRoomDatePicker(period: selectedPeriod, date: $draftDate, calendar: calendar) {
                selectedDate = draftDate
                showsDatePicker = false
            } onCancel: {
                showsDatePicker = false
            }
            .presentationDetents([.height(360)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(22)
            .presentationBackground(Color(white: 36 / 255))
        }
    }

    private var periodPicker: some View {
        HStack(spacing: Layout.periodSpacing) {
            ForEach(SingleRoomPeriod.allCases) { period in
                Button {
                    selectedPeriod = period
                } label: {
                    Text(period.rawValue)
                        .font(.custom("Pretendard-Regular", size: 16))
                        .foregroundStyle(selectedPeriod == period ? .black : .white.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .frame(height: 33)
                        .background(selectedPeriod == period ? .white : .black.opacity(0.65), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var statisticsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                draftDate = selectedDate
                showsDatePicker = true
            } label: {
                HStack(spacing: 7) {
                    Text(periodTitle)
                    Image(systemName: "arrowtriangle.down.fill").font(.system(size: 10))
                }
                .font(JourneyFont.labelBold)
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("singleRoom.datePicker")

            Group {
                switch recordState {
                case .unlinked:
                    statusMessage("러닝 기록을 연결할 수 없어요", "방별 러닝 기록 연동 후 통계를 확인할 수 있어요")
                case .loading:
                    ProgressView("러닝 기록을 불러오는 중이에요")
                        .tint(.white).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failed:
                    statusMessage("러닝 기록을 불러오지 못했어요", "잠시 후 다시 시도해 주세요")
                case .loaded:
                    if periodRecords == nil {
                        statusMessage("러닝 기록을 연결할 수 없어요", "현재 방의 기록을 다시 확인해 주세요")
                    } else if let periodRecords, periodRecords.isEmpty {
                        statusMessage("러닝 기록이 없어요", "러닝을 완료하면 이곳에서 기록을 확인할 수 있어요\n가벼운 러닝으로 첫 기록을 남겨보세요")
                    } else if let periodRecords {
                        statisticsContent(records: periodRecords)
                    }
                }
            }
        }
        .padding(.horizontal, 17)
        .padding(.top, 21)
        .padding(.bottom, 23)
        .frame(maxWidth: .infinity, minHeight: 580, alignment: .topLeading)
        .background(.black.opacity(0.38), in: RoundedRectangle(cornerRadius: Layout.statisticsCornerRadius))
    }

    private func statusMessage(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .font(.custom("Pretendard-Bold", size: 22))
                .foregroundStyle(.white)
            Text(detail)
                .font(.custom("Pretendard-Regular", size: 13))
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 500)
    }

    private func statisticsContent(records: [RunRecord]) -> some View {
        let summary = SingleRoomStatistics(records: records)
        return VStack(alignment: .leading, spacing: 0) {
            Text(summary.distanceKilometers)
                .font(.custom("Pretendard-Bold", size: 76))
                .foregroundStyle(.white)
                .monospacedDigit()
                .padding(.top, 26)
            Text("킬로미터")
                .font(JourneyFont.label)
                .foregroundStyle(.white)
                .padding(.top, -6)

            HStack(alignment: .top, spacing: 0) {
                statistic(summary.paceText, "평균 페이스")
                statistic(summary.durationText, "러닝 시간")
                statistic("—", "평균 심박수")
            }
            .padding(.top, 27)

            Rectangle().fill(.white.opacity(0.35)).frame(height: 1)
                .padding(.top, 24).padding(.bottom, 15)

            Text(selectedPeriod.chartTitle)
                .font(.custom("Pretendard-Bold", size: 14))
                .foregroundStyle(.white)

            if let buckets = chartBuckets(records: records) {
                SingleRoomDistanceChart(buckets: buckets)
                    .frame(height: Layout.chartHeight)
                    .padding(.top, 13)
            } else {
                Text("시간 구간별 거리 데이터가 연결되지 않았어요")
                    .font(JourneyFont.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, minHeight: Layout.chartHeight)
            }
        }
    }

    private func statistic(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(value)
                .font(.custom("Pretendard-Bold", size: 20))
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.custom("Pretendard-Regular", size: 11))
                .foregroundStyle(.white.opacity(0.75))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var periodTitle: String {
        let components = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        let year = components.year ?? 0
        let month = components.month ?? 0
        switch selectedPeriod {
        case .daily: return "\(year)년 \(month)월 \(components.day ?? 0)일"
        case .weekly: return "\(year)년 \(month)월 \(weekNumber(for: selectedDate))주차"
        case .monthly: return "\(year)년 \(month)월"
        case .yearly: return "\(year)년"
        }
    }

    private func weekNumber(for date: Date) -> Int {
        let firstOfMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
        let daysToMonday = (2 - calendar.component(.weekday, from: firstOfMonth) + 7) % 7
        let firstMonday = calendar.date(byAdding: .day, value: daysToMonday, to: firstOfMonth) ?? firstOfMonth
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
        return max(1, (calendar.dateComponents([.day], from: firstMonday, to: weekStart).day ?? 0) / 7 + 1)
    }

    private func chartBuckets(records: [RunRecord]) -> [SingleRoomChartBucket]? {
        if selectedPeriod == .daily {
            guard let hourlyDistances, let hourlyDate,
                  calendar.isDate(hourlyDate, inSameDayAs: selectedDate) else { return nil }
            return hourlyDistances.map {
                SingleRoomChartBucket(label: $0.hourLabel, distanceKilometers: max($0.distanceMeters, 0) / 1_000)
            }
        }
        let starts: [Date]
        let labels: [String]
        switch selectedPeriod {
        case .daily: return nil
        case .weekly:
            starts = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
            labels = ["월", "화", "수", "목", "금", "토", "일"]
        case .monthly:
            let firstWeek = calendar.dateInterval(of: .weekOfYear, for: interval.start)?.start ?? interval.start
            starts = (0..<6).compactMap { calendar.date(byAdding: .weekOfYear, value: $0, to: firstWeek) }
                .filter { $0 < interval.end }
            labels = starts.indices.map { "\($0 + 1)주" }
        case .yearly:
            starts = (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: interval.start) }
            labels = (1...12).map(String.init)
        }
        return zip(starts, labels).map { start, label in
            let end = calendar.date(byAdding: selectedPeriod == .weekly ? .day :
                (selectedPeriod == .monthly ? .weekOfYear : .month), value: 1, to: start) ?? interval.end
            let distance = records.filter { $0.finishedAt >= start && $0.finishedAt < end }
                .reduce(0.0) { $0 + ($1.distanceMeters.isFinite ? max($1.distanceMeters, 0) : 0) }
            return SingleRoomChartBucket(label: label, distanceKilometers: distance / 1_000)
        }
    }
}

private struct SingleRoomStatistics {
    let records: [RunRecord]

    private var validDistance: Double {
        records.reduce(0) { $0 + ($1.distanceMeters.isFinite ? max($1.distanceMeters, 0) : 0) }
    }
    var distanceKilometers: String {
        (validDistance / 1_000).formatted(.number.precision(.fractionLength(0...2)))
    }
    var durationText: String {
        let seconds = records.reduce(0) { $0 + max($1.durationSeconds, 0) }
        if seconds >= 3_600 { return String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60) }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
    var paceText: String {
        let valid = records.filter { $0.distanceMeters.isFinite && $0.distanceMeters > 0 && $0.durationSeconds > 0 }
        let distance = valid.reduce(0.0) { $0 + $1.distanceMeters }
        guard distance > 0 else { return "—" }
        let seconds = Int((Double(valid.reduce(0) { $0 + $1.durationSeconds }) / (distance / 1_000)).rounded())
        return "\(seconds / 60)'\(String(format: "%02d", seconds % 60))\""
    }
}

private struct SingleRoomChartBucket: Identifiable {
    let label: String
    let distanceKilometers: Double
    var id: String { label }
}

private struct SingleRoomDistanceChart: View {
    let buckets: [SingleRoomChartBucket]

    var body: some View {
        let upperBound = max(2, ceil((buckets.map(\.distanceKilometers).max() ?? 0) / 2) * 2)
        Chart(buckets) { bucket in
            BarMark(x: .value("기간", bucket.label), y: .value("거리", bucket.distanceKilometers), width: .ratio(0.38))
                .foregroundStyle(Color(red: 217 / 255, green: 246 / 255, blue: 122 / 255))
                .cornerRadius(3)
        }
        .chartYScale(domain: 0...upperBound)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 5)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1))
                    .foregroundStyle(.white.opacity(0.35))
                AxisValueLabel().foregroundStyle(.white.opacity(0.8))
            }
        }
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel().foregroundStyle(.white.opacity(0.8))
            }
        }
        .chartPlotStyle { plot in plot.background(.clear) }
        .overlay(alignment: .topLeading) {
            Text("km").font(.custom("Pretendard-Regular", size: 10))
                .foregroundStyle(.white.opacity(0.7)).offset(y: -8)
        }
    }
}

private struct SingleRoomDatePicker: View {
    let period: SingleRoomPeriod
    @Binding var date: Date
    let calendar: Calendar
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var year = 2026
    @State private var month = 1
    @State private var day = 1
    @State private var week = 1

    private var daysInMonth: Int {
        let base = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? date
        return calendar.range(of: .day, in: .month, for: base)?.count ?? 31
    }
    private var weeksInMonth: Int {
        let base = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? date
        let last = calendar.date(byAdding: .month, value: 1, to: base)?.addingTimeInterval(-1) ?? base
        let firstMondayOffset = (2 - calendar.component(.weekday, from: base) + 7) % 7
        let firstMonday = calendar.date(byAdding: .day, value: firstMondayOffset, to: base) ?? base
        let lastMonday = calendar.dateInterval(of: .weekOfYear, for: last)?.start ?? last
        return max(1, (calendar.dateComponents([.day], from: firstMonday, to: lastMonday).day ?? 0) / 7 + 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("취소", action: onCancel).foregroundStyle(.gray)
                Spacer()
                Text(period.pickerTitle).foregroundStyle(.white)
                Spacer()
                Button("완료") {
                    let base = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? date
                    switch period {
                    case .daily:
                        date = calendar.date(byAdding: .day, value: min(day, daysInMonth) - 1, to: base) ?? base
                    case .weekly:
                        let firstMondayOffset = (2 - calendar.component(.weekday, from: base) + 7) % 7
                        date = calendar.date(byAdding: .day, value: firstMondayOffset + (min(week, weeksInMonth) - 1) * 7, to: base) ?? base
                    case .monthly: date = base
                    case .yearly: date = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? base
                    }
                    onDone()
                }
                .foregroundStyle(Color(red: 217 / 255, green: 246 / 255, blue: 122 / 255))
            }
            .font(.custom("Pretendard-Bold", size: 16))
            .padding(.horizontal, 22).padding(.top, 35)

            HStack(spacing: 0) {
                wheel(selection: $year, values: Array((2020...max(2026, calendar.component(.year, from: .now))).reversed()), suffix: "년")
                if period != .yearly {
                    wheel(selection: $month, values: Array(1...12), suffix: "월")
                }
                if period == .daily {
                    wheel(selection: $day, values: Array(1...daysInMonth), suffix: "일")
                } else if period == .weekly {
                    wheel(selection: $week, values: Array(1...weeksInMonth), suffix: "주차")
                }
            }
            .padding(.top, 18)
            Spacer(minLength: 0)
        }
        .background(Color(white: 36 / 255))
        .onAppear {
            year = calendar.component(.year, from: date)
            month = calendar.component(.month, from: date)
            day = calendar.component(.day, from: date)
            let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? date
            let firstMondayOffset = (2 - calendar.component(.weekday, from: first) + 7) % 7
            let firstMonday = calendar.date(byAdding: .day, value: firstMondayOffset, to: first) ?? first
            let weekStart = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date
            week = max(1, (calendar.dateComponents([.day], from: firstMonday, to: weekStart).day ?? 0) / 7 + 1)
        }
    }

    private func wheel(selection: Binding<Int>, values: [Int], suffix: String) -> some View {
        Picker("", selection: selection) {
            ForEach(values, id: \.self) { value in
                Text(String(value) + suffix).tag(value).foregroundStyle(.white)
            }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
        .colorScheme(.dark)
    }
}

private enum SingleRoomPreview {
    static let date = Calendar.current.date(from: DateComponents(year: 2026, month: 8, day: 13, hour: 18))!

    static func room(location: JourneyLocation = .seoul) -> JourneyRoom {
        try! JourneyRoom(id: "single-preview", name: "개인방", kind: .personal,
                         ownerID: "preview-self", members: [RoomMember(id: "preview-self", nickname: "나")],
                         location: location, nextCheckpointName: "수원",
                         targetDistanceMeters: 30_000, completedDistanceMeters: 0)
    }

    static var records: [RunRecord] {
        stride(from: -400, through: 0, by: 33).map { offset in
            let finish = Calendar.current.date(byAdding: .day, value: offset, to: date)!
            return RunRecord(id: nil, userID: "preview-self", distanceMeters: Double((abs(offset) % 7) + 2) * 1_000,
                             durationSeconds: 1_900, startedAt: finish.addingTimeInterval(-1_900), finishedAt: finish)
        } + [RunRecord(id: nil, userID: "preview-self", distanceMeters: 6_000,
                       durationSeconds: 2_100, startedAt: date.addingTimeInterval(-2_100), finishedAt: date)]
    }

    static let hours = ["0", "10", "20", "30", "40"].enumerated().map {
        SingleRoomHourlyDistance(hourLabel: $0.element, distanceMeters: Double($0.offset + 1) * 600)
    }
}

#Preview("일간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), recordState: .loaded(roomID: "single-preview", records: SingleRoomPreview.records),
                                      hourlyDistances: SingleRoomPreview.hours, hourlyDate: SingleRoomPreview.date,
                                      initialDate: SingleRoomPreview.date) }
}
#Preview("주간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), recordState: .loaded(roomID: "single-preview", records: SingleRoomPreview.records),
                                      initialPeriod: .weekly, initialDate: SingleRoomPreview.date) }
}
#Preview("월간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), recordState: .loaded(roomID: "single-preview", records: SingleRoomPreview.records),
                                      initialPeriod: .monthly, initialDate: SingleRoomPreview.date) }
}
#Preview("연간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), recordState: .loaded(roomID: "single-preview", records: SingleRoomPreview.records),
                                      initialPeriod: .yearly, initialDate: SingleRoomPreview.date) }
}
#Preview("러닝 기록 없음") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), recordState: .loaded(roomID: "single-preview", records: []), initialDate: SingleRoomPreview.date) }
}
#Preview("일부 통계 누락") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), recordState: .loaded(roomID: "single-preview", records: SingleRoomPreview.records),
                                      initialDate: SingleRoomPreview.date) }
}
#Preview("실제 데이터 미연동") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room()) }
}
#Preview("수원 배경") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(location: .suwon), recordState: .loaded(roomID: "single-preview", records: [])) }
}
