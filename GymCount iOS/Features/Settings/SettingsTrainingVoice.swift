#if GYMCOUNT_SYNC
import SwiftUI

struct SettingsTrainingVoice: View {
    @ObservedObject var live: PhoneLiveTraining
    @AppStorage("training.voice.count") private var speakCount = true
    @AppStorage("training.voice.form") private var speakForm = true
    @AppStorage("training.voice.encouragement") private var speakEncouragement = true
    @AppStorage("training.voice.rest") private var speakRest = true
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RecordSectionTitle(String(localized: "训练播报"))
                    .accessibilityIdentifier("settings-training-voice")
                Spacer(minLength: 4)
                if !live.voiceEnabled {
                    Button(action: live.toggleVoice) {
                        Label(String(localized: "开启训练语音"), systemImage: "speaker.slash")
                            .font(Studio.Fonts.caption).frame(minHeight: Studio.controlHeight)
                    }
                    .accessibilityIdentifier("settings-enable-training-voice")
                }
            }
            .frame(minHeight: 38)
            .padding(.horizontal, Studio.inset)
            if Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true,
               !MandarinCoachingVoice.available.isEmpty {
                VoiceSampleRow(live: live)
                    .padding(.horizontal, Studio.inset)
                    .padding(.bottom, 10)
            }
            VStack(spacing: 0) {
                option("次数播报", "dumbbell", $speakCount, "voice-count")
                separator
                option("动作指导", "figure.strengthtraining.traditional", $speakForm, "voice-form")
                separator
                option("鼓励与达标", "trophy", $speakEncouragement, "voice-encouragement")
                separator
                option("组间休息提醒", "stopwatch", $speakRest, "voice-rest")
            }
            .padding(.horizontal, Studio.inset)
            .background(Studio.surface)
        }
    }

    private var separator: some View {
        Rectangle().fill(Studio.line).frame(height: Studio.hairline)
            .padding(.leading, typeSize.isAccessibilitySize ? 0 : 40)
    }

    private func option(_ name: LocalizedStringKey, _ symbol: String,
                        _ enabled: Binding<Bool>, _ id: String) -> some View {
        Toggle(isOn: enabled) {
            HStack(spacing: 12) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: symbol).font(.body).imageScale(.large)
                        .frame(width: 28).foregroundStyle(Studio.accent).accessibilityHidden(true)
                }
                Text(name).font(Studio.Fonts.body.weight(.medium)).foregroundStyle(Studio.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
        .frame(minHeight: 50).padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
        .accessibilityIdentifier(id)
    }
}

private struct VoiceSampleRow: View {
    @ObservedObject var live: PhoneLiveTraining
    private var preference = MandarinVoicePreference()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sample: (voice: MandarinCoachingVoice, audio: Data?)?
    @State private var failed = false

    private var voice: MandarinCoachingVoice { preference.voice }
    private var previewID: String { "settings-" + voice.rawValue }
    private var playing: Bool { live.previewingClip == previewID }

    var body: some View {
        HStack(spacing: 10) {
            NavigationLink {
                MandarinVoiceLibraryView(live: live)
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("中文播报声线").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                        HStack(spacing: 6) {
                            Text(voice.title).font(.headline)
                            Image(systemName: "chevron.forward").font(.caption.weight(.semibold))
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        }.foregroundStyle(Studio.ink)
                    }
                    .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
                    if !typeSize.isAccessibilitySize {
                        VoiceSampleWave(playing: playing).frame(height: 58)
                    } else {
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(String(localized: "中文播报声线"))
            .accessibilityValue(voice.title)
            .accessibilityIdentifier("settings-mandarin-voice")
            Button {
                guard let sample, sample.voice == voice, let audio = sample.audio else { failed = true; return }
                failed = !live.toggleVoicePreview(id: previewID, audio: audio)
            } label: {
                Image(systemName: playing ? "stop.fill" : "play.fill")
                    .font(.system(size: 17, weight: .bold)).foregroundStyle(Studio.surface)
                    .offset(x: playing ? 0 : 1)
                    .frame(width: 38, height: 38).background(Studio.ink, in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .disabled(live.workout != nil || sample?.voice != voice)
            .accessibilityLabel(playing ? String(localized: "停止试听") : String(localized: "声线试听"))
            .accessibilityValue(voice.title)
            .accessibilityIdentifier("settings-voice-preview")
        }
        .buttonStyle(RecordPressStyle())
        .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 16).fill(Studio.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(LinearGradient(colors: [Studio.accent.opacity(0.04), Studio.accent.opacity(0.14)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .strokeBorder(Studio.accent.opacity(0.12), lineWidth: Studio.hairline)
                }
        }
        .task(id: voice) {
            // Decode only the sample, never the coaching library on the main actor.
            let selected = voice
            let audio = await Task.detached(priority: .utility) {
                try? Sample.load(selected.resource)
            }.value
            guard !Task.isCancelled else { return }
            sample = (selected, audio)
        }
        .onChange(of: voice) { old, _ in
            if live.previewingClip == "settings-" + old.rawValue { live.stopVoicePreview() }
        }
        .onChange(of: scenePhase) { if scenePhase != .active { stopSample() } }
        .onChange(of: live.workout?.id) { stopSample() }
        .onDisappear { stopSample() }
        .alert(String(localized: "无法播放这段录音"), isPresented: $failed) {
            Button(String(localized: "确定"), role: .cancel) {}
        }
    }

    private func stopSample() {
        if playing { live.stopVoicePreview() }
    }

    private struct Sample: Decodable {
        let rhythm: Data
        enum CodingKeys: String, CodingKey { case rhythm = "encourage-rhythm" }

        nonisolated static func load(_ resource: String) throws -> Data {
            guard let url = Bundle.main.url(forResource: resource, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url)).rhythm
        }
    }
}

/// Decorative voice motif. The animation runs only while the sample is playing.
private struct VoiceSampleWave: View {
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/30, paused: !playing || reduced)) { frame in
            let time = playing && !reduced ? frame.date.timeIntervalSinceReferenceDate : 0
            Canvas { context, size in
                let count = max(1, Int(size.width / 5.5))
                let step = size.width / CGFloat(count)
                let colors = [Studio.accent, Studio.accent.opacity(0.45), Studio.accent, Studio.accent.opacity(0.78)]
                for i in 0..<count {
                    let x = (Double(i) + 0.5) / Double(count)
                    let peak = 0.85 * exp(-pow((x - 0.36) / 0.105, 2))
                    let side = 0.42 * exp(-pow((x - 0.64) / 0.15, 2)) + 0.44 * exp(-pow((x - 0.16) / 0.085, 2))
                    let pulse = time == 0 ? 1 : 0.8 + 0.25 * sin(x * 26 - time * 13)
                    let height = max(3, size.height * (peak + side) * pulse * (0.95 + 0.08 * sin(76 * x)))
                    let rect = CGRect(x: step * (CGFloat(i) + 0.13), y: (size.height - height) / 2,
                                      width: step * 0.74, height: height)
                    let gradient = GraphicsContext.Shading.linearGradient(Gradient(colors: colors),
                        startPoint: CGPoint(x: rect.minX, y: rect.midY), endPoint: CGPoint(x: rect.maxX, y: rect.midY))
                    context.fill(Path(roundedRect: rect, cornerRadius: step / 2), with: gradient)
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}
#endif
