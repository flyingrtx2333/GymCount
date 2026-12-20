#if GYMCOUNT_SYNC
import SwiftUI

struct MandarinRecordingSection: Identifiable {
    enum Category: CaseIterable {
        case encouragement, rest, counting, workout, exercises, quantities, completion, fragments

        init(clip: String) {
            switch clip.split(separator: "-", maxSplits: 1).first {
            case "encourage": self = .encouragement
            case "coach":
                self = clip.hasPrefix("coach-rest") || clip == "coach-soon" || clip == "coach-ready" ? .rest : .exercises
            case "count": self = .counting
            case "begin", "exercise", "completed": self = .exercises
            case "reps": self = .quantities
            case "finish" where clip != "finish-prefix": self = .completion
            case "number", "rep", "set", "finish": self = .fragments
            default: self = .workout
            }
        }

        var title: String {
            switch self {
            case .encouragement: String(localized: "鼓励语")
            case .rest: String(localized: "组间休息")
            case .counting: String(localized: "报数")
            case .workout: String(localized: "训练提示")
            case .exercises: String(localized: "动作播报")
            case .quantities: String(localized: "次数")
            case .completion: String(localized: "训练结束")
            case .fragments: String(localized: "数字与单位")
            }
        }
    }

    struct Recording: Identifiable {
        let id: String
        let title: String
        let numericTitle: String
        let audio: Data
    }

    let id: Category
    let recordings: [Recording]

    static func load(voice: MandarinCoachingVoice, traditional: Bool) async throws -> [Self] {
        struct Transcript: Decodable { let id: String; let text: String }
        guard let url = Bundle.main.url(forResource: "MandarinClipTitles", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let transcripts = try JSONDecoder().decode([Transcript].self, from: Data(contentsOf: url))
        var audio = try voice.recordings()
        let numbers = NumberFormatter()
        numbers.locale = Locale(identifier: traditional ? "zh_TW" : "zh_CN")
        numbers.numberStyle = .spellOut
        var groups: [Category: [Recording]] = [:]
        func append(id: String, text: String, data: Data) {
            let title = traditional ? text.applyingTransform(StringTransform("Hans-Hant"), reverse: false) ?? text : text
            var numericTitle = title
            if let suffix = id.split(separator: "-").last, let n = Int(suffix),
               let spoken = numbers.string(from: NSNumber(value: n)) {
                numericTitle = title.replacingOccurrences(of: spoken, with: String(n))
            }
            groups[Category(clip: id), default: []].append(Recording(id: id, title: title, numericTitle: numericTitle, audio: data))
        }
        for line in transcripts {
            if let data = audio.removeValue(forKey: line.id) { append(id: line.id, text: line.text, data: data) }
        }
        for (key, line) in TrainingCoach.Catalog.bundled.lines.sorted(by: { $0.key < $1.key }) {
            let id = "coach-" + key
            if let text = line["zh"], let data = audio.removeValue(forKey: id) {
                append(id: id, text: text, data: data)
            }
        }
        // A newly bundled recording is still playable before its transcript is supplied.
        for (key, data) in audio.sorted(by: { $0.key.localizedStandardCompare($1.key) == .orderedAscending }) {
            append(id: key, text: key, data: data)
        }
        return Category.allCases.compactMap { category in
            groups[category].map { Self(id: category, recordings: $0) }
        }
    }
}

struct MandarinVoiceLibraryView: View {
    @ObservedObject var live: PhoneLiveTraining
    private var preference = MandarinVoicePreference()
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var search = ""
    @State private var sections: [MandarinRecordingSection] = []
    @State private var loadedVoice: MandarinCoachingVoice?
    @State private var loadFailed = false
    @State private var playbackFailed = false

    private var selected: MandarinCoachingVoice { preference.voice }

    private var matchingSections: [MandarinRecordingSection] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return sections }
        return sections.compactMap { group in
            if group.id.title.localizedStandardContains(query) { return group }
            let matches = group.recordings.filter {
                $0.title.localizedStandardContains(query) || $0.numericTitle.localizedStandardContains(query)
            }
            return matches.isEmpty ? nil : MandarinRecordingSection(id: group.id, recordings: matches)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if typeSize.isAccessibilitySize { picker.pickerStyle(.menu) }
                else { picker.pickerStyle(.segmented) }
            }
            .frame(minHeight: Studio.controlHeight)
            .padding(.horizontal, Studio.inset)
            if loadedVoice != selected {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if loadFailed {
                ContentUnavailableView(String(localized: "无法读取录音"), systemImage: "waveform.slash")
            } else {
                let matches = matchingSections
                List {
                    ForEach(matches) { group in
                        Section {
                            ForEach(group.recordings) { recording in row(recording) }
                        } header: {
                            HStack {
                                Text(group.id.title)
                                Spacer()
                                Text(group.recordings.count.formatted()).monospacedDigit()
                            }
                            .font(Studio.Fonts.section).foregroundStyle(Studio.muted)
                            .textCase(nil)
                        }
                    }
                }
                .listStyle(.plain).recordListStyle()
                .overlay { if matches.isEmpty { ContentUnavailableView.search(text: search) } }
            }
        }
        .recordCanvasSpacing().background(Studio.background)
        .navigationTitle(String(localized: "声线试听")).navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if loadedVoice == selected, !loadFailed {
                ToolbarItem(placement: .topBarTrailing) {
                    Text("\(sections.reduce(0) { $0 + $1.recordings.count }) 段录音")
                        .font(Studio.Fonts.caption).foregroundStyle(Studio.muted).monospacedDigit()
                        .accessibilityIdentifier("voice-recording-total")
                }
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: String(localized: "搜索录音"))
        .task(id: selected) {
            let choice = selected
            do {
                let result = try await MandarinRecordingSection.load(voice: choice, traditional: Bundle.main.preferredLocalizations.first == "zh-Hant")
                guard !Task.isCancelled else { return }
                sections = result
                loadFailed = result.isEmpty
            } catch {
                guard !Task.isCancelled else { return }
                sections = []
                loadFailed = true
            }
            loadedVoice = choice
        }
        .onChange(of: selected) { live.stopVoicePreview() }
        .onChange(of: scenePhase) { if scenePhase != .active { live.stopVoicePreview() } }
        .onDisappear { live.stopVoicePreview() }
        .alert(String(localized: "无法播放这段录音"), isPresented: $playbackFailed) {
            Button(String(localized: "确定"), role: .cancel) {}
        }
    }

    private var picker: some View {
        Picker(String(localized: "中文播报声线"), selection: Binding<MandarinCoachingVoice?>(
            get: { preference.automatic ? nil : selected },
            set: { choice in
                if let choice { preference.manual = choice.rawValue }
                if preference.companion.isShown { preference.follows = choice == nil }
            }
        )) {
            if preference.companion.isShown {
                Text("跟随伴侣").tag(MandarinCoachingVoice?.none)
            }
            ForEach(MandarinCoachingVoice.available, id: \.self) { voice in
                Text(voice.title).tag(Optional(voice))
            }
        }
    }

    private func row(_ recording: MandarinRecordingSection.Recording) -> some View {
        let playing = live.previewingClip == recording.id
        return Button {
            playbackFailed = !live.toggleVoicePreview(id: recording.id, audio: recording.audio)
        } label: {
            HStack(spacing: 12) {
                Text(recording.title).font(Studio.Fonts.body)
                    .foregroundStyle(playing ? Studio.accent : Studio.ink)
                Spacer(minLength: 4)
                Image(systemName: playing ? "stop.circle.fill" : "play.circle")
                    .font(Studio.Fonts.body).imageScale(.large).foregroundStyle(playing ? Studio.accent : Studio.muted)
            }
            .frame(maxWidth: .infinity, minHeight: Studio.controlHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle()).disabled(live.workout != nil)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 0, leading: Studio.inset, bottom: 0, trailing: Studio.inset))
        .accessibilityLabel(recording.title)
        .accessibilityValue(playing ? String(localized: "正在播放") : "")
        .accessibilityHint(playing ? String(localized: "停止试听") : String(localized: "播放录音"))
        .accessibilityIdentifier("voice-clip-" + recording.id)
    }
}
#endif
