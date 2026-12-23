#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
import SwiftUI

struct PhoneDeveloperToolsView: View {
    var companion = CompanionPreferences()
    var body: some View {
        List {
            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("App 语言", systemImage: "globe")
                }
                #if GYMCOUNT_SYNC
                NavigationLink(companion.character.previewTitle()) { CompanionPreview() }
                #endif
            }
            .recordSectionStyle()
            Section {
                NavigationLink(String(localized: "同步录像与采样")) { PhoneCaptureView() }
                NavigationLink(String(localized: "采集记录与标注")) { VideoCaptureHistoryView() }
            }
            .recordSectionStyle()
        }
        .listStyle(.plain).recordListStyle().font(Studio.Fonts.body).recordCanvasSpacing()
        .navigationTitle(String(localized: "开发者工具"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Studio.background, for: .navigationBar)
    }
}
#if GYMCOUNT_SYNC
private struct CompanionPreview: View {
    var companion = CompanionPreferences()
    @State private var language = ""
    @State private var exercise = ExerciseType.bicepCurl
    @State private var phase = LiveWorkoutState.Phase.training
    @State private var connected = true
    @State private var repetition: UUID?
    @State private var count = 0
    @State private var session = UUID()
    @State private var started = Date.now
    @State private var lastRep = Date.now
    @Environment(\.locale) private var appLocale

    private var strings: Bundle {
        guard !language.isEmpty, let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }

    var body: some View {
        GeometryReader { geometry in
            preview(side: min(320, geometry.size.width * 0.76, geometry.size.height * 0.38))
        }
        .navigationTitle(Text(companion.character.previewTitle()))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func preview(side: CGFloat) -> some View {
        List {
            Section {
                // Isolated, unsaved example for the existing phase picker.
                let inBreak = phase == .resting
                let reps = inBreak ? (count == 0 ? 10 : count) : count
                FitnessCompanionView(workout: LiveWorkoutState(
                    id: session, startedAt: inBreak ? lastRep.addingTimeInterval(-90) : started,
                    exercise: exercise, weight: exercise.equipment == .bodyweight ? 0 : 5,
                    group: inBreak ? 2 : 1, repetitions: reps, total: reps + (inBreak ? 8 : 0),
                    activityAt: inBreak ? lastRep : started, phase: phase, liveRepetition: repetition,
                    previousSetReps: inBreak ? 8 : nil, hasRestClock: inBreak), connected: connected,
                    strings: strings, stageSide: side)
                    .environment(\.locale, language.isEmpty ? appLocale : Locale(identifier: language))
                    .id(language + session.uuidString)
            }
            Section {
                Picker("预览语言", selection: $language) {
                    Text("跟随 App").tag("")
                    Text(verbatim: "简体中文").tag("zh-Hans")
                    Text(verbatim: "繁體中文").tag("zh-Hant")
                    Text(verbatim: "English").tag("en")
                    Text(verbatim: "한국어").tag("ko")
                    Text(verbatim: "日本語").tag("ja")
                }
                Picker("动作", selection: $exercise) {
                    ForEach(ExerciseType.liveOptions, id: \.self) { item in
                        Text(item.recordName).tag(item)
                    }
                }
                .onChange(of: exercise) {
                    count = 0
                    repetition = nil
                }
                Picker("训练状态", selection: $phase) {
                    ForEach([LiveWorkoutState.Phase.training, .resting, .idle, .paused, .review, .saving], id: \.self) {
                        Text($0.title).tag($0)
                    }
                }
                .accessibilityIdentifier("preview-training-phase")
                .onChange(of: phase) {
                    if phase == .resting { lastRep = .now.addingTimeInterval(-15) }
                }
                Toggle("手表已连接", isOn: $connected)
                Button("模拟一次动作") {
                    count += 1
                    repetition = UUID()
                }
                .disabled(!connected || phase != .training)
                Button("重置预览") {
                    session = UUID()
                    started = .now
                    exercise = .bicepCurl
                    phase = .training
                    connected = true
                    count = 0
                    repetition = nil
                }
            }
        }
    }
}
#endif
#endif
