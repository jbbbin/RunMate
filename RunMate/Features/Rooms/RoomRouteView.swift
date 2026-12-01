import SwiftUI

/// 서버가 제공할 방별 누적 거리와 확정된 여정 순서를 담는 화면 입력값입니다.
/// `RunRecord`에는 방 ID가 없으므로 사용자 전체 기록으로 이 값을 만들지 않습니다.
struct RoomRouteData {
    let roomID: String
    let cumulativeDistanceMeters: Double
    let milestones: [RoomRouteMilestone]

    var isValid: Bool {
        cumulativeDistanceMeters.isFinite && cumulativeDistanceMeters >= 0
            && !milestones.isEmpty
            && milestones.allSatisfy {
                !$0.id.isEmpty && !$0.name.isEmpty
                    && $0.requiredCumulativeMeters.isFinite && $0.requiredCumulativeMeters >= 0
            }
            && Set(milestones.map(\.id)).count == milestones.count
            && zip(milestones, milestones.dropFirst()).allSatisfy {
                $0.requiredCumulativeMeters <= $1.requiredCumulativeMeters
            }
    }
}

struct RoomRouteMilestone: Identifiable {
    let id: String
    let name: String
    /// 출발점부터 이 지역까지의 누적 달성 기준입니다. 구간 거리와 구분합니다.
    let requiredCumulativeMeters: Double
}

struct RoomRouteView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RoomStore.self) private var rooms: RoomStore?

    let room: JourneyRoom
    let routeData: RoomRouteData?

    init(room: JourneyRoom, routeData: RoomRouteData? = nil) {
        self.room = room
        self.routeData = routeData
    }

    private var currentRoom: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == room.id }) ?? room
    }

    private var currentRoute: RoomRouteData? {
        guard let routeData, routeData.roomID == currentRoom.id, routeData.isValid else { return nil }
        return routeData
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(currentRoute.map { ($0.cumulativeDistanceMeters / 1_000).formatted(
                    .number.grouping(.never).precision(.fractionLength(2)).locale(Locale(identifier: "ko_KR"))
                ) } ?? "—")
                    .font(.system(size: 55, weight: .semibold))
                Text("km")
                    .font(.system(size: 32.5, weight: .regular))
            }
            .foregroundStyle(.white)
            .monospacedDigit()
            .accessibilityLabel(currentRoute.map {
                "현재 누적 거리 \(($0.cumulativeDistanceMeters / 1_000).formatted(.number.precision(.fractionLength(2))))킬로미터"
            } ?? "현재 누적 거리 미연동")
            .padding(.top, 17)
            .padding(.bottom, 18)

            ScrollView {
                if let currentRoute {
                    RoomRouteCanvas(route: currentRoute)
                        .padding(.bottom, 40)
                } else {
                    unavailableState
                        .frame(maxWidth: .infinity)
                        .padding(.top, 80)
                }
            }
            .scrollIndicators(.hidden)
        }
        .background(Color(white: 18 / 255).ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background(Color(white: 0.66), in: Circle())
                        .overlay { Circle().strokeBorder(.white.opacity(0.32), lineWidth: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
                .accessibilityIdentifier("roomRoute.back")
            }
            ToolbarItem(placement: .principal) {
                Text("현재 누적 거리")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
            }
        }
        .tint(.white)
    }

    private var unavailableState: some View {
        VStack(spacing: 14) {
            Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                .font(.system(size: 32))
            Text("방별 여정 데이터 미연동")
                .font(JourneyFont.bodyBold)
            Text("\(currentRoom.name)의 누적 거리와 마일스톤 기준이 연결되면 루트를 표시해요.")
                .font(JourneyFont.label)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
            Text("현재 \(currentRoom.location.name) · 다음 \(currentRoom.nextCheckpointName)")
                .font(JourneyFont.caption)
                .padding(.top, 4)
        }
        .foregroundStyle(.white.opacity(0.8))
    }
}

private enum RoomRouteLayout {
    static let milestoneSize: CGFloat = 80
    static let firstCenterY: CGFloat = 44
    static let firstStep: CGFloat = 83
    static let followingStep: CGFloat = 174

    static func center(at index: Int, width: CGFloat) -> CGPoint {
        let y = firstCenterY + (index == 0 ? 0 : firstStep + CGFloat(index - 1) * followingStep)
        let xRatio: CGFloat = index == 0 ? 109 / 402 : (index.isMultiple(of: 2) ? 93 / 402 : 309 / 402)
        return CGPoint(x: width * xRatio, y: y)
    }

    static func height(for count: Int) -> CGFloat {
        center(at: max(count - 1, 0), width: 402).y + milestoneSize / 2 + 16
    }
}

private struct RoomRouteCanvas: View {
    let route: RoomRouteData

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(0..<max(route.milestones.count - 1, 0), id: \.self) { index in
                    let reached = route.cumulativeDistanceMeters >= route.milestones[index + 1].requiredCumulativeMeters
                    let connector = RoomRouteConnector(index: index)
                    connector
                        .stroke(reached ? Color(white: 0.60) : Color(white: 0.24),
                                style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
                    connector
                        .stroke(.white.opacity(reached ? 0.76 : 0.57),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round,
                                                   dash: [5, 5]))
                }

                ForEach(Array(route.milestones.enumerated()), id: \.element.id) { index, milestone in
                    RoomRouteMilestoneBadge(
                        milestone: milestone,
                        isReached: route.cumulativeDistanceMeters >= milestone.requiredCumulativeMeters
                    )
                    .position(RoomRouteLayout.center(at: index, width: geometry.size.width))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(height: RoomRouteLayout.height(for: route.milestones.count))
    }
}

private struct RoomRouteMilestoneBadge: View {
    let milestone: RoomRouteMilestone
    let isReached: Bool

    var body: some View {
        Text(milestone.name)
            .font(.custom("Pretendard-SemiBold", size: 18))
            .foregroundStyle(Color(white: 34 / 255))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .padding(.horizontal, 5)
            .frame(width: RoomRouteLayout.milestoneSize, height: RoomRouteLayout.milestoneSize)
            .background(isReached ? Color(red: 217 / 255, green: 246 / 255, blue: 122 / 255)
                                  : Color(white: 0.36), in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(isReached ? 0.12 : 0.30), lineWidth: 1) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(milestone.name), \(isReached ? "달성" : "미달성")")
    }
}

private struct RoomRouteConnector: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let start = RoomRouteLayout.center(at: index, width: rect.width)
        let end = RoomRouteLayout.center(at: index + 1, width: rect.width)
        let direction: CGFloat = end.x > start.x ? 1 : -1
        let corner: CGFloat = index == 0 ? 83 : 65
        let kappa: CGFloat = 0.55228475
        var path = Path()
        path.move(to: start)

        if index == 0 {
            path.addLine(to: CGPoint(x: end.x - corner, y: start.y))
            path.addCurve(
                to: CGPoint(x: end.x, y: start.y + corner),
                control1: CGPoint(x: end.x - corner + corner * kappa, y: start.y),
                control2: CGPoint(x: end.x, y: start.y + corner - corner * kappa)
            )
            path.addLine(to: end)
        } else {
            let middleY = (start.y + end.y) / 2
            path.addLine(to: CGPoint(x: start.x, y: middleY - corner))
            path.addCurve(
                to: CGPoint(x: start.x + direction * corner, y: middleY),
                control1: CGPoint(x: start.x, y: middleY - corner + corner * kappa),
                control2: CGPoint(x: start.x + direction * corner - direction * corner * kappa, y: middleY)
            )
            path.addLine(to: CGPoint(x: end.x - direction * corner, y: middleY))
            path.addCurve(
                to: CGPoint(x: end.x, y: middleY + corner),
                control1: CGPoint(x: end.x - direction * corner + direction * corner * kappa, y: middleY),
                control2: CGPoint(x: end.x, y: middleY + corner - corner * kappa)
            )
            path.addLine(to: end)
        }
        return path
    }
}

@MainActor
private enum RoomRoutePreview {
    // 이 기준은 화면 검증 전용이며 서비스의 마일스톤 조건으로 사용하지 않습니다.
    static let milestones = [
        RoomRouteMilestone(id: "seoul", name: "서울", requiredCumulativeMeters: 0),
        RoomRouteMilestone(id: "suwon", name: "수원", requiredCumulativeMeters: 30_000),
        RoomRouteMilestone(id: "jeonju", name: "전주", requiredCumulativeMeters: 90_000),
        RoomRouteMilestone(id: "yeosu", name: "여수", requiredCumulativeMeters: 100_000),
        RoomRouteMilestone(id: "busan", name: "부산", requiredCumulativeMeters: 150_000),
        RoomRouteMilestone(id: "tokyo", name: "도쿄", requiredCumulativeMeters: 250_000),
        RoomRouteMilestone(id: "almaty", name: "알마티", requiredCumulativeMeters: 400_000),
        RoomRouteMilestone(id: "paris", name: "파리", requiredCumulativeMeters: 600_000)
    ]

    static func room(kind: JourneyRoomKind) -> JourneyRoom {
        let me = RoomMember(id: RoomStore.previewUserID, nickname: "나")
        return try! JourneyRoom(
            id: "route-preview-\(kind.rawValue)", name: kind == .group ? "시시비비" : "나의 여정",
            kind: kind, ownerID: me.id, members: [me], location: .seoul,
            nextCheckpointName: "수원", targetDistanceMeters: 30_000,
            completedDistanceMeters: 0
        )
    }

    static func view(kind: JourneyRoomKind = .group, distance: Double?) -> some View {
        let room = room(kind: kind)
        return NavigationStack {
            RoomRouteView(
                room: room,
                routeData: distance.map {
                    RoomRouteData(roomID: room.id, cumulativeDistanceMeters: $0, milestones: milestones)
                }
            )
        }
    }
}

#Preview("초기 · 0km") { RoomRoutePreview.view(distance: 0) }
#Preview("일부 달성 · 그룹") { RoomRoutePreview.view(distance: 92_510) }
#Preview("다음 마일스톤 직전") { RoomRoutePreview.view(distance: 99_999) }
#Preview("달성 기준과 일치") { RoomRoutePreview.view(distance: 100_000) }
#Preview("모든 마일스톤 달성") { RoomRoutePreview.view(distance: 600_000) }
#Preview("개인 방") { RoomRoutePreview.view(kind: .personal, distance: 92_510) }
#Preview("미연동") { RoomRoutePreview.view(distance: nil) }
