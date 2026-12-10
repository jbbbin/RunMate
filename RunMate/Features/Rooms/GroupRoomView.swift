import SwiftUI

struct GroupRoomView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(RoomStore.self) private var rooms: RoomStore?

    private let initialRoom: JourneyRoom

    init(room: JourneyRoom) {
        initialRoom = room
    }

    private var room: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == initialRoom.id }) ?? initialRoom
    }

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                RoomCheckpointProgressCard(room: room)
                    .padding(.bottom, 29)

                HStack {
                    Text("방 멤버 \(room.members.count)명")
                        .font(.custom("Pretendard-Regular", size: 16, relativeTo: .body))
                        .foregroundStyle(Color(red: 237 / 255, green: 237 / 255, blue: 237 / 255))
                    Spacer()
                    NavigationLink {
                        RoomRankingView(room: room)
                    } label: {
                        Text("랭킹보기")
                            .font(JourneyFont.caption)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(.white.opacity(0.3), in: Capsule())
                    }
                    .accessibilityIdentifier("groupRoom.ranking")
                }
                .padding(.horizontal, 7)
                .padding(.bottom, 16)

                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach(room.members) { member in
                        GroupRoomMemberCard(member: member)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 36)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background {
            JourneyBackground(imageName: "SEOUL")
                .overlay { Color.black.opacity(0.3).ignoresSafeArea() }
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
                NavigationLink {
                    RoomRouteView(room: room)
                } label: {
                    Image(systemName: "point.bottomleft.forward.to.point.topright.scurvepath")
                        .font(.system(size: 22))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
                .accessibilityLabel("여정 루트")
                .accessibilityIdentifier("groupRoom.route")
            }
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    RoomSettingsView(room: room, inviteCode: nil,
                                     showsInviteCode: true, showsLeaveButton: true)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 22))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
                .accessibilityLabel("방 설정")
                .accessibilityIdentifier("groupRoom.settings")
            }
        }
        .tint(.white)
    }

}

/// 그룹 방과 개인 방이 같은 체크포인트 진행 상태를 표시합니다.
struct RoomCheckpointProgressCard: View {
    let room: JourneyRoom

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(room.location.name)
                .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2))
                .padding(.bottom, 12)
            Text("다음 체크포인트, \(room.nextCheckpointName)까지")
                .font(JourneyFont.body)
                .padding(.bottom, 13)
            (Text(room.remainingDistanceMeters.journeyKilometers)
                .font(.custom("Pretendard-Bold", size: 32, relativeTo: .largeTitle))
             + Text("Km")
                .font(.custom("Pretendard-Bold", size: 24, relativeTo: .title2)))
                .monospacedDigit()

            Spacer(minLength: 0)
            ProgressView(value: room.progress)
                .progressViewStyle(RoomCheckpointProgressStyle())
                .accessibilityLabel("다음 체크포인트까지의 진행률")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, minHeight: 183, maxHeight: 183, alignment: .leading)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 18))
        .overlay(alignment: .topTrailing) {
            Image("RunnerIdle")
                .resizable()
                .frame(width: 124, height: 120)
                .padding(.top, 18)
                .padding(.trailing, 25)
                .accessibilityHidden(true)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(.white.opacity(0.65), lineWidth: 1)
                .shadow(color: .white.opacity(0.55), radius: 4)
        }
    }
}

private struct RoomCheckpointProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.4))
                Capsule()
                    .fill(Color(red: 217 / 255, green: 246 / 255, blue: 122 / 255))
                    .frame(width: geometry.size.width * min(max(configuration.fractionCompleted ?? 0, 0), 1))
            }
        }
        .frame(height: 17)
    }
}

private struct GroupRoomMemberCard: View {
    let member: RoomMember

    var body: some View {
        GeometryReader { geometry in
            let avatarSize = min(69, geometry.size.width * 0.39)
            VStack(spacing: 11) {
                HStack(spacing: 10) {
                    Image("GroupMemberAvatar")
                        .resizable()
                        .frame(width: avatarSize - 2, height: avatarSize - 8)
                        .frame(width: avatarSize, height: avatarSize)
                        .background(.white.opacity(member.isRunning ? 1 : 0.55), in: Circle())
                        .opacity(member.isRunning ? 1 : 0.55)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 12) {
                        Text(member.nickname)
                            .font(JourneyFont.labelBold)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        (Text((member.distanceMeters ?? 0).journeyKilometers)
                            .font(.custom("Pretendard-Bold", size: 20, relativeTo: .title3))
                         + Text("km")
                            .font(JourneyFont.body))
                            .lineLimit(1)
                    }
                    .foregroundStyle(member.isRunning ? .white : Color(white: 66 / 255))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(status(at: context.date))
                        .font(.custom("Pretendard-Bold", size: 11, relativeTo: .caption2))
                        .foregroundStyle(member.isRunning ? Color(white: 17 / 255) : .black)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 23)
                        .background(.white.opacity(member.isRunning ? 1 : 0.7), in: Capsule())
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(member.isRunning ? Color.black.opacity(0.3) : Color.white.opacity(0.1),
                        in: RoundedRectangle(cornerRadius: 18))
        }
        .frame(height: 125)
        .accessibilityElement(children: .combine)
    }

    private func status(at date: Date) -> String {
        guard member.isRunning else { return "Zzz..." }
        guard let startedAt = member.runningStartedAt else { return "달리는 중" }
        let minutes = max(Int(date.timeIntervalSince(startedAt) / 60), 0)
        if minutes >= 60 { return "\(minutes / 60)시간 동안 달리는 중" }
        return "\(max(minutes, 1))분 동안 달리는 중"
    }
}

private enum GroupRoomPreview {
    static func room(memberCount: Int) -> JourneyRoom {
        let members = (0..<memberCount).map { index in
            RoomMember(
                id: "preview-\(index)", nickname: index == 0 ? "젠다섯글자" : "멤버 \(index + 1)",
                isRunning: index < 2,
                distanceMeters: 7_000,
                runningStartedAt: index < 2 ? .now.addingTimeInterval(-3_600) : nil
            )
        }
        return try! JourneyRoom(
            id: "group-preview-\(memberCount)", name: "시시비비", kind: .group,
            ownerID: members[0].id, members: members, location: .seoul,
            nextCheckpointName: "수원", targetDistanceMeters: 39_000, completedDistanceMeters: 9_000
        )
    }
}

#Preview("멤버 2명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 2)) } }
#Preview("멤버 3명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 3)) } }
#Preview("멤버 4명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 4)) } }
#Preview("멤버 5명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 5)) } }
#Preview("멤버 6명") {
    NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 6)) }
}
#Preview("러닝/휴식 혼재") {
    NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 4)) }
}
