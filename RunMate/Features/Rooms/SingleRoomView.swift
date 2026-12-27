import SwiftUI
import Charts

private extension RunPeriod {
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

struct SingleRoomView: View {
    @Environment(RoomStore.self) private var rooms: RoomStore?
    @Environment(RunRecordStore.self) private var recordStore: RunRecordStore?

    private let initialRoom: JourneyRoom
    private let injectedRecords: [RunRecord]?
    private let calendar = Calendar.running

    @State private var selectedPeriod: RunPeriod
    /// 직접 고른 날짜. `nil`이면 오늘이라서, 화면을 켜 둔 채 자정이 지나도 방금 끝낸 러닝이 보입니다.
    @State private var pickedDate: Date?
    @State private var draftDate = Date.now
    @State private var showsDatePicker = false

    private enum Layout {
        static let horizontalInset: CGFloat = 16
        static let periodSpacing: CGFloat = 17
        static let statisticsCornerRadius: CGFloat = 19
        static let chartHeight: CGFloat = 178
    }

    /// `records`와 `initialDate`는 프리뷰에서만 넣습니다. 앱에서는 저장된 내 기록과 오늘을 씁니다.
    init(
        room: JourneyRoom,
        records: [RunRecord]? = nil,
        initialPeriod: RunPeriod = .daily,
        initialDate: Date? = nil
    ) {
        initialRoom = room
        injectedRecords = records
        _selectedPeriod = State(initialValue: initialPeriod)
        _pickedDate = State(initialValue: initialDate)
    }

    private var room: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == initialRoom.id }) ?? initialRoom
    }

    private var selectedDate: Date { pickedDate ?? .now }

    private var statistics: RunStatistics {
        RunStatistics(
            records: injectedRecords ?? recordStore?.records(inRoom: room.id) ?? [],
            period: selectedPeriod, date: selectedDate, calendar: calendar
        )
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
            JourneyBackground(imageName: room.location.imageName)
                .overlay { Color.black.opacity(0.5).ignoresSafeArea() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(room.name)
                    .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { RoomRouteView(room: room) } label: {
                    GlassCircleIcon(systemName: "point.bottomleft.forward.to.point.topright.scurvepath")
                }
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
                    GlassCircleIcon(systemName: "gearshape")
                }
                .accessibilityLabel("방 설정")
                .accessibilityIdentifier("singleRoom.settings")
            }
        }
        .tint(.white)
        .sheet(isPresented: $showsDatePicker) {
            SingleRoomDatePicker(period: selectedPeriod, date: $draftDate, calendar: calendar) {
                pickedDate = draftDate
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

    @ViewBuilder private var periodPicker: some View {
        if #available(iOS 26, *) {
            PeriodSegmentedControl(
                label: "기간", periods: RunPeriod.allCases, selection: $selectedPeriod,
                style: .init(selectedColor: .white, selectedTextColor: .black,
                             fontName: "Pretendard-Regular", fontSize: 16)
            )
            // 막대만 두면 밝은 배경에서 흰 글자가 묻혀서 뒤를 어둡게 깝니다.
            .background(.black.opacity(0.7), in: Capsule())
        } else {
            drawnPeriodPicker
        }
    }

    private var drawnPeriodPicker: some View {
        HStack(spacing: Layout.periodSpacing) {
            ForEach(RunPeriod.allCases) { period in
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
        let statistics = statistics
        return VStack(alignment: .leading, spacing: 0) {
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

            if statistics.records.isEmpty {
                statusMessage("러닝 기록이 없어요", "러닝을 완료하면 이곳에서 기록을 확인할 수 있어요\n가벼운 러닝으로 첫 기록을 남겨보세요")
            } else {
                statisticsContent(statistics)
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

    private func statisticsContent(_ statistics: RunStatistics) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(statistics.distanceMeters.journeyKilometers)
                .font(.custom("Pretendard-Bold", size: 76))
                .foregroundStyle(.white)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .padding(.top, 26)
            Text("킬로미터")
                .font(JourneyFont.label)
                .foregroundStyle(.white)
                .padding(.top, -6)

            HStack(alignment: .top, spacing: 0) {
                statistic(paceText(statistics.paceSecondsPerKilometer), "평균 페이스")
                statistic(durationText(statistics.durationSeconds), "러닝 시간")
                statistic(statistics.averageHeartRate.map { "\(Int($0.rounded())) bpm" } ?? "—", "평균 심박수")
            }
            .padding(.top, 27)

            Rectangle().fill(.white.opacity(0.35)).frame(height: 1)
                .padding(.top, 24).padding(.bottom, 15)

            Text(selectedPeriod.chartTitle)
                .font(.custom("Pretendard-Bold", size: 14))
                .foregroundStyle(.white)

            RunDistanceChart(statistics: statistics)
                .frame(height: Layout.chartHeight)
                .padding(.top, 27)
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

    private func paceText(_ secondsPerKilometer: Double?) -> String {
        guard let secondsPerKilometer else { return "—" }
        let seconds = Int(secondsPerKilometer.rounded())
        return "\(seconds / 60)'\(String(format: "%02d", seconds % 60))\""
    }

    private func durationText(_ seconds: Int) -> String {
        if seconds >= 3_600 { return String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60) }
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private var periodTitle: String {
        let components = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        let year = components.year ?? 0
        let month = components.month ?? 0
        switch selectedPeriod {
        case .daily: return "\(year)년 \(month)월 \(components.day ?? 0)일"
        case .weekly:
            let week = calendar.weekOfMonth(for: selectedDate)
            return "\(week.year)년 \(week.month)월 \(week.week)주차"
        case .monthly: return "\(year)년 \(month)월"
        case .yearly: return "\(year)년"
        }
    }
}

private struct RunDistanceChart: View {
    let statistics: RunStatistics

    /// 일간은 막대가 24개라 여섯 시간마다만 이름을 붙입니다.
    private var labelStep: Int { statistics.period == .daily ? 6 : 1 }

    var body: some View {
        let longest = (statistics.buckets.map(\.distanceMeters).max() ?? 0) / 1_000
        let upperBound = max(2, ceil(longest / 2) * 2)
        Chart(statistics.buckets) { bucket in
            BarMark(x: .value("기간", bucket.label), y: .value("거리", bucket.distanceMeters / 1_000),
                    width: .ratio(statistics.period == .daily ? 0.7 : 0.38))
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
            AxisMarks { value in
                if value.index.isMultiple(of: labelStep) {
                    AxisValueLabel().foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .chartPlotStyle { plot in plot.background(.clear) }
        .overlay(alignment: .topLeading) {
            Text("km").font(.custom("Pretendard-Regular", size: 10))
                .foregroundStyle(.white.opacity(0.7)).offset(y: -21)
        }
    }
}

/// 날짜 창 위쪽 버튼의 글자. 크기를 라벨 안에 둬야 글자뿐 아니라 버튼 전체가 눌립니다.
private struct DateSheetButtonLabel: View {
    let title: String

    var body: some View {
        if #available(iOS 26, *) {
            // 유리 버튼이 위아래에 여백을 더해 44pt 안팎이 됩니다.
            Text(title).padding(.horizontal, 4).frame(minHeight: 32)
        } else {
            Text(title).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
    }
}

private struct DateSheetButtonStyle: ViewModifier {
    let isProminent: Bool

    private static let lime = Color(red: 217 / 255, green: 246 / 255, blue: 122 / 255)

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            if isProminent {
                content.foregroundStyle(.black).buttonStyle(.glassProminent).tint(Self.lime)
            } else {
                content.foregroundStyle(.white).buttonStyle(.glass)
            }
        } else {
            content.foregroundStyle(isProminent ? Self.lime : .gray)
        }
    }
}

private struct SingleRoomDatePicker: View {
    let period: RunPeriod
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
                Button(action: onCancel) { DateSheetButtonLabel(title: "취소") }
                    .modifier(DateSheetButtonStyle(isProminent: false))
                Spacer()
                Text(period.pickerTitle).foregroundStyle(.white)
                Spacer()
                Button {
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
                } label: {
                    DateSheetButtonLabel(title: "완료")
                }
                .modifier(DateSheetButtonStyle(isProminent: true))
            }
            .font(.custom("Pretendard-Bold", size: 16))
            .padding(.horizontal, 16).padding(.top, 22)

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
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .background(Color(white: 36 / 255))
        .onAppear {
            year = calendar.component(.year, from: date)
            month = calendar.component(.month, from: date)
            day = calendar.component(.day, from: date)
            if period == .weekly { (year, month, week) = calendar.weekOfMonth(for: date) }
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

    static func room(distanceMeters: Double = 0) -> JourneyRoom {
        try! JourneyRoom(id: "single-preview", name: "개인방", kind: .personal,
                         ownerID: RoomStore.selfID, members: [RoomMember(id: RoomStore.selfID, nickname: "나", distanceMeters: distanceMeters)])
    }

    static var records: [RunRecord] {
        stride(from: -400, through: 0, by: 33).map { offset in
            record(daysAgo: -offset, meters: Double((abs(offset) % 7) + 2) * 1_000, seconds: 1_900, heartRate: nil)
        } + [record(daysAgo: 0, meters: 6_000, seconds: 2_100, heartRate: 145)]
    }

    private static func record(daysAgo: Int, meters: Double, seconds: Int, heartRate: Double?) -> RunRecord {
        let finish = Calendar.running.date(byAdding: .day, value: -daysAgo, to: date)!
        return RunRecord(id: nil, userID: RoomStore.selfID, distanceMeters: meters, durationSeconds: seconds,
                         startedAt: finish.addingTimeInterval(-Double(seconds)), finishedAt: finish, averageHeartRate: heartRate)
    }
}

#Preview("일간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), records: SingleRoomPreview.records, initialDate: SingleRoomPreview.date) }
}
#Preview("주간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), records: SingleRoomPreview.records,
                                      initialPeriod: .weekly, initialDate: SingleRoomPreview.date) }
}
#Preview("월간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), records: SingleRoomPreview.records,
                                      initialPeriod: .monthly, initialDate: SingleRoomPreview.date) }
}
#Preview("연간 러닝 기록") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), records: SingleRoomPreview.records,
                                      initialPeriod: .yearly, initialDate: SingleRoomPreview.date) }
}
#Preview("러닝 기록 없음") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(), records: []) }
}
#Preview("수원 배경") {
    NavigationStack { SingleRoomView(room: SingleRoomPreview.room(distanceMeters: 12_000), records: []) }
}
