import SwiftUI

/// 방 이름이나 친구를 신고하고, 친구를 차단하는 화면.
struct RoomSafetyView: View {
    @Environment(RoomStore.self) private var rooms
    let roomID: String

    /// 신고할 대상. `member`가 `nil`이면 방 이름입니다.
    private struct Target {
        var member: RoomMember?
    }

    @State private var target: Target?
    @State private var showsReasons = false
    @State private var isSending = false
    @State private var showsSent = false
    @State private var errorMessage: String?

    private var room: JourneyRoom? { rooms.rooms.first { $0.id == roomID } }
    private var friends: [RoomMember] { room?.members.filter { $0.id != RoomStore.selfID } ?? [] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                section("방 이름") {
                    card(room?.name ?? "") {
                        reasonDialog(for: nil, on: Button { report(Target()) } label: {
                            Image(systemName: "exclamationmark.bubble")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        })
                        .accessibilityLabel("방 이름 신고")
                        .accessibilityIdentifier("safety.reportRoom")
                    }
                }
                section("친구") {
                    if friends.isEmpty {
                        Text("아직 함께하는 친구가 없어요.").font(JourneyFont.label).foregroundStyle(ProfileStyle.secondary)
                    }
                    ForEach(friends) { friend in
                        card(rooms.blockedMembers[friend.id] ?? friend.nickname, isBlocked: rooms.blockedMembers[friend.id] != nil) {
                            reasonDialog(for: friend, on: menu(for: friend))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("차단하면 그 친구의 닉네임과 러닝 활동이 내 iPhone에서 가려져요. 상대에게는 알리지 않고, 함께 모은 거리는 그대로예요.")
                    Text("신고는 운영자가 확인해요. 급한 일은 이메일로 알려 주세요.")
                    if let url = URL(string: "mailto:\(AppContact.email)") {
                        Link(AppContact.email, destination: url).font(JourneyFont.labelBold).foregroundStyle(.black)
                    }
                }
                .font(JourneyFont.caption)
                .foregroundStyle(ProfileStyle.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .disabled(isSending)
        .overlay { if isSending { ProgressView() } }
        .profileScreen("신고·차단")
        .alert("신고를 보냈어요", isPresented: $showsSent) {
            if let member = target?.member, rooms.blockedMembers[member.id] == nil {
                Button("차단하기", role: .destructive) { rooms.block(member) }
            }
            Button("확인", role: .cancel) {}
        } message: {
            Text("운영자가 확인하고 필요한 조치를 할게요.")
        }
        .alert("신고를 보내지 못했어요", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("확인", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// 누른 버튼 옆에 신고 이유를 띄웁니다. iOS 26부터는 이 창이 붙은 곳을 가리키는 말풍선으로 나옵니다.
    private func reasonDialog(for member: RoomMember?, on button: some View) -> some View {
        button.confirmationDialog("신고하는 이유", isPresented: Binding(
            get: { showsReasons && target?.member?.id == member?.id },
            set: { if !$0 { showsReasons = false } }
        ), titleVisibility: .visible) {
            ForEach(member == nil ? [.offensiveName, .impersonation] : RoomReport.Reason.allCases) { reason in
                Button(reason.title) { send(reason) }
            }
            Button("취소", role: .cancel) {}
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(ProfileStyle.sectionTitle).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func card<Accessory: View>(
        _ name: String, isBlocked: Bool = false, @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 8) {
            Text(name).font(JourneyFont.bodyBold).lineLimit(1)
            if isBlocked {
                Text("차단함").font(JourneyFont.caption).foregroundStyle(ProfileStyle.secondary)
            }
            Spacer(minLength: 8)
            accessory()
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .frame(minHeight: 60)
        .profileCard()
    }

    private func menu(for friend: RoomMember) -> some View {
        Menu {
            Button("신고하기", systemImage: "exclamationmark.bubble") { report(Target(member: friend)) }
            if rooms.blockedMembers[friend.id] == nil {
                Button("차단하기", systemImage: "hand.raised", role: .destructive) { rooms.block(friend) }
            } else {
                Button("차단 풀기", systemImage: "hand.raised.slash") { rooms.unblock(friend.id) }
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("\(rooms.blockedMembers[friend.id] ?? friend.nickname) 신고 또는 차단")
        .accessibilityIdentifier("safety.menu.\(friend.id)")
    }

    private func report(_ target: Target) {
        self.target = target
        showsReasons = true
    }

    private func send(_ reason: RoomReport.Reason) {
        guard let target, !isSending else { return }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await rooms.report(memberID: target.member?.id, inRoom: roomID, reason: reason)
                showsSent = true
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
