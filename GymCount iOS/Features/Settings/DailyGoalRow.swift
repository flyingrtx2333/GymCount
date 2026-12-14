import SwiftUI

struct DailyGoalRow: View {
    var companion = CompanionPreferences()
    @ObservedObject var reminder: PhoneTrainingReminder
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft = ""
    @FocusState.Binding var editing: Bool
    @State private var visible = false
    @ScaledMetric(relativeTo: .title2) private var numberSize: CGFloat = 42

    private var enteredMinutes: Int {
        guard !draft.isEmpty, draft.allSatisfy({ $0.wholeNumberValue != nil }) else { return reminder.goalMinutes }
        return max(1, draft.reduce(0) { min(240, $0 * 10 + ($1.wholeNumberValue ?? 0)) })
    }

    private func save(_ value: Int) {
        reminder.setGoalMinutes(value)
        draft = String(reminder.goalMinutes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("每日训练目标").font(.subheadline.weight(.semibold)).foregroundStyle(Studio.ink)
                .fixedSize(horizontal: false, vertical: true)
            controls
        }
        .padding(.vertical, 12)
        .padding(.leading, Studio.inset)
        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize || !companion.isShown ? 0 : 158, alignment: .leading)
        .background {
            if companion.isShown && !typeSize.isAccessibilitySize {
                GeometryReader { geometry in
                    let width = geometry.size.width, height = geometry.size.height
                    let size = min(height, max(0, width - 204))
                    ZStack(alignment: .bottomTrailing) {
                        Image(decorative: "TrainingRoom").resizable().scaledToFill()
                            .frame(width: width * 0.82, height: height, alignment: .bottom)
                            .clipped()
                            .mask(LinearGradient(stops: [
                                .init(color: .clear, location: 0.04), .init(color: .black, location: 0.55)
                            ], startPoint: .leading, endPoint: .trailing))
                            .overlay(LinearGradient(colors: [Studio.background, .clear, .clear, .clear],
                                                    startPoint: .top, endPoint: .bottom))
                        if size > 100 {
                            CompanionGreetingModel(character: companion.character, resting: false, request: reminder.goalMinutes, active: visible, activity: .goal)
                                .frame(width: size, height: size)
                        }
                    }.frame(width: width, height: height, alignment: .bottomTrailing)
                }
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .onAppear {
            draft = String(reminder.goalMinutes)
            visible = true
        }
        .onChange(of: editing) { _, focused in
            if !focused { save(enteredMinutes) }
        }
        .onChange(of: reminder.goalMinutes) { _, value in
            if !editing { draft = String(value) }
        }
        .onDisappear {
            visible = false
            if editing { save(enteredMinutes) }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            step(-1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                // Size the editor to its digits so the localized unit stays beside the value.
                Text(verbatim: draft.isEmpty ? "0" : String(draft.prefix(3)))
                    .padding(.horizontal, 2).hidden().accessibilityHidden(true)
                    .overlay {
                        TextField("每日训练目标", text: $draft, prompt: Text(verbatim: "0"))
                            .textFieldStyle(.plain).keyboardType(.numberPad).focused($editing)
                            .multilineTextAlignment(.center)
                            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { event in
                                guard let field = event.object as? UITextField, field.accessibilityIdentifier == "daily-training-goal" else { return }
                                DispatchQueue.main.async { if field.isFirstResponder { field.selectAll(nil) } }
                            }
                            .accessibilityIdentifier("daily-training-goal")
                    }
                    .font(.system(size: min(numberSize, 44), weight: .bold, design: .rounded))
                    .monospacedDigit().foregroundStyle(Studio.ink)
                Text("分钟").font(.subheadline.weight(.medium)).foregroundStyle(Studio.ink)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .frame(minWidth: 74, minHeight: Studio.controlHeight)
            .padding(.horizontal, 3)
            .overlay(alignment: .bottom) {
                if editing { Rectangle().fill(Studio.accent).frame(height: 1) }
            }
            .contentShape(Rectangle())
            .onTapGesture { editing = true }
            step(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func step(_ delta: Int) -> some View {
        let value = editing ? enteredMinutes : reminder.goalMinutes
        return Button {
            save(value + delta)
            editing = false
        } label: {
            Image(systemName: delta < 0 ? "minus" : "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(delta < 0 ? Studio.accent : Studio.onAccent)
                .frame(width: 32, height: 32)
                .background {
                    if delta < 0 { Circle().strokeBorder(Studio.accent, lineWidth: 1.5) }
                    else { Circle().fill(Studio.accent) }
                }
                .frame(width: Studio.controlHeight, height: Studio.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(RecordPressStyle())
        .disabled(!(1...240).contains(value + delta))
        .accessibilityLabel(Text(verbatim: (delta < 0 ? "−1 " : "+1 ") + String(localized: "分钟")))
        .accessibilityIdentifier(delta < 0 ? "daily-goal-decrease" : "daily-goal-increase")
    }
}
