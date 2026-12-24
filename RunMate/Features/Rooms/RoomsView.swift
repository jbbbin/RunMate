import SwiftUI

struct RoomsView: View {
    @Environment(RoomStore.self) private var rooms
    @State private var showsRoomOptions = false
    @State private var showsCreateRoom = false
    @State private var showsJoinRoom = false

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
                            NavigationLink {
                                GroupRoomView(room: room)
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
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                            .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.2), lineWidth: 1) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("새 방 만들기")
                    .environment(\.colorScheme, .dark)
                    .accessibilityIdentifier("rooms.create")
                }
                .padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background { JourneyBackground(imageName: "SEOUL", dimmed: true) }
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.selection, trigger: rooms.pinnedRoomID)
            .navigationDestination(isPresented: $showsCreateRoom) {
                CreateRoomView()
            }
            .navigationDestination(isPresented: $showsJoinRoom) {
                JoinRoomView()
            }
        }
        .sheet(isPresented: $showsRoomOptions) {
            RoomAddOptionsSheet(
                onCreateRoom: { showsCreateRoom = true },
                onJoinRoom: { showsJoinRoom = true }
            )
            .presentationDetents([.height(428)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            .presentationBackground(Color(red: 17 / 255, green: 23 / 255, blue: 43 / 255).opacity(0.96))
        }
    }
}
