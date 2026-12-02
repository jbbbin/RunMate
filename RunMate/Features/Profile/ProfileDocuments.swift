import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        PolicyDocumentView(title: "개인정보 처리방침", content: ProfileDocumentCopy.privacyPolicy)
    }
}

struct TermsOfServiceView: View {
    var body: some View {
        PolicyDocumentView(title: "서비스 이용약관", content: ProfileDocumentCopy.termsOfService)
    }
}

private struct PolicyDocumentView: View {
    let title: String
    let content: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(content.components(separatedBy: "\n\n"), id: \.self) { section in
                    let parts = section.split(separator: "\n", maxSplits: 1)
                    if let heading = parts.first {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(String(heading))
                                .font(JourneyFont.bodyBold)
                                .accessibilityAddTraits(.isHeader)

                            if parts.count == 2 {
                                Text(String(parts[1]))
                                    .font(JourneyFont.caption)
                                    .lineSpacing(1)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .profileCard()
            .compositingGroup()
            .shadow(color: .black.opacity(0.08), radius: 2.5, y: 2)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .profileScreen(title)
    }
}

private enum ProfileDocumentCopy {
    static let privacyPolicy = """
    1. 개인정보 처리방침의 의의
    네이버주식회사(이하 ‘네이버’ 또는 회사’)는 회사의 서비스 및 제품(이하 ‘서비스’)을 제공하는 모든 과정에서 개인정보 보호법 등 개인정보 보호 관련 법령의 요구사항을 준수하기 위한 노력을 기울입니다. 또한 개인정보 보호에 관한 국제 규범을 준수하기 위한 활동도 수행합니다.
    본 개인정보 처리방침은 개인정보 보호법을 기준으로 작성하되, 네이버 내에서의 이용자 개인정보 처리 현황을 최대한 알기 쉽고 상세하게 설명하기 위해 노력하였습니다.이는 쉬운 용어를 사용한 개인정보 처리방침 작성 원칙인 ‘Plain Language Privacy Policy(쉬운 용어를 사용한 개인정보 처리방침)’를 도입한 것입니다.

    2. 수집하는 개인정보
    회원가입을 하지 않아도 정보 검색, 콘텐츠 보기 등 대부분의 네이버 서비스를 이용할 수 있습니다. 이때 서비스 제공에 필요한 최소한의 범위에서 자동으로 생성되는 정보를 수집하여 이용할 수 있으며, 접속한 이용자는 식별하지 않습니다.
    메일, 카페, 블로그 등 회원제 또는 개인화 서비스를 이용하기 위해 회원가입을 하는 경우, 네이버 이용약관, 네이버 운영정책, 기타 개별 서비스 운영정책 및 본 개인정보 처리방침의 내용에 기반하여 네이버와 서비스 이용 계약을 체결하게 됩니다.

    3. 수집한 개인정보의 이용
    회원 관리를 위하여 개인정보를 이용합니다.
    회원 가입 의사의 확인, 연령 확인 및 법정대리인 동의 진행, 이용자 및 법정대리인의 본인 확인, 이용자 식별, 회원탈퇴 의사의 확인 등 회원관리를 위하여 개인정보를 이용합니다.
    이용자 보호 및 안전한 서비스 이용환경 구축을 위하여 개인정보를 이용합니다.
    법령 및 네이버 이용약관을 위반하는 회원에 대한 이용 제한 조치, 부정 이용 행위를 포함하여 서비스의 원활한 운영에 지장을 주는 행위 방지 및 제재, 계정도용 및 부정거래 방지, 보안/프라이버시안전 측면에서 이용자가 안심하고 이용할 수 있는 서비스 이용환경 구축을 위해 개인정보를 이용합니다.
    """

    static let termsOfService = """
    1. 개인정보 처리방침의 의의
    네이버주식회사(이하 ‘네이버’ 또는 회사’)는 회사의 서비스 및 제품(이하 ‘서비스’)을 제공하는 모든 과정에서 개인정보 보호법 등 개인정보 보호 관련 법령의 요구사항을 준수하기 위한 노력을 기울입니다. 또한 개인정보 보호에 관한 국제 규범을 준수하기 위한 활동도 수행합니다.
    본 개인정보 처리방침은 개인정보 보호법을 기준으로 작성하되, 네이버 내에서의 이용자 개인정보 처리 현황을 최대한 알기 쉽고 상세하게 설명하기 위해 노력하였습니다.이는 쉬운 용어를 사용한 개인정보 처리방침 작성 원칙인 ‘Plain Language Privacy Policy(쉬운 용어를 사용한 개인정보 처리방침)’를 도입한 것입니다.

    2. 수집하는 개인정보
    회원가입을 하지 않아도 정보 검색, 콘텐츠 보기 등 대부분의 네이버 서비스를 이용할 수 있습니다. 이때 서비스 제공에 필요한 최소한의 범위에서 자동으로 생성되는 정보를 수집하여 이용할 수 있으며, 접속한 이용자는 식별하지 않습니다.
    메일, 카페, 블로그 등 회원제 또는 개인화 서비스를 이용하기 위해 회원가입을 하는 경우, 네이버 이용약관, 네이버 운영정책, 기타 개별 서비스 운영정책 및 본 개인정보 처리방침의 내용에 기반하여 네이버와 서비스 이용 계약을 체결하게 됩니다.

    3. 수집한 개인정보의 이용
    회원 관리를 위하여 개인정보를 이용합니다.
    회원 가입 의사의 확인, 연령 확인 및 법정대리인 동의 진행, 이용자 및 법정대리인의 본인 확인, 이용자 식별, 회원탈퇴 의사의 확인 등 회원관리를 위하여 개인정보를 이용합니다.
    이용자 보호 및 안전한 서비스 이용환경 구축을 위하여 개인정보를 이용합니다.
    법령 및 네이버 이용약관을 위반하는 회원에 대한 이용 제한 조치, 부정 이용 행위를 포함하여 서비스의 원활한 운영에 지장을 주는 행위 방지 및 제재, 계정도용 및 부정거래 방지, 보안/프라이버시안전 측면에서 이용자가 안심하고 이용할 수 있는 서비스 이용환경 구축을 위해 개인정보를 이용합니다.
    """
}
