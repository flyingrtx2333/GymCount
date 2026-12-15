import SwiftUI

struct WatchPrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GymStyle.spacing) {
                Text(String(localized: "训练保存在手表和配对的 iPhone 上。你可以授权同步至 Apple 健康。"))
                Text(String(localized: "计数反馈")).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
                Text(String(localized: "提交后，开发者会保存本组动作、负重、次数、手腕采样、设备版本和随机安装编号，用于改进计数。"))
                Link(String(localized: "完整隐私政策"), destination: .gymCountPrivacyPolicy)
                    .foregroundStyle(GymStyle.accent)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("settings.privacy.policy")
            }.gymPageContent()
        }
        .gymPage().gymNavigationTitle(String(localized: "隐私政策"), back: { dismiss() }, fullHeightScroll: true)
    }
}

#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
struct WatchAdvancedSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            NavigationLink { CollectionView() } label: {
                Label(String(localized: "采集测试"), systemImage: "waveform.path")
            }.accessibilityIdentifier("settings.capture")
        }
        .gymPage()
        .gymNavigationTitle(String(localized: "高级"), back: { dismiss() }, fullHeightScroll: true)
    }
}
#endif
