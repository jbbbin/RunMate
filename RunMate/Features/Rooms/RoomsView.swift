import SwiftUI

struct RoomsView: View {
    @Environment(RoomStore.self) private var rooms
    @State private var showsRoomOptions = false
    @State private var showsCreateRoom = false
    @State private var showsJoinRoom = false
    @State private var openedGroup: JourneyRoom?
    @State private var showsGroup = false
    /// 안내 창에서 고른 다음 화면. 창이 닫히는 도중에 열면 상단 바 유리가 밝은 모양으로 굳어, 다 닫힌 뒤에 엽니다.
    @State private var openNext: (() -> Void)?
    @State private var showsConsent = false

    var body: some View {
        NavigationStack {
            ScrollView {
                // 시스템 큰 제목은 어두운 배경에서도 검은색으로 나와 직접 그립니다.
                Text("방 목록")
                    .font(.custom("Pretendard-Bold", size: 28, relativeTo: .largeTitle))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 26).padding(.top, 48)
                    .accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 22) {
                    ForEach(rooms.rooms) { room in
                        if room.kind == .group {
                            Button {
                                openedGroup = room
                                showsGroup = true
                            } label: {
                                JourneyRoomCard(room: room, isPinned: rooms.pinnedRoomID == room.id)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(room.name), \(room.location.name), \(room.members.count)명, 방 보기")
                            .contextMenu {
                                Button("러닝 탭에 고정", systemImage: "pin.fill") { rooms.pin(room.id) }
                            }
                        } else {
                            NavigationLink {
                                SingleRoomView(room: room)
                            } label: {
                                JourneyRoomCard(room: room, isPinned: rooms.pinnedRoomID == room.id)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(room.name), \(room.location.name), 개인 방 보기")
                            .accessibilityIdentifier("rooms.personal.\(room.id)")
                            .contextMenu {
                                Button("러닝 탭에 고정", systemImage: "pin.fill") { rooms.pin(room.id) }
                            }
                        }
                    }
                    Button { showsRoomOptions = true } label: {
                        Image("AddRoomIcon").resizable().frame(width: 40, height: 42)
                            .frame(maxWidth: .infinity, minHeight: 79)
                            .glassSurface(in: RoundedRectangle(cornerRadius: 16)) {
                                RoundedRectangle(cornerRadius: 16)
                                    .fill(.ultraThinMaterial)
                                    .strokeBorder(.white.opacity(0.2), lineWidth: 1)
                            }
                            .contentShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("새 방 만들기")
                    .environment(\.colorScheme, .dark)
                    .accessibilityIdentifier("rooms.create")
                }
                .padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background { JourneyBackground(imageName: rooms.backgroundImageName, dimmed: true) }
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.selection, trigger: rooms.pinnedRoomID)
            .navigationDestination(isPresented: $showsGroup) {
                if let openedGroup { GroupRoomView(room: openedGroup) }
            }
            // 방에서 나가면 그 방 화면과 위에 열린 설정·랭킹 화면을 한 번에 닫습니다.
            .onChange(of: rooms.rooms.map(\.id)) { _, ids in
                if let openedGroup, !ids.contains(openedGroup.id) { showsGroup = false }
            }
            .navigationDestination(isPresented: $showsCreateRoom) {
                CreateRoomView()
            }
            .navigationDestination(isPresented: $showsJoinRoom) {
                JoinRoomView()
            }
        }
        .sheet(isPresented: $showsRoomOptions) {
            if openNext != nil, !rooms.hasSharingConsent {
                showsConsent = true
            } else {
                goNext()
            }
        } content: {
            RoomAddOptionsSheet(
                onCreateRoom: { openNext = { showsCreateRoom = true } },
                onJoinRoom: { openNext = { showsJoinRoom = true } }
            )
            .presentationDetents([.height(428)])
            .presentationDragIndicator(.visible)
            .modifier(RoomOptionsSheetBackground())
        }
        .sheet(isPresented: $showsConsent, onDismiss: goNext) { SharingConsentSheet() }
    }

    /// 고른 화면을 엽니다. 기록 공유에 동의하지 않았으면 열지 않습니다.
    private func goNext() {
        if rooms.hasSharingConsent { openNext?() }
        openNext = nil
    }
}

/// iOS 26부터는 배경을 정하지 않아야 시트가 뒤가 비치는 애플 유리로 나옵니다.
private struct RoomOptionsSheetBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content
                .presentationCornerRadius(32)
                .presentationBackground(Color(red: 17 / 255, green: 23 / 255, blue: 43 / 255).opacity(0.96))
        }
    }
}
