import SwiftUI

struct RoomAddOptionsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onCreateRoom: () -> Void
    let onJoinRoom: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("어떤 방을 이용할까요?")
                .font(.custom("Pretendard-Bold", size: 24))
                .foregroundStyle(.white)

            Text("함께 달릴 새로운 여정을 시작해 보세요.")
                .font(JourneyFont.label)
                .foregroundStyle(.white.opacity(0.65))
                .padding(.top, 6)

            VStack(spacing: 12) {
                optionButton(
                    icon: "plus.circle",
                    title: "새로운 방 만들기",
                    subtitle: "친구들과 함께할 방을 직접 만들어요",
                    action: onCreateRoom
                )

                optionButton(
                    icon: "person.badge.plus",
                    title: "초대받은 방 들어가기",
                    subtitle: "초대 코드로 친구의 방에 참여해요",
                    action: onJoinRoom
                )
            }
            .padding(.top, 24)

            // 크기와 배경을 라벨 안에 둬야 글자뿐 아니라 회색 칸 전체가 눌립니다.
            Button { dismiss() } label: {
                Text("취소")
                    .font(JourneyFont.bodyBold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                    .contentShape(RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .padding(.top, 20)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 22)
        .environment(\.colorScheme, .dark)
    }

    private func optionButton(
        icon: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                action()
            }
        } label: {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 25, weight: .regular))
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(JourneyFont.bodyBold)
                    Text(subtitle)
                        .font(JourneyFont.caption)
                        .foregroundStyle(.white.opacity(0.6))
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(.white.opacity(0.1), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }
}
