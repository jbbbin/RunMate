import SwiftUI

struct OnboardingView: View {
    let onStart: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selection = Page.friends

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 402, geometry.size.height / 778, 1)
            let compact = dynamicTypeSize.isAccessibilitySize

            VStack(spacing: 0) {
                TabView(selection: $selection) {
                    ForEach(Page.allCases, id: \.self) { page in
                        pageContent(page, scale: scale, scrolls: compact)
                            .tag(page)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxHeight: .infinity)

                pageIndicator
                    .padding(.top, (compact ? 4 : 55) * scale)

                startButton
                    .padding(.top, (compact ? 12 : 61) * scale)
                    .padding(.bottom, 20 * scale)
            }
        }
        .background(OnboardingPalette.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func pageContent(_ page: Page, scale: CGFloat, scrolls: Bool) -> some View {
        let content = VStack(spacing: 0) {
            OnboardingArtwork(page: page, scale: scrolls ? scale * 0.78 : scale)

            VStack(spacing: 14) {
                Text(page.title)
                    .font(.custom("Pretendard-Regular", size: 24, relativeTo: .title2))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)

                Text(page.subtitle)
                    .font(JourneyFont.body)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            .padding(.top, (scrolls ? 16 : 36) * scale)
        }

        return Group {
            if scrolls {
                ScrollView { content.padding(.vertical, 12) }
            } else {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    content
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("onboarding.page.\(page.rawValue)")
    }

    private var pageIndicator: some View {
        HStack(spacing: 0) {
            ForEach(Page.allCases, id: \.self) { page in
                let selected = selection == page
                Button {
                    select(page)
                } label: {
                    Capsule()
                        .fill(.white.opacity(selected ? 1 : 0.5))
                        .frame(width: selected ? 25 : 9, height: 9)
                        .padding(.horizontal, 5)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(page.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("온보딩 페이지")
        .accessibilityValue("\(selection.rawValue + 1) / \(Page.allCases.count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                if let next = Page(rawValue: selection.rawValue + 1) { select(next) }
            case .decrement:
                if let previous = Page(rawValue: selection.rawValue - 1) { select(previous) }
            @unknown default: break
            }
        }
    }

    private var startButton: some View {
        Button(action: onStart) {
            Text("시작하기")
                .font(.custom("Pretendard-Bold", size: 20, relativeTo: .title3))
                .foregroundStyle(OnboardingPalette.background)
                .padding(.horizontal, 24)
                .padding(.vertical, 8)
                .frame(minWidth: 230, minHeight: 50)
                .background(OnboardingPalette.lime, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.start")
    }

    private func select(_ page: Page) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
            selection = page
        }
    }

    fileprivate enum Page: Int, CaseIterable {
        case friends, journey, destinations

        var title: String {
            switch self {
            case .friends: "친구와 함께 달려요"
            case .journey: "함께 달린 만큼 멀리 떠나요"
            case .destinations: "새로운 도시를 만나봐요"
            }
        }

        var subtitle: String {
            switch self {
            case .friends: "각자의 러닝 거리가 하나의 여정으로 모여요"
            case .journey: "거리가 쌓일수록 다음 여행지에 가까워져요"
            case .destinations: "목표 거리를 달성하면 다음 여행지가 열려요"
            }
        }
    }
}

private enum OnboardingPalette {
    static let background = Color("LaunchBackground")
    static let lime = Color(red: 217.0 / 255, green: 246.0 / 255, blue: 122.0 / 255)
}

private struct OnboardingArtwork: View {
    let page: OnboardingView.Page
    let scale: CGFloat

    var body: some View {
        // These layers share the same 402 × 368 artboard. Scale the artwork as a unit.
        ZStack(alignment: .topLeading) {
            switch page {
            case .friends: friendsArtwork
            case .journey: journeyArtwork
            case .destinations: destinationsArtwork
            }
        }
        .frame(width: 402, height: 368, alignment: .topLeading)
        .clipped()
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: 402 * scale, height: 368 * scale, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private var friendsArtwork: some View {
        ZStack(alignment: .topLeading) {
            Image("OnboardingRoute").resizable()
                .frame(width: 468.003, height: 303.632)
                .offset(x: -38, y: 40)

            routeMarker("수원").offset(x: 268, y: 202)

            Image("OnboardingRunnerLime").resizable()
                .frame(width: 241, height: 243)
                .shadow(color: .black.opacity(0.25), radius: 15, y: 4)
                .offset(x: 11, y: 84)

            Image("OnboardingRunnerBlue").resizable()
                .frame(width: 202 * 2.8277, height: 189 * 1.6981)
                .offset(x: -202 * 0.891, y: -189 * 0.4119)
                .frame(width: 202, height: 189, alignment: .topLeading)
                .clipped()
                .shadow(color: .black.opacity(0.25), radius: 15, y: 4)
                .offset(x: 188, y: 138)

            HStack(spacing: 10) {
                Image("OnboardingFriendIcon").resizable()
                    .frame(width: 16.7969, height: 17.5684)
                Text("친구 \(Text("2명").font(.custom("Pretendard-Bold", fixedSize: 14)))이 러닝 중")
                    .font(.custom("Pretendard-Regular", fixedSize: 14))
            }
            .foregroundStyle(.white)
            .frame(width: 167, height: 30)
            .background(.white.opacity(0.2), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.15)) }
            .offset(x: 199, y: 60)

            routeMarker("서울").offset(x: -26, y: 1)
        }
    }

    private func routeMarker(_ city: String) -> some View {
        Text(city)
            .font(.custom("Pretendard-Bold", fixedSize: 16))
            .foregroundStyle(OnboardingPalette.background.opacity(0.7))
            .frame(width: 82, height: 82)
            .background(OnboardingPalette.lime.opacity(0.65), in: Circle())
            .overlay { Circle().strokeBorder(.white.opacity(0.38)) }
    }

    private var journeyArtwork: some View {
        ZStack(alignment: .topLeading) {
            Image("OnboardingSeoul").resizable()
                .frame(width: 402, height: 368 * 2.4858)
                .offset(y: -368 * 1.0071)
                .frame(width: 402, height: 368, alignment: .topLeading)
                .clipped()
                .opacity(0.8)

            LinearGradient(
                stops: [
                    .init(color: OnboardingPalette.background, location: 0),
                    .init(color: OnboardingPalette.background.opacity(0), location: 0.49519),
                    .init(color: OnboardingPalette.background, location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(width: 402, height: 368)

            VStack(alignment: .leading, spacing: 12) {
                Text("서울")
                    .font(.custom("Pretendard-Bold", fixedSize: 24))

                Text("다음 체크포인트, 수원까지")
                    .font(.custom("Pretendard-Regular", fixedSize: 16))

                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("30").font(.custom("Pretendard-Bold", fixedSize: 32))
                    Text("Km").font(.custom("Pretendard-Bold", fixedSize: 24))
                }
                .padding(.leading, 5)
            }
            .foregroundStyle(.white)
            .offset(x: 45, y: 98)

            Image("RunnerIdle").resizable()
                .frame(width: 124, height: 120)
                .offset(x: 242, y: 113)

            ZStack(alignment: .leading) {
                Image("OnboardingProgressTrack").resizable()
                    .frame(width: 313, height: 34)
                    .padding(.leading, 1)
                Capsule().fill(OnboardingPalette.lime).frame(width: 73, height: 34)
            }
            .offset(x: 37, y: 259)
        }
    }

    private var destinationsArtwork: some View {
        VStack(alignment: .leading, spacing: 11) {
            cityRow(["OnboardingCityPamukkale", "OnboardingCitySnow", "OnboardingCityAurora"])
                .offset(x: 18)
            cityRow(["OnboardingCitySunset", "OnboardingCityJeju", "Suwon"])
                .offset(x: -43)
        }
        .offset(y: 5)
    }

    private func cityRow(_ names: [String]) -> some View {
        HStack(spacing: 11) {
            ForEach(names, id: \.self) { name in
                Image(name).resizable().scaledToFill()
                    .frame(width: 135, height: 166)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
            }
        }
    }
}
