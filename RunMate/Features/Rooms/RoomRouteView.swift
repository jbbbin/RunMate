import SwiftUI

struct RoomRouteView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RoomStore.self) private var rooms: RoomStore?

    let room: JourneyRoom

    private var currentRoom: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == room.id }) ?? room
    }

    /// 올림하지 않습니다. 아직 도착하지 않은 도시의 거리가 먼저 보이지 않게 하기 위해서입니다.
    private var distanceText: String { RunFormat.kilometers(currentRoom.totalDistanceMeters) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(distanceText)
                    .font(.system(size: 55, weight: .semibold))
                Text("km")
                    .font(.system(size: 32.5, weight: .regular))
            }
            .foregroundStyle(.white)
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("현재 누적 거리 \(distanceText)킬로미터")
            .padding(.top, 17)
            .padding(.bottom, 18)

            ScrollView {
                RoomRouteCanvas(totalMeters: currentRoom.totalDistanceMeters)
                    .padding(.bottom, 40)
            }
            .scrollsClearOfMainTabBar()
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
    let totalMeters: Double
    private let locations = JourneyLocation.allCases

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ForEach(0..<locations.count - 1, id: \.self) { index in
                    let reached = totalMeters >= locations[index + 1].cumulativeMeters
                    let connector = RoomRouteConnector(index: index)
                    connector
                        .stroke(reached ? Color(white: 0.60) : Color(white: 0.24),
                                style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
                    connector
                        .stroke(.white.opacity(reached ? 0.76 : 0.57),
                                style: StrokeStyle(lineWidth: 1.5, lineCap: .round,
                                                   dash: [5, 5]))
                }

                ForEach(Array(locations.enumerated()), id: \.element.id) { index, location in
                    RoomRouteMilestoneBadge(
                        name: location.name,
                        isReached: totalMeters >= location.cumulativeMeters
                    )
                    .position(RoomRouteLayout.center(at: index, width: geometry.size.width))
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(height: RoomRouteLayout.height(for: locations.count))
    }
}

private struct RoomRouteMilestoneBadge: View {
    let name: String
    let isReached: Bool

    var body: some View {
        Text(name)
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
            .accessibilityLabel("\(name), \(isReached ? "달성" : "미달성")")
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
    static func view(kind: JourneyRoomKind = .group, distance: Double) -> some View {
        let me = RoomMember(id: RoomStore.selfID, nickname: "나", distanceMeters: distance)
        let room = try! JourneyRoom(
            id: "route-preview-\(kind.rawValue)", name: kind == .group ? "시시비비" : "나의 여정",
            kind: kind, ownerID: me.id, members: [me]
        )
        return NavigationStack { RoomRouteView(room: room) }
    }
}

#Preview("초기 · 0km") { RoomRoutePreview.view(distance: 0) }
#Preview("제주까지 · 그룹") { RoomRoutePreview.view(distance: 92_510) }
#Preview("사하라 사막 직전") { RoomRoutePreview.view(distance: 119_999) }
#Preview("사하라 사막 도착") { RoomRoutePreview.view(distance: 120_000) }
#Preview("완주") { RoomRoutePreview.view(distance: JourneyLocation.finishMeters) }
#Preview("개인 방") { RoomRoutePreview.view(kind: .personal, distance: 92_510) }
