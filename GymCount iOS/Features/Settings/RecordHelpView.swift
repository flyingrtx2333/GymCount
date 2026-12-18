import SwiftUI

struct RecordHelpView: View {
    #if GYMCOUNT_SYNC
    @State private var showingSync = false
    #endif
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth = 28.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Studio.spacing) {
                #if GYMCOUNT_SYNC
                guide("开始训练", icon: "applewatch", text: "在手表首页点选动作，按提示设置器械重量。")
                VStack(alignment: .leading, spacing: 8) {
                    guide("Siri", icon: "waveform", text: "说「用健身计数器开始哑铃弯举」，或添加短口令。")
                    NavigationLink { SiriWorkoutSettingsView() } label: {
                        Label("Siri 语音启动", systemImage: "plus.circle")
                            .font(Studio.Fonts.primaryAction).frame(minHeight: Studio.controlHeight)
                    }
                    .buttonStyle(RecordPressStyle())
                    .padding(.leading, typeSize.isAccessibilitySize ? 0 : iconWidth + 12)
                    .accessibilityIdentifier("help-workout-shortcuts")
                }
                guide("实时播报", icon: "speaker.wave.2", text: "在「训练」页查看次数和心率。点扬声器开关语音，在设置中选择播报内容。")
                #endif
                guide("训练记录", icon: "list.bullet.rectangle", text: "点「补记」添加训练，向左轻扫记录可编辑或删除。")
                guide("趋势", icon: "chart.xyaxis.line", text: "点柱子查看对应时段的动作和肌群，再点一次取消选择。")
                guide("备份与恢复", icon: "externaldrive", text: "在「设置 → 数据」备份或恢复记录。")
                #if GYMCOUNT_SYNC
                Button { showingSync = true } label: {
                    HStack(spacing: 8) {
                        guide("手表同步", icon: "arrow.triangle.2.circlepath", text: "手表上的记录还没出现时，点这里同步。")
                        Image(systemName: "chevron.forward")
                            .font(Studio.Fonts.control).foregroundStyle(Studio.muted)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(RecordPressStyle())
                .accessibilityIdentifier("help-watch-sync")
                #endif
                Text("肌肉模型改编自 [Écorché](https://github.com/Charleeh/ecorche)，基于 BodyParts3D 和 Z-Anatomy，采用 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 授权")
                    .font(Studio.Fonts.caption).foregroundStyle(Studio.muted).tint(Studio.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Studio.inset)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .recordCanvasSpacing()
        .background(Studio.background)
        .navigationTitle(String(localized: "使用帮助"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        #if GYMCOUNT_SYNC
        .recordSyncDialog(isPresented: $showingSync)
        #endif
    }

    private func guide(_ title: LocalizedStringKey, icon: String, text: LocalizedStringKey) -> some View {
        let symbol = Image(systemName: icon)
            .font(Studio.Fonts.section).imageScale(typeSize.isAccessibilitySize ? .medium : .large)
            .foregroundStyle(Studio.accent).accessibilityHidden(true)
        let heading = Text(title).font(Studio.Fonts.section).foregroundStyle(Studio.ink)
        let instruction = Text(text).font(Studio.Fonts.body).foregroundStyle(Studio.muted)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        symbol
                        heading
                    }
                    instruction
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    symbol.frame(width: iconWidth)
                    VStack(alignment: .leading, spacing: 4) {
                        heading
                        instruction
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
