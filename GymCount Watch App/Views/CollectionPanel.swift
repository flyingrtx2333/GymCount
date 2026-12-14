import SwiftUI

#if DEBUG || GYMCOUNT_CAPTURE
#if DEBUG || GYMCOUNT_INTERNAL_CAPTURE
// Shared by the live screen and layout previews; previews never start sensors or upload.
struct CollectionPanel: View {
    @Binding var exercise: String
    @Binding var actual: Int
    @Binding var notes: String
    let recording: Bool
    let reviewing: Bool
    let detected: Int
    let uploading: Bool
    let pending: Int
    let message: String
    let onStartStop: () -> Void
    let onUpload: () -> Void
    let onDiscard: () -> Void
    let onRetry: () -> Void
    var onBack: (() -> Void)? = nil
    var onPhoneSync: (() -> Void)? = nil
    var phoneConnecting = false
    var phoneMessage = ""
    var startingCapture = false
    var authorizing = false
    var needsAuthorization = false
    @State private var choosingExercise = false
    @State private var editingNotes = false

    private var exerciseName: String {
        if let training = ExerciseType(rawValue: exercise) { return training.displayName }
        switch exercise {
        case "rest": return String(localized: "静止")
        case "walking": return String(localized: "走动")
        case "other": return String(localized: "其他非训练")
        default: return String(localized: "其他非训练")
        }
    }

    var body: some View {
        VStack(spacing: GymStyle.spacing) {
            ScrollView {
            VStack(spacing: GymStyle.spacing) {
                if reviewing {
                    reviewCard
                } else {
                    if !recording {
                    Button { choosingExercise = true } label: {
                        HStack(spacing: 8) {
                            Image("Exercise-\(exercise)")
                                .renderingMode(.original)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 36, height: 36)
                                .accessibilityHidden(true)
                            Text(exerciseName).font(GymStyle.section)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(GymStyle.detail)
                                .foregroundStyle(GymStyle.muted)
                        }
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(recording || uploading)
                    .accessibilityIdentifier("capture.exercise")
                    }

                    if !recording {
                        Button { editingNotes = true } label: {
                            HStack(spacing: 4) {
                                Text(String(localized: "备注")).foregroundStyle(GymStyle.muted)
                                Spacer(minLength: 0)
                                Text(notes.isEmpty ? String(localized: "选填") : notes)
                                    .lineLimit(1).truncationMode(.tail)
                                    .foregroundStyle(GymStyle.muted)
                                Image(systemName: "chevron.right").font(GymStyle.detail)
                            }
                            .padding(.horizontal, 8)
                            .frame(minHeight: 44)
                            .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .disabled(uploading)
                        .accessibilityIdentifier("capture.notes")
                    }
                    if recording {
                    VStack(spacing: 2) {
                        Text(exercise == "bench_press" ? String(localized: "估计 · 结束核准") : String(localized: "手表计数"))
                            .font(GymStyle.detail)
                            .foregroundStyle(GymStyle.accent)
                        Text("\(detected)")
                            .font(GymStyle.counter)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .frame(maxWidth: .infinity)
                    }

                    actionButton(recording ? String(localized: "结束采集") : startingCapture ? String(localized: "正在准备采集…") : String(localized: "开始采集"),
                                 primary: !recording, action: onStartStop)
                        .disabled(uploading || (!recording && (startingCapture || authorizing || phoneConnecting)))
                        .accessibilityIdentifier("capture.startStop")
                    if !recording, let onPhoneSync {
                        Button(authorizing ? String(localized: "等待授权…") : phoneConnecting ? String(localized: "正在连接…") : needsAuthorization ? String(localized: "检查同步权限") : String(localized: "手机同步录像"), action: onPhoneSync)
                            .buttonStyle(GymActionStyle())
                            .disabled(phoneConnecting || startingCapture || authorizing || uploading)
                            .accessibilityIdentifier("capture.phoneSync")
                        if !phoneMessage.isEmpty {
                            Text(phoneMessage).font(GymStyle.detail).foregroundStyle(GymStyle.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                if reviewing {
                    actionButton(uploading ? String(localized: "正在上传") : String(localized: "确认并上传"),
                                 primary: true, action: onUpload)
                        .disabled(uploading)
                        .accessibilityIdentifier("capture.upload")
                    Button(String(localized: "丢弃此组"), role: .destructive, action: onDiscard)
                        .buttonStyle(GymActionStyle())
                        .disabled(uploading)
                }

                if pending > 0 {
                    actionButton(uploading ? String(localized: "正在上传") : String(localized: "重试上传 · \(pending) 组"),
                                 primary: false, action: onRetry)
                        .disabled(uploading || recording || reviewing)
                }
                if !message.isEmpty, !(uploading && message == String(localized: "正在上传…")), message != phoneMessage {
                    Text(message)
                        .font(GymStyle.detail)
                        .foregroundStyle(GymStyle.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("capture.message")
                }

            }
            .padding(.horizontal, GymStyle.inset)
            .padding(.bottom, 12)
            }
        }
        .gymPage()
        .gymNavigationTitle(reviewing ? String(localized: "确认采集") : recording ? exerciseName : String(localized: "采集"),
                            back: recording || reviewing || startingCapture ? nil : onBack, fullHeightScroll: true)
        .sheet(isPresented: $editingNotes) {
            NavigationStack {
            ScrollView {
                VStack(spacing: 8) {
                    TextField(String(localized: "握持方式、负重等"), text: $notes).font(GymStyle.body)
                    Button(String(localized: "完成")) { editingNotes = false }
                        .buttonStyle(GymActionStyle(primary: true))
                }
                .gymPageContent()
            }
            .gymPage().gymNavigationTitle(String(localized: "备注"), back: { editingNotes = false }, fullHeightScroll: true)
            .tint(GymStyle.accent)
            }
        }
        .sheet(isPresented: $choosingExercise) {
            NavigationStack {
                ScrollView {
                VStack(spacing: GymStyle.spacing) {
                    ForEach(ExerciseType.trainingOptions, id: \.self) { action in
                        exerciseOption(action.displayName, value: action.rawValue)
                    }
                    exerciseOption(String(localized: "静止"), value: "rest")
                    exerciseOption(String(localized: "走动"), value: "walking")
                    exerciseOption(String(localized: "其他非训练"), value: "other")
                }
                .gymPageContent()
                }
                .gymPage()
                .gymNavigationTitle(String(localized: "选择动作"), back: { choosingExercise = false }, fullHeightScroll: true)
                .tint(GymStyle.accent)
            }
        }
    }

    private var reviewCard: some View {
        VStack(spacing: GymStyle.spacing) {
            HStack {
                Text(String(localized: "已识别"))
                Spacer()
                Text(String(localized: "\(detected) 次")).foregroundStyle(GymStyle.ink)
            }
                .font(GymStyle.detail)
                .foregroundStyle(GymStyle.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 12))
            if ["rest", "walking", "other"].contains(exercise) {
                Text(String(localized: "实际次数：0")).font(GymStyle.body)
            } else {
            Text(String(localized: "实际次数"))
                .font(GymStyle.detail)
                .foregroundStyle(GymStyle.muted)
            HStack(spacing: 6) {
                countButton("minus", label: String(localized: "减少实际次数"), disabled: uploading || actual == 0) { actual -= 1 }
                VStack(spacing: 2) {
                    Text("\(actual)")
                        .font(GymStyle.counter)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity)
                countButton("plus", label: String(localized: "增加实际次数"), disabled: uploading || actual == 500) { actual += 1 }
            }
            }
        }
    }

    private func countButton(_ icon: String, label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(GymStyle.body)
                .frame(width: 44, height: 44)
                .background(GymStyle.surface, in: Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled || uploading)
        .accessibilityLabel(label)
    }

    private func actionButton(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(GymActionStyle(primary: primary))
    }

    private func exerciseOption(_ name: String, value: String) -> some View {
        Button {
            exercise = value
            choosingExercise = false
        } label: {
            HStack(spacing: 8) {
                Image("Exercise-\(value)")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text(name)
                Spacer()
                if exercise == value { Image(systemName: "checkmark").foregroundStyle(GymStyle.accent) }
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
            .background(GymStyle.surface, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
#endif
#endif
