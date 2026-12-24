import SwiftUI

struct GroupRoomView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(RoomStore.self) private var rooms: RoomStore?

    private let initialRoom: JourneyRoom

    init(room: JourneyRoom) {
        initialRoom = room
    }

    private var room: JourneyRoom {
        rooms?.rooms.first(where: { $0.id == initialRoom.id }) ?? initialRoom
    }

    /// 글자를 아주 크게 쓰면 두 칸에 다 들어가지 않아 한 줄에 한 명씩 보여줍니다.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 13), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                RoomCheckpointProgressCard(room: room, style: .cityPhoto)
                    .padding(.bottom, 22)

                HStack {
                    Text("방 멤버 \(room.members.count)명")
                        .font(JourneyFont.body)
                        .foregroundStyle(Color(white: 237 / 255))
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
                            // 보이는 크기는 그대로 두고 누르는 영역만 44pt로 넓힙니다.
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("groupRoom.ranking")
                }
                .padding(.leading, 7)
                .padding(.trailing, 15)
                .padding(.bottom, 12)

                LazyVGrid(columns: columns, alignment: .leading, spacing: 13) {
                    ForEach(room.members) { member in
                        GroupRoomMemberCard(member: member)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 25)
            .padding(.bottom, 32)
        }
        .scrollsClearOfMainTabBar()
        .scrollIndicators(.hidden)
        .background { Color.groupRoomBackground.ignoresSafeArea() }
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .frame(width: 24, height: 24)
                }
                .modifier(GroupRoomToolbarButtonStyle())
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
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 24, height: 24)
                }
                .modifier(GroupRoomToolbarButtonStyle())
                .accessibilityLabel("여정 루트")
                .accessibilityIdentifier("groupRoom.route")
            }
            if #available(iOS 26, *) {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    RoomSettingsView(room: room, inviteCode: room.inviteCode,
                                     showsInviteCode: true, showsLeaveButton: true)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 20, weight: .medium))
                        .frame(width: 24, height: 24)
                }
                .modifier(GroupRoomToolbarButtonStyle())
                .accessibilityLabel("방 설정")
                .accessibilityIdentifier("groupRoom.settings")
            }
        }
        .tint(.white)
    }
}

private extension Color {
    static let groupRoomBackground = Color(red: 6 / 255, green: 13 / 255, blue: 46 / 255)
    static let groupRoomAvatar = Color(red: 118 / 255, green: 144 / 255, blue: 254 / 255)
    static let groupRoomRunning = Color(red: 0, green: 45 / 255, blue: 233 / 255)
    static let groupRoomRunningCard = Color(red: 149 / 255, green: 170 / 255, blue: 1).opacity(0.5)
    static let groupRoomResting = Color(red: 53 / 255, green: 62 / 255, blue: 103 / 255)
}

/// 어두운 단색 배경에서도 잘 보이도록 밝은 원 위에 검은 아이콘을 올립니다.
private struct GroupRoomToolbarButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
                .foregroundStyle(.black)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
        } else {
            content
                .foregroundStyle(.black)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(.white.opacity(0.62))
        }
    }
}

/// 그룹 방과 개인 방이 같은 체크포인트 진행 상태를 표시합니다.
struct RoomCheckpointProgressCard: View {
    enum Style {
        /// 도시 사진 배경 위에 올리는 반투명 카드. 개인 방에서 씁니다.
        case translucent
        /// 카드 안에 도시 사진을 넣은 카드. 그룹 방에서 씁니다.
        case cityPhoto
    }

    let room: JourneyRoom
    var style: Style = .translucent

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        switch style {
        case .translucent: translucentCard
        case .cityPhoto: cityPhotoCard
        }
    }

    private var translucentCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            texts()
            Spacer(minLength: 0)
            progressBar(fill: Color(red: 217 / 255, green: 246 / 255, blue: 122 / 255))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, minHeight: 183, maxHeight: 183, alignment: .leading)
        .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 18))
        .overlay(alignment: .topTrailing) { runner }
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(.white.opacity(0.65), lineWidth: 1)
                .shadow(color: .white.opacity(0.55), radius: 4)
        }
    }

    private var cityPhotoCard: some View {
        // 글자를 아주 크게 쓰면 캐릭터를 빼고 글자에 자리를 내줍니다.
        let showsRunner = !dynamicTypeSize.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 0) {
            texts(extraSpacing: 1.5)
                .lineLimit(showsRunner ? 1 : nil)
                .minimumScaleFactor(0.7)
                // 도시 이름이 길어도 캐릭터와 겹치지 않게 합니다.
                .padding(.trailing, showsRunner ? 106 : 0)
            Spacer(minLength: 6)
            progressBar(fill: .white)
        }
        .foregroundStyle(.white)
        // 남극처럼 밝은 사진에서도 흰 글자와 진행 막대가 보이게 합니다.
        .shadow(color: .black.opacity(0.45), radius: 4)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, minHeight: 183, alignment: .leading)
        .background {
            CityPhotoCrop(imageName: room.location.imageName)
                .overlay(.black.opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .shadow(color: .white, radius: 2)
        }
        .overlay(alignment: .topTrailing) {
            if showsRunner { runner }
        }
        .accessibilityElement(children: .combine)
    }

    private func texts(extraSpacing: CGFloat = 0) -> some View {
        VStack(alignment: .leading, spacing: extraSpacing) {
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
        }
    }

    private var runner: some View {
        Image("RunnerIdle")
            .resizable()
            .frame(width: 124, height: 120)
            .padding(.top, 18)
            .padding(.trailing, 25)
            .accessibilityHidden(true)
    }

    private func progressBar(fill: Color) -> some View {
        ProgressView(value: room.progress)
            .progressViewStyle(RoomCheckpointProgressStyle(fill: fill))
            .accessibilityLabel("다음 체크포인트까지의 진행률")
    }
}

/// 세로로 긴 도시 사진에서 카드에 보일 부분만 잘라 보여줍니다.
private struct CityPhotoCrop: View {
    let imageName: String

    /// 사진에서 카드 가운데에 올 높이. 디자인에서 잘라 쓴 위치입니다.
    private let focusY: CGFloat = 0.628

    var body: some View {
        GeometryReader { geometry in
            Image(imageName)
                .resizable()
                .scaledToFill()
                .frame(width: geometry.size.width)
                .alignmentGuide(.top) { $0.height * focusY - geometry.size.height / 2 }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

private struct RoomCheckpointProgressStyle: ProgressViewStyle {
    let fill: Color

    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.4))
                Capsule()
                    .fill(fill)
                    .frame(width: geometry.size.width * min(max(configuration.fractionCompleted ?? 0, 0), 1))
            }
        }
        .frame(height: 17)
    }
}

private struct GroupRoomMemberCard: View {
    let member: RoomMember

    var body: some View {
        VStack(spacing: 13) {
            HStack(alignment: .bottom, spacing: 19) {
                avatar
                VStack(alignment: .leading, spacing: 0) {
                    Text(member.nickname)
                        .font(JourneyFont.bodyBold)
                        // 가장 긴 8자 닉네임도 잘리지 않고 들어가는 크기입니다.
                        .minimumScaleFactor(0.55)
                        .padding(.bottom, 4)
                    Text("이번 러닝")
                        .font(.custom("Pretendard-Regular", size: 11, relativeTo: .caption2))
                        .foregroundStyle(Color(white: 171 / 255))
                        .padding(.bottom, 1)
                    (Text(member.recentRunMeters.journeyKilometers)
                        .font(.custom("Pretendard-Bold", size: 20, relativeTo: .title3))
                     + Text("km")
                        .font(JourneyFont.body))
                        // 거리는 잘리면 안 되므로 이름보다 더 작아질 수 있게 합니다.
                        .minimumScaleFactor(0.5)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // 칸 높이에 맞추느라 글자가 줄어들지 않게 합니다.
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(member.isRunning ? .white : Color(white: 170 / 255))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.leading, 5)

            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(status(at: context.date))
                    .font(.custom("Pretendard-Bold", size: 11, relativeTo: .caption2))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background {
                        Capsule()
                            .fill(member.isRunning ? Color.groupRoomRunning : .groupRoomResting)
                            .shadow(color: .white.opacity(member.isRunning ? 0.5 : 0), radius: 3)
                    }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 9)
        .padding(.bottom, 11)
        .frame(maxWidth: .infinity, minHeight: 125)
        .background(member.isRunning ? Color.groupRoomRunningCard : .white.opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            // 왼쪽 위와 오른쪽 아래 모서리만 밝은 유리 테두리입니다.
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.15), .white.opacity(0.4)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.7
                )
        }
        .accessibilityElement(children: .combine)
    }

    private var avatar: some View {
        Image(member.avatarImageName)
            .resizable()
            .frame(width: 67, height: 61)
            .frame(width: 69, height: 69)
            .background {
                Circle()
                    .fill(Color.groupRoomAvatar)
                    .overlay(Circle().fill(.black.opacity(member.isRunning ? 0 : 0.2)))
            }
            .overlay(alignment: .topLeading) {
                if member.isRunning {
                    Circle()
                        .fill(Color.groupRoomRunning)
                        .strokeBorder(.white, lineWidth: 1.5)
                        .frame(width: 13, height: 13)
                        .offset(x: 49, y: 2)
                }
            }
            .accessibilityHidden(true)
    }

    private func status(at date: Date) -> String {
        guard member.isRunning else { return "휴식 중" }
        guard let startedAt = member.runningStartedAt else { return "달리는 중" }
        let minutes = max(Int(date.timeIntervalSince(startedAt) / 60), 0)
        if minutes >= 60 { return "\(minutes / 60)시간 동안 달리는 중" }
        return "\(max(minutes, 1))분 동안 달리는 중"
    }
}

private extension RoomMember {
    /// 모자 색은 멤버 id로 정합니다. 누가 들어오거나 나가도 바뀌지 않습니다.
    /// `hashValue`는 앱을 켤 때마다 달라져서 id의 글자 값을 직접 더합니다.
    var avatarImageName: String {
        let sum = id.utf8.reduce(0) { $0 + Int($1) }
        return sum.isMultiple(of: 2) ? "GroupMemberAvatar" : "GroupMemberAvatarLime"
    }
}

private enum GroupRoomPreview {
    /// 앞의 세 명은 달리는 중, 나머지는 쉬는 중입니다.
    private static let members = [
        RoomMember(id: "preview-2", nickname: "젠", isRunning: true, distanceMeters: 2_300,
                   runningStartedAt: .now.addingTimeInterval(-3_600), currentRunMeters: 7_000),
        RoomMember(id: "preview-1", nickname: "하르딘", isRunning: true,
                   runningStartedAt: .now.addingTimeInterval(-1_800), currentRunMeters: 5_200),
        RoomMember(id: "preview-3", nickname: "루크", isRunning: true,
                   runningStartedAt: .now.addingTimeInterval(-900), currentRunMeters: 3_000),
        RoomMember(id: "preview-4", nickname: "클레어", lastRunMeters: 3_000),
        RoomMember(id: "preview-5", nickname: "빈"),
        RoomMember(id: "preview-7", nickname: "젠다섯글자", lastRunMeters: 12_340)
    ]

    static func room(memberCount: Int) -> JourneyRoom {
        try! JourneyRoom(
            id: "group-preview-\(memberCount)", name: "시시비비", kind: .group,
            ownerID: members[0].id, members: Array(members.prefix(memberCount))
        )
    }

    /// 한 명은 달리고 한 명은 쉬는 방.
    static let mixedPair = try! JourneyRoom(
        id: "group-preview-mixed", name: "시시비비", kind: .group,
        ownerID: members[0].id, members: [members[0], members[3]]
    )
}

#Preview("멤버 2명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 2)) } }
#Preview("멤버 3명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 3)) } }
#Preview("멤버 4명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 4)) } }
#Preview("멤버 5명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 5)) } }
#Preview("멤버 6명") { NavigationStack { GroupRoomView(room: GroupRoomPreview.room(memberCount: 6)) } }
#Preview("러닝/휴식 혼재") { NavigationStack { GroupRoomView(room: GroupRoomPreview.mixedPair) } }
