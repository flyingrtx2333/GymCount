#if GYMCOUNT_SYNC
import AppIntents
import IntentsUI
import SwiftUI

struct SiriWorkoutSettingsView: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var saved: [ExerciseType: INVoiceShortcut] = [:]
    @State private var selection: VoiceShortcutSelection?
    @State private var lookupFailed = false
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if lookupFailed {
                    Button { Task { await reload() } } label: {
                        Label("无法读取已添加的口令，轻点重试", systemImage: "arrow.clockwise")
                            .font(Studio.Fonts.body)
                    }.buttonStyle(RecordPressStyle())
                }
                ForEach(ExerciseType.liveOptions, id: \.self) { exercise in
                    shortcutRow(exercise)
                    Rectangle().fill(Studio.line).frame(height: Studio.hairline)
                        .padding(.leading, typeSize.isAccessibilitySize ? 0 : 56)
                }
                DisclosureGroup("在「快捷指令」中设置") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("选「开始健身计数」，指定动作，再把快捷指令命名为要说的口令。")
                        Text("在手表上使用时，打开快捷指令的「详细信息」，开启「在 Apple Watch 上显示」。")
                        ShortcutsLink()
                            .accessibilityIdentifier("siri-open-shortcuts")
                    }
                    .font(Studio.Fonts.body).foregroundStyle(Studio.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                }
                .font(Studio.Fonts.section)
                .padding(.vertical, Studio.spacing)
            }
            .padding(.horizontal, Studio.inset)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .recordCanvasSpacing()
        .background(Studio.background)
        .navigationTitle("Siri 语音启动")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task(id: phase) { if phase == .active { await reload() } }
        // Some system versions save immediately, even if the sheet is swiped away.
        .sheet(item: $selection, onDismiss: { Task { await reload() } }) { item in
            VoiceShortcutEditor(item: item) { result in
                selection = nil
                switch result {
                case .saved(let shortcut): saved[item.exercise] = shortcut
                case .deleted: saved.removeValue(forKey: item.exercise)
                case .cancelled: break
                case .failed(let message): errorMessage = message
                }
            }
        }
        .alert("Siri 语音启动", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("确定", role: .cancel) {}
        } message: { Text(errorMessage ?? "") }
    }

    private func shortcutRow(_ exercise: ExerciseType) -> some View {
        let existing = saved[exercise]
        let suggested = WorkoutVoiceShortcut.phrase(for: exercise)
        let phrase = existing?.invocationPhrase ?? suggested
        let action = existing == nil ? String(localized: "添加") : String(localized: "编辑")
        return Button {
            selection = VoiceShortcutSelection(exercise: exercise, existing: existing)
        } label: {
            HStack(spacing: 12) {
                if !typeSize.isAccessibilitySize {
                    RecordExerciseIcon(exercise: exercise, size: 44)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(phrase).font(Studio.Fonts.body.weight(.medium)).foregroundStyle(Studio.ink)
                    if phrase != suggested {
                        Text(exercise.displayName).font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    }
                    if exercise.usesManualCounting {
                        Text("手动计数").font(Studio.Fonts.caption).foregroundStyle(Studio.muted)
                    }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    Image(systemName: existing == nil ? "plus.circle" : "checkmark.circle.fill")
                        .font(Studio.Fonts.rowMetric)
                        .foregroundStyle(existing == nil ? Studio.accent : Studio.success)
                    if !typeSize.isAccessibilitySize {
                        Text(action).font(Studio.Fonts.control).foregroundStyle(Studio.accent)
                    }
                }
                .fixedSize().accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: Studio.rowHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioRowPressStyle())
        .accessibilityValue(Text(action))
        .accessibilityIdentifier("siri-shortcut-" + exercise.rawValue)
    }

    private func reload() async {
        do {
            let shortcuts = try await INVoiceShortcutCenter.shared.allVoiceShortcuts()
            guard !Task.isCancelled else { return }
            var current: [ExerciseType: INVoiceShortcut] = [:]
            for shortcut in shortcuts {
                guard let activity = shortcut.shortcut.userActivity,
                      let exercise = WorkoutVoiceShortcut.exercise(from: activity) else { continue }
                current[exercise] = shortcut
            }
            saved = current
            lookupFailed = false
        } catch {
            if !Task.isCancelled { lookupFailed = true }
        }
    }
}

private struct VoiceShortcutSelection: Identifiable {
    let exercise: ExerciseType
    let existing: INVoiceShortcut?
    var id: ExerciseType { exercise }
}

private struct VoiceShortcutEditor: UIViewControllerRepresentable {
    enum Outcome {
        case saved(INVoiceShortcut), deleted, cancelled, failed(String)
    }

    let item: VoiceShortcutSelection
    let finish: (Outcome) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> UIViewController {
        if let existing = item.existing {
            let editor = INUIEditVoiceShortcutViewController(voiceShortcut: existing)
            editor.delegate = context.coordinator
            return editor
        }
        let shortcut = INShortcut(userActivity: WorkoutVoiceShortcut.activity(for: item.exercise))
        let editor = INUIAddVoiceShortcutViewController(shortcut: shortcut)
        editor.delegate = context.coordinator
        return editor
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}

    final class Coordinator: NSObject, INUIAddVoiceShortcutViewControllerDelegate, INUIEditVoiceShortcutViewControllerDelegate {
        let finish: (Outcome) -> Void
        init(finish: @escaping (Outcome) -> Void) { self.finish = finish }

        private func didSave(_ shortcut: INVoiceShortcut?, error: Error?) {
            if let error { finish(.failed(error.localizedDescription)) }
            else if let shortcut { finish(.saved(shortcut)) }
            else { finish(.failed(String(localized: "未能保存口令，请在「快捷指令」中设置。"))) }
        }

        func addVoiceShortcutViewController(_ controller: INUIAddVoiceShortcutViewController,
                                            didFinishWith shortcut: INVoiceShortcut?, error: Error?) {
            didSave(shortcut, error: error)
        }

        func addVoiceShortcutViewControllerDidCancel(_ controller: INUIAddVoiceShortcutViewController) {
            finish(.cancelled)
        }

        func editVoiceShortcutViewController(_ controller: INUIEditVoiceShortcutViewController,
                                             didUpdate shortcut: INVoiceShortcut?, error: Error?) {
            didSave(shortcut, error: error)
        }

        func editVoiceShortcutViewController(_ controller: INUIEditVoiceShortcutViewController,
                                             didDeleteVoiceShortcutWithIdentifier identifier: UUID) {
            finish(.deleted)
        }

        func editVoiceShortcutViewControllerDidCancel(_ controller: INUIEditVoiceShortcutViewController) {
            finish(.cancelled)
        }
    }
}
#endif
