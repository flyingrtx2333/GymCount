//
//  HelpView.swift
//  GymCount Watch App
//
//  Created by 向钧升 on 2025/9/26.
//

import SwiftUI

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                guide("开始训练", icon: "play.fill", text: "在首页点选动作，按提示设置器械重量。")
                guide("计数核对", icon: "plusminus", text: "手表自动计数，用 − 或 + 调整本组次数。")
                guide("查看记录", icon: "chart.bar.fill", text: "点「结束」保存，到首页的「历史」查看。")
                guide("Siri", icon: "waveform", text: "说「用健身计数器开始哑铃弯举」。短口令可在 iPhone 版「设置 → Siri 语音启动」中添加。")
                guide("健康同步", icon: "heart", text: "在设置中允许写入体能训练，开启自动同步或手动同步历史记录。")
            }
            .gymPageContent()
        }
        .gymPage()
        .gymNavigationTitle(NSLocalizedString("help_title", comment: "使用帮助"), back: { dismiss() }, fullHeightScroll: true)
    }

    private func guide(_ title: LocalizedStringKey, icon: String, text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: GymStyle.spacing) {
            Image(systemName: icon).font(GymStyle.body).foregroundStyle(GymStyle.accent)
                .frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(GymStyle.button).foregroundStyle(GymStyle.ink)
                Text(text).font(GymStyle.caption).foregroundStyle(GymStyle.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HelpView()
}
